from sqlalchemy import Boolean, Column, Integer, String, false

from database import Base


class PlayerSettings(Base):
    """Ustawienia Playera, jeden wiersz na użytkownika. Brak wiersza = wartości domyślne ze schematu."""

    __tablename__ = "player_settings"

    user_id = Column(String, primary_key=True)
    speed_percent = Column(Integer, nullable=False)
    pause_seconds = Column(Integer, nullable=False)
    pause_auto = Column(Boolean, nullable=False, server_default=false())
    repeat = Column(String(3), nullable=False)
