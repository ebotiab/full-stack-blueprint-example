#!/usr/bin/env bash
# Fail when two names in one directory differ only in case (`make check`).
#
# macOS and Windows file systems ignore case; Linux, where the CI runs, does not. Two files such as
# `DayLine.tsx` and `dayline.ts` both exist, but `import './DayLine'` reaches `dayline.ts` on a Mac
# and the type errors point away from the cause; `Notes.md` and `notes.md` cannot even be checked
# out together there. So within one directory, no two names may be equal ignoring case, and no two
# files equal ignoring case and extension unless they differ only in extension (`index.ts`,
# `index.css`).
#
# It compares the paths git would commit: tracked files and untracked ones that are not ignored.
# Outside a git repository there is nothing to commit yet, so it says so and passes.
#
# With no argument it checks this project. The template repository checks its own root with it:
#   bash template/scripts/check-file-names.sh .
set -euo pipefail

cd "${1:-$(dirname "$0")/..}"

if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  echo "Not a git repository yet: no file names to compare (run \`git init\` to check them)."
  exit 0
fi

clashes=$(git -c core.quotePath=false ls-files --cached --others --exclude-standard | awk '
  function add(list, key, name) { list[key] = (key in list) ? list[key] ", " name : name }
  {
    n = split($0, part, "/")
    parent = "."
    for (i = 1; i <= n; i++) {
      name = part[i]
      if (!((parent SUBSEP name) in seen)) {
        seen[parent SUBSEP name] = 1
        # Any two names equal ignoring case.
        key = parent SUBSEP tolower(name)
        add(same, key, name)
        if (++names[key] > 1) clash[key] = 1
        # Two files equal ignoring case and extension, whose names without it differ in case.
        if (i == n) {
          stem = name
          sub(/\.[^.]*$/, "", stem)
          if (stem == "") stem = name
          key = parent SUBSEP "." tolower(stem)
          add(same, key, name)
          if (!((key SUBSEP stem) in stems)) {
            stems[key SUBSEP stem] = 1
            if (++count[key] > 1) clash[key] = 1
          }
        }
      }
      parent = (parent == "." ? name : parent "/" name)
    }
  }
  END {
    for (key in clash) {
      split(key, part, SUBSEP)
      print "  " part[1] "/: " same[key]
    }
  }' | sort -u)

if [ -z "$clashes" ]; then
  exit 0
fi

cat <<'MSG'
These names in one directory differ only in case (or in case and extension). On macOS and
Windows they are the same file, or an import such as `./DayLine` reaches the wrong one; on Linux,
where the CI runs, they are not:
MSG
printf '%s\n' "$clashes"
echo "Rename one of each group (git mv) so the names differ in more than case."
exit 1
