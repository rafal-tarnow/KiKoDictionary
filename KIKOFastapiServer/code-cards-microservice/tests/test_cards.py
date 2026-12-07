import pytest
from httpx import AsyncClient

from tests.factories import card_questions, cards_url, create_card, create_deck

Headers = dict[str, str]

CODE_ANSWER = "Use a list comprehension:\n\n```python\nsquares = [x * x for x in range(10)]\n```\n"


@pytest.fixture
async def deck(client: AsyncClient, user_a: Headers) -> dict:
    return await create_deck(client, user_a, name="Python", code_language="python")


class TestCreateCard:
    async def test_markdown_is_stored_verbatim(self, client: AsyncClient, user_a: Headers, deck: dict) -> None:
        question = "    indented code block\n\nWhat does `zip()` do?"

        card = await create_card(client, user_a, deck["id"], question=question, answer=CODE_ANSWER)

        # Bez obcinania spacji - wciecia w kodzie maja znaczenie
        assert card["question"] == question
        assert card["answer"] == CODE_ANSWER
        assert card["deck_id"] == deck["id"]

    async def test_new_card_has_fresh_review_state(self, client: AsyncClient, user_a: Headers, deck: dict) -> None:
        card = await create_card(client, user_a, deck["id"])

        assert card["is_new"] is True
        assert card["due_at"] is None
        assert card["repetitions"] == card["lapses"] == 0
        assert card["ease_factor"] == 2.5

    async def test_cards_are_appended_or_inserted_at_top(self, client: AsyncClient, user_a: Headers, deck: dict) -> None:
        await create_card(client, user_a, deck["id"], question="first")
        await create_card(client, user_a, deck["id"], question="second")
        await create_card(client, user_a, deck["id"], question="top", at_top=True)

        assert await card_questions(client, user_a, deck["id"]) == ["top", "first", "second"]

    @pytest.mark.parametrize(
        "payload",
        [
            pytest.param({"answer": "A"}, id="missing-question"),
            pytest.param({"question": "Q"}, id="missing-answer"),
            pytest.param({"question": " \n\t ", "answer": "A"}, id="blank-question"),
            pytest.param({"question": "Q", "answer": "\n\n"}, id="blank-answer"),
            pytest.param({"question": "x" * 10_001, "answer": "A"}, id="question-too-long"),
            pytest.param({"question": "Q", "answer": "x" * 50_001}, id="answer-too-long"),
            pytest.param({"question": "Q", "answer": "A", "due_at": None}, id="srs-fields-are-read-only"),
        ],
    )
    async def test_rejects_invalid_payload(
        self, client: AsyncClient, user_a: Headers, deck: dict, payload: dict
    ) -> None:
        response = await client.post(cards_url(deck["id"]), json=payload, headers=user_a)

        assert response.status_code == 422

    async def test_enforces_card_limit(
        self, client: AsyncClient, user_a: Headers, deck: dict, monkeypatch: pytest.MonkeyPatch
    ) -> None:
        from src.core.config import settings

        monkeypatch.setattr(settings, "MAX_CARDS_PER_DECK", 1)
        await create_card(client, user_a, deck["id"])

        response = await client.post(cards_url(deck["id"]), json={"question": "Q", "answer": "A"}, headers=user_a)

        assert response.status_code == 409

    async def test_unknown_deck_returns_404(self, client: AsyncClient, user_a: Headers) -> None:
        response = await client.post(cards_url(999), json={"question": "Q", "answer": "A"}, headers=user_a)

        assert response.json()["error_code"] == "DECK_NOT_FOUND"


