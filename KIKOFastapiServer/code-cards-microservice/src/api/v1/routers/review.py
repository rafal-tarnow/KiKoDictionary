from typing import Annotated

from fastapi import APIRouter, Query, status

from src.api.deps import CurrentUserDep, ReviewServiceDep
from src.schemas import ErrorResponse, ReviewCard, ReviewRequest, ReviewSession

router = APIRouter(
    prefix="/decks/{deck_id}",
    tags=["Review (spaced repetition)"],
    responses={
        status.HTTP_401_UNAUTHORIZED: {"model": ErrorResponse},
        status.HTTP_404_NOT_FOUND: {"model": ErrorResponse},
    },
)


@router.get(
    "/review",
    response_model=ReviewSession,
    summary="Cards to study now: overdue reviews first, then new cards",
)
async def get_review_session(
    deck_id: int,
    user: CurrentUserDep,
    service: ReviewServiceDep,
    limit: Annotated[int, Query(ge=1, le=100)] = 20,
) -> ReviewSession:
    return await service.get_session(user.id, deck_id, limit)


@router.post(
    "/cards/{card_id}/review",
    response_model=ReviewCard,
    summary="Rate a card after revealing the answer (again / hard / good / easy)",
)
async def review_card(
    deck_id: int, card_id: int, data: ReviewRequest, user: CurrentUserDep, service: ReviewServiceDep
) -> ReviewCard:
    return await service.review_card(user.id, deck_id, card_id, data.rating)
