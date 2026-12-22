from sqlalchemy.ext.asyncio import AsyncSession

from src.core.config import Settings
from src.core.exceptions import DeckNotFoundError, InvalidReorderError, LimitExceededError
from src.db.models import Deck
from src.db.types import utc_now
from src.repositories import DeckRepository, DeckStats
from src.schemas import DeckCreate, DeckRead, DeckUpdate, ReorderRequest
from src.services.ordering import PositionManager


def to_deck_read(deck: Deck, stats: DeckStats) -> DeckRead:
    return DeckRead.model_validate(deck).model_copy(
        update={
            "card_count": stats.total,
            "due_count": stats.due,
            "new_count": stats.new,
            "next_due_at": stats.next_due_at,
        }
    )


class DeckService:
    """Logika biznesowa talii. Kazda operacja jest ograniczona do talii danego usera."""

    def __init__(self, session: AsyncSession, settings: Settings) -> None:
        self._session = session
        self._settings = settings
        self._decks = DeckRepository(session)
        self._positions = PositionManager(self._decks, settings.POSITION_STEP, settings.POSITION_MIN_GAP)

    async def list_decks(self, user_id: str) -> list[DeckRead]:
        rows = await self._decks.list_with_stats(user_id, utc_now())
        return [to_deck_read(deck, stats) for deck, stats in rows]

    async def get_deck(self, user_id: str, deck_id: int) -> DeckRead:
        deck = await self.get_owned_deck(user_id, deck_id)
        return await self._read(deck)

    async def create_deck(self, user_id: str, data: DeckCreate) -> DeckRead:
        if await self._decks.count(user_id) >= self._settings.MAX_DECKS_PER_USER:
            raise LimitExceededError(f"You can have at most {self._settings.MAX_DECKS_PER_USER} decks")

        deck = Deck(
            user_id=user_id,
            **data.model_dump(),
            position=await self._positions.position_for_new_item(user_id),
        )
        self._decks.add(deck)
        await self._session.commit()
        return to_deck_read(deck, DeckStats())

    async def update_deck(self, user_id: str, deck_id: int, data: DeckUpdate) -> DeckRead:
        deck = await self.get_owned_deck(user_id, deck_id)
        for field, value in data.changes().items():
            setattr(deck, field, value)
        await self._session.commit()
        return await self._read(deck)

    async def delete_deck(self, user_id: str, deck_id: int) -> None:
        deck = await self.get_owned_deck(user_id, deck_id)
        # Karty usuwa baza (ON DELETE CASCADE)
        await self._decks.delete(deck)
        await self._session.commit()

    async def reorder_deck(self, user_id: str, deck_id: int, data: ReorderRequest) -> DeckRead:
        deck = await self.get_owned_deck(user_id, deck_id)
        if deck_id in (data.prev_id, data.next_id):
            raise InvalidReorderError("Deck cannot be its own neighbour")

        prev_deck = await self._get_neighbour(user_id, data.prev_id)
        next_deck = await self._get_neighbour(user_id, data.next_id)

        await self._positions.move(deck, user_id, prev_deck, next_deck)
        await self._session.commit()
        return await self._read(deck)

    async def get_owned_deck(self, user_id: str, deck_id: int) -> Deck:
        deck = await self._decks.get_for_user(user_id, deck_id)
        if deck is None:
            # 404 (a nie 403) - nie zdradzamy, ze talia o takim ID istnieje u kogos innego
            raise DeckNotFoundError()
        return deck

    async def get_stats(self, deck_id: int) -> DeckStats:
        return await self._decks.get_stats(deck_id, utc_now())

    async def _read(self, deck: Deck) -> DeckRead:
        return to_deck_read(deck, await self.get_stats(deck.id))

    async def _get_neighbour(self, user_id: str, deck_id: int | None) -> Deck | None:
        if deck_id is None:
            return None
        neighbour = await self._decks.get_for_user(user_id, deck_id)
        if neighbour is None:
            raise InvalidReorderError(f"Neighbour deck {deck_id} not found")
        return neighbour
