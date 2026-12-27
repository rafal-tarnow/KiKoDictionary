from fastapi import APIRouter, Depends, Query
from sqlalchemy.orm import Session

from crud.sentence_review import get_review_session, get_review_stats, reset_sentence_progress, review_sentence
from database import get_db
from dependencies import CurrentUser, get_current_user
from schemas.review import ReviewRequest, ReviewSentence, ReviewSession, ReviewStats
from schemas.sentence import MySentence

# Rejestrowany PRZED routers/sentence.py - inaczej "/review" trafiłoby do "/{sentence_id}"
router = APIRouter(prefix="/api/sentences", tags=["review (spaced repetition)"])


@router.get("/review", response_model=ReviewSession)
def read_review_session_endpoint(
    limit: int = Query(20, ge=1, le=100),
    db: Session = Depends(get_db),
    current_user: CurrentUser = Depends(get_current_user),
):
    """Zdania do nauki teraz: najpierw zaległe powtórki, potem nowe."""
    return get_review_session(db, limit, current_user)


@router.get("/review/stats", response_model=ReviewStats)
def read_review_stats_endpoint(
    db: Session = Depends(get_db),
    current_user: CurrentUser = Depends(get_current_user),
):
    """Ile zdań czeka na naukę i kiedy najbliższa powtórka."""
    return get_review_stats(db, current_user)


@router.post("/{sentence_id}/review", response_model=ReviewSentence)
def review_sentence_endpoint(
    sentence_id: int,
    review: ReviewRequest,
    db: Session = Depends(get_db),
    current_user: CurrentUser = Depends(get_current_user),
):
    """Ocena po odsłonięciu odpowiedzi: again / hard / good / easy."""
    return review_sentence(db, sentence_id, review.rating, current_user)


@router.post("/{sentence_id}/reset-progress", response_model=MySentence)
def reset_progress_endpoint(
    sentence_id: int,
    db: Session = Depends(get_db),
    current_user: CurrentUser = Depends(get_current_user),
):
    """Zdanie znowu jest "nowe" - algorytm zaczyna od zera."""
    return reset_sentence_progress(db, sentence_id, current_user)
