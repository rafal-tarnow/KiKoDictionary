from datetime import datetime, timedelta

import pytest
from httpx import AsyncClient

from tests.factories import DECKS_URL, cards_url, create_card, create_deck, deck_names

Headers = dict[str, str]


class TestCreateDeck:
    async def test_creates_deck_with_defaults(self, client: AsyncClient, user_a: Headers) -> None:
        response = await client.post(DECKS_URL, json={"name": "  Python basics  "}, headers=user_a)

        assert response.status_code == 201
        body = response.json()
        assert body["name"] == "Python basics"
        assert body["description"] is None
        assert body["color"] == "#673AB7"
        assert body["code_language"] is None
        assert body["card_count"] == body["due_count"] == body["new_count"] == 0
        assert datetime.fromisoformat(body["created_at"]).utcoffset() == timedelta(0)

    async def test_code_language_is_normalised(self, client: AsyncClient, user_a: Headers) -> None:
        deck = await create_deck(client, user_a, code_language=" C++ ", color="#ff5722")

        assert deck["code_language"] == "c++"
        assert deck["color"] == "#FF5722"

    async def test_blank_code_language_is_stored_as_null(self, client: AsyncClient, user_a: Headers) -> None:
        deck = await create_deck(client, user_a, code_language="  ")

        assert deck["code_language"] is None

    async def test_new_decks_are_appended_to_the_end(self, client: AsyncClient, user_a: Headers) -> None:
        for name in ("A", "B", "C"):
            await create_deck(client, user_a, name=name)

        assert await deck_names(client, user_a) == ["A", "B", "C"]

    @pytest.mark.parametrize(
        "payload",
        [
            pytest.param({}, id="missing-name"),
            pytest.param({"name": "   "}, id="blank-name"),
            pytest.param({"name": "x" * 101}, id="name-too-long"),
            pytest.param({"name": "D", "color": "red"}, id="invalid-color"),
            pytest.param({"name": "D", "code_language": "py thon"}, id="invalid-language"),
            pytest.param({"name": "D", "code_language": "x" * 31}, id="language-too-long"),
            pytest.param({"name": "D", "unknown": 1}, id="unknown-field"),
        ],
    )
    async def test_rejects_invalid_payload(self, client: AsyncClient, user_a: Headers, payload: dict) -> None:
        response = await client.post(DECKS_URL, json=payload, headers=user_a)

        assert response.status_code == 422

    async def test_enforces_deck_limit(self, client: AsyncClient, user_a: Headers, monkeypatch: pytest.MonkeyPatch) -> None:
        from src.core.config import settings

        monkeypatch.setattr(settings, "MAX_DECKS_PER_USER", 1)
        await create_deck(client, user_a)

        response = await client.post(DECKS_URL, json={"name": "Second"}, headers=user_a)

        assert response.status_code == 409
        assert response.json()["error_code"] == "LIMIT_EXCEEDED"


class TestReadDecks:
    async def test_list_and_details_contain_card_statistics(self, client: AsyncClient, user_a: Headers) -> None:
        deck = await create_deck(client, user_a)
        card = await create_card(client, user_a, deck["id"])
        await create_card(client, user_a, deck["id"])
        await client.post(f"{cards_url(deck['id'])}/{card['id']}/review", json={"rating": "good"}, headers=user_a)

        listed = (await client.get(DECKS_URL, headers=user_a)).json()[0]
        single = (await client.get(f"{DECKS_URL}/{deck['id']}", headers=user_a)).json()

        for body in (listed, single):
            assert body["card_count"] == 2
            assert body["new_count"] == 1
            assert body["due_count"] == 0  # powtorzona karta wraca dopiero jutro

    async def test_empty_deck_is_listed_with_zero_counts(self, client: AsyncClient, user_a: Headers) -> None:
        await create_deck(client, user_a)

        body = (await client.get(DECKS_URL, headers=user_a)).json()[0]

        assert (body["card_count"], body["due_count"], body["new_count"]) == (0, 0, 0)

    async def test_unknown_deck_returns_404(self, client: AsyncClient, user_a: Headers) -> None:
        response = await client.get(f"{DECKS_URL}/999", headers=user_a)

        assert response.status_code == 404
        assert response.json()["error_code"] == "DECK_NOT_FOUND"


