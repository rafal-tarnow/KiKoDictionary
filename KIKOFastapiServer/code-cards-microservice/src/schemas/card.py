from datetime import datetime
from typing import Annotated

from pydantic import StringConstraints, computed_field

from src.core.config import settings
from src.schemas.common import ApiModel, PartialUpdateModel

# Markdown: NIE obcinamy spacji na poczatku (wciecia w kodzie maja znaczenie),
# tylko koncowe puste linie. Pusta tresc jest odrzucana.
CardQuestion = Annotated[
    str, StringConstraints(min_length=1, max_length=settings.MAX_QUESTION_CHARS, pattern=r"\S")
]
CardAnswer = Annotated[str, StringConstraints(min_length=1, max_length=settings.MAX_ANSWER_CHARS, pattern=r"\S")]


class CardCreate(ApiModel):
    question: CardQuestion
    answer: CardAnswer
    # Nowa karta domyslnie na gorze listy; False -> na samym koncu
    at_top: bool = True


class CardUpdate(PartialUpdateModel):
    question: CardQuestion | None = None
    answer: CardAnswer | None = None


class CardRead(ApiModel):
    id: int
    deck_id: int
    question: str
    answer: str
    position: float
    # --- Spaced repetition ---
    due_at: datetime | None
    interval_days: float
    ease_factor: float
    repetitions: int
    lapses: int
    last_reviewed_at: datetime | None
    created_at: datetime
    updated_at: datetime

    @computed_field  # type: ignore[prop-decorator]
    @property
    def is_new(self) -> bool:
        return self.due_at is None


class CardPage(ApiModel):
    """Jedna strona kart talii (ten sam format co paginacja w sentences-microservice)."""

    data: list[CardRead]
    page: int
    per_page: int
    total: int
    total_pages: int
