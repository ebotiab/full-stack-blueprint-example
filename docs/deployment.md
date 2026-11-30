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
**pooled** one (host with `-pooler`).

**Logfire.** Create a project at https://logfire.pydantic.dev. Create a **write token** (Settings →
Write tokens) for the API's `LOGFIRE_TOKEN`, and a **read token** (Settings → Read tokens) for
`my-project obs status`: save it in `~/.config/my-project/logfire-read-token` or export it as `LOGFIRE_READ_TOKEN`. For browser errors,
create a frontend application in the project (Frontend → Applications) and set the two values it generates in Vercel:
its restricted token as `VITE_LOGFIRE_TOKEN` and the URL of the project's region as `VITE_LOGFIRE_BASE_URL`.

**API (Render).** Dashboard → New → Blueprint → this repository. Render reads `render.yaml`
(Docker, Frankfurt, free plan, health check `/api/healthz`) and asks for the secrets: `DATABASE_URL`
(Neon, direct) and `LOGFIRE_TOKEN`. Its URL will be `https://my-project-api.onrender.com` unless the name
is taken. Migrations run at start-up. The free plan sleeps after 15 idle minutes; the first request then takes about a minute.

**Visor (Vercel).** Import the repository at https://vercel.com/new with root directory
`frontend`. `frontend/vercel.json` proxies `/api` to `https://full-stack-blueprint-example-api.onrender.com`: if the API's real URL is
different, change it there. Web Analytics: turn it on in the project (no cookies).

**Origin secret (recommended).** So that nothing reaches the API without going through Vercel,
generate a value (`python3 -c "import secrets; print(secrets.token_urlsafe(32))"`) and set it as
`ORIGIN_SECRET` in the Vercel project (Production and Preview: previews call the same API) and as
`MY_PROJECT_ORIGIN_SECRET` on the API's platform. The API then answers 403 to /api requests that did not
come through the visor's domain (`/api/healthz` excepted), so scripts call `https://<visor>/api/…`.
Without the Vercel variable, Vercel sends the literal text `$ORIGIN_SECRET`: set both or neither.

**Agent.** Set the model's key on the API's platform: `ANTHROPIC_API_KEY` for the default model, or
the variable of the provider in `MY_PROJECT_AI_MODEL`. Until then `/api/agent` answers 503. Logfire traces keep the text of questions and
answers; `MY_PROJECT_AGENT_TRACE_CONTENT=false` keeps only the metadata.

**GitHub.** Protect `main`: require pull requests and the checks `Backend` and `Frontend`, and
allow auto-merge (Settings → General → "Allow auto-merge"). `make github-setup` creates the labels
and the queue issue of [Handing work to agents](working-with-agents.md).

**First administrator.** Once the API is deployed, create it against the production database:
`printf '%s\n' "$PASSWORD" | DATABASE_URL="<Neon direct URL>" uv run my-project users create --email … --admin` from `backend/`.

**After a deploy.** `cd backend && uv run my-project obs status --commit <sha> --wait 15` says when the commit is live
and lists any error since.

<!-- Add here the production addresses and what to look at when something fails. -->
