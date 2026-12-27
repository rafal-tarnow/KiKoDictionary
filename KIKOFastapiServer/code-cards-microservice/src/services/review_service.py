from maia_srs import Rating, apply_review, next_intervals
from sqlalchemy.ext.asyncio import AsyncSession

from src.core.config import Settings
from src.db.models import Card
from src.db.types import utc_now
from src.repositories import CardRepository
from src.schemas import CardRead, IntervalPreview, ReviewCard, ReviewSession
from src.services.card_service import CardService
from src.services.deck_service import DeckService


def to_review_card(card: Card) -> ReviewCard:
    return ReviewCard(
        card=CardRead.model_validate(card),
        next_intervals=IntervalPreview(**next_intervals(card)),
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
        apply_review(card, rating, utc_now())
        await self._session.commit()
        return to_review_card(card)
