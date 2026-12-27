from dataclasses import dataclass
from datetime import datetime, timedelta, timezone

from maia_srs import DEFAULT_EASE, Rating, apply_review, next_intervals, reset_progress

NOW = datetime(2026, 12, 7, 12, 0, tzinfo=timezone.utc)


@dataclass
class Item:
    due_at: datetime | None = None
    interval_days: float = 0.0
    ease_factor: float = DEFAULT_EASE
    repetitions: int = 0
    lapses: int = 0
    last_reviewed_at: datetime | None = None


def test_apply_review_writes_the_whole_state() -> None:
    item = Item()

    apply_review(item, Rating.GOOD, NOW)
    apply_review(item, Rating.HARD, NOW)

    assert item == Item(
        due_at=NOW + timedelta(days=3), interval_days=3.0, ease_factor=2.35, repetitions=2, last_reviewed_at=NOW
    )


def test_forgetting_a_learned_item_counts_as_a_lapse() -> None:
    item = Item()
    apply_review(item, Rating.GOOD, NOW)

    apply_review(item, Rating.AGAIN, NOW)

    assert (item.repetitions, item.lapses, item.due_at) == (0, 1, NOW + timedelta(minutes=10))


def test_next_intervals_use_api_names() -> None:
    assert next_intervals(Item()) == {"again": 600, "hard": 43_200, "good": 86_400, "easy": 345_600}


def test_reset_makes_the_item_new_again() -> None:
    item = Item()
    apply_review(item, Rating.EASY, NOW)

    reset_progress(item)

    assert item == Item()
