#!/usr/bin/env bash
# Create what the agent workflow needs on GitHub (`make github-setup`): the labels AGENTS.md names
# ("How the work flows", "Issues") and the pinned issue that holds the queue.
#
# Safe to repeat: it reads what exists and creates only what is missing. A label or a queue issue
# that is already there is never changed, whatever its color or text.
#
# It writes to the repository on GitHub, so it needs `gh` signed in as someone who can, and it is
# never part of `make setup`: run it once, when the repository exists.
set -euo pipefail

cd "$(dirname "$0")/.."

fail() { echo "$1" >&2; exit 1; }
command -v gh >/dev/null 2>&1 || fail "gh (the GitHub CLI) is not installed: https://cli.github.com"
repo=$(gh repo view --json nameWithOwner --jq .nameWithOwner 2>/dev/null) \
  || fail "gh finds no GitHub repository for this checkout: push it first, and check 'gh auth status'."
echo "GitHub set-up for $repo"

existing=$(gh label list --limit 1000 --json name --jq '.[].name')
# label <name> <color> <description>
label() {
  if grep -Fxq -- "$1" <<<"$existing"; then
    echo "  ok       label $1"
  else
    gh label create "$1" --color "$2" --description "$3" >/dev/null
    echo "  created  label $1"
  fi
}
label "level:light" c2e0c6 "A small change that follows an existing pattern"
label "level:standard" fef2c0 "A feature the skills cover, or logic with real edge cases"
label "level:demanding" f9d0c4 "Expensive to get wrong: the plan is reviewed first"
label "approved" 0e8a16 "The owner approved it: an agent takes it without asking"
label "parked" d4c5f9 "Not now, or a session stopped on it"
label "queue" 1d76db "The order in which approved issues are taken"

# The queue is the open issue labelled `queue`: "<number> <true|false: pinned>".
queue=$(gh issue list --label queue --state open --limit 1 --json number,isPinned \
  --jq '.[] | "\(.number) \(.isPinned)"')
if [ -z "$queue" ]; then
  body='The approved issues, in the order to take them: one per line as `- #<number>`, the first one
first. Agents read this list (the `take-the-next-issue` skill) and never edit it.

An issue listed here is taken only while it is open and has the `approved` label.'
  url=$(gh issue create --title "Queue" --label queue --body "$body")
  number=${url##*/}
  pinned=false
  echo "  created  queue issue #$number"
else
  number=${queue%% *}
  pinned=${queue##* }
  echo "  ok       queue issue #$number"
fi
if [ "$pinned" = true ]; then
  echo "  ok       queue issue #$number is pinned"
else
  gh issue pin "$number" >/dev/null \
    || fail "Could not pin issue #$number (a repository pins at most three issues): unpin one and run this again."
  echo "  pinned   queue issue #$number"
fi
