from pydantic import Field

from src.schemas.card import CardRead
from src.schemas.common import ApiModel
from src.domain.srs import Rating


class ReviewRequest(ApiModel):
    rating: Rating = Field(description="again / hard / good / easy")


class IntervalPreview(ApiModel):
    """Za ile sekund karta wroci po danej ocenie (podpisy przyciskow)."""

    again: int
    hard: int
    good: int
    easy: int


class ReviewCard(ApiModel):
    card: CardRead
    next_intervals: IntervalPreview


class ReviewSession(ApiModel):
    deck_id: int
    due_count: int = Field(description="Wszystkie zalegle karty talii (nie tylko w tej paczce)")
    new_count: int = Field(description="Wszystkie nowe karty talii")
    cards: list[ReviewCard]
