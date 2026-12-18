#!/usr/bin/env bash
# Check the tools this project needs, and say how to fix whatever is missing. `make doctor`.
set -uo pipefail

problems=0
ok() { printf '  ok    %s\n' "$1"; }
bad() { printf '  FAIL  %s\n        fix: %s\n' "$1" "$2"; problems=$((problems + 1)); }

# version_at_least <found> <wanted>: true if found >= wanted (dotted numbers).
version_at_least() { [ "$(printf '%s\n%s\n' "$2" "$1" | sort -V | head -n1)" = "$2" ]; }

printf 'Checking tools for %s\n' 'My Project'

if command -v git >/dev/null 2>&1; then ok "git $(git --version | awk '{print $3}')"
else bad "git is not installed" "install it from https://git-scm.com/downloads"; fi

if command -v uv >/dev/null 2>&1; then
  uv_version=$(uv --version | awk '{print $2}')
  # 0.9.17 reads the relative `exclude-newer = "7 days"` of backend/pyproject.toml.
  # Each uv release has its own download catalog. Check for an installed or downloadable
  # stable interpreter without changing the environment or rejecting a working older uv.
  if ! version_at_least "$uv_version" "0.9.17"; then
    bad "uv $uv_version is too old (0.9.17 or newer is needed)" "uv self update  (or: brew upgrade uv)"
  elif ! uv python list 3.15 --color never | grep -E '^cpython-3\.15\.[0-9]+[-+]' >/dev/null; then
    bad "uv $uv_version cannot find stable Python 3.15" "upgrade uv or install Python 3.15 for this platform"
  else
    ok "uv $uv_version (Python 3.15 installed or available)"
  fi
else
  bad "uv is not installed" "curl -LsSf https://astral.sh/uv/install.sh | sh  (or: brew install uv)"
fi

if command -v node >/dev/null 2>&1; then
  node_version=$(node --version | sed 's/^v//')
  if version_at_least "$node_version" "22.12.0"; then ok "node $node_version"
  else bad "node $node_version is too old (22.12 or newer is needed)" "install Node 26 LTS: https://nodejs.org (or: nvm install 26 / brew install node@26)"; fi
else
  bad "node is not installed" "install Node 26 LTS: https://nodejs.org (or: nvm install 26 / brew install node@26)"
fi
if command -v npm >/dev/null 2>&1; then
  npm_version=$(npm --version)
  # 11.10 applies `min-release-age` (frontend/.npmrc); older versions ignore it with a warning.
  if version_at_least "$npm_version" "11.10.0"; then ok "npm $npm_version"
  else bad "npm $npm_version is too old (11.10 or newer applies the 7-day wait in frontend/.npmrc)" "npm install -g npm@11  (or install Node 26 LTS: https://nodejs.org)"; fi
else
  bad "npm is not installed" "it comes with Node: reinstall Node 26 LTS from https://nodejs.org"
fi

# Without Docker (a cloud coding session), a PostgreSQL that already answers on the project's port
# with the container's user and password does the same job (scripts/cloud-setup.sh starts one).
pg_without_docker() {
  command -v psql >/dev/null 2>&1 && PGPASSWORD=my_project \
    psql -XAtq -h localhost -p 5434 -U my_project -d my_project -c 'SELECT 1' >/dev/null 2>&1
}

if command -v docker >/dev/null 2>&1; then
  if docker info >/dev/null 2>&1; then
    ok "docker $(docker version --format '{{.Server.Version}}' 2>/dev/null) (daemon running)"
    if docker compose version >/dev/null 2>&1; then ok "docker compose $(docker compose version --short)"
    else bad "docker compose is missing" "update Docker Desktop, or install the compose plugin: https://docs.docker.com/compose/install/"; fi
    expected=${COMPOSE_PROJECT_NAME:-my-project}
    # The local PostgreSQL port must be free, or already ours.
    owner=$(docker ps --filter "publish=5434" --format '{{.Names}}' | head -n1)
    if [ -n "$owner" ] && [ "$owner" != "${expected}-postgres" ]; then
      bad "port 5434 is used by the container $owner" "stop it, or move this project to a free port (commit your work first): copier update --defaults --data postgres_port=<port>"
    elif [ -z "$owner" ] && (exec 3<>/dev/tcp/127.0.0.1/5434) 2>/dev/null; then
      bad "port 5434 is used by another program" "stop it, or move this project to a free port (commit your work first): copier update --defaults --data postgres_port=<port>"
    else
      ok "port 5434 is available for PostgreSQL"
    fi
    # Different test projects can share this host. Never recommend removing another
    # project's containers to resolve a name collision.
    for container in "${expected}-postgres"; do
      project=$(docker inspect --format '{{index .Config.Labels "com.docker.compose.project"}}' "$container" 2>/dev/null || true)
      if [ -n "$project" ] && [ "$project" != "$expected" ]; then
        bad "the container $container belongs to the Compose project $project, not $expected" "choose a unique COMPOSE_PROJECT_NAME and free ports, or use an isolated environment"
      fi
    done
  elif pg_without_docker; then
    ok "PostgreSQL on localhost:5434, without Docker"
  else
    bad "docker is installed but its daemon is not running" "start Docker Desktop (or: sudo systemctl start docker)"
  fi
elif pg_without_docker; then
  ok "PostgreSQL on localhost:5434, without Docker"
else
  bad "docker is not installed (needed for the local PostgreSQL)" "install Docker Desktop: https://docs.docker.com/get-docker/"
fi

if [ "$problems" -gt 0 ]; then
  printf '\n%d problem(s) found. Fix them and run `make doctor` again.\n' "$problems"
  exit 1
fi
printf '\nAll tools are ready. Next: `make setup`.\n'
