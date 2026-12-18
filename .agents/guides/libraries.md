# Library guidance and project exceptions

- **Library skills are generic; the project wins.** Where a linked library skill and `AGENTS.md` or
  the project's own skills disagree, follow this project. Known differences: the `fastapi` skill
  runs the app with `fastapi dev` (here `make dev`) and suggests FastAPI's native OpenTelemetry,
  but Logfire traces the requests here (`observability.py`);
  it suggests SQLModel, but queries here are plain SQL with asyncpg ("SQL, no ORM");
  it presents FastAPI Cloud as the way to deploy, but this project deploys to Render (`.agents/guides/operations.md`);
  ty provides editor diagnostics and Pyright is required by CI;
  `logfire-instrumentation` suggests `logfire run` and its own `configure()`, but Logfire is
  configured once in `observability.py` (add `instrument_*()` calls there). Skip its first and last
  steps, signing in (`whoami`, `auth`, `projects`) and checking that data reached Logfire: work on
  the code without signing in, verify with pytest (tests never send) and, after a deploy, with
  `obs status`. Logfire accounts, projects and tokens are for the user.
  `building-pydantic-ai-agents`, `logfire-evals` and `logfire-gateway` start with a model in
  `Agent(...)`, `logfire.configure()` next to the agent and Logfire or Gateway sign-in
  (`logfire-cli auth`, `whoami`, keys), and say not to use `send_to_logfire='if-token-present'`:
  here the agent has no model of its own (`MY_PROJECT_AI_MODEL`), Logfire is configured once in
  `observability.py` with `if-token-present` on purpose (nothing is sent without a token), and
  keys are for the user.
