"""
Spaced repetition - wariant algorytmu SM-2 (SuperMemo 2) z ocenami jak w Anki.

Po odslonieciu odpowiedzi uzytkownik ocenia, jak dobrze pamietal:
  - again -> nie pamietal: karta wraca za 10 minut, licznik powtorek od zera,
  - hard  -> pamietal z trudem: krotszy odstep, karta staje sie "trudniejsza",
  - good  -> pamietal: standardowy odstep (interwal * ease),
  - easy  -> pamietal bez wysilku: dluzszy odstep, karta staje sie "latwiejsza".

Kolejne odstepy (good): 1 dzien -> 6 dni -> 6 * 2.5 = 15 dni -> 37 dni -> ...
`ease_factor` (min. 1.3) zapamietuje, jak trudna jest karta: kazde "hard"/"again"
skraca przyszle odstepy, kazde "easy" je wydluza.

Modul jest czysty (bez bazy i FastAPI) - latwo go testowac i zmieniac parametry.
"""

import enum
from dataclasses import dataclass
from datetime import datetime, timedelta

MIN_EASE = 1.3
MAX_EASE = 5.0
DEFAULT_EASE = 2.5
EASE_PENALTY_AGAIN = 0.2
EASE_PENALTY_HARD = 0.15
EASE_BONUS_EASY = 0.15

RELEARN_DELAY = timedelta(minutes=10)
HARD_MULTIPLIER = 1.2
EASY_BONUS = 1.3
MAX_INTERVAL_DAYS = 36_500.0  # ~100 lat - ochrona przed przepelnieniem dat

# Odstepy (w dniach) dla 1. i 2. udanej powtorki (hard dla nowej karty = 12 h)
FIRST_INTERVALS = {"hard": 0.5, "good": 1.0, "easy": 4.0}
SECOND_INTERVALS = {"hard": 3.0, "good": 6.0, "easy": 8.0}


class Rating(str, enum.Enum):
    AGAIN = "again"
    HARD = "hard"
    GOOD = "good"
    EASY = "easy"


@dataclass(frozen=True, slots=True)
class SrsState:
    repetitions: int = 0
    interval_days: float = 0.0
    ease_factor: float = DEFAULT_EASE
    lapses: int = 0


@dataclass(frozen=True, slots=True)
class SrsResult:
    state: SrsState
    due_at: datetime


def _clamp_ease(value: float) -> float:
    return round(min(MAX_EASE, max(MIN_EASE, value)), 2)


def _success_intervals(state: SrsState) -> dict[str, float]:
    """Odstepy (w dniach) dla hard / good / easy - zawsze rosnace: hard < good < easy."""
    if state.repetitions == 0:
        return dict(FIRST_INTERVALS)
    if state.repetitions == 1:
        return dict(SECOND_INTERVALS)

    current = max(state.interval_days, 1.0)
    hard = max(current * HARD_MULTIPLIER, current + 1)
    good = max(current * state.ease_factor, hard + 1)
    easy = max(current * state.ease_factor * EASY_BONUS, good + 1)
    return {
        "hard": min(round(hard), MAX_INTERVAL_DAYS),
        "good": min(round(good), MAX_INTERVAL_DAYS),
        "easy": min(round(easy), MAX_INTERVAL_DAYS),
    }


def schedule(state: SrsState, rating: Rating, now: datetime) -> SrsResult:
    """Nowy stan karty i termin kolejnej powtorki po ocenie `rating`."""
    if rating is Rating.AGAIN:
        was_learned = state.repetitions > 0
        new_state = SrsState(
            repetitions=0,
            interval_days=0.0,
            # Nowej karty nie karzemy - "zapomnienie" liczy sie dopiero dla nauczonej
            ease_factor=_clamp_ease(state.ease_factor - EASE_PENALTY_AGAIN) if was_learned else state.ease_factor,
            lapses=state.lapses + 1 if was_learned else state.lapses,
        )
        return SrsResult(state=new_state, due_at=now + RELEARN_DELAY)

    interval = _success_intervals(state)[rating.value]
    ease = state.ease_factor
    if rating is Rating.HARD:
        ease = _clamp_ease(ease - EASE_PENALTY_HARD)
    elif rating is Rating.EASY:
        ease = _clamp_ease(ease + EASE_BONUS_EASY)

    new_state = SrsState(
        repetitions=state.repetitions + 1,
        interval_days=interval,
        ease_factor=ease,
        lapses=state.lapses,
    )
    return SrsResult(state=new_state, due_at=now + timedelta(days=interval))


def preview_intervals(state: SrsState) -> dict[Rating, int]:
    """Za ile sekund karta wroci po kazdej z ocen - podpisy przyciskow ("10 min", "6 d")."""
    intervals = _success_intervals(state)
    return {
        Rating.AGAIN: int(RELEARN_DELAY.total_seconds()),
        Rating.HARD: int(intervals["hard"] * 86_400),
        Rating.GOOD: int(intervals["good"] * 86_400),
        Rating.EASY: int(intervals["easy"] * 86_400),
    }
