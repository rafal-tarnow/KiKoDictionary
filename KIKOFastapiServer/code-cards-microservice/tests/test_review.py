from datetime import datetime, timedelta, timezone

import pytest
from httpx import AsyncClient

from tests.factories import cards_url, create_card, create_deck, review_url

Headers = dict[str, str]

START = datetime(2026, 12, 7, 12, 0, tzinfo=timezone.utc)


class Clock:
    """Sterowany czas serwera - pozwala "przeskoczyc" do terminu powtorki."""

    def __init__(self) -> None:
        self.now = START

    def __call__(self) -> datetime:
        return self.now

    def advance(self, **delta: float) -> None:
        self.now += timedelta(**delta)


@pytest.fixture
def clock(monkeypatch: pytest.MonkeyPatch) -> Clock:
    fake = Clock()
    monkeypatch.setattr("src.services.review_service.utc_now", fake)
    monkeypatch.setattr("src.services.deck_service.utc_now", fake)
    return fake


@pytest.fixture
async def deck(client: AsyncClient, user_a: Headers) -> dict:
    return await create_deck(client, user_a, name="Python")


async def rate(client: AsyncClient, headers: Headers, deck_id: int, card_id: int, rating: str) -> dict:
    response = await client.post(f"{cards_url(deck_id)}/{card_id}/review", json={"rating": rating}, headers=headers)
    assert response.status_code == 200, response.text
    return response.json()


async def session_questions(client: AsyncClient, headers: Headers, deck_id: int, **params) -> list[str]:
    response = await client.get(review_url(deck_id), params=params, headers=headers)
    assert response.status_code == 200, response.text
    return [item["card"]["question"] for item in response.json()["cards"]]


