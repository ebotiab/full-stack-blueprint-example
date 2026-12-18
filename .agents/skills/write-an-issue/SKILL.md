---
name: write-an-issue
description: >-
  Write a GitHub issue for My Project that a new agent session can take with no other context — its level (how much model it needs), why, what to do, the rules to keep and when it is done. Use it whenever you create an issue — planning work, splitting a task, or noting something found outside the task in hand.
---

# Write an issue

The issue is the whole briefing of the session that takes it: that session has not seen this
conversation. Write it right after exploring the code, when judging the work is cheapest.

1. **Look first.** Search for an issue that already covers it
   (`gh issue list --state all --search "<words>"`), and read enough of the code to name the files
   the change lands in and the existing code to follow as a pattern.
2. **Choose the level** from the table in `AGENTS.md`, "Issues": `light`, `standard` or
   `demanding`. Judge by the hardest decision in the task, not by its size; between two levels,
   take the higher one. An issue that needs `high` effort says so next to its level.
3. **Write the body** in a file, with these sections in this order. Keep the headings as they
   are: the issue form (`.github/ISSUE_TEMPLATE/task.yml`) produces the same ones.

   ```markdown
   ### Level

   standard: a new route and its screen, both covered by the skills.

   ### Why

   Who needs this and what goes wrong without it, in a sentence or two.

   ### What to do

   The change as behaviour, and where it lands: the route, the table, the screen, the files. Name
   the existing code to follow.

   ### Rules to keep

   What must stay true while doing it: the invariants and conventions of `AGENTS.md` this task
   could break, and what not to touch.

   ### Done when

   - One line per observable behaviour: "`POST /api/stops` without a name answers 422".

   ### Out of scope

   What a reader might expect from the title and is not part of this issue.

   ### Parts

   Only for a wide issue: the pull requests it takes, in order. The last one closes it.
   ```

   Write what the reader cannot find out alone: the purpose, the decision already taken, the
   trap. Leave out what `AGENTS.md` and the skills already say.

   Each "Done when" line must be checkable by a test, or by a look of a few seconds that the line
   itself describes ("the list shows the newest stop first"). "Works well" and "is fast" are not
   criteria. You are defining done for another session: write the lines now, before any code,
   and do not leave them for the session that implements.
4. **Publish only when requested.** Otherwise return the draft to the owner. With permission,
   create it with the level’s label and report its number and level.

   ```bash
   gh issue create --title "<the outcome, in a few words>" --label "level:standard" --body-file <file>
   ```

   If `gh` answers that the label does not exist, the repository needs setup. With permission run
   `make github-setup` (it creates the labels and the queue issue, and changes nothing that
   exists) and repeat the command. If only REST is available, `ship-a-change`,
   "In a cloud session", has the same commands through `gh api`.

Creating an issue does not start it, and a new issue is an idea until the owner approves it
(`AGENTS.md`, "How the work flows"): never add `approved` yourself. Go on with the task in hand.
