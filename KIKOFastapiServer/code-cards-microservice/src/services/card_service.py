from sqlalchemy.ext.asyncio import AsyncSession

from src.core.config import Settings
from src.core.exceptions import CardNotFoundError, InvalidReorderError, LimitExceededError
from src.db.models import Card
from src.db.models.card import DEFAULT_EASE_FACTOR
from src.repositories import CardRepository
from src.schemas import CardCreate, CardRead, CardUpdate, ReorderRequest
from src.services.deck_service import DeckService
from src.services.ordering import PositionManager, position_between


class CardService:
    """
    Logika biznesowa kart. Kazda operacja najpierw sprawdza, czy talia nalezy
    do usera - karta "dziedziczy" wlasciciela po talii.
    """

    def __init__(self, session: AsyncSession, settings: Settings) -> None:
        self._session = session
        self._settings = settings
        self._decks = DeckService(session, settings)
        self._cards = CardRepository(session)
        self._positions = PositionManager(self._cards, settings.POSITION_STEP, settings.POSITION_MIN_GAP)

    async def list_cards(self, user_id: str, deck_id: int) -> list[CardRead]:
        deck = await self._decks.get_owned_deck(user_id, deck_id)
        cards = await self._cards.list_ordered(deck.id)
        return [CardRead.model_validate(card) for card in cards]

    async def get_card(self, user_id: str, deck_id: int, card_id: int) -> CardRead:
        return CardRead.model_validate(await self.get_owned_card(user_id, deck_id, card_id))

    async def create_card(self, user_id: str, deck_id: int, data: CardCreate) -> CardRead:
        deck = await self._decks.get_owned_deck(user_id, deck_id)
        if await self._cards.count(deck.id) >= self._settings.MAX_CARDS_PER_DECK:
            raise LimitExceededError(f"A deck can have at most {self._settings.MAX_CARDS_PER_DECK} cards")

        if data.at_top:
            first = await self._cards.first(deck.id, exclude_id=-1)
            position = position_between(None, first.position if first else None, self._settings.POSITION_STEP)
        else:
            position = await self._positions.position_for_new_item(deck.id)

        card = Card(
            deck_id=deck.id,
            question=data.question,
            answer=data.answer,
            position=position,
        )
        self._cards.add(card)
        await self._session.commit()
        return CardRead.model_validate(card)

    async def update_card(self, user_id: str, deck_id: int, card_id: int, data: CardUpdate) -> CardRead:
        card = await self.get_owned_card(user_id, deck_id, card_id)
        for field, value in data.changes().items():
            setattr(card, field, value)
        await self._session.commit()
        return CardRead.model_validate(card)

    async def delete_card(self, user_id: str, deck_id: int, card_id: int) -> None:
        card = await self.get_owned_card(user_id, deck_id, card_id)
        await self._cards.delete(card)
        await self._session.commit()

    async def reorder_card(self, user_id: str, deck_id: int, card_id: int, data: ReorderRequest) -> CardRead:
        card = await self.get_owned_card(user_id, deck_id, card_id)
        if card_id in (data.prev_id, data.next_id):
            raise InvalidReorderError("Card cannot be its own neighbour")

        prev_card = await self._get_neighbour(deck_id, data.prev_id)
        next_card = await self._get_neighbour(deck_id, data.next_id)

        await self._positions.move(card, deck_id, prev_card, next_card)
        await self._session.commit()
        return CardRead.model_validate(card)

    async def move_to_top(self, user_id: str, deck_id: int, card_id: int) -> CardRead:
        card = await self.get_owned_card(user_id, deck_id, card_id)
        first = await self._cards.first(deck_id, exclude_id=card.id)
        if first is not None and first.position <= card.position:
            await self._positions.move(card, deck_id, None, first)
            await self._session.commit()
        return CardRead.model_validate(card)

    async def move_to_bottom(self, user_id: str, deck_id: int, card_id: int) -> CardRead:
        card = await self.get_owned_card(user_id, deck_id, card_id)
        last = await self._cards.last(deck_id, exclude_id=card.id)
        if last is not None and last.position >= card.position:
            await self._positions.move(card, deck_id, last, None)
            await self._session.commit()
        return CardRead.model_validate(card)

    async def reset_progress(self, user_id: str, deck_id: int, card_id: int) -> CardRead:
        """Karta znow jest "nowa" - algorytm powtorek zaczyna od zera."""
        card = await self.get_owned_card(user_id, deck_id, card_id)
        card.due_at = None
        card.interval_days = 0.0
        card.ease_factor = DEFAULT_EASE_FACTOR
        card.repetitions = 0
        card.lapses = 0
        card.last_reviewed_at = None
        await self._session.commit()
        return CardRead.model_validate(card)

    async def get_owned_card(self, user_id: str, deck_id: int, card_id: int) -> Card:
        deck = await self._decks.get_owned_deck(user_id, deck_id)
        card = await self._cards.get_in_deck(deck.id, card_id)
        if card is None:
            raise CardNotFoundError()
        return card

    async def _get_neighbour(self, deck_id: int, card_id: int | None) -> Card | None:
        if card_id is None:
            return None
        neighbour = await self._cards.get_in_deck(deck_id, card_id)
        if neighbour is None:
            raise InvalidReorderError(f"Neighbour card {card_id} not found in this deck")
        return neighbour
