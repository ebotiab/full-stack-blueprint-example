"""Integration tests against PostgreSQL: the migration runner, the query helpers, the pool."""

import asyncio
from pathlib import Path
from unittest.mock import AsyncMock

import asyncpg
import httpx
import pytest
from asgi_lifespan import LifespanManager

from my_project.api.deps import ConnectionDep
from my_project.api.main import create_app
from my_project.db.migrate import (
    MigrationError,
    list_migrations,
    migrate,
    migration_dsn,
)
from my_project.db.pool import (
    connect,
    fetch_one,
    fetch_value,
)

from .conftest import reset_test_schema


@pytest.mark.parametrize(
    "host",
    [
        "ep-abc-pooler.eu.aws.neon.tech",
        "aws-0-eu.pooler.supabase.com:6543",
        "db.x.supabase.co:6543",
    ],
)
def test_migrations_reject_known_transaction_poolers(host: str) -> None:
    with pytest.raises(MigrationError, match="session-mode") as error:
        migration_dsn(f"postgresql://user:example@{host}/db")
    assert "example" not in str(error.value)


@pytest.mark.parametrize(
    "host", ["ep-abc.eu.aws.neon.tech", "aws-0-eu.pooler.supabase.com:5432", "localhost:6543"]
)
def test_migrations_preserve_direct_or_session_connections(host: str) -> None:
    url = f"postgresql://{host}/db?sslmode=require"
    assert migration_dsn(url) == url


def test_migrations_reject_conflicting_numbers(tmp_path: Path) -> None:
    (tmp_path / "0002_first.sql").touch()
    (tmp_path / "0002_second.sql").touch()
    with pytest.raises(MigrationError, match="Duplicate migration number 0002"):
        list_migrations(tmp_path)


def test_migrations_reject_ambiguous_names(tmp_path: Path) -> None:
    (tmp_path / "10_change.sql").touch()
    with pytest.raises(MigrationError, match="NNNN_name"):
        list_migrations(tmp_path)


async def test_reset_requires_the_database_marker() -> None:
    conn = AsyncMock(spec=asyncpg.Connection)
    conn.fetchval.return_value = False
    with pytest.raises(pytest.fail.Exception, match="not marked"):
        await reset_test_schema(conn, "other_test")
    conn.execute.assert_not_awaited()


async def test_migrate_applies_everything_once(db_conn: asyncpg.Connection) -> None:
    versions = [m.version for m in list_migrations()]
    assert await migrate(db_conn) == versions
    assert await migrate(db_conn) == []
    assert await db_conn.fetchval("SELECT count(*) FROM schema_migrations") == len(versions)


async def test_concurrent_runners_apply_each_migration_once(db_url: str) -> None:
    async def run() -> list[str]:
        async with connect(db_url) as conn:
            return await migrate(conn)

    results = await asyncio.gather(run(), run(), run())
    applied = [version for result in results for version in result]
    assert sorted(applied) == [m.version for m in list_migrations()]


async def test_a_changed_migration_is_rejected(db_conn: asyncpg.Connection, tmp_path: Path) -> None:
    migration = tmp_path / "0001_example.sql"
    migration.write_text("CREATE TABLE example (id int);", encoding="utf-8")
    assert await migrate(db_conn, tmp_path) == ["0001_example"]
    migration.write_text("CREATE TABLE example (id bigint);", encoding="utf-8")
    (tmp_path / "0000_pending.sql").write_text("CREATE TABLE pending (id int);")
    with pytest.raises(MigrationError, match="0001_example"):
        await migrate(db_conn, tmp_path)
    assert await db_conn.fetchval("SELECT to_regclass('pending')") is None


async def test_fetch_one_returns_the_row_or_raises(db_conn: asyncpg.Connection) -> None:
    row = await fetch_one(db_conn, "SELECT 1 AS one, $1::text AS text", "a")
    assert dict(row) == {"one": 1, "text": "a"}
    with pytest.raises(LookupError, match="no row"):
        await fetch_one(db_conn, "SELECT 1 WHERE false")


async def test_fetch_value_checks_the_type(db_conn: asyncpg.Connection) -> None:
    assert await fetch_value(db_conn, int, "SELECT $1::int + 1", 41) == 42
    with pytest.raises(TypeError, match="Expected int, got NoneType"):
        await fetch_value(db_conn, int, "SELECT NULL::int")


async def test_switching_sign_in_preserves_existing_accounts(
    db_conn: asyncpg.Connection, tmp_path: Path
) -> None:
    old = tmp_path / "0002_oidc_users.sql"
    new = tmp_path / "0002_auth.sql"
    original_sql = """
        CREATE TABLE users (id bigint PRIMARY KEY);
        CREATE TABLE memberships (user_id bigint REFERENCES users(id));
        INSERT INTO users VALUES (7);
        INSERT INTO memberships VALUES (7);
    """
    old.write_text(original_sql)
    await migrate(db_conn, tmp_path)

    old.unlink()
    new.write_text("CREATE TABLE users (id bigint PRIMARY KEY);")
    earlier = tmp_path / "0001_pending.sql"
    earlier.write_text("CREATE TABLE pending_change (id int);")
    with pytest.raises(MigrationError, match="explicit account conversion"):
        await migrate(db_conn, tmp_path)
    assert await db_conn.fetchval("SELECT to_regclass('pending_change')") is None
    assert await db_conn.fetchval("SELECT count(*) FROM schema_migrations") == 1

    old.write_text(original_sql)
    new.unlink()
    conversion = tmp_path / "0005_convert_accounts.sql"
    conversion.write_text("ALTER TABLE users ADD COLUMN converted boolean DEFAULT true;")
    assert await migrate(db_conn, tmp_path) == [earlier.stem, conversion.stem]
    membership = await db_conn.fetchval(
        "SELECT u.id FROM users u JOIN memberships m ON m.user_id = u.id WHERE u.converted"
    )
    assert membership == 7


@pytest.mark.usefixtures("app_settings")
async def test_a_route_gets_a_connection_from_the_pool() -> None:
    app = create_app()

    @app.get("/api/test/database")
    async def database(conn: ConnectionDep) -> dict[str, int]:
        return {"answer": await fetch_value(conn, int, "SELECT 41 + 1")}

    async with (
        LifespanManager(app),
        httpx.AsyncClient(transport=httpx.ASGITransport(app=app), base_url="http://test") as http,
    ):
        response = await http.get("/api/test/database")
    assert response.json() == {"answer": 42}
