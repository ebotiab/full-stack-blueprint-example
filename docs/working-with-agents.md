# Handing work to agents

Give the agent the outcome, a way to verify it and limits on what it may change. A direct task
can stay local. For example, “Add a test for a malformed request, run `make check-python` and
then `make check`. Leave a local diff.” A request to publish a PR does not authorize merging.
Give release permission explicitly in the task or as a scoped project rule.

## Persistent work and handoffs

Use `make context` in the checkout to identify the branch, commit and changed paths. The
`continue-work` skill has a checkpoint format for Codex, Claude Code Projects and other tools.
Write one checkpoint per task with the goal, remaining budget, owner, tested commit, evidence,
open blockers and next action. Keep it with the issue, PR or handoff. A local note is visible
to other machines only after you share it. A coordinator can run independent tasks in parallel
in separate checkouts. Give shared files such as the API contract and migrations one writer.

Short project rules belong in `AGENTS.md` between the project markers. Keep lasting decisions
in `notes/` as ordinary Markdown in Git. You can open that folder as an Obsidian vault.
The agents only need the files. Never store transcripts, traces, secrets or customer data there.

## Optional GitHub queue

1. **Have the work written as issues.** Ask an agent ("write an issue for …"): it uses the
   `write-an-issue` skill. Each issue states its level, which says how much model it needs, and
   "Done when", which is what you will get. Read that part before approving.
2. **Approve.** Add the label `approved` (`gh issue edit <number> --add-label approved`, or on the
   issue's page) and list the issue in the pinned "Queue" issue, in the order you want. Without the
   label an issue is an idea that no session takes; `parked` says not now.
3. **Start a session on the next one.** Open the project with your agent, with a model that
   matches the issue's level, and say "take the next approved issue" or "take issue 12". One
   session per issue. A `demanding` issue starts with "plan issue 12"; the code comes after you
   have read the plan.
4. **Look at the result.** The pull request maps each criterion to its test, lists the
   "Decisions made" for you to disagree with, and ends with "How to see it". A session that could
   not finish says on the issue what it tried and what fails, and labels it `parked`: answer
   there, then take `parked` off for the next session.

Create the labels and the queue issue once per repository, with `gh` signed in:

```bash
make github-setup   # level:light, level:standard, level:demanding, approved, parked, queue, and the pinned "Queue" issue
```

It only creates what is missing, so it is safe to run again. New issues can also be written on
GitHub's page: the "Task" form asks for the same sections the agents write.

## Running the queue while you are away

Use one queue reader. Start it manually or schedule “Use `take-the-next-issue` for one approved
light or standard issue. You may assign the issue and open a PR. Leave merging to me.” Pick
one coordinator to assign parallel tasks. An assignee alone cannot prevent races between sessions
sharing a login. Pause the schedule or remove `approved` to prevent new claims. Use `parked`
to hold one issue. Keep production credentials out of these sessions.

## Cloud sessions

An agent can work on this repository from a session that runs in the cloud instead of on your
computer, so you can start a task from a phone and come back to a pull request. In Claude Code
(claude.ai/code) the repository prepares such a session by itself: `.claude/settings.json` has a
`SessionStart` hook that runs `scripts/cloud-setup.sh`, which does nothing on your computer.

Supply Git, Bash, Make and uv, Node and npm, plus Docker or a Linux image with PostgreSQL
server tools (including `pg_config`, `initdb` and `pg_ctl`) and client commands.
Without Docker the script reuses a compatible server on localhost:5434 or initializes a
temporary cluster in a private directory on loopback. It leaves system services alone.
Use npm 11.10 or later. The hook can install npm under the user’s home directory. If Chromium
downloads are blocked, set `E2E_CHROME_PATH` to the installed browser for the whole environment.

Other tools can run `bash scripts/cloud-setup.sh --force`. An explicit run fails on setup errors.
With committed locks it runs `UV_LOCKED=1 make bootstrap` and preserves generated contracts.
A first generation runs `make setup`. Review the script before enabling hooks in an unfamiliar
checkout. Restrict network and repository access. Do not supply production connection strings
or deployment credentials. GitHub permissions vary. Return a local handoff if writes are disabled.

To let cloud sessions see production, give the environment a read-only Logfire API key (the
Logfire step of the deploy instructions says which) as a **network secret**, not as a variable:
type Bearer, header `Authorization`, allowed host `logfire-eu.pydantic.dev`. The cloud's proxy adds it
to the requests for that host after they leave the session, so the key itself is never inside it.

## Skills for coding agents

Codex and Claude Code find the same instructions and skills in this project. Codex reads
`AGENTS.md` and `.agents/skills/`; Claude Code reads `CLAUDE.md`, which imports `AGENTS.md`, and
`.claude/skills/`, a link to `.agents/skills/`. Open the project's folder in the Codex app, or run
`codex` or `claude` in it. `make check` fails if one of those files or the link goes missing.

The entry point stays short. Agents read task-specific guidance under `.agents/guides/` when
needed. `make check` validates those files and checks `AGENTS.md` against Codex’s default 32 KiB
budget or a configured limit. Review hooks, skills and MCP access before trusting a project.

`.agents/skills/` gives agents the project's own procedures and links to the skills that FastAPI,
Typer, Pydantic AI and Logfire ship in their packages, so the guidance matches the
installed versions. More skills that fit this project live in other repositories; add the ones you
want with [`npx skills`](https://github.com/vercel-labs/skills) (it needs Node), which records the
commit of each in `skills-lock.json` (commit it). `--min-release-age=7` runs a release of the tool
that is at least 7 days old, as the rest of the project installs:

```bash
npx --min-release-age=7 skills add pydantic/skills --skill pydantic                # Pydantic models and validation
npx --min-release-age=7 skills add pydantic/skills --skill logfire-query           # query this project's traces
npx --min-release-age=7 skills add pydantic/skills --skill logfire-frontend        # browser errors and Web Vitals
npx --min-release-age=7 skills add microsoft/playwright-cli --skill playwright-cli # drive a browser from the agent
npx --min-release-age=7 skills add neondatabase/agent-skills --skill neon-postgres # the production database
npx --min-release-age=7 skills add render-oss/skills --skill render-deploy         # deploys on Render
```

They are read as instructions: look at what a skill says before adding it.
