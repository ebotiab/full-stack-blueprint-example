# Architecture

## The parts

```mermaid
flowchart LR
    browser(["Browser"]) --> visor["Visor<br/>React · Vite · TypeScript"]
    visor -- "/api, typed client" --> api["API<br/>FastAPI"]
    api -- "plain SQL" --> db[("PostgreSQL")]
    api -.-> logfire["Logfire<br/>traces and errors"]
```

- **API** (`backend/`): FastAPI on Python 3.14. Every route is under `/api`.
- **Database**: PostgreSQL, queried with plain SQL through asyncpg. A schema change is a
  numbered SQL file in `backend/src/my_project/db/migrations/`.
- **Visor** (`frontend/`): the browser app. It calls the API through a client whose types are
  generated from the API's OpenAPI schema, so a change in the API that the visor does not follow
  fails the checks.
- **Logfire**: receives the traces and errors of the API and the visor in production. It is also how a
  coding agent sees production: `.mcp.json` and `.codex/config.toml` declare Logfire's MCP server.

## Where things are

| Path | What is there |
| --- | --- |
| `backend/src/my_project/api/` | The app and its routes |
| `backend/src/my_project/db/` | Connection pool, migration runner and migrations |
| `backend/tests/` | pytest tests |
| `backend/openapi.json` | The API contract, generated and committed |
| `frontend/src/` | The visor's components and its typed API client |
| `frontend/e2e/` | Browser tests (Playwright) |
| `docs/` | These pages |

<!-- Describe here the parts that are specific to this project as it grows. -->
