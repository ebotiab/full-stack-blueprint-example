#!/usr/bin/env bash
# Claude Code remote hook or explicit cloud setup. Local SessionStart is a no-op.
# Preserve a resumed session's API contract. Never reconfigure system services or install
# system packages. The image supplies make, uv, Node and npm, Docker or PostgreSQL tools.
set -euo pipefail
[ "${CLAUDE_CODE_REMOTE:-}" = true ] || [ "${1:-}" = --force ] || exit 0
cd "$(dirname "$0")/.."
log=$(mktemp "${TMPDIR:-/tmp}/my-project-cloud-setup.XXXXXX")
fail() {
  printf '[cloud-setup] NOT fully ready. %s (full log: %s)\n' "$1" "$log"
  # The session hook lets the agent diagnose the problem. A setup command must fail its job.
  if [ "$mode" = --force ]; then exit 1; fi
  exit 0
}

mode=${1:-}
command -v make >/dev/null || fail "Install make in the environment."
command -v uv >/dev/null || fail "Install uv in the environment."

# Generate contracts only on the first setup. A partial checkout or a deleted lock must
# fail before starting services or resolving new versions behind the developer's back.
target=setup
if [ -f backend/uv.lock ] || [ -f backend/openapi.json ] ||
   [ -f frontend/package-lock.json ] || [ -f frontend/src/api/schema.d.ts ] ||
   git ls-files --error-unmatch backend/uv.lock >/dev/null 2>&1; then
  [ -s backend/uv.lock ] || fail "Restore the missing backend/uv.lock."
  [ -s frontend/package-lock.json ] || fail "Restore the missing frontend/package-lock.json."
  target=bootstrap
  export UV_LOCKED=1
fi

# Variables last for the hook and subsequent Claude commands. For other environments set
# E2E_CHROME_PATH and PATH in their own persistent configuration.
keep() {
  if [ -n "${CLAUDE_ENV_FILE:-}" ]; then
    printf 'export %s=%q\n' "$1" "$2" >> "$CLAUDE_ENV_FILE"
  fi
  export "$1=$2"
}

npm_version=$(npm --version 2>/dev/null || echo 0)
if [ "$(printf '%s\n11.10.0\n' "$npm_version" | sort -V | head -n1)" != "11.10.0" ]; then
  # Do not change global npm or require sudo on a shared machine.
  prefix="$HOME/.local/my-project/npm"
  if [ ! -x "$prefix/bin/npm" ]; then
    npm install --prefix "$prefix" --global --ignore-scripts npm@11.20.0 >> "$log" 2>&1 \
      || fail "Provide npm 11.10 or newer."
  fi
  keep PATH "$prefix/bin:$PATH"
  if [ -z "${CLAUDE_ENV_FILE:-}" ]; then
    echo "[cloud-setup] Add $prefix/bin to PATH for subsequent commands."
  fi
fi
chrome=${E2E_CHROME_PATH:-${CHROME_PATH:-/usr/bin/google-chrome}}
if [ -x "$chrome" ]; then keep E2E_CHROME_PATH "$chrome"; fi

# On a Linux image without Docker, use an existing local server or initialize a private,
# disposable cluster. It listens only on loopback. The app can create test databases, but
# cannot administer the server. Neither /etc/postgresql nor a running cluster is modified.
PORT=5434
start_postgres() {
  local bin cluster
  local -a pg=()
  bin=$(pg_config --bindir) || return 1
  [ -x "$bin/initdb" ] || return 1
  cluster=$(mktemp -d "${TMPDIR:-/tmp}/pg.XXXXXX") || return 1
  if [ "$(id -u)" = 0 ]; then
    chown postgres "$cluster" || return 1
    pg=(runuser -u postgres --)
  fi
  "${pg[@]}" "$bin/initdb" -D "$cluster" -U _cloud_admin --encoding=UTF8 \
    --auth-local=trust --auth-host=scram-sha-256 || return 1
  "${pg[@]}" "$bin/pg_ctl" -D "$cluster" -l "$cluster/server.log" -w \
    -o "-h 127.0.0.1 -p $PORT -k ." start || return 1
  "${pg[@]}" "$bin/psql" -X -v ON_ERROR_STOP=1 -h "$cluster" -p "$PORT" -U _cloud_admin -d postgres <<'SQL' || return 1
CREATE ROLE "my_project" LOGIN CREATEDB PASSWORD 'my_project';
CREATE DATABASE "my_project" OWNER "my_project";
SQL
}

if ! docker info >/dev/null 2>&1 && ! pg_isready -q -h localhost -p "$PORT" 2>/dev/null; then
  start_postgres >> "$log" 2>&1 || fail "Provide Docker or PostgreSQL server tools on port $PORT."
fi

make "$target" >> "$log" 2>&1 || fail "make $target failed."
echo "[cloud-setup] ready: make $target passed. Run make check before a pull request."
