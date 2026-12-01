"""Production status read from Logfire traces (`my-project obs status`).

Answers what you ask after merging to main: which commit is deployed and since when, and which
errors happened since it arrived. An error is what failed in the service: an unhandled exception
or a 5xx response. A 4xx is the API answering as designed (a 401 until someone signs in, a 404,
a 422): Logfire keeps its `HTTPException` at warning level, and it does not count.

Logfire only knows a version from the traces it sent, and a deployment that nobody has called yet
has sent none (on a platform that runs the API as functions, it starts with its first request).
So while it waits for a commit, `obs status` asks production's own /api/healthz (`PRODUCTION_URL`):
the request starts the new version, which records "api started", and the answer says which
commit production runs.

Read-only: it uses a *read* token of the Logfire project, kept outside the repository (the LOGFIRE_READ_TOKEN variable or the file ~/.config/my-project/logfire-read-token).
"""

import datetime as dt
import os
import re
from collections.abc import Callable, Mapping
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Protocol

import httpx

PROJECT = "my-project"
SERVICE = f"{PROJECT}-api"
#: Where production serves /api. Generated as the platform's usual address for this project:
#: change it here when the real one differs (`obs status --url` replaces it for one run), or
#: leave it empty to ask nothing. `fmt: skip` keeps it on one line whatever its length.
PRODUCTION_URL = "https://full-stack-blueprint-example-api.onrender.com"  # fmt: skip
TOKEN_ENV = "LOGFIRE_READ_TOKEN"  # noqa: S105
TOKEN_FILE = Path.home() / ".config" / PROJECT / "logfire-read-token"
#: From this level on a record is an error (Logfire's numeric levels: 13 = warning, 17 = error).
ERROR_LEVEL = 17
#: The records that count as errors. Not `is_exception`: it is also true for the `HTTPException`
#: behind a 4xx, which Logfire records as a warning.
ERRORS = f"(level >= {ERROR_LEVEL} OR http_response_status_code >= 500)"
_COMMIT = re.compile(r"[0-9a-f]{7,40}")
_ENVIRONMENT = re.compile(r"[A-Za-z0-9_.-]+")

Row = dict[str, Any]


class QueryClient(Protocol):
    def query_json_rows(
        self,
        sql: str,
        *,
        min_timestamp: dt.datetime,
        limit: int | None = None,
        environment: str | list[str] | None = None,
    ) -> Any: ...


def read_token(env: Mapping[str, str] | None = None, token_file: Path = TOKEN_FILE) -> str | None:
    """The read token: the environment variable first, then the local file."""
    environ = os.environ if env is None else env
    token = environ.get(TOKEN_ENV, "").strip()
    if token:
        return token
    try:
        return token_file.read_text(encoding="utf-8").strip() or None
    except OSError:
        return None


def is_commit(version: str | None, commit: str) -> bool:
    """Is `version` the requested commit? Accepts an abbreviated hash (7+ characters)."""
    wanted = commit.strip().lower()
    return bool(version) and bool(_COMMIT.fullmatch(wanted)) and str(version).startswith(wanted)


@dataclass
class Status:
    environment: str
    version: str | None
    first_seen: dt.datetime | None
    errors: list[Row]

    def summary(self) -> str:
        lines = [f"Environment: {self.environment}"]
        if self.version is None:
            lines.append(f"No traces from {SERVICE} yet.")
            return "\n".join(lines)
        lines.append(
            f"Deployed version: {self.version} (first seen {self.first_seen:%Y-%m-%d %H:%M} UTC)"
        )
        if not self.errors:
            lines.append("Errors since then: none.")
        else:
            lines.append(f"Errors since then: {len(self.errors)}")
            for row in self.errors:
                what = row.get("exception_type") or row.get("span_name") or "error"
                detail = row.get("exception_message") or row.get("message") or ""
                lines.append(f"  {row.get('start_timestamp')}  {what}: {str(detail)[:160]}")
        return "\n".join(lines)


def _parse(value: Any) -> dt.datetime | None:
    if not value:
        return None
    parsed = dt.datetime.fromisoformat(str(value))
    return parsed if parsed.tzinfo else parsed.replace(tzinfo=dt.UTC)


