from typing import TYPE_CHECKING

from sqlalchemy import Index, String
from sqlalchemy.orm import Mapped, mapped_column, relationship

from src.db.base import Base
from src.db.models.mixins import PositionMixin, TimestampMixin

if TYPE_CHECKING:
    from src.db.models.card import Card

DEFAULT_DECK_COLOR = "#673AB7"  # Colors.deepPurple - glowny kolor aplikacji


class Deck(TimestampMixin, PositionMixin, Base):
    """Talia fiszek, np. "Python - podstawy", "SQL joins"."""

    __tablename__ = "decks"

    id: Mapped[int] = mapped_column(primary_key=True)
    # UUID usera z auth-microservice (claim "sub" w JWT)
    user_id: Mapped[str] = mapped_column(String(36), nullable=False)

    name: Mapped[str] = mapped_column(String(100), nullable=False)
    description: Mapped[str | None] = mapped_column(String(1000))
    color: Mapped[str] = mapped_column(String(7), default=DEFAULT_DECK_COLOR, nullable=False)
    # Domyslny jezyk blokow kodu wstawianych w edytorze (np. "python", "dart")
    code_language: Mapped[str | None] = mapped_column(String(30))

    # passive_deletes: usuwanie kart robi baza (ON DELETE CASCADE),
    # ORM nie musi ich ladowac - wazne przy sesji asynchronicznej.
    cards: Mapped[list["Card"]] = relationship(
        back_populates="deck",
        cascade="all, delete-orphan",
        passive_deletes=True,
        lazy="raise",
    )

    __table_args__ = (Index("ix_decks_user_id_position", "user_id", "position"),)

    def __repr__(self) -> str:
        return f"<Deck id={self.id} name={self.name!r}>"
