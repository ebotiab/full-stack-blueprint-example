# My Project

A FastAPI API with a React visor.

This site is the documentation of My Project for the people who use it and work on it.

<div class="grid cards" markdown>

- **[Getting started](getting-started.md)**

    Install the tools, run the project on your machine and check that everything passes.

- **[Architecture](architecture.md)**

    The parts of the project, how a request travels through them and where each lives.

- **[API](api.md)**

    Where the API reference is and how the API's contract is kept up to date.

- **[Deployment](deployment.md)**

    Where the project runs in production, how a change gets there and the one-time set-up.

- **[Handing work to agents](working-with-agents.md)**

    How work is written as issues, approved and taken by coding agents, also from a cloud session.

</div>

## Writing these pages

Each page is a Markdown file in `docs/`, and the menu is the `nav` list in `zensical.toml`.
`make docs` serves the site on http://localhost:8001 and reloads it as you save;
`make docs-build`, part of `make check`, fails on a broken link. A push to `main` that changes
the pages publishes them.

!!! tip "What belongs here"

    Write for a reader who has not seen the code: what the project does, how to use it and why
    it works the way it does. Instructions for coding agents stay in `AGENTS.md`.
