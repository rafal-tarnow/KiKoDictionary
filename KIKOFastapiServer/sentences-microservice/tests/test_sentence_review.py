from datetime import datetime, timedelta, timezone

import pytest

from tests.test_sentence_ordering import BASE, add

START = datetime(2026, 12, 27, 12, 0, tzinfo=timezone.utc)
SRS_FIELDS = {"due_at", "interval_days", "ease_factor", "repetitions", "lapses", "last_reviewed_at", "is_new"}


class Clock:
    """Sterowany czas serwera - pozwala "przeskoczyć" do terminu powtórki."""

    def __init__(self) -> None:
        self.now = START

    def __call__(self) -> datetime:
        return self.now

    def advance(self, **delta: float) -> None:
        self.now += timedelta(**delta)


@pytest.fixture(autouse=True)
def clock(monkeypatch) -> Clock:
    fake = Clock()
    monkeypatch.setattr("crud.sentence_review.utc_now", fake)
    return fake


def rate(client, headers, sentence_id: int, rating: str) -> dict:
    response = client.post(f"{BASE}/{sentence_id}/review", json={"rating": rating}, headers=headers)
    assert response.status_code == 200, response.text
    return response.json()


def session(client, headers, **params) -> dict:
    response = client.get(f"{BASE}/review", params=params, headers=headers)
    assert response.status_code == 200, response.text
    return response.json()


def session_texts(client, headers, **params) -> list[str]:
    return [item["sentence"]["original_text"] for item in session(client, headers, **params)["sentences"]]


def stats(client, headers) -> dict:
    response = client.get(f"{BASE}/review/stats", headers=headers)
    assert response.status_code == 200, response.text
    return response.json()


class TestSession:
    def test_new_sentences_come_in_list_order(self, client, user_a):
        for text in "ABC":
            add(client, user_a, text)

        body = session(client, user_a)

        assert [item["sentence"]["original_text"] for item in body["sentences"]] == ["C", "B", "A"]
        assert (body["due_count"], body["new_count"]) == (0, 3)
        assert body["sentences"][0]["next_intervals"] == {"again": 600, "hard": 43_200, "good": 86_400, "easy": 345_600}

    def test_reviewed_sentence_returns_when_due_and_before_new_ones(self, client, user_a, clock):
        a = add(client, user_a, "A")
        add(client, user_a, "B")

        reviewed = rate(client, user_a, a["id"], "good")

        assert reviewed["sentence"]["is_new"] is False
        assert reviewed["sentence"]["repetitions"] == 1
        # Ze strefą czasową - inaczej aplikacja odczytałaby termin jako czas lokalny
        assert datetime.fromisoformat(reviewed["sentence"]["due_at"]) == START + timedelta(days=1)
        assert reviewed["next_intervals"]["good"] == 6 * 86_400
        assert session_texts(client, user_a) == ["B"]

        clock.advance(days=1)
        assert session_texts(client, user_a) == ["A", "B"]

    def test_forgotten_sentence_returns_after_ten_minutes(self, client, user_a, clock):
        a = add(client, user_a, "A")

        rate(client, user_a, a["id"], "again")

        assert session_texts(client, user_a) == []
        clock.advance(minutes=10)
        assert session_texts(client, user_a) == ["A"]

    def test_longest_overdue_first(self, client, user_a, clock):
        easy = add(client, user_a, "easy")
        good = add(client, user_a, "good")
        rate(client, user_a, easy["id"], "easy")  # +4 dni
        rate(client, user_a, good["id"], "good")  # +1 dzień

        clock.advance(days=5)

        assert session_texts(client, user_a) == ["good", "easy"]

    def test_limit(self, client, user_a):
        for text in "ABC":
            add(client, user_a, text)

        assert session_texts(client, user_a, limit=2) == ["C", "B"]
        assert client.get(f"{BASE}/review", params={"limit": 0}, headers=user_a).status_code == 422

    @pytest.mark.parametrize("missing", ["original_text", "translated_text"])
    def test_incomplete_sentence_is_not_studied(self, client, user_a, missing):
        body = {"original_text": "Pies", "translated_text": "Dog", "source_language": "pl", "target_language": "en"}
        client.post(f"{BASE}/", json=body | {missing: "  "}, headers=user_a)

        assert session_texts(client, user_a) == []
        assert stats(client, user_a)["total"] == 0


class TestStats:
    def test_counts_and_nearest_future_review(self, client, user_a, clock):
        assert stats(client, user_a) == {"total": 0, "due_count": 0, "new_count": 0, "next_due_at": None}
        easy, good, _new = (add(client, user_a, text) for text in ("easy", "good", "new"))
        rate(client, user_a, easy["id"], "easy")
        rate(client, user_a, good["id"], "good")

        body = stats(client, user_a)
        assert (body["total"], body["due_count"], body["new_count"]) == (3, 0, 1)
        assert datetime.fromisoformat(body["next_due_at"]) == START + timedelta(days=1)

        clock.advance(days=2)
        body = stats(client, user_a)
        assert (body["due_count"], body["new_count"]) == (1, 1)
        assert datetime.fromisoformat(body["next_due_at"]) == START + timedelta(days=4)


class TestProgress:
    def test_list_shows_progress(self, client, user_a):
        a = add(client, user_a, "A")
        rate(client, user_a, a["id"], "good")

        listed = client.get(f"{BASE}/me", headers=user_a).json()["data"][0]

        assert SRS_FIELDS <= listed.keys()
        assert listed["interval_days"] == 1

    def test_editing_text_keeps_progress(self, client, user_a):
        a = add(client, user_a, "A")
        rate(client, user_a, a["id"], "good")

        edited = client.put(f"{BASE}/{a['id']}", json={"original_text": "A2"}, headers=user_a).json()

        assert (edited["original_text"], edited["repetitions"]) == ("A2", 1)

    def test_reset_makes_the_sentence_new(self, client, user_a):
        a = add(client, user_a, "A")
        rate(client, user_a, a["id"], "good")

        response = client.post(f"{BASE}/{a['id']}/reset-progress", headers=user_a)

        assert response.status_code == 200
        assert response.json() == a
        assert session_texts(client, user_a) == ["A"]

    def test_unknown_rating_is_rejected(self, client, user_a):
        a = add(client, user_a, "A")

        assert client.post(f"{BASE}/{a['id']}/review", json={"rating": "perfect"}, headers=user_a).status_code == 422


class TestPrivacy:
    def test_community_does_not_expose_learning_progress(self, client, user_a, user_b):
        a = add(client, user_a, "A")
        rate(client, user_a, a["id"], "hard")

        listed = client.get(f"{BASE}/community", headers=user_b).json()["data"][0]

        assert not SRS_FIELDS & listed.keys()

    def test_clone_starts_as_new(self, client, user_a, user_b):
        a = add(client, user_a, "A")
        rate(client, user_a, a["id"], "good")

        clone = client.post(f"{BASE}/{a['id']}/clone", headers=user_b).json()

        assert (clone["is_new"], clone["repetitions"]) == (True, 0)

    def test_users_study_only_their_own_sentences(self, client, user_a, user_b):
        a = add(client, user_a, "A")

        assert session_texts(client, user_b) == []
        assert client.post(f"{BASE}/{a['id']}/review", json={"rating": "good"}, headers=user_b).status_code == 404
        assert client.post(f"{BASE}/{a['id']}/reset-progress", headers=user_b).status_code == 404

    def test_requires_authentication(self, client):
        assert client.get(f"{BASE}/review").status_code == 401
        assert client.get(f"{BASE}/review/stats").status_code == 401
