#!/usr/bin/env bash
# Check that Codex and Claude Code find the same instructions and skills (`make check`).
#
# Codex reads AGENTS.md and .agents/skills/. Claude Code reads CLAUDE.md, which imports AGENTS.md
# (a line `@AGENTS.md`), and .claude/skills, a link to .agents/skills. If one of these goes
# missing, one agent works without what the other knows.
#
# Codex reads AGENTS.md up to a number of bytes, `project_doc_max_bytes` (32768 unless
# .codex/config.toml overrides it), and cuts the rest without stopping.
# Claude Code reads all of it. So the file must fit, or Codex works without its last sections.
#
# A generated project (it has .copier-answers.yml) keeps its own instructions inside AGENTS.md,
# between the lines `<!-- project:start -->` and `<!-- project:end -->`, so that both agents read
# them and `copier update`, which rewrites the template's text around them, never conflicts there.
#
# The project's own skills are plain directories: each needs a SKILL.md whose `name` is the
# directory's name, which is how agents find a skill. The libraries the project uses ship agent
# skills inside their packages; .agents/skills/ links to them in backend/.venv, so an agent reads
# the guidance of the installed version. A link stops resolving when the package moves or drops
# its skill, or when the Python version in the path changes.
#
# With no argument it checks this project. The template repository checks its own root with it:
#   bash template/scripts/check-skills.sh .
set -euo pipefail

cd "${1:-$(dirname "$0")/..}"

missing=()
[ -s AGENTS.md ] || missing+=("AGENTS.md is missing or empty: it is every agent's instructions.")
grep -qxF '@AGENTS.md' CLAUDE.md 2>/dev/null \
  || missing+=("CLAUDE.md does not import AGENTS.md: it needs a line that is exactly @AGENTS.md.")
if [ ! -L .claude/skills ] || [ ! .claude/skills -ef .agents/skills ]; then
  missing+=(".claude/skills is not a link to .agents/skills: ln -sfn ../.agents/skills .claude/skills")
fi
if [ ${#missing[@]} -gt 0 ]; then
  echo "Codex and Claude Code would not find the same instructions and skills:"
  printf '  %s\n' "${missing[@]}"
  exit 1
fi

# The key is a top-level one: it only counts before the file's first [table].
limit=""
if [ -f .codex/config.toml ]; then
  limit=$(sed -n -e '/^[[:space:]]*\[/q' \
    -e 's/^[[:space:]]*project_doc_max_bytes[[:space:]]*=[[:space:]]*\([0-9_]*\).*/\1/p' \
    .codex/config.toml | tr -d _ | tail -n 1)
fi
limit=${limit:-32768}
size=$(($(wc -c <AGENTS.md)))
if [ "$size" -gt "$limit" ]; then
  cat <<EOF
AGENTS.md is $size bytes and Codex reads only the first $limit: it would work without the end
of the file, which Claude Code reads. The number is \`project_doc_max_bytes\` in
.codex/config.toml (32768 when the file does not set it before its first [table]). Move a
procedure from AGENTS.md into a skill under .agents/skills/, which an agent reads when the task
needs it, or raise \`project_doc_max_bytes\` above the size of the file.
EOF
  exit 1
fi

if [ -f .copier-answers.yml ]; then
  # These are links in the short entry point. Skills loaded on demand still need to exist.
  required=(.agents/guides/{backend,libraries,operations}.md notes/README.md
    .agents/skills/{change-the-api,continue-work,look-at-production,ship-a-change,take-the-next-issue,write-an-issue}/SKILL.md)
  if [ -f frontend/package.json ]; then required+=(.agents/guides/frontend.md); fi
  for path in "${required[@]}"; do
    if [ ! -s "$path" ]; then
      echo "Missing project guidance: $path" >&2
      exit 1
    fi
  done
  start=$(grep -nxF '<!-- project:start -->' AGENTS.md | cut -d: -f1 || true)
  end=$(grep -nxF '<!-- project:end -->' AGENTS.md | cut -d: -f1 || true)
  if ! [[ $start =~ ^[0-9]+$ && $end =~ ^[0-9]+$ ]] || [ "$start" -ge "$end" ]; then
    cat <<'EOF'
AGENTS.md needs its project section: one line that is exactly <!-- project:start -->, then the
project's own instructions, then one line that is exactly <!-- project:end -->. The template never
changes the lines between them, so `copier update` does not conflict there. Put the two lines
back under the heading "## This project", around the project's own text.
EOF
    exit 1
  fi
fi

own=()
for dir in .agents/skills/*/; do
  dir=${dir%/}
  [ -L "$dir" ] && continue
  name=${dir##*/}
  grep -qx "name: $name" "$dir/SKILL.md" 2>/dev/null || own+=("$dir")
done
if [ ${#own[@]} -gt 0 ]; then
  echo "These project skills have no SKILL.md whose front matter says \`name: <directory name>\`:"
  printf '  %s\n' "${own[@]}"
  exit 1
fi

broken=()
# The Python version in the links' paths (python3.15) must be the project's (backend/.python-version).
python=$(cat backend/.python-version 2>/dev/null || true)
linked=""
for link in .agents/skills/*; do
  [ -L "$link" ] || continue
  if [ ! -f "$link/SKILL.md" ]; then
    target=$(readlink "$link")
    broken+=("$link -> $target")
    if [[ $target =~ /python(3\.[0-9]+)/ ]] && [ "${BASH_REMATCH[1]}" != "$python" ]; then
      linked=${BASH_REMATCH[1]}
    fi
  fi
done

if [ ${#broken[@]} -eq 0 ]; then
  exit 0
fi

echo "These library skills do not resolve to a SKILL.md:"
printf '  %s\n' "${broken[@]}"
if [ -n "$linked" ]; then
  echo "Their paths name python$linked, but backend/.python-version says $python: change the version"
  echo "in each link's path (ln -sfn <new target> <link>), then run this again."
  exit 1
fi
cat <<'EOF'
They point into backend/.venv: run `make setup` (uv sync) first. If they still fail, the package
moved or dropped the skill; this lists where the installed packages keep their skills now:
  find backend/.venv -path '*/.agents/skills/*' -name SKILL.md
Point the link there (a relative symlink) or delete it.
EOF
exit 1
