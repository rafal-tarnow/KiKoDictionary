from fastapi import APIRouter, status

from src.api.deps import CurrentUserDep, DeckServiceDep
from src.schemas import DeckCreate, DeckRead, DeckUpdate, ErrorResponse, ReorderRequest

router = APIRouter(
    prefix="/decks",
    tags=["Decks"],
    responses={
        status.HTTP_401_UNAUTHORIZED: {"model": ErrorResponse},
        status.HTTP_404_NOT_FOUND: {"model": ErrorResponse},
    },
)


@router.get("", response_model=list[DeckRead], summary="List my decks (in display order, with card stats)")
async def list_decks(user: CurrentUserDep, service: DeckServiceDep) -> list[DeckRead]:
    return await service.list_decks(user.id)


@router.post(
    "",
    response_model=DeckRead,
    status_code=status.HTTP_201_CREATED,
    summary="Create a deck (appended to the end of the list)",
    responses={status.HTTP_409_CONFLICT: {"model": ErrorResponse}},
)
async def create_deck(data: DeckCreate, user: CurrentUserDep, service: DeckServiceDep) -> DeckRead:
    return await service.create_deck(user.id, data)


@router.get("/{deck_id}", response_model=DeckRead, summary="Get a deck")
async def get_deck(deck_id: int, user: CurrentUserDep, service: DeckServiceDep) -> DeckRead:
    return await service.get_deck(user.id, deck_id)


@router.patch("/{deck_id}", response_model=DeckRead, summary="Partially update a deck")
async def update_deck(deck_id: int, data: DeckUpdate, user: CurrentUserDep, service: DeckServiceDep) -> DeckRead:
    return await service.update_deck(user.id, deck_id, data)


@router.delete(
    "/{deck_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="Delete a deck together with all its cards",
)
async def delete_deck(deck_id: int, user: CurrentUserDep, service: DeckServiceDep) -> None:
    await service.delete_deck(user.id, deck_id)


@router.post(
    "/{deck_id}/reorder",
    response_model=DeckRead,
    summary="Move a deck between two neighbours (drag & drop)",
    responses={status.HTTP_400_BAD_REQUEST: {"model": ErrorResponse}},
)
async def reorder_deck(
    deck_id: int, data: ReorderRequest, user: CurrentUserDep, service: DeckServiceDep
) -> DeckRead:
    return await service.reorder_deck(user.id, deck_id, data)
