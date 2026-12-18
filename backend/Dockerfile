# API image for Render. Built from backend/ (the service's root directory).
FROM ghcr.io/astral-sh/uv:python3.15-trixie-slim

WORKDIR /app
ENV UV_COMPILE_BYTECODE=1 UV_LINK_MODE=copy UV_NO_DEV=1 PYTHONUNBUFFERED=1

# Dependencies first, so code changes reuse this layer. Behind a TLS-inspecting proxy,
# pass a trusted PEM bundle with docker build --secret id=ca_bundle,src=/path/to/bundle.pem .
# The optional mount exists only for each install. Never disable certificate verification.
# Logfire also reads pyproject.toml at runtime.
COPY --chmod=0644 pyproject.toml uv.lock README.md ./
RUN --mount=type=cache,target=/root/.cache/uv --mount=type=secret,id=ca_bundle \
    if [ -f /run/secrets/ca_bundle ]; then export SSL_CERT_FILE=/run/secrets/ca_bundle; fi; \
    uv sync --locked --no-install-project

# Install a wheel. An editable install points at the builder's source tree, which can
# be unreadable by the runtime user when the checkout was created with umask 077.
COPY src ./src
RUN --mount=type=cache,target=/root/.cache/uv --mount=type=secret,id=ca_bundle \
    if [ -f /run/secrets/ca_bundle ]; then export SSL_CERT_FILE=/run/secrets/ca_bundle; fi; \
    uv sync --locked --no-editable

# The API runs as an unprivileged user: at run time it only reads /app.
RUN useradd --no-create-home --uid 10001 --shell /usr/sbin/nologin app
USER app

ENV PATH="/app/.venv/bin:$PATH" PORT=8000
EXPOSE 8000
# Pending migrations run when the API starts (MY_PROJECT_MIGRATE_ON_START, on by default for
# this target): Render's free plan has no pre-deploy command.
# uvicorn directly: the image only has production dependencies, not the `fastapi` CLI.
CMD ["sh", "-c", "exec uvicorn my_project.api.main:app --host 0.0.0.0 --port ${PORT} --proxy-headers --forwarded-allow-ips='*'"]
