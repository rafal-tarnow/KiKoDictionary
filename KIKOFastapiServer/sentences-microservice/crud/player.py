"""
Lista Playera: zdania użytkownika odtwarzane po kolei.

Lista jest krótka i klient zawsze ma ją w całości, więc pozycje to po prostu 1, 2, 3...
nadawane od nowa przy każdym przestawieniu (inaczej niż w sentence_ordering.py).
"""

from fastapi import HTTPException, status
from sqlalchemy import func
from sqlalchemy.dialects.sqlite import insert
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session, contains_eager

from crud.sentence import get_sentence
from dependencies import CurrentUser
from models.player_item import PlayerItem
from models.player_settings import PlayerSettings
from models.sentence import Sentence
from schemas.player import PlayerSettingsPublic, PlayerSettingsUpdate
from schemas.sentence import SentenceReorder


def _items(db: Session, user_id: str) -> list[PlayerItem]:
    return (
        db.query(PlayerItem)
        .join(PlayerItem.sentence)
        .options(contains_eager(PlayerItem.sentence))
        .filter(PlayerItem.user_id == user_id)
        .order_by(PlayerItem.position.asc(), PlayerItem.id.asc())
        .all()
    )


def get_player_sentences(db: Session, current_user: CurrentUser) -> list[Sentence]:
    return [item.sentence for item in _items(db, current_user.id)]


def add_to_player(db: Session, sentence_id: int, current_user: CurrentUser) -> bool:
    """Na koniec listy. `False`, gdy zdanie już na niej jest (ponowne dodanie to nie błąd)."""
    sentence = get_sentence(db, sentence_id, current_user)
    if sentence.player_item is not None:
        return False

    last = db.query(func.max(PlayerItem.position)).filter(PlayerItem.user_id == current_user.id).scalar()
    db.add(PlayerItem(user_id=current_user.id, sentence_id=sentence.id, position=(last or 0) + 1))
    try:
        db.commit()
    except IntegrityError:  # dwa kliknięcia naraz: drugie przegrywa na ograniczeniu "unique"
        db.rollback()
        return False
    return True


def remove_from_player(db: Session, sentence_id: int, current_user: CurrentUser) -> None:
    """Samo zdanie zostaje w "My Sentences"."""
    db.query(PlayerItem).filter(
        PlayerItem.user_id == current_user.id, PlayerItem.sentence_id == sentence_id
    ).delete()
    db.commit()


def reorder_player(db: Session, sentence_id: int, reorder: SentenceReorder, current_user: CurrentUser) -> list[Sentence]:
    """Ustawia zdanie tuż za prev_id, a gdy go brak - tuż przed next_id."""
    items = _items(db, current_user.id)
    by_sentence = {item.sentence_id: item for item in items}

    moved = by_sentence.get(sentence_id)
    if moved is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Sentence is not in the player")

    anchor_id = reorder.prev_id if reorder.prev_id is not None else reorder.next_id
    if anchor_id is not None:
        if anchor_id == sentence_id or anchor_id not in by_sentence:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=f"Neighbour sentence {anchor_id} not found")
        items.remove(moved)
        anchor = items.index(by_sentence[anchor_id])
        items.insert(anchor + 1 if reorder.prev_id is not None else anchor, moved)
        for position, item in enumerate(items, start=1):
            item.position = position
        db.commit()
    return get_player_sentences(db, current_user)


def get_player_settings(db: Session, current_user: CurrentUser) -> PlayerSettingsPublic:
    saved = db.get(PlayerSettings, current_user.id)
    return PlayerSettingsPublic() if saved is None else PlayerSettingsPublic.model_validate(saved)


def update_player_settings(db: Session, update: PlayerSettingsUpdate, current_user: CurrentUser) -> PlayerSettingsPublic:
    changes = update.model_dump(exclude_none=True)
    if changes:
        # Jedno zapytanie: dwie pierwsze zmiany naraz nie zderzą się przy tworzeniu wiersza
        row = PlayerSettingsPublic(**changes).model_dump()
        db.execute(
            insert(PlayerSettings)
            .values(user_id=current_user.id, **row)
            .on_conflict_do_update(index_elements=["user_id"], set_=changes)
        )
        db.commit()
    return get_player_settings(db, current_user)
