"""`obs status` logic, with a fake Logfire client (no network, no token), and what is traced."""

import datetime as dt
import json
from pathlib import Path
from typing import Annotated, Any

import httpx
from asgi_lifespan import LifespanManager
from fastapi import Depends, FastAPI, HTTPException
from logfire.testing import CaptureLogfire
from pydantic import BaseModel

from my_project import obs
from my_project.observability import (
    deployed_commit,
    instrument_api,
)
from my_project.settings import PREFIX


async def test_instrumented_startup() -> None:
    """ASGITransport alone skips startup. Exercise the real integration without a database."""
    app = FastAPI()
    instrument_api(app)
    async with LifespanManager(app):
        assert app.openapi()["openapi"]


class FakeClient:
    def __init__(self, *answers: list[dict[str, Any]]) -> None:
        self.answers = list(answers)
        self.queries: list[str] = []

    def query_json_rows(
        self,
        sql: str,
        *,
        min_timestamp: dt.datetime,
        limit: int | None = None,
        environment: str | list[str] | None = None,
    ) -> Any:
        self.queries.append(sql)
        return {"columns": [], "rows": self.answers.pop(0)}


def test_status_reports_the_deployed_version_and_its_errors() -> None:
    client = FakeClient(
        [{"service_version": "abc1234def", "first_seen": "2026-11-18T10:00:00Z"}],
        [
            {
                "start_timestamp": "2026-11-18T10:05:00Z",
                "exception_type": "ValueError",
                "exception_message": "boom",
            }
        ],
    )
    status = obs.fetch_status(client, "production")
    assert status.version == "abc1234def"
    assert status.first_seen == dt.datetime(2026, 11, 18, 10, tzinfo=dt.UTC)
    assert "ValueError: boom" in status.summary()
    # Errors are chosen by level and status: the exception behind a 4xx is not one.
    assert obs.ERRORS in client.queries[1]
    assert "is_exception" not in client.queries[1]


def test_status_without_traces() -> None:
    status = obs.fetch_status(FakeClient([]), "production")
    assert status.version is None
    assert "No traces" in status.summary()


def test_wait_for_commit_stops_when_the_commit_shows_up() -> None:
    versions = iter(["old0000", "old0000", "abc1234def"])
    sleeps: list[float] = []

    def fetch() -> obs.Status:
        return obs.Status("production", next(versions), None, [])

    status, seen, _ = obs.wait_for_commit(fetch, "abc1234", minutes=5, sleep=sleeps.append)
    assert seen
    assert status.version == "abc1234def"
    assert len(sleeps) == 2


def test_waiting_calls_production_which_starts_a_deployment_nobody_has_called() -> None:
    """Logfire knows the new version only once it has sent a trace, and it sends its first when
    something calls it: the wait itself asks /api/healthz."""
    asked: list[str] = []

    def fetch() -> obs.Status:
        return obs.Status("production", "abc1234def" if asked else "old0000", None, [])

    def health() -> str:
        asked.append("healthz")
        return "abc1234def"

    # Zero minutes: production answers with the commit at the deadline, so its traces get one
    # more round instead of a "not deployed".
    status, seen, live = obs.wait_for_commit(
        fetch, "abc1234", minutes=0, sleep=lambda _: None, health=health
    )
    assert seen
    assert status.version == "abc1234def"
    assert live == "abc1234def"
    assert asked == ["healthz"]


def test_waiting_stops_at_the_deadline_and_says_what_production_answered() -> None:
    def old() -> obs.Status:
        return obs.Status("production", "old0000", None, [])

    url = "https://api.example.com"
    rounds: list[float] = []

    # Production still runs the old commit: the deploy has not arrived.
    _, seen, live = obs.wait_for_commit(
        old, "abc1234", minutes=0, sleep=rounds.append, health=lambda: "old0000aaaa"
    )
    assert (seen, live, rounds) == (False, "old0000aaaa", [])
    assert "deploy log" in obs.not_seen("abc1234", 0, url, live)

    # Production runs the commit and Logfire never hears of it: one more round, then stop.
    _, seen, live = obs.wait_for_commit(
        old, "abc1234", minutes=0, sleep=rounds.append, health=lambda: "abc1234def"
    )
    assert (seen, live, len(rounds)) == (False, "abc1234def", 1)
    assert "LOGFIRE_TOKEN" in obs.not_seen("abc1234", 0, url, live)

    # No answer, and no address at all.
    assert "PRODUCTION_URL" in obs.not_seen("abc1234", 0, url, None)
    assert "request its /api/healthz once" in obs.not_seen("abc1234", 0, "", None)


