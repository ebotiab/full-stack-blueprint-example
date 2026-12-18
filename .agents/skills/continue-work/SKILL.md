---
name: continue-work
description: >-
  Plan, split, resume or hand off a long-running goal in My Project. Use for persistent
  tasks, cloud handoffs, parallel sessions or interrupted work. Skip for a single small change.
---

# Continue a goal

## Start or resume

1. Read the owner’s latest request, the issue or handoff, and `make context`. Compare the recorded
   base and last verified commit with `git log -5 --oneline`, `git status` and the current diff.
   A stale note is a lead. Verify it against the code and recheck changed assumptions.
2. Restate the observable goal, constraints, allowed actions and stopping conditions. Identify any
   time or cost cap. Preserve decisions already made. Never extend the budget or treat a request
   for implementation as permission to publish, merge, spend or use production credentials.
3. Pick the smallest unfinished criterion. Reproduce the failure or run its focused test.
   With committed locks, `UV_LOCKED=1 make bootstrap` installs dependencies without rewriting the
   contract. For a Python-only iteration, `make check-python` works without external services.
   It does not replace `make check`. Fix setup errors before trusting a passing subset.

## Coordinate

- A coordinator routes follow-ups to the current owner. Give each independent task a named owner,
  paths it may edit, input commit, test command, branch and completion condition. Use an isolated
  checkout per writer. Prefer one session for tightly coupled work. Delegate only when authorized.
- Assign one writer to shared files such as lockfiles, migrations and the OpenAPI contract.
  Review the base again before integrating. Regenerate the contract from the merged Python code
  once. Do not manually merge generated output.
- Linked Git worktrees get separate databases (`bash scripts/db-name.sh`). Independent clones
  sharing one host may use the same main database and ports. Use separate environments for them.
  Never run concurrent suites against a single disposable database or reset shared services.
- A schedule or coordinator may select from the queue. Never let multiple sessions compete to
  claim it. If ownership is unclear, stay read-only and report the conflict.

## Leave a checkpoint

After a milestone, before context compaction or a change of machine, and on a blocker, replace the
last checkpoint for this task. Use the authorized issue or PR, a branch-specific Markdown file
such as `notes/work/42-search.md` if requested, or the response. A local file or unpushed commit
will not reach another machine. Say where the changes actually live. Never commit chat transcripts,
credentials, customer samples or raw traces.

```markdown
Goal and explicit limits
- Outcome, non-goals, permissions, time or spend remaining
State
- Issue, owner, branch, base SHA, tested SHA and any uncommitted paths
- Completed criteria and evidence (test or command, result, relevant file)
- Pending criteria, failed attempts, skipped checks and why
Next
- One safe action or exact command, expected result and blocker if any
```

Run focused tests between milestones. On integration run `make check` against the combined change,
review the diff for scope and secrets, and report which criteria passed. Stop when they are met.
If progress stalls, follow `AGENTS.md`, "When to stop". Keep only durable rules in "This project".
Capture a lasting trade-off as a decision in `notes/`. Archive completed tasks in the issue or PR.
