---
name: take-the-next-issue
description: >-
  Pick the next approved issue of My Project from the queue and take it to a merged pull request, or report why none can be taken. Use it when asked to take the next issue or to work through the queue, and as the whole prompt of a scheduled or unattended session.
---

# Take the next issue

One session takes one issue and then ends: the next issue gets a new session with a clean
context. The rules are in `AGENTS.md`, "How the work flows"; this is the order.

1. **Read the queue, the approved issues and the open pull requests.**

   ```bash
   gh issue list --label queue --state open --limit 1 --json number,body
   gh issue list --label approved --state open --limit 100 --json number,title,labels,assignees
   gh pr list --state open --json number,title,body,files
   ```

   The candidates are the open issues with `approved`, in the order the queue's body lists them
   (`#12`); approved issues it does not list come after, oldest first. An issue the queue lists
   without `approved` is not a candidate. With no queue issue, go oldest first and tell the owner
   that `make github-setup` creates one.
2. **Take the first candidate that passes all of these**, noting why each earlier one did not:
   - It is not `parked` and nobody is assigned to it.
   - Its level is one this session covers: the levels your prompt names, otherwise the ones your
     model and effort cover in the table of `AGENTS.md`, "Issues". Never `level:demanding`: its
     plan is reviewed with the owner first. An issue without a level is not ready: say so in a
     comment on it.
   - No open pull request already answers it (its description says `Closes` or `Part of` with
     the issue's number).
   - If it adds a migration or changes the API, no open pull request touches `backend/openapi.json` or a
     file under `db/migrations/`: that work goes one at a time.
3. **Nothing passes?** Say which issues were skipped and why, a line each, and end the session.
   Never take an issue without `approved`, and never invent work.
4. **Claim it and read it.** `gh issue edit <number> --add-assignee @me` (if GitHub refuses the
   assignee, go on), then `gh issue view <number> --json title,body,comments`: the whole issue
   and what was said on it. For an issue with "Parts", take the first part that no merged pull request covers
   (`gh pr list --state merged --search "<number> in:body"`).
5. **Do it** on a branch off an up-to-date `main`, named `<number>-<short-name>`. Write the test
   of each "Done when" line before its code, and use `change-the-api` when the API changes.
6. **Ship it** with `ship-a-change`, to its last step. After a part that does not close the
   issue, free it for the next session: `gh issue edit <number> --remove-assignee @me`.

If you have to stop (`AGENTS.md`, "When to stop"): push the branch, write on the issue what was
tried and what fails, run `gh issue edit <number> --add-label parked --remove-assignee @me`, and
end the session.

In a cloud session `gh issue …` and `gh pr …` are refused: `ship-a-change`, "In a cloud
session", has the same commands through `gh api`.
