# Operations and upgrades

## Deploy

The API runs on Render (Docker, Frankfurt, free plan) from `render.yaml`. Migrations run when it
starts (`MY_PROJECT_MIGRATE_ON_START`, on by default here): the free plan has no pre-deploy step. The default database is Neon (EU region). Logfire receives the traces when `LOGFIRE_TOKEN` is set. The agent needs its provider's key on the platform (`ANTHROPIC_API_KEY` for the default model). The first administrator is created with the CLI against the production database (README, "Accounts").
The one-time manual steps (accounts, secrets, variables) are in `docs/deployment.md`. Never create
or change cloud services without the user's explicit go-ahead.

## Template updates

The template owns the files it generated: an update rewrites the lines the template improved and
keeps the project's changes around them, and it conflicts only where both changed the same lines.
Three places are the project's alone and never conflict: the lines between `<!-- project:start -->`
and `<!-- project:end -->` in `AGENTS.md` and in `README.md`, and `project.mk`. Every file the
project adds is its own too (routes, migrations, tests, screens, skills, pages in `docs/`). So write the
project's instructions, introduction and make targets in those places, and leave the template's
text in `AGENTS.md`, `README.md`, the `Makefile`, `scripts/`, `.github/` and the skills it ships as
it is: a project that rewrites them resolves a conflict at each update that touches them.

The project can take later improvements of its template: with a clean worktree, run
`copier update --defaults` (add `--vcs-ref=HEAD` for the template's latest commit), resolve any
conflict markers and run `make setup` and `make check`. Open a pull request if authorized.
Read the template's release notes first, from the project's version (`_commit` in
`.copier-answers.yml`) to the latest; the template's repository is `_src_path` there. They name any
new default the project would take and the `--data` that keeps the old behavior: tell the user
before taking one.
