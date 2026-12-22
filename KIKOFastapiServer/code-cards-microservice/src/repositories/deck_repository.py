from collections.abc import Sequence
from dataclasses import dataclass
from datetime import datetime

from sqlalchemy import ColumnElement, case, func, select

from src.db.models import Card, Deck
from src.repositories.base import PositionedRepository


@dataclass(frozen=True, slots=True)
class DeckStats:
    total: int = 0
    due: int = 0  # karty juz powtarzane, ktorych termin minal
    new: int = 0  # karty jeszcze nigdy nie powtarzane
    next_due_at: datetime | None = None  # najblizszy termin w przyszlosci


def _stats_columns(now: datetime) -> tuple:
    due = func.coalesce(func.sum(case(((Card.due_at.is_not(None)) & (Card.due_at <= now), 1), else_=0)), 0)
    new = func.coalesce(func.sum(case((Card.id.is_not(None) & Card.due_at.is_(None), 1), else_=0)), 0)
    next_due_at = func.min(case((Card.due_at > now, Card.due_at)))
    return func.count(Card.id), due, new, next_due_at


class DeckRepository(PositionedRepository[Deck]):
    model = Deck

    def _scope_filter(self, scope: str) -> ColumnElement[bool]:
        return Deck.user_id == scope

    async def get_for_user(self, user_id: str, deck_id: int) -> Deck | None:
        query = select(Deck).where(Deck.id == deck_id, Deck.user_id == user_id)
        return (await self.session.execute(query)).scalars().first()

    async def list_with_stats(self, user_id: str, now: datetime) -> Sequence[tuple[Deck, DeckStats]]:
        """Jedno zapytanie (LEFT JOIN + GROUP BY) zamiast N+1 zapytan o liczniki kart."""
        query = (
            select(Deck, *_stats_columns(now))
            .outerjoin(Card, Card.deck_id == Deck.id)
            .where(Deck.user_id == user_id)
            .group_by(Deck.id)
            .order_by(Deck.position.asc(), Deck.id.asc())
        )
        rows = (await self.session.execute(query)).all()
        return [(deck, DeckStats(*stats)) for deck, *stats in rows]

    async def get_stats(self, deck_id: int, now: datetime) -> DeckStats:
        query = select(*_stats_columns(now)).where(Card.deck_id == deck_id)
        return DeckStats(*(await self.session.execute(query)).one())
