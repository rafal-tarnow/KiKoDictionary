from datetime import datetime
from typing import TYPE_CHECKING

from sqlalchemy import ForeignKey, Index, Text
from sqlalchemy.orm import Mapped, mapped_column, relationship

from src.db.base import Base
from src.db.models.mixins import PositionMixin, TimestampMixin
from src.db.types import UTCDateTime

if TYPE_CHECKING:
    from src.db.models.deck import Deck

DEFAULT_EASE_FACTOR = 2.5


class Card(TimestampMixin, PositionMixin, Base):
    """
    Fiszka: pytanie i odpowiedz w Markdown (z blokami kodu ```python ... ```).
    Backend przechowuje surowy Markdown - renderuje go frontend.

    Pola SRS (spaced repetition, algorytm SM-2 - patrz `src/services/srs.py`):
      - due_at = NULL -> karta nowa (jeszcze nie powtarzana),
      - interval_days / ease_factor / repetitions -> stan algorytmu,
      - lapses -> ile razy zapomniana karta (statystyka "trudnych" kart).
    """

    __tablename__ = "cards"

    id: Mapped[int] = mapped_column(primary_key=True)
    deck_id: Mapped[int] = mapped_column(ForeignKey("decks.id", ondelete="CASCADE"), nullable=False)

    question: Mapped[str] = mapped_column(Text, nullable=False)
    answer: Mapped[str] = mapped_column(Text, nullable=False)

    # --- Spaced repetition ---
    due_at: Mapped[datetime | None] = mapped_column(UTCDateTime())
    interval_days: Mapped[float] = mapped_column(default=0.0, nullable=False)
    ease_factor: Mapped[float] = mapped_column(default=DEFAULT_EASE_FACTOR, nullable=False)
    repetitions: Mapped[int] = mapped_column(default=0, nullable=False)
    lapses: Mapped[int] = mapped_column(default=0, nullable=False)
    last_reviewed_at: Mapped[datetime | None] = mapped_column(UTCDateTime())

    deck: Mapped["Deck"] = relationship(back_populates="cards", lazy="raise")

    __table_args__ = (
        Index("ix_cards_deck_id_position", "deck_id", "position"),
        # Sesja nauki: "karty talii X do powtorki teraz"
        Index("ix_cards_deck_id_due_at", "deck_id", "due_at"),
    )

    def __repr__(self) -> str:
        return f"<Card id={self.id} deck_id={self.deck_id}>"