class TestReviewSession:
    async def test_new_cards_come_in_deck_order(self, client: AsyncClient, user_a: Headers, deck: dict, clock: Clock) -> None:
        for question in ("first", "second", "third"):
            await create_card(client, user_a, deck["id"], question=question)

        body = (await client.get(review_url(deck["id"]), headers=user_a)).json()

        # Od gory listy, czyli od ostatnio dodanej
        assert [item["card"]["question"] for item in body["cards"]] == ["third", "second", "first"]
        assert body["new_count"] == 3
        assert body["due_count"] == 0
        assert body["cards"][0]["next_intervals"] == {"again": 600, "hard": 43_200, "good": 86_400, "easy": 345_600}

    async def test_reviewed_card_leaves_the_session_until_due(
        self, client: AsyncClient, user_a: Headers, deck: dict, clock: Clock
    ) -> None:
        card = await create_card(client, user_a, deck["id"], question="Q1")
        await create_card(client, user_a, deck["id"], question="Q2")

        reviewed = await rate(client, user_a, deck["id"], card["id"], "good")

        assert reviewed["card"]["is_new"] is False
        assert reviewed["card"]["repetitions"] == 1
        assert datetime.fromisoformat(reviewed["card"]["due_at"]) == START + timedelta(days=1)
        assert datetime.fromisoformat(reviewed["card"]["last_reviewed_at"]) == START
        # Podglad przyciskow dla NASTEPNEJ powtorki (druga udana -> 6 dni)
        assert reviewed["next_intervals"]["good"] == 6 * 86_400
        assert await session_questions(client, user_a, deck["id"]) == ["Q2"]

        clock.advance(days=1)
        assert await session_questions(client, user_a, deck["id"]) == ["Q1", "Q2"]  # zalegle przed nowymi

    async def test_forgotten_card_returns_after_ten_minutes(
        self, client: AsyncClient, user_a: Headers, deck: dict, clock: Clock
    ) -> None:
        card = await create_card(client, user_a, deck["id"], question="Hard one")

        await rate(client, user_a, deck["id"], card["id"], "again")

        assert await session_questions(client, user_a, deck["id"]) == []
        clock.advance(minutes=10)
        assert await session_questions(client, user_a, deck["id"]) == ["Hard one"]

    async def test_overdue_cards_are_sorted_by_due_date(
        self, client: AsyncClient, user_a: Headers, deck: dict, clock: Clock
    ) -> None:
        easy = await create_card(client, user_a, deck["id"], question="easy")
        good = await create_card(client, user_a, deck["id"], question="good")
        await rate(client, user_a, deck["id"], easy["id"], "easy")  # +4 dni
        await rate(client, user_a, deck["id"], good["id"], "good")  # +1 dzien

        clock.advance(days=5)
        body = (await client.get(review_url(deck["id"]), headers=user_a)).json()

        assert [item["card"]["question"] for item in body["cards"]] == ["good", "easy"]
        assert body["due_count"] == 2
        deck_stats = (await client.get(f"/api/v1/decks/{deck['id']}", headers=user_a)).json()
        assert deck_stats["due_count"] == 2
        assert deck_stats["new_count"] == 0

    async def test_deck_reports_the_nearest_future_review(
        self, client: AsyncClient, user_a: Headers, deck: dict, clock: Clock
    ) -> None:
        async def next_due() -> list[str | None]:
            single = (await client.get(f"/api/v1/decks/{deck['id']}", headers=user_a)).json()
            listed = (await client.get("/api/v1/decks", headers=user_a)).json()[0]
            return [single["next_due_at"], listed["next_due_at"]]

        easy = await create_card(client, user_a, deck["id"])
        good = await create_card(client, user_a, deck["id"])
        assert await next_due() == [None, None]

        await rate(client, user_a, deck["id"], easy["id"], "easy")  # +4 dni
        await rate(client, user_a, deck["id"], good["id"], "good")  # +1 dzien
        for value in await next_due():
            assert datetime.fromisoformat(value) == START + timedelta(days=1)

        clock.advance(days=2)  # "good" jest juz zalegla, wiec liczy sie "easy"
        for value in await next_due():
            assert datetime.fromisoformat(value) == START + timedelta(days=4)

    async def test_limit(self, client: AsyncClient, user_a: Headers, deck: dict, clock: Clock) -> None:
        for index in range(5):
            await create_card(client, user_a, deck["id"], question=f"Q{index}")

        assert await session_questions(client, user_a, deck["id"], limit=2) == ["Q4", "Q3"]
        response = await client.get(review_url(deck["id"]), params={"limit": 0}, headers=user_a)
        assert response.status_code == 422

    async def test_session_of_foreign_deck_is_not_found(
        self, client: AsyncClient, user_b: Headers, deck: dict
    ) -> None:
        response = await client.get(review_url(deck["id"]), headers=user_b)

        assert response.status_code == 404


class TestRating:
    async def test_invalid_rating_is_rejected(self, client: AsyncClient, user_a: Headers, deck: dict) -> None:
        card = await create_card(client, user_a, deck["id"])

        response = await client.post(
            f"{cards_url(deck['id'])}/{card['id']}/review", json={"rating": "perfect"}, headers=user_a
        )

        assert response.status_code == 422

    async def test_reset_progress_makes_card_new_again(
        self, client: AsyncClient, user_a: Headers, deck: dict, clock: Clock
    ) -> None:
        card = await create_card(client, user_a, deck["id"])
        await rate(client, user_a, deck["id"], card["id"], "good")
        await rate(client, user_a, deck["id"], card["id"], "again")

        response = await client.post(f"{cards_url(deck['id'])}/{card['id']}/reset-progress", headers=user_a)

        body = response.json()
        assert response.status_code == 200
        assert body["is_new"] is True
        assert body["due_at"] is None and body["last_reviewed_at"] is None
        assert (body["repetitions"], body["lapses"], body["ease_factor"]) == (0, 0, 2.5)

    async def test_editing_card_keeps_review_progress(
        self, client: AsyncClient, user_a: Headers, deck: dict, clock: Clock
    ) -> None:
        card = await create_card(client, user_a, deck["id"])
        await rate(client, user_a, deck["id"], card["id"], "good")

        response = await client.patch(
            f"{cards_url(deck['id'])}/{card['id']}", json={"answer": "Better answer"}, headers=user_a
        )

        assert response.json()["repetitions"] == 1
