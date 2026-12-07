from sqlalchemy.ext.asyncio import AsyncSession

from src.core.config import Settings
from src.db.models import Card
from src.db.types import utc_now
from src.domain.srs import Rating, SrsState, preview_intervals, schedule
from src.repositories import CardRepository
from src.schemas import CardRead, IntervalPreview, ReviewCard, ReviewSession
from src.services.card_service import CardService
from src.services.deck_service import DeckService


def _state_of(card: Card) -> SrsState:
    return SrsState(
        repetitions=card.repetitions,
        interval_days=card.interval_days,
        ease_factor=card.ease_factor,
        lapses=card.lapses,
    )


def to_review_card(card: Card) -> ReviewCard:
    preview = preview_intervals(_state_of(card))
    return ReviewCard(
        card=CardRead.model_validate(card),
        next_intervals=IntervalPreview(**{rating.value: seconds for rating, seconds in preview.items()}),
    )


class ReviewService:
    """Sesja nauki (spaced repetition): ktore karty pokazac i jak je zaplanowac po ocenie."""

    def __init__(self, session: AsyncSession, settings: Settings) -> None:
        self._session = session
        self._settings = settings
        self._decks = DeckService(session, settings)
        self._cards = CardService(session, settings)
        self._card_repo = CardRepository(session)

    async def get_session(self, user_id: str, deck_id: int, limit: int) -> ReviewSession:
        """
        Najpierw zalegle powtorki (najstarsze najpierw), potem nowe karty w kolejnosci talii.
        Klient pobiera kolejna paczke, gdy skonczy biezaca.
        """
        deck = await self._decks.get_owned_deck(user_id, deck_id)
        limit = min(limit, self._settings.MAX_REVIEW_BATCH)
        now = utc_now()

        cards = list(await self._card_repo.list_due(deck.id, now, limit))
        if len(cards) < limit:
            cards += await self._card_repo.list_new(deck.id, limit - len(cards))

        stats = await self._decks.get_stats(deck.id)
        return ReviewSession(
            deck_id=deck.id,
            due_count=stats.due,
            new_count=stats.new,
            cards=[to_review_card(card) for card in cards],
        )

    async def review_card(self, user_id: str, deck_id: int, card_id: int, rating: Rating) -> ReviewCard:
        card = await self._cards.get_owned_card(user_id, deck_id, card_id)
        now = utc_now()

        result = schedule(_state_of(card), rating, now)
        card.repetitions = result.state.repetitions
        card.interval_days = result.state.interval_days
        card.ease_factor = result.state.ease_factor
        card.lapses = result.state.lapses
        card.due_at = result.due_at
        card.last_reviewed_at = now

        await self._session.commit()
        return to_review_card(card)