class TestReadUpdateDeleteCard:
    async def test_get_update_delete(self, client: AsyncClient, user_a: Headers, deck: dict) -> None:
        card = await create_card(client, user_a, deck["id"], question="Old Q", answer="Old A")
        url = f"{cards_url(deck['id'])}/{card['id']}"

        assert (await client.get(url, headers=user_a)).json()["question"] == "Old Q"

        updated = (await client.patch(url, json={"answer": "New A"}, headers=user_a)).json()
        assert updated["question"] == "Old Q"
        assert updated["answer"] == "New A"

        assert (await client.patch(url, json={"question": None}, headers=user_a)).status_code == 422
        assert (await client.delete(url, headers=user_a)).status_code == 204
        response = await client.get(url, headers=user_a)
        assert response.status_code == 404
        assert response.json()["error_code"] == "CARD_NOT_FOUND"

    async def test_card_from_other_deck_is_not_found(self, client: AsyncClient, user_a: Headers, deck: dict) -> None:
        other = await create_deck(client, user_a, name="Other")
        card = await create_card(client, user_a, other["id"])

        response = await client.get(f"{cards_url(deck['id'])}/{card['id']}", headers=user_a)

        assert response.status_code == 404

    async def test_foreign_user_cannot_touch_card(
        self, client: AsyncClient, user_a: Headers, user_b: Headers, deck: dict
    ) -> None:
        card = await create_card(client, user_a, deck["id"])
        url = f"{cards_url(deck['id'])}/{card['id']}"

        for response in (
            await client.get(url, headers=user_b),
            await client.patch(url, json={"answer": "x"}, headers=user_b),
            await client.delete(url, headers=user_b),
            await client.post(f"{url}/move-to-top", headers=user_b),
            await client.post(f"{url}/review", json={"rating": "easy"}, headers=user_b),
        ):
            assert response.status_code == 404


class TestOrdering:
    @pytest.fixture
    async def cards(self, client: AsyncClient, user_a: Headers, deck: dict) -> dict[str, int]:
        return {q: (await create_card(client, user_a, deck["id"], question=q))["id"] for q in "ABCD"}

    async def test_reorder_between_neighbours(
        self, client: AsyncClient, user_a: Headers, deck: dict, cards: dict[str, int]
    ) -> None:
        response = await client.post(
            f"{cards_url(deck['id'])}/{cards['D']}/reorder",
            json={"prev_id": cards["A"], "next_id": cards["B"]},
            headers=user_a,
        )

        assert response.status_code == 200
        assert await card_questions(client, user_a, deck["id"]) == list("ADBC")

    async def test_move_to_top_and_bottom(
        self, client: AsyncClient, user_a: Headers, deck: dict, cards: dict[str, int]
    ) -> None:
        base = cards_url(deck["id"])

        assert (await client.post(f"{base}/{cards['C']}/move-to-top", headers=user_a)).status_code == 200
        assert await card_questions(client, user_a, deck["id"]) == list("CABD")

        assert (await client.post(f"{base}/{cards['A']}/move-to-bottom", headers=user_a)).status_code == 200
        assert await card_questions(client, user_a, deck["id"]) == list("CBDA")

    async def test_moving_edge_card_to_its_edge_is_a_no_op(
        self, client: AsyncClient, user_a: Headers, deck: dict, cards: dict[str, int]
    ) -> None:
        base = cards_url(deck["id"])
        before = (await client.get(f"{base}/{cards['A']}", headers=user_a)).json()["position"]

        top = (await client.post(f"{base}/{cards['A']}/move-to-top", headers=user_a)).json()
        bottom = (await client.post(f"{base}/{cards['D']}/move-to-bottom", headers=user_a)).json()

        assert top["position"] == before
        assert bottom["question"] == "D"
        assert await card_questions(client, user_a, deck["id"]) == list("ABCD")

    async def test_single_card_can_be_moved_safely(self, client: AsyncClient, user_a: Headers, deck: dict) -> None:
        card = await create_card(client, user_a, deck["id"])

        response = await client.post(f"{cards_url(deck['id'])}/{card['id']}/move-to-bottom", headers=user_a)

        assert response.status_code == 200

    async def test_neighbour_from_other_deck_is_rejected(
        self, client: AsyncClient, user_a: Headers, deck: dict, cards: dict[str, int]
    ) -> None:
        other = await create_deck(client, user_a, name="Other")
        stranger = await create_card(client, user_a, other["id"])

        response = await client.post(
            f"{cards_url(deck['id'])}/{cards['A']}/reorder", json={"prev_id": stranger["id"]}, headers=user_a
        )

        assert response.status_code == 400
