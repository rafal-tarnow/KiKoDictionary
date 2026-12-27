from fastapi import APIRouter, Depends, Query, status
from sqlalchemy.orm import Session
from typing import Optional
from schemas.sentence import MySentence, SentenceCreate, SentenceUpdate, SentenceReorder, PaginatedMySentences, PaginatedSentences

# ================= ZMIANA: Importujemy wszystkie funkcje CRUD, w tym nowe =================
from crud.sentence import (
    create_sentence, 
    get_my_sentences, 
    get_community_sentences, 
    get_sentence, 
    update_sentence, 
    delete_sentence,
    clone_sentence,
    reorder_sentence,
    move_sentence_to_top,
    move_sentence_to_bottom,
)
from database import get_db

# ================= ZMIANA: Importujemy naszą zależność =================
from dependencies import get_current_user, get_optional_user_id, CurrentUser
import math

router = APIRouter(prefix="/api/sentences", tags=["sentences"])

# ================= 1. PRZESTRZEŃ PUBLICZNA =================

# ================= [NOWE - PRODUKCJA 8]: Mądry endpoint Community =================
@router.get("/community", response_model=PaginatedSentences) # <--- ZMIANA
def read_community_sentences_endpoint(
    page: int = Query(1, ge=1),
    per_page: int = Query(10, ge=1, le=100),
    source_lang: Optional[str] = Query(None, description="Filtruj po języku źródłowym, np. 'en'"),
    target_lang: Optional[str] = Query(None, description="Filtruj po języku docelowym, np. 'pl'"),
    db: Session = Depends(get_db),
    user_id: Optional[str] = Depends(get_optional_user_id) 
):
    sentences, total = get_community_sentences(
        db=db, 
        page=page, 
        per_page=per_page, 
        source_language=source_lang,
        target_language=target_lang
    )
    total_pages = math.ceil(total / per_page) if total > 0 else 1
    
    # [ZMIANA]: FastAPI samo zamieni to na JSON i zwaliduje!
    return {
        "data": sentences,
        "page": page,
        "per_page": per_page,
        "total": total,
        "total_pages": total_pages,
        "is_authenticated": user_id is not None 
    }
    


# ================= [NOWE - PRODUKCJA 9]: Akcja kopiowania =================
# Używamy POST, a status odpowiedzi to 201 Created (standard REST API)
@router.post("/{sentence_id}/clone", response_model=MySentence, status_code=status.HTTP_201_CREATED)
def clone_sentence_endpoint(
    sentence_id: int,
    db: Session = Depends(get_db),
    current_user: CurrentUser = Depends(get_current_user) # UWAGA: Tutaj autoryzacja jest WYMAGANA
):
    """Kopiuje zdanie ze społeczności i dodaje do prywatnej listy użytkownika."""
    return clone_sentence(db, sentence_id, current_user)
# ==============================================================================


# ================= 2. PRZESTRZEŃ PRYWATNA =================

@router.get("/me", response_model=PaginatedMySentences) # <--- ZMIANA
def read_my_sentences_endpoint(
    page: int = Query(1, ge=1),
    per_page: int = Query(10, ge=1, le=100),
    db: Session = Depends(get_db),
    current_user: CurrentUser = Depends(get_current_user)
):
    sentences, total = get_my_sentences(db, page, per_page, current_user)
    total_pages = math.ceil(total / per_page) if total > 0 else 1
    
    # [ZMIANA]: Czysty słownik, FastAPI ogarnie resztę
    return {
        "data": sentences,
        "page": page,
        "per_page": per_page,
        "total": total,
        "total_pages": total_pages
    }

# CZYSTA KOLEKCJA (DODAWANIE)
@router.post("/", response_model=MySentence)
def create_sentence_endpoint(
    sentence: SentenceCreate, 
    db: Session = Depends(get_db),
    current_user: CurrentUser = Depends(get_current_user) # [ZMIANA]: Wymagamy zalogowania
):
    return create_sentence(db, sentence, current_user) # [ZMIANA]: Przekazujemy user_id

# ZABEZPIECZONY KONKRETNY ZASÓB (CZYTANIE/EDYCJA/USUWANIE)
@router.get("/{sentence_id}", response_model=MySentence)
def read_sentence_endpoint(
    sentence_id: int, 
    db: Session = Depends(get_db),
    current_user: CurrentUser = Depends(get_current_user) # [ZMIANA]
):
    return get_sentence(db, sentence_id, current_user) # [ZMIANA]

@router.put("/{sentence_id}", response_model=MySentence)
def update_sentence_endpoint(
    sentence_id: int, 
    sentence_update: SentenceUpdate, 
    db: Session = Depends(get_db),
    current_user: CurrentUser = Depends(get_current_user) # [ZMIANA]
):
    return update_sentence(db, sentence_id, sentence_update, current_user) # [ZMIANA]

@router.delete("/{sentence_id}")
def delete_sentence_endpoint(
    sentence_id: int, 
    db: Session = Depends(get_db),
    current_user: CurrentUser = Depends(get_current_user) # [ZMIANA]
):
    return delete_sentence(db, sentence_id, current_user) # [ZMIANA]


# ================= Kolejnosc na liscie "My Sentences" =================
@router.post("/{sentence_id}/reorder", response_model=MySentence)
def reorder_sentence_endpoint(
    sentence_id: int,
    reorder: SentenceReorder,
    db: Session = Depends(get_db),
    current_user: CurrentUser = Depends(get_current_user)
):
    """Drag & drop: przenosi zdanie miedzy prev_id (nad) a next_id (pod)."""
    return reorder_sentence(db, sentence_id, reorder, current_user)


@router.post("/{sentence_id}/move-to-top", response_model=MySentence)
def move_sentence_to_top_endpoint(
    sentence_id: int,
    db: Session = Depends(get_db),
    current_user: CurrentUser = Depends(get_current_user)
):
    """Przenosi zdanie na sam poczatek listy (gora pierwszej strony)."""
    return move_sentence_to_top(db, sentence_id, current_user)


@router.post("/{sentence_id}/move-to-bottom", response_model=MySentence)
def move_sentence_to_bottom_endpoint(
    sentence_id: int,
    db: Session = Depends(get_db),
    current_user: CurrentUser = Depends(get_current_user)
):
    """Przenosi zdanie na sam koniec listy (dol ostatniej strony)."""
    return move_sentence_to_bottom(db, sentence_id, current_user)
