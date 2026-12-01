"""Tests of the example route, /api/messages: they go when the example goes (change-the-api)."""

import httpx
import pytest
from asgi_lifespan import LifespanManager

from my_project.api.main import create_app
from my_project.auth.deps import current_user
from my_project.auth.users import User


@pytest.mark.usefixtures("app_settings")
async def test_messages_come_from_the_database() -> None:
    app = create_app()
    # A stand-in for the signed-in user: tests/test_auth.py covers signing in.
    app.dependency_overrides[current_user] = lambda: User(id=1, email="a@b.example", is_admin=False)
    transport = httpx.ASGITransport(app=app)
    async with (
        LifespanManager(app),
        httpx.AsyncClient(transport=transport, base_url="http://test") as http,
    ):
        response = await http.get("/api/messages")
    assert response.status_code == 200
    # Newest first: the demo's three messages (0003_demo_messages.sql), then the template's.
    assert [m["text"] for m in response.json()][-1] == "Hello from PostgreSQL"
    assert len(response.json()) == 4
