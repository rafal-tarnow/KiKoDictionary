import httpx
import secrets
import uuid
from jose import JWTError, jwt
from datetime import datetime, timedelta, timezone
from fastapi import APIRouter, Depends, HTTPException, status, Response, BackgroundTasks
from fastapi.security import OAuth2PasswordRequestForm
from sqlalchemy.ext.asyncio import AsyncSession

from src.core.config import settings
from src.core.security import get_password_hash

from src.db.session import get_db
from src.db.repository.user_repository import UserRepository
from src.db.repository.refresh_token_repository import RefreshTokenRepository
from src.db.repository.password_reset_repository import PasswordResetRepository
from src.db.models.refresh_token import RefreshToken

from src.core.security import verify_password, create_access_token, create_refresh_token, token_fingerprint

from src.api.v1.schemas import user as user_schema
from src.api.v1.schemas.user import UserRegister, UserCreate 
from src.api.v1.schemas import token as token_schema
from src.api.v1.schemas.auth import ForgotPasswordRequest, ResetPasswordRequest

from src.services.email.service import email_service




router = APIRouter(prefix="/api/v1/auth", tags=["Authentication"])

# Jak długo po odświeżeniu serwer przyjmuje jeszcze poprzedni token. Klient może go wysłać
# uczciwie: dwie karty przeglądarki naraz albo odpowiedź z nowym tokenem zgubiona przez sieć.
REFRESH_REUSE_GRACE_SECONDS = 60


async def _find_session(repo: RefreshTokenRepository, token: str, payload: dict) -> RefreshToken | None:
    """Sesja, do której należy token - także wtedy, gdy token został już wymieniony na nowszy."""
    if session_id := payload.get("sid"):
        return await repo.get_by_id(session_id)
    # Token wydany, zanim tokeny dostały pole sid
    return await repo.get_by_token(token)


def _is_just_replaced(old_token: str, current_token: str) -> bool:
    """Czy current_token zastąpił bezpośrednio old_token, i to przed chwilą."""
    # Token z naszej bazy, więc jego podpis jest już sprawdzony
    current = jwt.get_unverified_claims(current_token)
    age = datetime.now(timezone.utc).timestamp() - current.get("iat", 0)
    return current.get("prev") == token_fingerprint(old_token) and age <= REFRESH_REUSE_GRACE_SECONDS


@router.post("/register", response_model=user_schema.UserPublic, status_code=status.HTTP_201_CREATED)
async def register_user(
    user_in: UserRegister, 
    db: AsyncSession = Depends(get_db)
):
    # --- 1. WERYFIKACJA CAPTCHA Z TIMEOUTEM (BEZ ZMIAN) ---
    captcha_url = f"{settings.CAPTCHA_SERVICE_URL}/captcha/verify"
    captcha_payload = {"id": str(user_in.captcha_id), "answer": user_in.captcha_answer}

    async with httpx.AsyncClient(timeout=5.0) as client:
        try:
            response = await client.post(captcha_url, json=captcha_payload)
            response.raise_for_status() 
            verify_data = response.json()
            if not verify_data.get("is_valid"):
                raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Invalid CAPTCHA answer")
        except httpx.TimeoutException as exc:
            raise HTTPException(status_code=status.HTTP_504_GATEWAY_TIMEOUT, detail="Captcha verification timed out. Please try again later.") from exc
        except httpx.RequestError as exc:
            raise HTTPException(status_code=status.HTTP_503_SERVICE_UNAVAILABLE, detail="Captcha service unavailable. Please try again later.") from exc
        except httpx.HTTPStatusError as exc:
            raise HTTPException(status_code=status.HTTP_503_SERVICE_UNAVAILABLE, detail="Error communicating with captcha service.") from exc

    # --- 2. LOGIKA BIZNESOWA REJESTRACJI ---
    user_create_data = UserCreate(
        **user_in.model_dump(exclude={"captcha_id", "captcha_answer"})
    )

    repo = UserRepository(db)
    
    # ================= [ZMIANA 1]: Sprawdzamy TYLKO email =================
    db_user = await repo.get_by_email(email=user_create_data.email)
    if db_user:
        raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail="Email already registered")
    
    # USUNIĘTO sprawdzanie get_by_username - to zadanie spadło na generator w Repozytorium!
    # ======================================================================
    
    user = await repo.create(user_data=user_create_data)
    return user


