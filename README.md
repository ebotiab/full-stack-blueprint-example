# My Project

A FastAPI API with a React visor.

<!-- The lines between project:start and project:end are this project's own: introduce it here.
The template never changes them, so `copier update` cannot conflict there ("Template updates"). -->

<!-- project:start -->

## Live demo

**[Open the live demo](https://full-stack-blueprint-example.vercel.app)** ·
**[Public API documentation](https://full-stack-blueprint-example.vercel.app/docs)**

Choose **Try the demo**, select **Read the stored messages and summarize them**, and send it.
Pydantic AI reads four fictional PostgreSQL rows and answers through Groq Free
(`openai/gpt-oss-20b`) on the US Logfire AI Gateway. Ask a follow-up and open **Inside this
response** for your timing, tool use, tokens and reported cost. Render Free can take a minute to wake up.

[How the chat works](https://full-stack-blueprint-example.vercel.app/#observability) ·
[Explore the example trace in Logfire](https://logfire-us.pydantic.dev/public-trace/a52caeb8-f7f4-4851-a620-22e4e1c4c0f7?spanId=0a438f28431cf17a) ·
[Timing summary](https://full-stack-blueprint-example.vercel.app/chat-trace.html)

Open the Logfire link without an account and select a span to inspect a reviewed copy of a real chat turn.

Each visitor session gets five attempts. Everyone shares 20 per UTC day and 100 per UTC month,
including failed runs. The chat remembers the previous exchange for 30 minutes. Signing out
ends your session. Visitor conversations are never published automatically.

<!-- project:end -->

- **API**: FastAPI on Python 3.15, PostgreSQL through asyncpg with plain SQL migrations, traces in Logfire.
- **Visor**: Vite + React + TypeScript + Tailwind CSS 4, calling the API through a client typed from its OpenAPI schema.
- **Deploy**: the API on Render, the visor on Vercel, PostgreSQL on Neon by default.

Working with a coding agent? It reads [AGENTS.md](AGENTS.md), which has the layout, the commands
and the conventions; this README covers the same ground for people.

## Start from scratch

You need [uv](https://docs.astral.sh/uv/), [Node 26](https://nodejs.org) and [Docker](https://docs.docker.com/get-docker/). Then:

```bash
make doctor   # checks the tools and says how to fix what is missing
make setup    # installs everything, starts PostgreSQL on :5434, migrates
make dev      # API on http://localhost:8000/api, visor on http://localhost:5173
```

The API documentation is at http://localhost:8000/docs while `make dev` runs. Nothing needs
credentials locally: Logfire sends nothing without a token, and the database is the local container. The
agent (`POST /api/agent`) answers 503 until you put a model key in `backend/.env` (`ANTHROPIC_API_KEY`
for the default model, `MY_PROJECT_AI_MODEL` to change it).
Optional local settings: `backend/.env.example` and `frontend/.env.example`.

## Everyday commands

| Command | What it does |
| --- | --- |
| `make context` | Shows the checkout, commit, package, local database name and changed paths. |
| `make check` | Formatting, lint, types, API contract, tests, build and Playwright: what the CI runs. |
| `make check-python` | Quick feedback from Ruff, pyright and pytest without the database tests. Needs only uv and the committed lockfile. |
| `make bootstrap` | Install dependencies and migrate locally without regenerating the API contract. |
| `make test` | pytest and Vitest; `make e2e` runs Playwright. |
| `make coverage` | The backend lines that no test runs (a report, no threshold). |
| `make fmt` | Formats and auto-fixes the code. |
| `make types` | Regenerates the OpenAPI schema and the visor's API types after an API change. |
| `make migrate` | Applies new migrations (`backend/src/my_project/db/migrations/`). |
| `make docs` | Serves the documentation site (`docs/`) on http://localhost:8001 with live reload. |
| `make github-setup` | Creates the labels and the queue issue that agents work from (once; needs `gh`). |
| `make help` | Lists every target. |

## Documentation

The rest is in the documentation site, the Markdown pages in `docs/`
(<https://ebotiab.github.io/full-stack-blueprint-example/> once GitHub Pages is on):

| Page | What it covers |
| --- | --- |
| [Getting started](docs/getting-started.md) | Running the project on your machine, several worktrees and the test database. |
| [Architecture](docs/architecture.md) | The parts of the project and where each lives. |
| [API](docs/api.md) | The API reference and its contract. |
| [Accounts](docs/accounts.md) | Creating accounts and API keys, and how sign-in works. |
| [Deploy](docs/deployment.md) | The one-time steps that connect each service. |
| [Handing work to agents](docs/working-with-agents.md) | Issues, the approved queue and the skills. |
| [Commit style and template updates](docs/maintenance.md) | How commits are written and how to take the template's improvements. |

`make docs` serves the site on http://localhost:8001 and reloads as you save. To add a page, create
`docs/<name>.md` and list it under `nav` in `zensical.toml`. `.github/workflows/docs.yml`
publishes the site on every push to `main` that changes it, once Pages is on: in the repository's
Settings → Pages, choose **GitHub Actions** as the source (GitHub Pages is public; a private
repository needs a paid plan).