def _rows(payload: Any) -> list[Row]:
    rows = payload.get("rows", []) if isinstance(payload, dict) else payload
    return [dict(row) for row in rows or []]


def fetch_status(client: QueryClient, environment: str, *, days: int = 7) -> Status:
    if not _ENVIRONMENT.fullmatch(environment):
        raise ValueError(f"Invalid environment name: {environment!r}")
    since = dt.datetime.now(dt.UTC) - dt.timedelta(days=days)
    where = f"service_name = '{SERVICE}'"
    versions = _rows(
        client.query_json_rows(
            f"SELECT service_version, min(start_timestamp) AS first_seen, "
            f"max(start_timestamp) AS last_seen FROM records WHERE {where} "
            f"GROUP BY service_version ORDER BY last_seen DESC LIMIT 1",
            min_timestamp=since,
            environment=environment,
        )
    )
    if not versions:
        return Status(environment, None, None, [])
    current = versions[0]
    first_seen = _parse(current.get("first_seen"))
    errors = _rows(
        client.query_json_rows(
            f"SELECT start_timestamp, span_name, message, exception_type, exception_message "
            f"FROM records WHERE {where} AND {ERRORS} "
            f"ORDER BY start_timestamp DESC LIMIT 20",
            min_timestamp=first_seen or since,
            environment=environment,
        )
    )
    return Status(environment, current.get("service_version"), first_seen, errors)


def _get_json(url: str) -> Any:
    return httpx.get(url, timeout=10.0, follow_redirects=True).json()


def ask_health(url: str, get: Callable[[str], Any] = _get_json) -> str | None:
    """The commit production's /api/healthz answers with; None when it gives none (no answer, not
    this API, or a deployment that does not know its commit)."""
    try:
        payload = get(f"{url.rstrip('/')}/api/healthz")
    except httpx.HTTPError, ValueError:
        return None
    commit = payload.get("commit") if isinstance(payload, dict) else None
    return commit if isinstance(commit, str) and commit else None


def wait_for_commit(
    fetch: Callable[[], Status],
    commit: str,
    *,
    minutes: float,
    sleep: Callable[[float], None],
    poll_s: float = 30.0,
    health: Callable[[], str | None] | None = None,
) -> tuple[Status, bool, str | None]:
    """Poll until `commit` is the deployed version or `minutes` pass.

    Each round that does not see it calls `health` (`ask_health` on production), which starts a
    deployment nobody has called yet. Returns (status, seen, the commit `health` last answered).
    The minutes bound the wait for the deploy: when production first answers with the commit at
    the deadline, its traces get one more round to arrive.
    """
    deadline = dt.datetime.now(dt.UTC) + dt.timedelta(minutes=minutes)
    live: str | None = None
    while True:
        status = fetch()
        if is_commit(status.version, commit):
            return status, True, live
        was_live = is_commit(live, commit)
        if health is not None:
            live = health()
        late = dt.datetime.now(dt.UTC) >= deadline
        if late and (was_live or not is_commit(live, commit)):
            return status, False, live
        sleep(poll_s)


def not_seen(commit: str, minutes: float, url: str, live: str | None) -> str:
    """Why `commit` is not the version in the traces after the wait, and where to look next:
    `live` is what production's own /api/healthz last answered (`wait_for_commit`)."""
    head = f"Commit {commit} is not the deployed version in Logfire after {minutes:g} minutes."
    if not url:
        return (
            f"{head} No production address is set (PRODUCTION_URL in obs.py, or --url), so "
            "nothing called the new deployment, and one that nobody has called yet sends no "
            "trace: request its /api/healthz once and run this again."
        )
    healthz = f"{url.rstrip('/')}/api/healthz"
    if live is None:
        return (
            f"{head} {healthz} gave no commit: if production is at another address, write it "
            "in PRODUCTION_URL (obs.py) or pass --url; if not, look at the platform's deploy log."
        )
    if is_commit(live, commit):
        return (
            f"{head} But {healthz} answers with it: the deploy arrived and its traces did not. "
            "Check LOGFIRE_TOKEN on the API's platform."
        )
    return (
        f"{head} {healthz} still answers with {live[:12]}: the deploy has not arrived. Look at "
        "the platform's deploy log."
    )
