#!/usr/bin/env bash
# Start this project's shared containers, provision this checkout's databases and point a
# linked worktree's backend/.env at its development database.
#
# Without a running Docker (a cloud coding session), it uses a PostgreSQL that already answers on
# the project's port with the container's user and password (scripts/cloud-setup.sh starts one).
set -euo pipefail
cd "$(dirname "$0")/.."
dev=$1
local_postgres=$2
test_db=$dev-test
user=my_project

if docker info >/dev/null 2>&1; then
  pg=(docker compose exec -T postgres)
  docker compose up -d --wait postgres \
    || docker compose up -d --wait postgres
else
  # psql and createdb then run here, not in the container, and read the server from PG* variables.
  port=${local_postgres##*:}
  export PGHOST=localhost PGPORT="$port" PGPASSWORD="$user"
  pg=(env)
  if ! command -v psql >/dev/null 2>&1 || ! psql -XAtq -U "$user" -d "$user" -c 'SELECT 1' >/dev/null 2>&1; then
    echo "Docker is not running, and no PostgreSQL on localhost:$port accepts the user '$user'." >&2
    echo "Start Docker; in a cloud session, scripts/cloud-setup.sh starts that PostgreSQL." >&2
    exit 1
  fi
fi

database_exists() {
  "${pg[@]}" psql -XAt -v ON_ERROR_STOP=1 -U "$user" -d "$user" -v db="$1" <<'SQL'
SELECT 1 FROM pg_database WHERE datname = :'db';
SQL
}

for db in "$dev" "$test_db"; do
  exists=$(database_exists "$db")
  if [ "$exists" != 1 ]; then
    args=("$db")
    # createdb's optional description marks only a newly created disposable database.
    if [ "$db" = "$test_db" ]; then args+=("MY_PROJECT_TEST_DATABASE_URL"); fi
    "${pg[@]}" createdb -U "$user" --maintenance-db="$user" "${args[@]}" \
      || [ "$(database_exists "$db")" = 1 ]
  fi
done

if [ "$dev" = "$user" ]; then exit 0; fi

env_file=backend/.env
# A symlink is an explicit choice to share settings between checkouts.
if [ -L "$env_file" ]; then exit 0; fi
key=MY_PROJECT_DATABASE_URL
marker="# This git worktree's own database (make db-up, scripts/db-name.sh)."
git_dir=$(git rev-parse --absolute-git-dir)
legacy=$(basename "$git_dir" | LC_ALL=C tr '[:upper:]' '[:lower:]' | LC_ALL=C tr -c 'a-z0-9\n' '_' | cut -c1-55)
old_line="$key=$local_postgres/wt_$legacy"
new_line="$key=$local_postgres/$dev"

if [ -f "$env_file" ] && awk -v marker="$marker" -v old="$old_line" \
    'previous == marker && $0 == old { found = 1 } { previous = $0 } END { exit !found }' "$env_file"; then
  # Upgrade just the value the previous template wrote. Leave the old database available for
  # pg_dump. Replace the file atomically, preserving its permissions.
  temp=$(mktemp "$env_file.XXXXXX")
  trap 'rm -f "$temp"' EXIT
  cp -p "$env_file" "$temp"
  awk -v marker="$marker" -v old="$old_line" -v new="$new_line" \
    'previous == marker && $0 == old { $0 = new } { previous = $0; print }' "$env_file" > "$temp"
  mv "$temp" "$env_file"
  echo "$env_file now uses $dev. Previous database wt_$legacy is available for pg_dump."
elif ! grep -qsE '^[[:space:]]*(export[[:space:]]+)?(MY_PROJECT_)?DATABASE_URL[[:space:]]*=' "$env_file"; then
  { if [ -s "$env_file" ]; then echo; fi
    echo "$marker"
    echo "$new_line"; } >> "$env_file"
  echo "$env_file: $key now points at $dev."
fi
