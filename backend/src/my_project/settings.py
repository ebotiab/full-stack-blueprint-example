"""Settings read from the environment (and from backend/.env). Everything works locally without credentials."""

import re
from functools import lru_cache
from typing import Annotated, Self
from urllib.parse import urlsplit

from pydantic import AliasChoices, Field, field_validator, model_validator
from pydantic_settings import BaseSettings, NoDecode, SettingsConfigDict

#: Prefix of this project's environment variables.
PREFIX = "MY_PROJECT_"
#: User, password and database name of the docker-compose PostgreSQL (make db-up).
_LOCAL_DB = "my_project"
#: The docker-compose PostgreSQL. A git worktree has its own database there, which `make db-up`
#: writes to the worktree's backend/.env (scripts/db-name.sh).
LOCAL_DATABASE_URL = f"postgresql://{_LOCAL_DB}:{_LOCAL_DB}@localhost:5434/{_LOCAL_DB}"


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_prefix=PREFIX, env_file=".env", extra="ignore")

    #: `local`, `preview` or `production`. Logfire groups traces by it.
    environment: str = Field(
        default="local",
        validation_alias=AliasChoices(f"{PREFIX}ENVIRONMENT", "LOGFIRE_ENVIRONMENT"),
    )
    #: In production the platform (or you) sets DATABASE_URL; locally it is the docker-compose container.
    database_url: str = Field(
        default=LOCAL_DATABASE_URL,
        validation_alias=AliasChoices(f"{PREFIX}DATABASE_URL", "DATABASE_URL"),
    )
    db_pool_min_size: int = 1
    db_pool_max_size: int = 8
    #: Public read-only example with a shared non-admin visitor account. Never use with private data.
    demo_enabled: bool = False
    #: Activate only after verifying a dedicated free BYOK route, telemetry and its limits.
    demo_chat_enabled: bool = False
    #: Exact project-specific Gateway Connect route; never a URL or a fallback endpoint.
    demo_gateway_route: str = Field(default="", pattern=r"^[a-z0-9-]*$")
    #: Apply pending migrations when the API starts. On by default where the platform has no
    #: pre-deploy step (this target).
    migrate_on_start: bool = True
    #: The value Vercel adds as `x-origin-secret` to every /api request it proxies
    #: (frontend/vercel.json, from the Vercel variable ORIGIN_SECRET). When set, the API refuses
    #: /api requests without it: only the visor's domain reaches the API. Empty: not checked.
    origin_secret: str = ""
    #: The agent's model (agent/), as Pydantic AI names it: `provider:model`. Its key is the
    #: provider's own variable: ANTHROPIC_API_KEY, OPENAI_API_KEY, or PYDANTIC_AI_GATEWAY_API_KEY for
    #: `gateway/…` models. Without it, /api/agent answers 503.
    ai_model: str = "anthropic:claude-opus-5-5"
    #: Keep questions, model output and tool arguments out of AI instrumentation by default.
    agent_trace_content: bool = False
    #: The visor's origins, comma-separated (`https://my-app.vercel.app`). Only browsers that do not
    #: send `Sec-Fetch-Site` (from before 2023) need them: see `auth/deps.py`, `check_same_origin`.
    auth_public_origins: Annotated[list[str], NoDecode] = Field(default_factory=list)

    @field_validator("auth_public_origins", mode="before")
    @classmethod
    def _split_origins(cls, value: object) -> object:
        if isinstance(value, str):
            return [origin.strip() for origin in value.split(",") if origin.strip()]
        return value

    @model_validator(mode="after")
    def _use_direct_neon_for_demo(self) -> Self:
        """Migrations and chat both hold session locks across transactions."""
        if not self.demo_enabled:
            return self
        url = urlsplit(self.database_url)
        if url.scheme not in {"postgres", "postgresql"}:
            return self
        # Neon adds -pooler to the endpoint ID. Keep the encoded userinfo and TLS options.
        userinfo, at, address = url.netloc.rpartition("@")
        match = re.fullmatch(
            r"(ep-[a-z0-9-]+)-pooler((?:\.[a-z0-9-]+)+\.neon\.tech\.?(?::[0-9]+)?)",
            address,
            flags=re.IGNORECASE | re.ASCII,
        )
        if match:
            direct = userinfo + at + match[1] + match[2]
            self.database_url = url._replace(netloc=direct).geturl()
        return self


@lru_cache
def get_settings() -> Settings:
    return Settings()
