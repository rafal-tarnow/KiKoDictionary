from fastapi import APIRouter

from src.api.v1.routers import cards, decks, review

api_router = APIRouter()
api_router.include_router(decks.router)
api_router.include_router(cards.router)
api_router.include_router(review.router)