def test_ask_health_reads_the_commit_and_survives_no_answer() -> None:
    urls: list[str] = []

    def answers(url: str) -> Any:
        urls.append(url)
        return {"status": "ok", "version": "0.1.0", "commit": "abc1234def"}

    def unreachable(url: str) -> Any:
        raise httpx.ConnectError("no route")

    assert obs.ask_health("https://api.example.com/", answers) == "abc1234def"
    assert urls == ["https://api.example.com/api/healthz"]
    assert obs.ask_health("https://api.example.com", lambda _: {"commit": None}) is None
    assert obs.ask_health("https://api.example.com", lambda _: ["not", "ours"]) is None
    assert obs.ask_health("https://api.example.com", unreachable) is None


def test_read_token_prefers_the_environment(tmp_path: Path) -> None:
    token_file = tmp_path / "token"
    token_file.write_text("from-file\n", encoding="utf-8")
    assert obs.read_token({obs.TOKEN_ENV: "from-env"}, token_file) == "from-env"
    assert obs.read_token({}, token_file) == "from-file"
    assert obs.read_token({}, tmp_path / "missing") is None


def test_deployed_commit_reads_our_variable_then_the_platforms(tmp_path: Path) -> None:
    missing = tmp_path / "DEPLOYED_COMMIT"
    assert deployed_commit({}, missing) is None
    assert deployed_commit({"RAILWAY_GIT_COMMIT_SHA": "r1"}, missing) == "r1"
    both = {f"{PREFIX}COMMIT": "own", "RENDER_GIT_COMMIT": "r2"}
    assert deployed_commit(both, missing) == "own"
    missing.write_text("f1\n", encoding="utf-8")
    assert deployed_commit({}, missing) == "f1"


class ResetBody(BaseModel):
    email: str
    code: str


async def test_requests_are_traced_without_their_arguments(capfire: CaptureLogfire) -> None:
    """Neither a request's body nor its signed-in user reaches Logfire; a validation error does,
    without the value that was sent."""
    app = FastAPI()

    @app.post("/reset")
    async def reset(body: ResetBody) -> None: ...

    instrument_api(app)
    transport = httpx.ASGITransport(app=app)
    async with httpx.AsyncClient(transport=transport, base_url="http://test") as http:
        await http.post("/reset", json={"email": "ada@example.com", "code": "ABCD-EFGH"})
        await http.post("/reset", json={"email": "ada@example.com"})
    spans = capfire.exporter.exported_spans_as_dict()
    traced = json.dumps([span["attributes"] for span in spans], default=str)
    assert "fastapi.arguments.errors" in traced
    assert "ada@example.com" not in traced
    assert "ABCD-EFGH" not in traced


def not_signed_in() -> str:
    raise HTTPException(401, "Not signed in.")


async def test_a_401_is_recorded_below_the_error_level_and_a_500_at_it(
    capfire: CaptureLogfire,
) -> None:
    """What `obs status` counts (`obs.ERRORS`): a signed-out visitor's 401 is a warning, although
    its `HTTPException` is recorded; an unhandled exception is an error."""
    app = FastAPI()

    @app.get("/me")
    async def me(user: Annotated[str, Depends(not_signed_in)]) -> str:
        return user

    @app.get("/boom")
    async def boom() -> None:
        raise ValueError("boom")

    def levels() -> list[int]:
        spans = capfire.exporter.exported_spans_as_dict()
        capfire.exporter.clear()
        return [span["attributes"].get("logfire.level_num", 0) for span in spans]

    instrument_api(app)
    transport = httpx.ASGITransport(app=app, raise_app_exceptions=False)
    async with httpx.AsyncClient(transport=transport, base_url="http://test") as http:
        assert (await http.get("/me")).status_code == 401
        signed_out = levels()
        assert (await http.get("/boom")).status_code == 500
        failed = levels()
    assert 0 < max(signed_out) < obs.ERROR_LEVEL
    assert max(failed) >= obs.ERROR_LEVEL