class TestUpdateDeck:
    async def test_partial_update_changes_only_sent_fields(self, client: AsyncClient, user_a: Headers) -> None:
        deck = await create_deck(client, user_a, name="Old", description="Desc", code_language="dart")

        body = (await client.patch(f"{DECKS_URL}/{deck['id']}", json={"name": "New"}, headers=user_a)).json()

        assert body["name"] == "New"
        assert body["description"] == "Desc"
        assert body["code_language"] == "dart"

    async def test_optional_fields_can_be_cleared(self, client: AsyncClient, user_a: Headers) -> None:
        deck = await create_deck(client, user_a, description="Desc", code_language="dart")

        response = await client.patch(
            f"{DECKS_URL}/{deck['id']}", json={"description": None, "code_language": None}, headers=user_a
        )

        assert response.json()["description"] is None
        assert response.json()["code_language"] is None

    @pytest.mark.parametrize("field", ["name", "color"])
    async def test_required_fields_cannot_be_null(self, client: AsyncClient, user_a: Headers, field: str) -> None:
        deck = await create_deck(client, user_a)

        response = await client.patch(f"{DECKS_URL}/{deck['id']}", json={field: None}, headers=user_a)

        assert response.status_code == 422


class TestDeleteDeck:
    async def test_delete_removes_deck_and_cards(self, client: AsyncClient, user_a: Headers, engine) -> None:
        from sqlalchemy import func, select

        from src.db.models import Card

        deck = await create_deck(client, user_a)
        await create_card(client, user_a, deck["id"])

        response = await client.delete(f"{DECKS_URL}/{deck['id']}", headers=user_a)

        assert response.status_code == 204
        assert (await client.get(cards_url(deck["id"]), headers=user_a)).status_code == 404
        async with engine.connect() as conn:
            assert (await conn.execute(select(func.count()).select_from(Card))).scalar_one() == 0


class TestReorderDecks:
    async def test_drag_and_drop(self, client: AsyncClient, user_a: Headers) -> None:
        ids = {name: (await create_deck(client, user_a, name=name))["id"] for name in "ABC"}

        response = await client.post(
            f"{DECKS_URL}/{ids['C']}/reorder", json={"prev_id": None, "next_id": ids["A"]}, headers=user_a
        )

        assert response.status_code == 200
        assert await deck_names(client, user_a) == ["C", "A", "B"]

    async def test_deck_cannot_be_its_own_neighbour(self, client: AsyncClient, user_a: Headers) -> None:
        deck = await create_deck(client, user_a)

        response = await client.post(f"{DECKS_URL}/{deck['id']}/reorder", json={"prev_id": deck["id"]}, headers=user_a)

        assert response.status_code == 400
        assert response.json()["error_code"] == "INVALID_REORDER"


class TestIsolationBetweenUsers:
    async def test_user_cannot_see_or_change_foreign_deck(
        self, client: AsyncClient, user_a: Headers, user_b: Headers
    ) -> None:
        deck = await create_deck(client, user_a, name="Private")
        url = f"{DECKS_URL}/{deck['id']}"

        assert await deck_names(client, user_b) == []
        assert (await client.get(url, headers=user_b)).status_code == 404
        assert (await client.patch(url, json={"name": "Hacked"}, headers=user_b)).status_code == 404
        assert (await client.delete(url, headers=user_b)).status_code == 404
        assert (await client.get(cards_url(deck["id"]), headers=user_b)).status_code == 404
        assert (await client.post(cards_url(deck["id"]), json={"question": "Q", "answer": "A"}, headers=user_b)).status_code == 404
        assert await deck_names(client, user_a) == ["Private"]

    async def test_foreign_deck_cannot_be_used_as_neighbour(
        self, client: AsyncClient, user_a: Headers, user_b: Headers
    ) -> None:
        mine = await create_deck(client, user_a)
        foreign = await create_deck(client, user_b)

        response = await client.post(
            f"{DECKS_URL}/{mine['id']}/reorder", json={"next_id": foreign["id"]}, headers=user_a
        )

        assert response.status_code == 400
