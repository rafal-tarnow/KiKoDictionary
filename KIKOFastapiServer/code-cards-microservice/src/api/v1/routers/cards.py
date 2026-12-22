from typing import Annotated

from fastapi import APIRouter, Query, status

from src.api.deps import CardServiceDep, CurrentUserDep
from src.schemas import CardCreate, CardPage, CardRead, CardUpdate, ErrorResponse, ReorderRequest

# Karty zawsze w kontekscie talii: /decks/{deck_id}/cards/...
router = APIRouter(
    prefix="/decks/{deck_id}/cards",
    tags=["Deck cards"],
    responses={
        status.HTTP_401_UNAUTHORIZED: {"model": ErrorResponse},
        status.HTTP_404_NOT_FOUND: {"model": ErrorResponse},
    },
)


@router.get("", response_model=CardPage, summary="List deck cards, page by page (newest on top)")
async def list_cards(
    deck_id: int,
    user: CurrentUserDep,
    service: CardServiceDep,
    page: Annotated[int, Query(ge=1)] = 1,
    per_page: Annotated[int, Query(ge=1, le=100)] = 10,
) -> CardPage:
    return await service.list_cards(user.id, deck_id, page, per_page)


@router.post(
    "",
    response_model=CardRead,
    status_code=status.HTTP_201_CREATED,
    summary="Create a card (top of the deck, or the end with at_top=false)",
    responses={status.HTTP_409_CONFLICT: {"model": ErrorResponse}},
)
async def create_card(deck_id: int, data: CardCreate, user: CurrentUserDep, service: CardServiceDep) -> CardRead:
    return await service.create_card(user.id, deck_id, data)


@router.get("/{card_id}", response_model=CardRead, summary="Get a card")
async def get_card(deck_id: int, card_id: int, user: CurrentUserDep, service: CardServiceDep) -> CardRead:
    return await service.get_card(user.id, deck_id, card_id)


@router.patch("/{card_id}", response_model=CardRead, summary="Partially update a card (question / answer)")
async def update_card(
    deck_id: int, card_id: int, data: CardUpdate, user: CurrentUserDep, service: CardServiceDep
) -> CardRead:
    return await service.update_card(user.id, deck_id, card_id, data)


@router.delete("/{card_id}", status_code=status.HTTP_204_NO_CONTENT, summary="Delete a card")
async def delete_card(deck_id: int, card_id: int, user: CurrentUserDep, service: CardServiceDep) -> None:
    await service.delete_card(user.id, deck_id, card_id)


@router.post(
    "/{card_id}/reorder",
    response_model=CardRead,
    summary="Move a card between two neighbours (drag & drop)",
    responses={status.HTTP_400_BAD_REQUEST: {"model": ErrorResponse}},
)
async def reorder_card(
    deck_id: int, card_id: int, data: ReorderRequest, user: CurrentUserDep, service: CardServiceDep
) -> CardRead:
    return await service.reorder_card(user.id, deck_id, card_id, data)


@router.post("/{card_id}/move-to-top", response_model=CardRead, summary="Move a card to the top of the deck")
async def move_card_to_top(deck_id: int, card_id: int, user: CurrentUserDep, service: CardServiceDep) -> CardRead:
    return await service.move_to_top(user.id, deck_id, card_id)


@router.post("/{card_id}/move-to-bottom", response_model=CardRead, summary="Move a card to the end of the deck")
async def move_card_to_bottom(
    deck_id: int, card_id: int, user: CurrentUserDep, service: CardServiceDep
) -> CardRead:
    return await service.move_to_bottom(user.id, deck_id, card_id)


@router.post(
    "/{card_id}/reset-progress",
    response_model=CardRead,
    summary="Forget the review history - the card becomes new again",
)
async def reset_card_progress(
    deck_id: int, card_id: int, user: CurrentUserDep, service: CardServiceDep
) -> CardRead:
    return await service.reset_progress(user.id, deck_id, card_id)
