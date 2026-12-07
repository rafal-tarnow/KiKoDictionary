# Import wszystkich modeli w jednym miejscu - Alembic (migrations/env.py)
# i testy importuja ten pakiet, zeby Base.metadata znal wszystkie tabele.
from src.db.models.card import Card
from src.db.models.deck import DEFAULT_DECK_COLOR, Deck

__all__ = ["DEFAULT_DECK_COLOR", "Card", "Deck"]
