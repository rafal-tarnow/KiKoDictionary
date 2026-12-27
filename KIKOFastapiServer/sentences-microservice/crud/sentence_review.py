"""
Powtórki zdań z "My Sentences" (spaced repetition).

Sam algorytm (SM-2) jest wspólny z fiszkami Code Cards: ../shared/maia_srs.
Tutaj jest tylko wybór zdań do sesji i zapis postępu.
"""

from datetime import datetime

from maia_srs import Rating, apply_review, next_intervals, reset_progress
from sqlalchemy import case, func
from sqlalchemy.orm import Query, Session

from crud.sentence import get_sentence
from db_types import utc_now
from dependencies import CurrentUser
from models.sentence import Sentence


def _studiable(db: Session, user_id: str) -> Query:
    """Zdania usera, które mają i pytanie, i odpowiedź (formularz pozwala zapisać tylko jedno z nich)."""
    return db.query(Sentence).filter(
        Sentence.user_id == user_id,
        func.trim(Sentence.original_text) != "",
        func.trim(Sentence.translated_text) != "",
    )


def _with_intervals(sentence: Sentence) -> dict:
    return {"sentence": sentence, "next_intervals": next_intervals(sentence)}


def _stats(db: Session, user_id: str, now: datetime) -> dict:
    total, due, new, next_due_at = (
        _studiable(db, user_id)
        .with_entities(
            func.count(Sentence.id),
            func.count(case((Sentence.due_at <= now, 1))),
            func.count(case((Sentence.due_at.is_(None), 1))),
            func.min(case((Sentence.due_at > now, Sentence.due_at))),
        )
        .one()
    )
    return {"total": total, "due_count": due, "new_count": new, "next_due_at": next_due_at}


def get_review_stats(db: Session, current_user: CurrentUser) -> dict:
    return _stats(db, current_user.id, utc_now())


def get_review_session(db: Session, limit: int, current_user: CurrentUser) -> dict:
    """Najpierw zaległe (najdawniej zaległe pierwsze), potem nowe w kolejności listy (od góry)."""
    now = utc_now()
    query = _studiable(db, current_user.id)

    sentences = query.filter(Sentence.due_at <= now).order_by(Sentence.due_at.asc(), Sentence.id.asc()).limit(limit).all()
    if len(sentences) < limit:
        sentences += (
            query.filter(Sentence.due_at.is_(None))
            .order_by(Sentence.position.asc(), Sentence.id.asc())
            .limit(limit - len(sentences))
            .all()
        )

    stats = _stats(db, current_user.id, now)
    return {
        "due_count": stats["due_count"],
        "new_count": stats["new_count"],
        "sentences": [_with_intervals(sentence) for sentence in sentences],
    }


def review_sentence(db: Session, sentence_id: int, rating: Rating, current_user: CurrentUser) -> dict:
    db_sentence = get_sentence(db, sentence_id, current_user)
    apply_review(db_sentence, rating, utc_now())
    db.commit()
    db.refresh(db_sentence)
    return _with_intervals(db_sentence)


def reset_sentence_progress(db: Session, sentence_id: int, current_user: CurrentUser) -> Sentence:
    db_sentence = get_sentence(db, sentence_id, current_user)
    reset_progress(db_sentence)
    db.commit()
    db.refresh(db_sentence)
    return db_sentence
