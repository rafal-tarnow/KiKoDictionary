import pytest

from tests.test_sentence_ordering import BASE, add, five, my_texts  # noqa: F401 (five = fixture)

PLAYER = f"{BASE}/player"


def put(client, headers, sentence_id: int) -> bool:
    response = client.put(f"{PLAYER}/{sentence_id}", headers=headers)
    assert response.status_code == 200, response.text
    return response.json()["added"]


def texts(client, headers) -> list[str]:
    response = client.get(PLAYER, headers=headers)
    assert response.status_code == 200, response.text
    return [s["original_text"] for s in response.json()["sentences"]]


@pytest.fixture
def abc(client, user_a, five) -> dict[str, int]:  # noqa: F811
    for text in "ABC":
        assert put(client, user_a, five[text]) is True
    return five


def test_sentences_play_in_the_order_they_were_added(client, user_a, abc):
    assert texts(client, user_a) == list("ABC")


def test_adding_twice_changes_nothing(client, user_a, abc):
    assert put(client, user_a, abc["A"]) is False
    assert texts(client, user_a) == list("ABC")


def test_remove_keeps_the_sentence_itself(client, user_a, abc):
    for _ in range(2):  # drugie usunięcie to nie błąd
        assert client.delete(f"{PLAYER}/{abc['B']}", headers=user_a).status_code == 204
    assert texts(client, user_a) == list("AC")
    assert my_texts(client, user_a) == list("EDCBA")

    assert put(client, user_a, abc["B"]) is True
    assert texts(client, user_a) == list("ACB")


def test_edited_sentence_is_up_to_date_in_the_player(client, user_a, abc):
    client.put(f"{BASE}/{abc['A']}", json={"original_text": "A2"}, headers=user_a)
    assert texts(client, user_a) == ["A2", "B", "C"]


def test_deleted_sentence_leaves_the_player_and_its_reused_id_does_not_return(client, user_a, abc):
    put(client, user_a, abc["E"])  # E ma najwyższe id - SQLite nada je ponownie
    assert client.delete(f"{BASE}/{abc['E']}", headers=user_a).status_code == 200
    assert add(client, user_a, "NEW")["id"] == abc["E"]
    assert texts(client, user_a) == list("ABC")


@pytest.mark.parametrize(
    ("moved", "prev", "next_", "expected"),
    [("C", None, "A", "CAB"), ("A", "C", None, "BCA"), ("A", "B", "C", "BAC"), ("C", "A", "B", "ACB"), ("B", None, None, "ABC")],
)
def test_reorder(client, user_a, abc, moved, prev, next_, expected):
    response = client.post(
        f"{PLAYER}/{abc[moved]}/reorder", json={"prev_id": abc.get(prev), "next_id": abc.get(next_)}, headers=user_a
    )
    assert response.status_code == 200, response.text
    assert [s["original_text"] for s in response.json()["sentences"]] == list(expected)
    assert texts(client, user_a) == list(expected)
    # Kolejność na liście "My Sentences" jest niezależna
    assert my_texts(client, user_a) == list("EDCBA")


def test_reorder_errors(client, user_a, abc):
    def status(sentence, **body):
        return client.post(f"{PLAYER}/{abc[sentence]}/reorder", json=body, headers=user_a).status_code

    assert status("E", prev_id=abc["A"]) == 404  # nie ma go w Playerze
    assert status("A", prev_id=abc["E"]) == 400
    assert status("A", prev_id=abc["A"]) == 400


def test_other_users_and_guests_have_no_access(client, user_a, user_b, abc):
    assert texts(client, user_b) == []
    assert client.put(f"{PLAYER}/{abc['D']}", headers=user_b).status_code == 404
    client.delete(f"{PLAYER}/{abc['A']}", headers=user_b)
    assert client.post(f"{PLAYER}/{abc['A']}/reorder", json={"prev_id": abc["B"]}, headers=user_b).status_code == 404
    assert texts(client, user_a) == list("ABC")

    assert client.get(PLAYER).status_code == 401
    assert client.put(f"{PLAYER}/{abc['A']}").status_code == 401


DEFAULTS = {"speed_percent": 100, "pause_seconds": 2, "pause_auto": False, "repeat": "all"}


def settings(client, headers) -> dict:
    return client.get(PLAYER, headers=headers).json()["settings"]


def test_settings_are_saved_per_user_and_only_the_given_fields_change(client, user_a, user_b):
    assert settings(client, user_a) == DEFAULTS

    for change in ({"speed_percent": 80}, {"repeat": "one"}, {"pause_seconds": 0}, {"pause_auto": True}, {}):
        response = client.patch(f"{PLAYER}/settings", json=change, headers=user_a)
        assert response.status_code == 200, response.text
        assert response.json() == settings(client, user_a)

    assert settings(client, user_a) == {"speed_percent": 80, "pause_seconds": 0, "pause_auto": True, "repeat": "one"}
    client.patch(f"{PLAYER}/settings", json={"pause_auto": False}, headers=user_a)
    assert settings(client, user_a)["pause_auto"] is False
    assert settings(client, user_b) == DEFAULTS


@pytest.mark.parametrize(
    "change", [{"speed_percent": 49}, {"speed_percent": 201}, {"pause_seconds": -1}, {"pause_seconds": 61}, {"repeat": "two"}]
)
def test_wrong_settings_are_rejected(client, user_a, change):
    assert client.patch(f"{PLAYER}/settings", json=change, headers=user_a).status_code == 422
    assert settings(client, user_a) == DEFAULTS


def test_guest_cannot_change_settings(client):
    assert client.patch(f"{PLAYER}/settings", json={"repeat": "off"}).status_code == 401
