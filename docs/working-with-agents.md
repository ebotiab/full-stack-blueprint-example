# Handing work to agents

Every agent session starts from zero, so the agreement with all of them is written down:
`AGENTS.md` ("How the work flows", "Issues") says how work is chosen, what an agent decides alone
and records for you, the short list of things it asks first, and when it stops. Your side of it:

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

The template ships no orchestrator and no always-on service: in a one-person project your
attention is the limit, not the number of agents. Two ways to keep the queue moving, both with
the `take-the-next-issue` skill as the whole prompt:

- **A cloud or background session per issue, started by hand.** Start one on this repository
  with the prompt "use the take-the-next-issue skill" (or "take issue 12"). It needs the
  repository, GitHub access that can read issues and open and merge pull requests, and an
  environment where `make setup` and `make check` pass, which includes Docker for the local
  PostgreSQL. Where `make check` cannot run, tell the session to open the pull request and stop
  instead of merging: merging deploys.
- **A scheduled session.** Your agent's scheduler, or a timer on a machine of yours that starts
  the agent without a terminal, runs the same prompt every few hours, with the levels that
  session may take ("take the next approved issue of level light or standard"). It takes one
  issue per run and ends.

Run one at a time: two sessions that both add a migration or change the API collide on
migration numbers and the generated API files, and every merge is a deploy you want to be able to tell
apart. To stop it, turn the schedule off; or take `approved` off the issues, since a session that
finds nothing approved ends without doing anything; `parked` holds back a single issue. Give
these sessions GitHub access only: no cloud or database credentials. What needs them is on the
"Ask first" list of `AGENTS.md`, and a session that reaches it stops and writes to you on the issue.

## Skills for coding agents

`.agents/skills/` (also `.claude/skills/`) gives agents the project's own procedures and links to
the skills that FastAPI, Typer, Pydantic AI and Logfire ship in their packages, so the guidance matches the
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
