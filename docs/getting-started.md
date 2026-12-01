# Getting started

From a fresh clone to the project running on your machine.

## What you need

| Tool | What it does |
| --- | --- |
| [uv](https://docs.astral.sh/uv/) | Runs Python and installs its packages |
| [Node 26](https://nodejs.org) | Runs the visor's tools |
| [Docker](https://docs.docker.com/get-docker/) | Runs the local PostgreSQL |

## Run it

```bash
make doctor   # checks the tools and says how to fix what is missing
make setup    # installs everything, starts PostgreSQL, migrates
make dev      # runs the project with reload
```

| What | Where |
| --- | --- |
| The visor | http://localhost:5173 |
| The API | http://127.0.0.1:8000/api |
| Interactive API reference | http://127.0.0.1:8000/docs |

Nothing needs credentials locally.

## Several worktrees and the test database

Several git worktrees of the project can run `make setup` and `make check` at the same time: they
share one local PostgreSQL. Run `bash scripts/db-name.sh` to see this checkout's development
database. Its disposable database has the same name followed by `-test`. Pytest checks the name
and the database comment before it empties the public schema. For a separately managed test
database ending in `-test` or `_test`, set its PostgreSQL database comment to
`MY_PROJECT_TEST_DATABASE_URL` only after confirming it is disposable.

When updating a project with existing worktrees, `make db-up` moves its own generated URL in
`backend/.env` to the new database name and reports the previous name. Existing databases keep
their data. To carry development data forward, dump the previous database and restore it into
the new development database before running `make setup`. Custom connection URLs are preserved.

## Check it

```bash
make check
```

It runs everything the CI runs and ends with a summary, one line per step. `make help` lists
every other command.
