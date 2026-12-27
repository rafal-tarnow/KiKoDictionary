import hashlib
import uuid
from datetime import datetime, timedelta, timezone
from typing import Optional

import bcrypt
from jose import jwt

from .config import settings

# bcrypt uwzględnia tylko pierwsze 72 bajty hasła. Poprzednia implementacja (passlib + crypt)
# obcinała dłuższe hasła po cichu - robimy to jawnie, żeby istniejące hashe dalej pasowały,
# a bcrypt>=5 (który dla dłuższych haseł rzuca ValueError) nie powodował błędów 500.
_BCRYPT_MAX_PASSWORD_BYTES = 72


def _password_bytes(password: str) -> bytes:
    return password.encode("utf-8")[:_BCRYPT_MAX_PASSWORD_BYTES]


def verify_password(plain_password: str, hashed_password: str) -> bool:
    try:
        return bcrypt.checkpw(_password_bytes(plain_password), hashed_password.encode("utf-8"))
    except ValueError:
        # Niepoprawny / nie-bcryptowy hash (np. znacznik usuniętego konta) = złe hasło
        return False


def get_password_hash(password: str) -> str:
    return bcrypt.hashpw(_password_bytes(password), bcrypt.gensalt()).decode("utf-8")


def create_access_token(data: dict, expires_delta: Optional[timedelta] = None) -> str:
    to_encode = data.copy()
    if expires_delta:
        expire = datetime.now(timezone.utc) + expires_delta
    else:
        expire = datetime.now(timezone.utc) + timedelta(minutes=settings.ACCESS_TOKEN_EXPIRE_MINUTES)
    to_encode.update({"exp": expire, "type": "access"})
    encoded_jwt = jwt.encode(to_encode, settings.SECRET_KEY, algorithm=settings.ALGORITHM)
    return encoded_jwt


def token_fingerprint(token: str) -> str:
    """Skrót tokena - pozwala rozpoznać token bez zapisywania go w jawnej postaci."""
    return hashlib.sha256(token.encode("utf-8")).hexdigest()


def create_refresh_token(data: dict) -> str:
    """
    Oczekiwane pola w data: sub (użytkownik), sid (sesja = id wiersza w refresh_tokens),
    a przy odświeżaniu także prev (skrót tokena, który ten nowy zastępuje).
    """
    to_encode = data.copy()
    now = datetime.now(timezone.utc)
    expire = now + timedelta(days=settings.REFRESH_TOKEN_EXPIRE_DAYS)
    # jti: bez niego dwa tokeny wydane w tej samej sekundzie byłyby identyczne,
    # a kolumna refresh_token jest unikalna (logowanie kończyło się błędem 500).
    to_encode.update({"exp": expire, "iat": now, "jti": uuid.uuid4().hex, "type": "refresh"})
    encoded_jwt = jwt.encode(to_encode, settings.SECRET_KEY, algorithm=settings.ALGORITHM)
    return encoded_jwt
