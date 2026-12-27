from typing import Optional
from datetime import datetime
from sqlalchemy import delete, update
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.future import select
from sqlalchemy.orm import selectinload

from src.db.models.refresh_token import RefreshToken

class RefreshTokenRepository:
    def __init__(self, db_session: AsyncSession):
        self.db = db_session

    async def create(self, session_id: str, user_id: str, token: str, expires_at: datetime) -> RefreshToken:
        db_token = RefreshToken(
            id=session_id,
            user_id=user_id,
            refresh_token=token,
            expires_at=expires_at
        )
        self.db.add(db_token)
        await self.db.commit()
        await self.db.refresh(db_token)
        return db_token

    async def get_by_token(self, token: str) -> Optional[RefreshToken]:
        result = await self.db.execute(
            select(RefreshToken)
            .options(selectinload(RefreshToken.user)) # Opcjonalnie, aby załadować od razu dane usera
            .filter(RefreshToken.refresh_token == token)
        )
        return result.scalars().first()
    
    async def get_by_id(self, session_id: str) -> Optional[RefreshToken]:
        """Aktualny stan sesji - zawsze prosto z bazy, z pominięciem obiektu wczytanego wcześniej."""
        result = await self.db.execute(
            select(RefreshToken)
            .filter(RefreshToken.id == session_id)
            .execution_options(populate_existing=True)
        )
        return result.scalars().first()

    async def rotate(self, session_id: str, old_token: str, new_token: str, expires_at: datetime) -> bool:
        """
        Podmienia token sesji, ale tylko jeśli nikt nie zrobił tego wcześniej.
        Jeden warunkowy UPDATE: z kilku równoległych żądań wygrywa dokładnie jedno (True).
        """
        result = await self.db.execute(
            update(RefreshToken)
            .where(RefreshToken.id == session_id, RefreshToken.refresh_token == old_token)
            .values(refresh_token=new_token, expires_at=expires_at)
            .execution_options(synchronize_session=False)
        )
        await self.db.commit()
        return result.rowcount == 1

    async def delete(self, token_id: str) -> None:
        # Pojedynczy DELETE ... WHERE zamiast pobrania + usunięcia obiektu.
        # Jest idempotentny: gdy dwa równoległe żądania (np. podwójne wylogowanie)
        # usuwają ten sam token, nie ma ostrzeżenia SAWarning "expected to delete 1 row(s); 0 were matched".
        await self.db.execute(delete(RefreshToken).where(RefreshToken.id == token_id))
        await self.db.commit()

    # Dodaj to na końcu klasy RefreshTokenRepository
    async def delete_all_for_user(self, user_id: str) -> None:
        """
        Usuwa wszystkie tokeny odświeżające danego użytkownika.
        Używane przy zmianie hasła, aby wylogować użytkownika ze wszystkich urządzeń.
        """
        stmt = delete(RefreshToken).where(RefreshToken.user_id == user_id)
        await self.db.execute(stmt)
        await self.db.commit()