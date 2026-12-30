"""Ustawienia w profilu (PATCH /users/me/profile)."""
import httpx
import pytest

from src.core.security import get_password_hash
from src.db.models.user import User
from src.db.models.user_profile import UserProfile
from src.main import app
from tests.conftest import TestingSessionLocal

EMAIL = "profil@example.com"
PASSWORD = "secure123"


@pytest.fixture
async def api(setup_database):
    async with TestingSessionLocal() as session:
        db_user = User(email=EMAIL, username="Profil", hashed_password=get_password_hash(PASSWORD))
        db_user.profile = UserProfile(native_language="pl")
        session.add(db_user)
        await session.commit()
    transport = httpx.ASGITransport(app=app)
    async with httpx.AsyncClient(transport=transport, base_url="http://test") as client:
        tokens = await client.post("/api/v1/auth/login", data={"username": EMAIL, "password": PASSWORD})
        client.headers["Authorization"] = f"Bearer {tokens.json()['access_token']}"
        yield client


async def profile(api) -> dict:
    return (await api.get("/api/v1/users/me")).json()["profile"]


async def test_accent_is_american_until_changed(api):
    assert (await profile(api))["english_accent"] == "en-US"

    response = await api.patch("/api/v1/users/me/profile", json={"english_accent": "en-GB"})

    assert response.status_code == 200
    assert response.json()["english_accent"] == "en-GB"
    # Pozostałe ustawienia zostają bez zmian
    assert await profile(api) == response.json()
    assert response.json()["native_language"] == "pl"


async def test_changing_language_keeps_the_accent(api):
    await api.patch("/api/v1/users/me/profile", json={"english_accent": "en-GB"})
    await api.patch("/api/v1/users/me/profile", json={"native_language": "es"})
    assert (await profile(api))["english_accent"] == "en-GB"


async def test_unknown_accent_is_rejected(api):
    response = await api.patch("/api/v1/users/me/profile", json={"english_accent": "en-AU"})
    assert response.status_code == 422
