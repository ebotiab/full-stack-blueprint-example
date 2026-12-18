# Deployment

| Part | Where it runs |
| --- | --- |
| API | Render |
| Visor | Vercel |
| Database | Neon (PostgreSQL) |
| Traces and errors | Logfire |
| This site | GitHub Pages |

## How a change reaches production

```mermaid
flowchart LR
    pr["Pull request"] --> ci["CI runs<br/>make check"]
    ci --> main["Merge into main"]
    main --> deploy["Deploy"]
```

Merging into `main` deploys: nothing is deployed by hand.

## One-time set-up

Pushing to `main` deploys; the CI must pass first. These one-time steps connect the services.
None of them is needed to develop locally.

**Database (Neon).** Create a project at https://console.neon.tech in an EU region (Frankfurt,
`aws-eu-central-1`). Copy two connection strings from "Connect": the **direct** one, and the
**pooled** one (host with `-pooler`). Migrations take a session advisory lock. Always use the
direct connection for the migrator. Give previews a separate database with synthetic data.

**Using Supabase instead.** Use its [PostgreSQL connection](https://supabase.com/docs/guides/database/connecting-to-postgres)
in the same `DATABASE_URL`. Prefer direct mode, or the shared session pooler on port 5432
when only IPv4 is available. Use those modes for migrations. Keep FastAPI as the only public data interface.
[Disable the Data API](https://supabase.com/docs/guides/api/securing-your-api) before applying
the SQL in this project. If you also need that API, isolate private tables, audit grants and
enable and test row-level security on every exposed table first. Keep one migration history.

**Logfire.** Logfire is how your coding agent sees production: the API sends a trace of every
request, the visor sends the errors of the browser, and the agent queries them through Logfire's MCP
server instead of guessing ("is the commit I merged live and without errors?", "what failed at
21:40?"). Create a project at https://logfire.pydantic.dev in the **EU** region: the project was
generated for it (`logfire_region` in `.copier-answers.yml`), and a Logfire account stays in the
region where it signed up. If Logfire then offers a prompt to paste to your coding agent, skip
it: this project is already instrumented. What to create there:

- A **write token** (Settings → Write tokens): `LOGFIRE_TOKEN` on the API's platform.
- A **read token** (Settings → Read tokens) for `my-project obs status`: save it in
  `~/.config/my-project/logfire-read-token` or export it as `LOGFIRE_READ_TOKEN`.
- A **frontend application** (Frontend → Applications), for browser errors. Set the two values
  it generates in Vercel: its restricted token as `VITE_LOGFIRE_TOKEN` and the region's URL,
  `https://logfire-eu.pydantic.dev`, as `VITE_LOGFIRE_BASE_URL`. The visor sends only the traces that
  had an error, so healthy browser traffic does not show up: `frontend/src/telemetry.ts` says
  which two lines to remove to see it.
- **Access for the agent.** The MCP server is declared in `.mcp.json` (Claude Code) and
  `.codex/config.toml` (Codex). On your computer it signs in through the browser the first time:
  `/mcp` in Claude Code, `codex mcp login logfire` in Codex. A cloud session cannot open a
  browser: it needs an **API key** (Settings → API Keys) with the scope `project:read`, plus
  `project:read_alert` to see issues; [Cloud sessions](working-with-agents.md#cloud-sessions) says where it goes.

For an account in the other region, run `copier update --defaults --data logfire_region=us`.

**API (Render).** Dashboard → New → Blueprint → this repository. Render reads `render.yaml`
(Docker, Frankfurt, free plan, health check `/api/healthz`) and asks for the secrets: `DATABASE_URL`
(Neon, direct) and `LOGFIRE_TOKEN`. Its URL will be `https://my-project-api.onrender.com` unless the name
is taken. Migrations run at start-up. The free plan sleeps after 15 idle minutes; the first request then takes about a minute.

**Visor (Vercel).** Import the repository at https://vercel.com/new with root directory
`frontend`. `frontend/vercel.json` proxies `/api` to `https://full-stack-blueprint-example-api.onrender.com`: if the API's real URL is
different, change it there. Web Analytics: turn it on in the project (no cookies).

**Origin secret (recommended).** So that nothing reaches the API without going through Vercel,
generate a value (`python3 -c "import secrets; print(secrets.token_urlsafe(32))"`) and set it as
`ORIGIN_SECRET` in Vercel Production and as
`MY_PROJECT_ORIGIN_SECRET` on the API's platform. The API then answers 403 to /api requests that did not
come through the visor's domain (`/api/healthz` excepted), so scripts call `https://<visor>/api/…`.
Point previews at a separate test API with its own secret, or keep previews disabled.
Without the Vercel variable, Vercel sends the literal text `$ORIGIN_SECRET`: set both or neither.

**Agent.** Set the model's key on the API's platform: `ANTHROPIC_API_KEY` for the default model, or
the variable of the provider in `MY_PROJECT_AI_MODEL`. Without a key `/api/agent` answers 503. Pydantic AI traces omit message content by default.
Only set `MY_PROJECT_AGENT_TRACE_CONTENT=true` after reviewing consent, redaction and retention.

**GitHub.** Protect `main`: require pull requests and the checks `Backend` and `Frontend`, and
optionally allow auto-merge (Settings → General → "Allow auto-merge"). `make github-setup` creates the labels
and the queue issue of [Handing work to agents](working-with-agents.md).

**First administrator.** Once the API is deployed, create it against the production database:
`printf '%s\n' "$PASSWORD" | DATABASE_URL="<Neon direct URL>" uv run my-project users create --email … --admin` from `backend/`.

**After a deploy.** Ask your agent whether the commit is live and without errors: it looks in
Logfire (the `look-at-production` skill). From your terminal,
`cd backend && uv run my-project obs status --commit <sha> --wait 15` says when the commit is live and
lists any error since. While it waits it asks production's own `/api/healthz`, because a
deployment that nobody has called yet has sent no trace. It reads the address from
`PRODUCTION_URL` in `backend/src/my_project/obs.py`, generated as `https://full-stack-blueprint-example-api.onrender.com`: once the API
is deployed, write the real address there if it is another one.

<!-- Add here the production addresses and what to look at when something fails. -->
