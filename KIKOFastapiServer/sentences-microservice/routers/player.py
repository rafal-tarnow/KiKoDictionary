from fastapi import APIRouter, Depends, status
from sqlalchemy.orm import Session

from crud import player
from database import get_db
from dependencies import CurrentUser, get_current_user
from schemas.player import PlayerAddResult, PlayerList, PlayerPublic, PlayerSettingsPublic, PlayerSettingsUpdate
from schemas.sentence import SentenceReorder

router = APIRouter(prefix="/api/sentences/player", tags=["player"])


@router.get("", response_model=PlayerPublic)
def read_player_endpoint(db: Session = Depends(get_db), current_user: CurrentUser = Depends(get_current_user)):
    return {
        "sentences": player.get_player_sentences(db, current_user),
        "settings": player.get_player_settings(db, current_user),
    }


@router.patch("/settings", response_model=PlayerSettingsPublic)
def update_player_settings_endpoint(
    update: PlayerSettingsUpdate,
    db: Session = Depends(get_db),
    current_user: CurrentUser = Depends(get_current_user),
):
    return player.update_player_settings(db, update, current_user)


@router.put("/{sentence_id}", response_model=PlayerAddResult)
def add_to_player_endpoint(
    sentence_id: int,
    db: Session = Depends(get_db),
    current_user: CurrentUser = Depends(get_current_user),
):
    """Dodaje na koniec listy. PUT, bo powtórzenie niczego nie zmienia."""
    return {"added": player.add_to_player(db, sentence_id, current_user)}


@router.delete("/{sentence_id}", status_code=status.HTTP_204_NO_CONTENT)
def remove_from_player_endpoint(
    sentence_id: int,
    db: Session = Depends(get_db),
    current_user: CurrentUser = Depends(get_current_user),
):
    player.remove_from_player(db, sentence_id, current_user)


@router.post("/{sentence_id}/reorder", response_model=PlayerList)
def reorder_player_endpoint(
    sentence_id: int,
    reorder: SentenceReorder,
    db: Session = Depends(get_db),
    current_user: CurrentUser = Depends(get_current_user),
):
    return {"sentences": player.reorder_player(db, sentence_id, reorder, current_user)}
