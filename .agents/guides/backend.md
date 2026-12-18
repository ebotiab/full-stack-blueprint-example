# Python backend

- `backend/`: the API. Python 3.15 (`.python-version`) with uv, FastAPI, asyncpg (no ORM), pydantic-settings, Typer, Logfire.
  - `src/my_project/api/`: the app (`main.py`) and its routes (`routes.py`). Every route is under `/api`.
  - `src/my_project/db/`: the connection pool (`pool.py`), the migration runner (`migrate.py`) and the SQL migrations (`migrations/NNNN_name.sql`).
  - `src/my_project/auth/`: sign-in. Accounts, sessions and API keys in PostgreSQL (`0002_auth.sql`), the `CurrentUser`/`AdminUser` dependencies (`deps.py`) and `/api/auth/*` (`routes.py`). The package docstring lists its invariants.
  - `src/my_project/settings.py`: configuration from environment variables prefixed `MY_PROJECT_`; defaults work locally.
  - `src/my_project/agent/`: an LLM agent built with Pydantic AI. The agent, its tools and the limits of one run in `assistant.py`; the model from `MY_PROJECT_AI_MODEL` in `model.py`; `POST /api/agent` in `routes.py`.
  - `src/my_project/observability.py`: Logfire set-up and the deployed commit. `obs.py`: production status from traces, and production's address (`PRODUCTION_URL`).
  - `src/my_project/cli.py`: the `my-project` command (`migrate`, `users`, `api-keys`, `openapi`, `obs status`).
  - `openapi.json`: the API contract, generated (`make types`). Committed.
  - `tests/`: pytest; the integration tests use a real PostgreSQL database.

## Working on the API

Organize features under `backend/src/my_project/<feature>/`. Keep `api/main.py` as the
composition root. Register a router there under `/api`. A small route can do its own work.
When a rule needs reuse or independent tests, extract it into a typed function in the feature.
Keep HTTP exceptions and status codes in the route. CLI commands call the same
functions without manufacturing requests. Pass dependencies explicitly.

Use `async with conn.transaction():` for changes that must succeed together. Pass the same
connection to the participating functions. Keep network calls outside the transaction.
Check ownership in the query, bind values and bound result sets. A signed-in user still needs
permission to access each object. Test the denied case with a second identity.

- **SQL, no ORM.** Queries are plain SQL run with asyncpg, with `$1` parameters (never string
  formatting: ruff's `S608` rejects it), next to the code that uses them; rows become Pydantic models right there. Write the
  SQL yourself and do not add an ORM or a query builder: explicit SQL is easier to review and test.
  A query that always returns a row (`INSERT … RETURNING`, an aggregate) uses `fetch_one` or
  `fetch_value` from `db/pool.py`, typed and never None; `conn.fetchrow` and `conn.fetchval` are
  for a row that may not exist (None becomes a 404).
- **Migrations.** A schema change is a new file `backend/src/my_project/db/migrations/NNNN_short_name.sql`
  (next number). Never edit an applied migration: the runner stores checksums and refuses changed files.
  The runner is idempotent and takes a PostgreSQL advisory lock, so concurrent starts are safe.
  Each file runs in one transaction: a statement PostgreSQL refuses inside one (`CREATE INDEX
  CONCURRENTLY`) fails; the docstring of `db/migrate.py` says what to do instead.
- **Git worktrees.** Several worktrees can run `make setup`, `make check` and the tests at the same
  time. They share the local PostgreSQL, and each worktree has its own databases in it,
  a development database named by `bash scripts/db-name.sh` and its disposable `-test` database.
  The main checkout keeps `my_project` for development. `make db-up` creates them and writes the worktree's
  `MY_PROJECT_DATABASE_URL` to its `backend/.env`, so `make`, the app and the CLI all use them. `make db-down`
  stops PostgreSQL for every checkout. A removed worktree’s databases remain until the owner authorizes cleanup.
  Local make targets force this checkout’s local URL even with a custom `.env`. The standalone
  CLI uses configured URLs. Migrate over a direct or session connection, never a transaction pooler.
- **No caching by default.** Every API response carries `Cache-Control: no-store` unless its route
  sets `Cache-Control` itself (`api/main.py`), so no shared cache serves one caller's response to
  another. Set it only on routes whose data is public; Vercel's CDN still skips the proxied `/api`
  until `frontend/vercel.json` turns `x-vercel-enable-rewrite-caching` back on for that path.
- **Sign-in.** Protect a route with a `user: CurrentUser` parameter (`AdminUser` for
  administrators) from `auth/deps.py`: 401 without credentials, 403 without permission. The
  browser sends the session cookie by itself, and scripts an API key (`Authorization: Bearer`).
  Keep the invariants in `auth/__init__.py`, which `tests/test_auth.py` checks: the session token
  never goes in JSON, tokens are stored hashed, no GET changes state, a cookie request that
  changes state passes `check_same_origin`. `0002_auth.sql` never changes: extend the tables in a
  new migration. Accounts are created with the CLI (`users create`); there is no sign-up route.
- **The agent.** Agent code lives in `agent/`: instructions and tools in `assistant.py` (more
  agents next to it), the model only from `MY_PROJECT_AI_MODEL` and the provider's own key variable, never
  a key in code. The agent is built without a model, so the API starts without a key and
  `/api/agent` answers 503 until one is set. Every run passes `assistant.LIMITS`. Tests never call
  a real model (`tests/conftest.py` blocks it): use Pydantic AI's `TestModel` or `FunctionModel`,
  as `tests/test_agent.py` does. The route needs a signed-in user (`CurrentUser`).
  AI trace content is off by default. Keep prompts, answers and tool data private.
  The `building-pydantic-ai-agents` skill has the patterns; Logfire is already set up for the
  agent (`instrument_agent` in `observability.py`).
