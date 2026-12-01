---
name: look-at-production
description: >-
  See what My Project is doing in production through Logfire — whether a commit is live and clean, what is failing, what is slow, what the browser reported. Use it after merging a change, when something fails or feels slow, before touching code that production depends on, and whenever a guess about production could be replaced by looking.
---

# Look at production

Logfire is here so that you can see production instead of guessing: the API sends a trace of
every request (route, status, duration, the SQL it ran) and the visor sends the errors of the
browser. Look before you theorize, and look again after you fix.

## How

Logfire's MCP server is declared for this project (`logfire` in `.mcp.json` and
`.codex/config.toml`). Its tools:

- `query_schema_reference`: call it once before writing a query. It gives the tables and the
  column names; do not write SQL from memory.
- `query_run`: SQL over the telemetry. Always filter by time and by environment.
- `issue_list`: exceptions grouped by kind, with the first and the last time each was seen.
- `project_list` and `project_logfire_link`: the project, and a link to a trace for the owner.

What to filter by:

| | Value |
| --- | --- |
| Project | the owner's Logfire project for this application (`project_list` when unsure) |
| Environment | `production`; a development machine sends nothing without a token |
| API | `service_name = 'my-project-api'`; `service_version` is the deployed commit |
| Visor | the browser's records carry the visor's commit as their version, and exist only for sessions that had an error |

The questions worth asking, in the order that usually pays:

1. **Is the new commit live, and clean?** The latest `service_version` of `my-project-api`, when it
   was first seen, and the errors since then. A deploy takes a few minutes: if the version is
   still the old one, ask again after a minute or two, for up to fifteen, in the background.
   Logfire only knows a version that has sent a trace, and a deployment nobody has called yet
   has sent none: when the commit does not show up, request production's `/api/healthz` once
   (the address is `PRODUCTION_URL` in `backend/src/my_project/obs.py`). Its `commit` says whether
   the deploy arrived, and the request starts the new version, which records "api started": ask
   Logfire again a moment later. If it answers the old commit, the deploy has not arrived.
2. **What is failing?** Records at error level or with a 5xx status in the last hours, grouped by
   route and exception type; then one whole trace of the worst group.
3. **What is slow?** The slowest routes by duration and, inside one trace, which SQL took the time.
4. **What did the browser see?** The visor's error records around the time the owner mentions.
5. **Did the fix work?** The query of question 2 again after the deploy, compared with before.

An error is what failed in the service: `level >= 'error'` (an unhandled exception) or
`http_response_status_code >= 500`. A 4xx is the API answering as designed (a 401 until someone
signs in, a 404, a 422): Logfire keeps its `HTTPException` as a warning, so `is_exception` and
`issue_list` show it too. Do not count it as an error or chase it after a deploy.

If the server's tools are missing or answer 401, this session has no access to Logfire (README,
"Deploy", says how the owner gives it). Say so and do not guess. From a machine with the read
token, `cd backend && uv run my-project obs status --commit <sha> --wait 15` answers question 1, and
asks `/api/healthz` itself while it waits: exit 0 means deployed and no errors, 1 errors since
the deploy, 2 the commit did not show up in time (its message says what production answered and
where to look), 3 no token.

## Rules

- **Reading only.** Do not create or change alerts, dashboards or anything else in Logfire
  unless the owner asks for exactly that.
- **What you see stays in the conversation.** Traces can show paths, query text and what people
  typed. Never copy them into the repository, a commit, a pull request or an issue: describe the
  failure in your own words.
- **Say what you looked at.** Report the time range, the filter and what you found. "No errors
  in the last 24 hours" is a finding too.
- **A quiet Logfire is not proof.** No records can mean no traffic, or telemetry that is not
  arriving. Check that recent records exist at all before concluding that all is well.
