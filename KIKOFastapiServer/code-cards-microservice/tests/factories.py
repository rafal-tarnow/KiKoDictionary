from datetime import datetime, timedelta, timezone
from typing import Any

from httpx import AsyncClient
from jose import jwt

from src.core.config import settings

USER_A = "11111111-1111-1111-1111-111111111111"
USER_B = "22222222-2222-2222-2222-222222222222"

DECKS_URL = "/api/v1/decks"


def make_token(
    user_id: str,
    token_type: str = "access",
    expires_in: timedelta = timedelta(minutes=15),
    secret: str | None = None,
) -> str:
    """Token w tym samym formacie co wystawia auth-microservice."""
    payload = {"sub": user_id, "type": token_type, "exp": datetime.now(timezone.utc) + expires_in}
    return jwt.encode(payload, secret or settings.SECRET_KEY, algorithm=settings.ALGORITHM)


def auth_header(user_id: str, **kwargs: Any) -> dict[str, str]:
    return {"Authorization": f"Bearer {make_token(user_id, **kwargs)}"}


def cards_url(deck_id: int) -> str:
    return f"{DECKS_URL}/{deck_id}/cards"


def review_url(deck_id: int) -> str:
    return f"{DECKS_URL}/{deck_id}/review"


async def create_deck(client: AsyncClient, headers: dict[str, str], **fields: Any) -> dict[str, Any]:
    payload = {"name": "Deck", **fields}
    response = await client.post(DECKS_URL, json=payload, headers=headers)
    assert response.status_code == 201, response.text
    return response.json()


async def create_card(client: AsyncClient, headers: dict[str, str], deck_id: int, **fields: Any) -> dict[str, Any]:
    payload = {"question": "Q", "answer": "A", **fields}
    response = await client.post(cards_url(deck_id), json=payload, headers=headers)
    assert response.status_code == 201, response.text
    return response.json()


async def deck_names(client: AsyncClient, headers: dict[str, str]) -> list[str]:
    response = await client.get(DECKS_URL, headers=headers)
    assert response.status_code == 200, response.text
    return [deck["name"] for deck in response.json()]


async def card_questions(client: AsyncClient, headers: dict[str, str], deck_id: int) -> list[str]:
    """Pytania w kolejnosci wyswietlania (gora listy najpierw)."""
    response = await client.get(cards_url(deck_id), params={"per_page": 100}, headers=headers)
    assert response.status_code == 200, response.text
    return [card["question"] for card in response.json()["data"]]
