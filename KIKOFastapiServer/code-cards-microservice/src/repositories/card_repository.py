from collections.abc import Sequence
from datetime import datetime

from sqlalchemy import ColumnElement, select

from src.db.models import Card
from src.repositories.base import PositionedRepository


class CardRepository(PositionedRepository[Card]):
    """
    Karty wyswietlamy od NAJWIEKSZEJ pozycji: nowa karta (max + step) jest na gorze listy.
    "top" / "bottom" ponizej to miejsca na ekranie, a nie wartosci `position`.
    """

    model = Card

    def _scope_filter(self, scope: int) -> ColumnElement[bool]:
        return Card.deck_id == scope

    async def get_in_deck(self, deck_id: int, card_id: int) -> Card | None:
        query = select(Card).where(Card.id == card_id, Card.deck_id == deck_id)
        return (await self.session.execute(query)).scalars().first()

    async def list_page(self, deck_id: int, offset: int, limit: int) -> Sequence[Card]:
        """Fragment talii w kolejnosci wyswietlania (gora listy najpierw)."""
        query = (
            select(Card)
            .where(Card.deck_id == deck_id)
            .order_by(Card.position.desc(), Card.id.desc())
            .offset(offset)
            .limit(limit)
        )
        return (await self.session.execute(query)).scalars().all()

    async def top(self, deck_id: int, exclude_id: int | None = None) -> Card | None:
        return await self._edge(deck_id, exclude_id, Card.position.desc(), Card.id.desc())

    async def bottom(self, deck_id: int, exclude_id: int | None = None) -> Card | None:
        return await self._edge(deck_id, exclude_id, Card.position.asc(), Card.id.asc())

    async def _edge(self, deck_id: int, exclude_id: int | None, *order: ColumnElement) -> Card | None:
        query = select(Card).where(Card.deck_id == deck_id).order_by(*order).limit(1)
        if exclude_id is not None:
            query = query.where(Card.id != exclude_id)
        return (await self.session.execute(query)).scalars().first()

    async def list_due(self, deck_id: int, now: datetime, limit: int) -> Sequence[Card]:
        """Karty do powtorki - najdawniej zalegle najpierw."""
        query = (
            select(Card)
            .where(Card.deck_id == deck_id, Card.due_at.is_not(None), Card.due_at <= now)
            .order_by(Card.due_at.asc(), Card.id.asc())
            .limit(limit)
        )
        return (await self.session.execute(query)).scalars().all()

    async def list_new(self, deck_id: int, limit: int) -> Sequence[Card]:
        """Nowe karty - w kolejnosci listy (od gory), ulozonej przez uzytkownika."""
        query = (
            select(Card)
            .where(Card.deck_id == deck_id, Card.due_at.is_(None))
            .order_by(Card.position.desc(), Card.id.desc())
            .limit(limit)
        )
        return (await self.session.execute(query)).scalars().all()