@router.post("/login", response_model=token_schema.Token)
async def login_for_access_token(
    db: AsyncSession = Depends(get_db), 
    form_data: OAuth2PasswordRequestForm = Depends()):

    repo = UserRepository(db)
    user = await repo.get_by_email(email=form_data.username)
    if not user or not verify_password(form_data.password, user.hashed_password):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Incorrect email or password",
            headers={"WWW-Authenticate": "Bearer"},
        )
    
    access_token = create_access_token(
        data={
            "sub": str(user.id),
            "tier": user.account_subscription.value.lower() 
        }
    )
    # Jedno logowanie = jedna sesja. Każde urządzenie ma własną, niezależną od pozostałych.
    session_id = str(uuid.uuid4())
    refresh_token = create_refresh_token(data={"sub": str(user.id), "sid": session_id})

    # save RefreshToken
    refresh_token_repo = RefreshTokenRepository(db)
    expires_at = datetime.now(timezone.utc) + timedelta(days=settings.REFRESH_TOKEN_EXPIRE_DAYS)
    await refresh_token_repo.create(
        session_id=session_id,
        user_id=user.id,
        token=refresh_token,
        expires_at=expires_at
    )
    
    return {"access_token": access_token, "refresh_token": refresh_token, "token_type": "bearer"}


@router.post("/logout", status_code=status.HTTP_204_NO_CONTENT)
async def logout(
    token_request: token_schema.RefreshTokenRequest,
    db: AsyncSession = Depends(get_db)):

    refresh_token_repo = RefreshTokenRepository(db)

    # Podpis sprawdzamy, ale wygasły token też może zakończyć swoją sesję
    try:
        payload = jwt.decode(
            token_request.refresh_token,
            settings.SECRET_KEY,
            algorithms=[settings.ALGORITHM],
            options={"verify_exp": False},
        )
    except JWTError:
        payload = {}

    # find token in database
    db_token = await _find_session(refresh_token_repo, token_request.refresh_token, payload)

    # if token exist, delete it
    if db_token:
        await refresh_token_repo.delete(token_id=db_token.id)

    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.post("/refresh", response_model=token_schema.Token)
async def refresh_access_token(
    token_request: token_schema.RefreshTokenRequest,
    db: AsyncSession = Depends(get_db)
):
    refresh_token_repo = RefreshTokenRepository(db)
    user_repo = UserRepository(db)
    
    # 1. Weryfikacja sygnatury i poprawności struktury JWT
    try:
        payload = jwt.decode(
            token_request.refresh_token, settings.SECRET_KEY, algorithms=[settings.ALGORITHM]
        )
        if payload.get("type") != "refresh":
             raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid token type")
    except JWTError as exc:
        # Jeśli token jest całkowicie fałszywy lub sfałszowano sygnaturę, odrzucamy go natychmiast
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Could not validate token") from exc

    # 2. Szukamy sesji w bazie (White-listing)
    db_refresh_token = await _find_session(refresh_token_repo, token_request.refresh_token, payload)

    # Sesji nie ma: wylogowanie, zmiana hasła albo sesja zamknięta w punkcie 6.
    # Odrzucamy TYLKO to żądanie. Kasowanie w tym miejscu wszystkich sesji użytkownika powodowało,
    # że jedno urządzenie ze starym tokenem wylogowywało pozostałe, a one później kolejne.
    if not db_refresh_token:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Token has been compromised or revoked. Please log in again.",
            headers={"WWW-Authenticate": "Bearer"},
        )

    # 3. Sprawdź, czy token po prostu nie wygasł z powodu czasu (7 dni)
    # Usunięto tu kasowanie tokena. Niech kasuje go cykliczny skrypt na serwerze 
    # (albo zostawiamy go jako martwy dowód w bazie).
    expires_at = db_refresh_token.expires_at
    
    # [ZMIANA]: Fallback dla baz typu SQLite, które mogą gubić info o strefie
    if expires_at.tzinfo is None:
        expires_at = expires_at.replace(tzinfo=timezone.utc)

    if expires_at < datetime.now(timezone.utc):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Refresh token expired. Please log in again.",
            headers={"WWW-Authenticate": "Bearer"},
        )
    
    # 4. BEZPIECZEŃSTWO KRYTYCZNE: Sprawdzamy czy użytkownik wciąż jest aktywny!
    user = await user_repo.get_by_id(db_refresh_token.user_id)
    if not user or not user.is_active:
        # Użytkownik został usunięty lub zablokowany, kasujemy jego token.
        await refresh_token_repo.delete_all_for_user(user_id=db_refresh_token.user_id)
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="User account is deactivated or deleted"
        )

    # 5. Stwórz nowy token dostępowy
    new_access_token = create_access_token(
        data={
            "sub": str(user.id),
            "tier": user.account_subscription.value.lower()
        }
    )
    
    # 6. (Token Rotation): podmień token sesji na NOWY
    session_id = db_refresh_token.id
    new_refresh_token = create_refresh_token(
        data={
            "sub": str(user.id),
            "sid": session_id,
            "prev": token_fingerprint(token_request.refresh_token),
        }
    )
    rotated = await refresh_token_repo.rotate(
        session_id=session_id,
        old_token=token_request.refresh_token,
        new_token=new_refresh_token,
        expires_at=datetime.now(timezone.utc) + timedelta(days=settings.REFRESH_TOKEN_EXPIRE_DAYS)
    )

    # --- MECHANIZM "TOKEN REUSE DETECTION" ---
    # Sesja istnieje, ale ma już nowszy token, czyli ktoś użył starego drugi raz.
    if not rotated:
        current = await refresh_token_repo.get_by_id(session_id)
        if current and _is_just_replaced(token_request.refresh_token, current.refresh_token):
            # Uczciwy przypadek: oddajemy ten sam nowy token, żeby wszyscy klienci sesji mieli jeden
            new_refresh_token = current.refresh_token
        else:
            # Możliwa kradzież tokena: zamykamy tę sesję (także dla posiadacza nowszego tokena),
            # ale nie ruszamy innych urządzeń użytkownika.
            await refresh_token_repo.delete(token_id=session_id)
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Token has been compromised or revoked. Please log in again.",
                headers={"WWW-Authenticate": "Bearer"},
            )
    # ----------------------------------------

    return {
        "access_token": new_access_token,
        "refresh_token": new_refresh_token,
        "token_type": "bearer"
    }

