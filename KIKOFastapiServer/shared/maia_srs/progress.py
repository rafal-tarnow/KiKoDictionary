"""
Postep nauki zapisany na obiekcie z bazy (fiszka, zdanie).

Funkcje dzialaja na kazdym obiekcie z polami `Reviewable`, wiec serwisy nie przepisuja
stanu algorytmu recznie. Zapis do bazy (commit) nalezy do serwisu.
"""

from datetime import datetime
from typing import Protocol

from maia_srs.algorithm import DEFAULT_EASE, Rating, SrsState, preview_intervals, schedule


class Reviewable(Protocol):
    due_at: datetime | None  # None = nowe, jeszcze nie powtarzane
    interval_days: float
    ease_factor: float
    repetitions: int
    lapses: int
    last_reviewed_at: datetime | None


def _state_of(item: Reviewable) -> SrsState:
    return SrsState(
        repetitions=item.repetitions,
        interval_days=item.interval_days,
        ease_factor=item.ease_factor,
        lapses=item.lapses,
    )


def apply_review(item: Reviewable, rating: Rating, now: datetime) -> None:
    """Zapisuje na obiekcie nowy stan i termin kolejnej powtorki po ocenie."""
    result = schedule(_state_of(item), rating, now)
    item.repetitions = result.state.repetitions
    item.interval_days = result.state.interval_days
    item.ease_factor = result.state.ease_factor
    item.lapses = result.state.lapses
    item.due_at = result.due_at
    item.last_reviewed_at = now


def reset_progress(item: Reviewable) -> None:
    """Obiekt znow jest "nowy" - algorytm zaczyna od zera."""
    item.due_at = None
    item.interval_days = 0.0
    item.ease_factor = DEFAULT_EASE
    item.repetitions = 0
    item.lapses = 0
    item.last_reviewed_at = None


def next_intervals(item: Reviewable) -> dict[str, int]:
    """Za ile sekund obiekt wroci po kazdej ocenie, np. {"again": 600, "good": 86400, ...}."""
    return {rating.value: seconds for rating, seconds in preview_intervals(_state_of(item)).items()}
