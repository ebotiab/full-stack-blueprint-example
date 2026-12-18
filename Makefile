# Tasks for My Project. `make help` lists them.
#
# Every target runs without prompts and ends with a reliable exit code; the multi-step ones
# (setup, check, test) keep going after a failure and finish with a short summary
# (scripts/steps.sh). The CI runs `make check-backend` and `make check-frontend`: the same steps.
SHELL := bash
.SHELLFLAGS := -euo pipefail -c
.DEFAULT_GOAL := help
MAKEFLAGS += --no-print-directory

API_PORT ?= 8000
WEB_PORT ?= 5173
# This checkout's local database, in the PostgreSQL every checkout shares (docker-compose.yml):
# my_project in the main checkout, a distinct name in a git worktree, so that worktrees can run
# `make setup` and `make check` at the same time (scripts/db-name.sh).
DB_NAME := $(shell bash scripts/db-name.sh)
ifeq ($(strip $(DB_NAME)),)
$(error Could not determine this checkout's database name)
endif
LOCAL_POSTGRES := postgresql://my_project:my_project@localhost:5434
# Never let a shell or .env left over from an admin task redirect local writes.
LOCAL_ENV := MY_PROJECT_DATABASE_URL=$(LOCAL_POSTGRES)/$(DB_NAME)
# pytest's throwaway database (emptied by the tests). The CI sets its own.
TEST_DATABASE_URL ?= $(LOCAL_POSTGRES)/$(DB_NAME)-test
STEPS := bash scripts/steps.sh

# In both halves: a pull request that only touches one half runs only that half in the CI.
SHARED_STEPS := \
	"File names unique ignoring case::bash scripts/check-file-names.sh"

PYTHON_STEPS := \
	"Python format (ruff format)::cd backend && uv run ruff format --check ." \
	"Python lint (ruff check)::cd backend && uv run ruff check ." \
	"Python types (pyright)::cd backend && uv run pyright"

BACKEND_STEPS := \
	$(PYTHON_STEPS) \
	"Workflows (zizmor)::cd backend && uv run zizmor --offline --no-progress ../.github" \
	"OpenAPI schema up to date (backend/openapi.json)::$(MAKE) openapi-check" \
	"Python tests (pytest + PostgreSQL)::cd backend && MY_PROJECT_TEST_DATABASE_URL='$(TEST_DATABASE_URL)' uv run pytest" \
	"Agent instructions and skills (AGENTS.md, .agents/skills)::bash scripts/check-skills.sh" \
	"Docs build (zensical)::$(MAKE) docs-build"

FRONTEND_STEPS := \
	"Visor format (oxfmt)::cd frontend && npm run --silent fmt:check" \
	"Visor lint (oxlint)::cd frontend && npm run --silent lint" \
	"Visor types (tsc)::cd frontend && npm run --silent typecheck" \
	"API types up to date (frontend/src/api/schema.d.ts)::$(MAKE) schema-check" \
	"Visor unit tests (Vitest)::cd frontend && npm run --silent test" \
	"Visor build (vite build)::cd frontend && npx vite build" \
	"Visor browser tests (Playwright)::cd frontend && npx playwright test"

.PHONY: help context doctor setup bootstrap github-setup dev check check-python check-backend check-frontend e2e schema-check test coverage fmt types openapi-check migrate db-up db-down docs docs-build

help: ## List the tasks
	@grep -hE '^[a-zA-Z0-9_-]+:.*## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*## "}; {printf "  make %-15s %s\n", $$1, $$2}'

# This project's own targets, variables and extra check steps live in project.mk: the template
# creates that file once and never changes it, so nothing added there conflicts with `copier
# update`. This file is the template's: an update rewrites the lines it improves.
-include project.mk

context: ## Show the checkout, Python package and working changes without network access
	@printf '%s\n' 'backend/src/my_project · Python 3.15 · pyright · frontend/'
	@printf 'Local database: %s\n' '$(DB_NAME)'
	@git status --short --branch
	@git log -1 --format='HEAD %H' 2>/dev/null || echo 'No commit yet'
	@printf '%s\n' 'Start with AGENTS.md. For handoffs see .agents/skills/continue-work/SKILL.md.'

doctor: ## Check the tools (uv, Node, Docker) and say how to fix what is missing
	@bash scripts/doctor.sh

setup: bootstrap ## Prepare the project and generate the API schema and types
	@$(MAKE) types

bootstrap: ## Prepare dependencies and the local database without overwriting the API contract
	@bash scripts/doctor.sh
	@$(STEPS) \
		"Python dependencies (uv sync)::cd backend && uv sync" \
		"Visor dependencies (npm)::cd frontend && if [ -f package-lock.json ]; then npm ci; else npm install; fi" \
		"Playwright browser (Chromium)::cd frontend && if [ -n \"$${E2E_CHROME_PATH:-}\" ]; then echo \"Using the Chrome at $${E2E_CHROME_PATH:-}\"; else npx playwright install chromium; fi" \
		"PostgreSQL and migrations::$(MAKE) migrate"

github-setup: ## Create the agent workflow's labels and pinned queue issue on GitHub (needs gh; safe to repeat)
	@bash scripts/github-setup.sh

dev: ## Run the API (:$(API_PORT)) and the visor (:$(WEB_PORT)) with reload; Ctrl-C stops both
	@$(MAKE) migrate
	# Give each server its own process group. Never signal the agent or other sessions.
	@set -m; \
		(cd backend && $(LOCAL_ENV) exec uv run uvicorn my_project.api.main:app --reload --port $(API_PORT)) & api=$$!; \
		(cd frontend && API_PORT=$(API_PORT) exec npm run dev -- --port $(WEB_PORT) --strictPort) & web=$$!; \
		trap 'kill -- "-$$api" "-$$web" 2>/dev/null || true' EXIT; \
		trap 'exit 130' INT; trap 'exit 143' TERM; \
		if help wait | grep -q -- '-n'; then wait -n; else wait; fi

# Verification must not silently resolve new versions or repair a stale lockfile.
check check-python check-backend openapi-check test coverage: export UV_LOCKED := 1

check-python: ## Fast Python feedback without Docker or Node. Run make check before delivery.
	@$(STEPS) $(PYTHON_STEPS) \
		"Python tests (database tests skipped)::cd backend && env -u MY_PROJECT_TEST_DATABASE_URL uv run pytest -q"

check: ## Everything the CI checks: format, lint, types, API contract, tests, docs, build, Playwright
	@$(MAKE) db-up
	@$(STEPS) $(SHARED_STEPS) $(BACKEND_STEPS) $(FRONTEND_STEPS)

check-backend: ## The backend half of `make check`
	@$(if $(CI),true,$(MAKE) db-up)
	@$(STEPS) $(SHARED_STEPS) $(BACKEND_STEPS)

check-frontend: ## The visor half of `make check`
	@$(STEPS) $(SHARED_STEPS) $(FRONTEND_STEPS)

test: ## Run the tests: pytest against PostgreSQL and Vitest (Playwright: make e2e)
	@$(if $(CI),true,$(MAKE) db-up)
	@$(STEPS) \
		"Python tests (pytest)::cd backend && MY_PROJECT_TEST_DATABASE_URL='$(TEST_DATABASE_URL)' uv run pytest" \
		"Visor unit tests (Vitest)::cd frontend && npm run --silent test"

coverage: ## Which backend lines no test runs (pytest-cov): a report to read, no threshold
	@$(if $(CI),true,$(MAKE) db-up)
	@cd backend && MY_PROJECT_TEST_DATABASE_URL='$(TEST_DATABASE_URL)' uv run pytest --cov --cov-report=term-missing:skip-covered

e2e: ## Run the Playwright browser tests (they answer /api themselves)
	@cd frontend && npx playwright test

# ruff's fixes come first: one that removes code (an unused import) can leave lines to format.
# The formatter runs even when lint errors remain that need a hand, and `make fmt` then fails.
fmt: ## Format and auto-fix: ruff and oxfmt
	@cd backend && status=0 && { uv run ruff check --fix . || status=$$?; } && uv run ruff format . && exit $$status
	@cd frontend && npm run --silent fmt

types: ## Regenerate backend/openapi.json and the visor's API types after changing the API
	@cd backend && uv run my-project openapi --output openapi.json
	@cd frontend && npm run --silent types

openapi-check: ## Fail if backend/openapi.json does not match the code
	@cd backend && uv run my-project openapi | diff -u openapi.json - \
		|| { echo "backend/openapi.json is out of date: run 'make types' and commit the result."; exit 1; }

schema-check: ## Fail if frontend/src/api/schema.d.ts does not match backend/openapi.json
	@cd frontend && npm run --silent types:print | diff -u src/api/schema.d.ts - \
		|| { echo "frontend/src/api/schema.d.ts is out of date: run 'make types' and commit the result."; exit 1; }

migrate: ## Apply pending SQL migrations to the local database
	@$(MAKE) db-up
	@cd backend && $(LOCAL_ENV) uv run my-project migrate

db-up: ## Start the local PostgreSQL (docker compose; without Docker, the one already on its port) and create this checkout's databases
	@bash scripts/db-up.sh "$(DB_NAME)" "$(LOCAL_POSTGRES)"

db-down: ## Stop the local PostgreSQL for every checkout (the data stays in a Docker volume)
	@docker compose stop postgres

DOCS_PORT ?= 8001

docs: ## Serve the documentation site (docs/) on :$(DOCS_PORT) with live reload
	@cd backend && uv run zensical serve --config-file ../zensical.toml --dev-addr localhost:$(DOCS_PORT)

docs-build: ## Build the documentation site into site/; fails on warnings such as a broken link
	@cd backend && uv run zensical build --strict --config-file ../zensical.toml