@router.post("/forgot-password", status_code=status.HTTP_202_ACCEPTED)
async def forgot_password(
    request: ForgotPasswordRequest,
    background_tasks: BackgroundTasks, # <--- Wstrzykiwanie zadań w tle
    db: AsyncSession = Depends(get_db)
):
    """
    Inicjuje proces resetowania hasła.
    Zwraca 202 Accepted niezależnie od tego, czy email istnieje (Security).
    """
    user_repo = UserRepository(db)
    user = await user_repo.get_by_email(request.email)

    if user:
        # 1. Generujemy bezpieczny token (URL-safe string)
        token = secrets.token_urlsafe(32)
        
        # 2. Zapisujemy token w bazie
        reset_repo = PasswordResetRepository(db)
        expires_at = datetime.now(timezone.utc) + timedelta(minutes=settings.RESET_TOKEN_EXPIRE_MINUTES)
        
        await reset_repo.create(
            user_id=user.id,
            token=token,
            expires_at=expires_at
        )

        # 3. Wysyłamy email w tle (nie blokujemy odpowiedzi API)
        background_tasks.add_task(
            email_service.send_reset_password_email,
            email_to=user.email,
            token=token
        )

    # ZAWSZE zwracamy ten sam komunikat dla bezpieczeństwa
    return {"message": "If the email exists, a reset link has been sent."}


@router.post("/reset-password", status_code=status.HTTP_200_OK)
async def reset_password(
    request: ResetPasswordRequest,
    db: AsyncSession = Depends(get_db)
):
    """
    Ustawia nowe hasło na podstawie ważnego tokena.
    """
    reset_repo = PasswordResetRepository(db)
    user_repo = UserRepository(db)

    # 1. Sprawdź czy token jest poprawny i ważny
    db_token = await reset_repo.get_valid_token(request.token)
    if not db_token:
        # Tutaj możemy rzucić 400, bo user już wszedł w link i oczekuje efektu
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Invalid or expired reset token"
        )

    # 2. Znajdź użytkownika
    user = await user_repo.get_by_id(db_token.user_id)
    if not user:
         raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="User not found"
        )

    # 3. Zhashuj nowe hasło i zaktualizuj usera
    new_hashed_password = get_password_hash(request.new_password)
    
    # Robimy to elegancko:
    user.hashed_password = new_hashed_password # Zmieniamy pole na obiekcie
    # Zlecamy zapis repozytorium
    await user_repo.update(user)

    # 4. Oznacz token jako zużyty
    await reset_repo.mark_as_used(db_token.id)
    
    # 5. WYLOGUJ ZE WSZYSTKICH URZĄDZEŃ (Bezpieczeństwo)
    refresh_token_repo = RefreshTokenRepository(db)
    await refresh_token_repo.delete_all_for_user(user.id) 

    # await db.commit() <--- TO MOŻESZ USUNĄĆ, bo metody repozytoriów (mark_as_used, delete_all...) 
    # robią commit wewnątrz siebie. Nadmiarowy commit nie szkodzi, ale nie jest potrzebny.

    return {"message": "Password has been reset successfully"}