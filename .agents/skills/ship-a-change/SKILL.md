---
name: ship-a-change
description: >-
  Take a change in My Project from a branch to verified production — checks, pull request, auto-merge and the look at Logfire after the deploy. Use it whenever a task is ready to become a pull request, or when asked to merge, deploy or check production.
---

# Ship a change

The rules behind each step are in `AGENTS.md` ("How the work flows", "Before opening a pull
request", "Conventions"). This is the order.

1. **Branch.** Work on a branch off an up-to-date `main`, one task per branch. When the task is
   an issue, read all of it first: its "Done when" is what the pull request answers to.
2. **API changed?** Run `make types` and keep the regenerated `backend/openapi.json` and `frontend/src/api/schema.d.ts`.
   Schema changed? A new migration file, never an edit of an applied one (`make migrate` applies it locally).
3. **Check.** `make fmt`, then `make check`. Fix until the summary says every step passed.
   Run it once, at the end, not after every edit.
4. **Commit and push.** Follow `AGENTS.md`, "Commit style": `commit_style=gitmoji`,
   one Unicode emoji, a space and an English imperative summary
   (for example, `🐛 Reject expired sessions`). Include lockfiles when dependencies changed.
   Before the first push from a clone whose `git config --local user.email` is empty, to a public
   repository (`gh repo view --json visibility --jq .visibility` says `PUBLIC`): a push publishes
   the author email of every commit for good. If `git config user.email` is not the account's
   noreply address, `gh api user --jq '"\(.id)+\(.login)@users.noreply.github.com"'`, ask the
   owner which to publish, set it with `git config user.email <address>` (this clone only, never
   `--global`) and re-author the branch's commits that carry the other one:
   `git rebase --exec 'git commit --amend --no-edit --reset-author' origin/main`.
5. **Pull request.** `gh pr create`. The title uses the same commit style and summarizes the
   whole change. The description has these sections, in this order:
   - What changes and why, in a few lines, with `Closes #N` when the task is an issue (`Part of
     #N` for a part of a wider issue that is not the last one).
   - **Done when**: each criterion of the issue with the test that checks it (file and test
     name), or the look that confirms it. Without an issue, what was asked, in the same form.
   - **Decisions made**: the choices the owner might have made differently, a line each with its
     reason, or "None".
   - **Review**: what deserves attention, and which checks passed.
   - **How to see it**: the screen and the steps (where to go, what to do, what appears), or the
     command to run for a change with no screen.
6. **Merge on green.** When nothing is left to decide and, for a risky change, an agent that did
   not write it has reviewed it (`AGENTS.md`, "A second pair of eyes"). `--auto` waits for the CI only if `main`
   requires its checks, and merging is deploying. First normalize the final PR title to the
   selected style, including bot PRs, then read `pr_title=$(gh pr view --json title --jq .title)`.
   Pass it explicitly as the squash subject: GitHub's default can use an individual commit's
   subject instead of the PR title. If the title changes after scheduling auto-merge, refresh
   the scheduled subject too. Check protection:
   `gh api 'repos/{owner}/{repo}/branches/main' --jq '.protection.required_status_checks.contexts'`
   - It lists `Backend` and `Frontend`: `gh pr merge --squash --auto --subject "$pr_title"`. If the CI fails, read the
     failing job (`gh run view --log-failed`), fix, push; the mark stays. If it answers "Pull
     request is in clean status", the CI already passed and there is nothing to wait for:
     `gh pr merge --squash --subject "$pr_title"`.
   - It does not (`main` is not protected yet): wait for the CI yourself,
     `gh pr checks --watch --fail-fast && gh pr merge --squash --subject "$pr_title"` (if it says no checks are reported
     yet, run it again in a moment), and tell the user to protect `main` (README, "Deploy").
7. **After the merge.** Update your local `main` (`git checkout main && git pull`).
   Read the PR's merge SHA (`gh pr view <number> --json mergeCommit --jq .mergeCommit.oid`) and
   inspect `git show -s --format=%s <merge-sha>`: it must keep the selected style and final PR title
   (a PR number suffix is fine). Report a mismatch; never rewrite published history to fix style. If the visor changed, open the production URL and look at the change.
8. **Production.** If `backend/` changed, the task ends when production runs the merge commit
   without errors. Ask Logfire through its MCP server: the `look-at-production` skill, first
   question. Investigate any error it shows before finishing. If the commit does not show up,
   production may only have had no visitor yet: that question says how one request to
   `/api/healthz` settles it. Look at the platform's deploy log when production still answers
   with the old commit. Without the MCP server, from a machine with the read token:
   `cd backend && uv run my-project obs status --commit <merge commit sha> --wait 15` (exit 0:
   deployed, no errors; 1: errors since the deploy; 2: the commit did not show up in time, and
   the message says what production answered and where to look; 3: no read token).
   With neither, say that production was not checked.

## In a cloud session

A cloud session (`AGENTS.md`, "Cloud sessions") cannot use `gh pr …` or `gh issue …`: its GitHub
access refuses the API behind them. The REST API through `gh api` does the same, and `{owner}`
and `{repo}` are written as they are: `gh` fills them in. Steps 1 to 4 do not change; then:

- **Pull request.** Write the description to a file first.

  ```bash
  gh api "repos/{owner}/{repo}/pulls" -f title="<title>" -f head="$(git branch --show-current)" -f base=main -F body=@<file> --jq '.number, .html_url'
  ```

  If that is refused too, push the branch and say so: the owner opens the pull request from the
  session's page.
- **Checks.** There is no `--auto` without that API, so wait for the CI yourself, in the
  background, asking again after a minute or two:

  ```bash
  gh api "repos/{owner}/{repo}/commits/$(git rev-parse HEAD)/check-runs" --jq '.check_runs[] | "\(.name): \(.status) \(.conclusion)"'
  ```

  Fix what fails and push again. Go on only when `Backend` and `Frontend` both say `success`.
- **Merge**, squashed, with the pull request's title as the subject, when nothing is left to
  decide (step 6). Never with a check failing or still running, and never by pushing to `main`.

  ```bash
  gh api -X PUT "repos/{owner}/{repo}/pulls/<number>/merge" -f merge_method=squash -f commit_title="<title> (#<number>)" --jq .sha
  ```

- **After the merge.** That call prints the merge commit. Steps 7 and 8 apply: a cloud session
  sees production through the Logfire MCP server when the owner gave its environment a key, and
  has no read token for `obs status`.

Issues, with the same API:

| Instead of | Use |
| --- | --- |
| `gh issue view <n>` | `gh api "repos/{owner}/{repo}/issues/<n>" --jq '.title, .body'`, and `…/issues/<n>/comments --jq '.[].body'` |
| `gh issue list --label approved` | `gh api "repos/{owner}/{repo}/issues?labels=approved&state=open&per_page=100" --jq '.[] \| select(.pull_request \| not) \| "\(.number) \(.title) \([.labels[].name])"'` |
| `gh issue create` | `gh api "repos/{owner}/{repo}/issues" -f title="<title>" -F body=@<file> -f "labels[]=level:standard" --jq .html_url` |
| `gh issue comment <n>` | `gh api "repos/{owner}/{repo}/issues/<n>/comments" -F body=@<file>` |
| `gh issue edit <n> --add-label parked` | `gh api "repos/{owner}/{repo}/issues/<n>/labels" -f "labels[]=parked"` |
| `gh pr list` | `gh api "repos/{owner}/{repo}/pulls?state=open" --jq '.[] \| "\(.number) \(.title)"'`, and `…/pulls/<n>/files --jq '.[].filename'` |

The session has no login of its own to assign an issue to: skip the assignee.
