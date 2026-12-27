"""Sesje i odświeżanie tokenów.

Zasada: jedno logowanie = jedna sesja (jeden wiersz w refresh_tokens). Problem jednej sesji
nie może wylogować pozostałych urządzeń tego samego użytkownika.
"""
import asyncio
import uuid
from datetime import datetime, timedelta, timezone
from unittest.mock import patch

import httpx
import pytest
from jose import jwt
from sqlalchemy.future import select

from src.api.v1.routers import auth as auth_router
from src.core.config import settings
from src.core.security import create_refresh_token, get_password_hash
from src.db.models.refresh_token import RefreshToken
from src.db.models.user import User
from src.main import app
from tests.conftest import TestingSessionLocal

EMAIL = "sesje@example.com"
PASSWORD = "secure123"


@pytest.fixture(autouse=True)
async def user(setup_database):
    async with TestingSessionLocal() as session:
        db_user = User(email=EMAIL, username="Sesje", hashed_password=get_password_hash(PASSWORD))
        session.add(db_user)
        await session.commit()
        return db_user


@pytest.fixture
async def api():
    transport = httpx.ASGITransport(app=app)
    async with httpx.AsyncClient(transport=transport, base_url="http://test") as client:
        yield client


async def login(api) -> str:
    response = await api.post("/api/v1/auth/login", data={"username": EMAIL, "password": PASSWORD})
    assert response.status_code == 200
    return response.json()["refresh_token"]


async def refresh(api, token: str):
    return await api.post("/api/v1/auth/refresh", json={"refresh_token": token})


async def rows() -> list[RefreshToken]:
    async with TestingSessionLocal() as session:
        return list((await session.execute(select(RefreshToken))).scalars())


async def test_refresh_returns_working_tokens(api):
    response = await refresh(api, await login(api))
    assert response.status_code == 200
    me = await api.get(
        "/api/v1/users/me", headers={"Authorization": f"Bearer {response.json()['access_token']}"}
    )
    assert me.status_code == 200
    assert (await refresh(api, response.json()["refresh_token"])).status_code == 200


async def test_dead_token_of_one_device_does_not_log_out_another(api):
    phone, laptop = await login(api), await login(api)
    await api.post("/api/v1/auth/logout", json={"refresh_token": phone})

    assert (await refresh(api, phone)).status_code == 401
    assert (await refresh(api, laptop)).status_code == 200


async def test_reused_old_token_ends_only_its_own_session(api):
    phone, laptop = await login(api), await login(api)
    current = (await refresh(api, phone)).json()["refresh_token"]

    with patch.object(auth_router, "REFRESH_REUSE_GRACE_SECONDS", -1):
        assert (await refresh(api, phone)).status_code == 401
    # Podejrzana sesja jest zamknięta także dla posiadacza najnowszego tokena...
    assert (await refresh(api, current)).status_code == 401
    # ...a drugie urządzenie działa dalej
    assert (await refresh(api, laptop)).status_code == 200


async def test_previous_token_works_within_grace_period(api):
    """Dwie karty przeglądarki albo odpowiedź zgubiona przez sieć."""
    old = await login(api)
    first, second = await refresh(api, old), await refresh(api, old)
    assert (first.status_code, second.status_code) == (200, 200)
    assert first.json()["refresh_token"] == second.json()["refresh_token"]
    assert (await refresh(api, first.json()["refresh_token"])).status_code == 200


async def test_grace_period_covers_only_the_directly_previous_token(api):
    oldest = await login(api)
    middle = (await refresh(api, oldest)).json()["refresh_token"]
    await refresh(api, middle)
    assert (await refresh(api, oldest)).status_code == 401


async def test_parallel_refreshes_keep_the_session(api):
    old = await login(api)
    responses = await asyncio.gather(*(refresh(api, old) for _ in range(5)))
    assert [r.status_code for r in responses] == [200] * 5
    assert len({r.json()["refresh_token"] for r in responses}) == 1
    assert len(await rows()) == 1


async def test_logins_in_the_same_second_get_different_tokens(api):
    tokens = [await login(api) for _ in range(3)]
    assert len(set(tokens)) == 3


async def test_token_issued_before_this_change_still_works(api, user):
    """Stare tokeny nie mają pól sid/jti - wdrożenie nie może nikogo wylogować."""
    expires_at = datetime.now(timezone.utc) + timedelta(days=7)
    legacy = jwt.encode(
        {"sub": str(user.id), "exp": expires_at, "type": "refresh"},
        settings.SECRET_KEY,
        algorithm=settings.ALGORITHM,
    )
    async with TestingSessionLocal() as session:
        session.add(RefreshToken(user_id=user.id, refresh_token=legacy, expires_at=expires_at))
        await session.commit()

    response = await refresh(api, legacy)
    assert response.status_code == 200
    # Od pierwszego odświeżenia sesja ma już token nowego typu
    assert (await refresh(api, response.json()["refresh_token"])).status_code == 200


async def test_token_of_unknown_session_is_rejected(api, user):
    laptop = await login(api)
    unknown = create_refresh_token(data={"sub": str(user.id), "sid": str(uuid.uuid4())})
    assert (await refresh(api, unknown)).status_code == 401
    assert (await refresh(api, laptop)).status_code == 200


async def test_logout_with_previous_token_ends_the_session(api):
    """Wylogowanie w karcie, która nie zna jeszcze najnowszego tokena, też ma zadziałać."""
    old = await login(api)
    current = (await refresh(api, old)).json()["refresh_token"]
    await api.post("/api/v1/auth/logout", json={"refresh_token": old})
    assert (await refresh(api, current)).status_code == 401


async def test_deactivated_user_loses_all_sessions(api):
    phone, _ = await login(api), await login(api)
    async with TestingSessionLocal() as session:
        db_user = (await session.execute(select(User).filter(User.email == EMAIL))).scalars().one()
        db_user.is_active = False
        await session.commit()
    assert (await refresh(api, phone)).status_code == 403
    assert await rows() == []
