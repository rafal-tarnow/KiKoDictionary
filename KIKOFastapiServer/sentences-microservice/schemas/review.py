from datetime import datetime
from typing import List, Optional

from maia_srs import Rating
from pydantic import BaseModel, ConfigDict

from schemas.sentence import MySentence


class ReviewRequest(BaseModel):
    rating: Rating  # again / hard / good / easy

    model_config = ConfigDict(extra="forbid")


class IntervalPreview(BaseModel):
    """Za ile sekund zdanie wróci po danej ocenie (podpisy przycisków)."""
    again: int
    hard: int
    good: int
    easy: int


class ReviewSentence(BaseModel):
    sentence: MySentence
    next_intervals: IntervalPreview


class ReviewStats(BaseModel):
    """Liczniki nauki. Zdania bez oryginału albo bez tłumaczenia się nie liczą - nie da się ich przepytać."""
    total: int
    due_count: int  # już powtarzane, termin minął
    new_count: int  # jeszcze nigdy nie powtarzane
    next_due_at: Optional[datetime] = None  # najbliższy termin w przyszłości


class ReviewSession(BaseModel):
    due_count: int
    new_count: int
    sentences: List[ReviewSentence]
