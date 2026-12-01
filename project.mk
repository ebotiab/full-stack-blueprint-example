# This project's own make targets. The Makefile includes this file, and `make help` lists its
# targets too.
#
# The template creates this file once and never changes it: add targets, variables and check
# steps here instead of in the Makefile, which `copier update` rewrites where the template
# improved it. Keep the Makefile's rules: no target asks for input, and each ends with a reliable
# exit code.
#
# A target, with the `## description` that `make help` prints:
#
#   .PHONY: demo
#   demo: ## Load the demo data into the local database
#   	@cd backend && uv run python scripts/demo.py
#
# A step that `make check` and the CI run with the others ("Name::command", as in the Makefile;
# FRONTEND_STEPS adds one to the visor's half, SHARED_STEPS to both halves):
#
#   BACKEND_STEPS += "Demo data loads::$(MAKE) demo"
