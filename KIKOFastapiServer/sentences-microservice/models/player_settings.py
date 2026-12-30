from sqlalchemy import Column, Integer, String

from database import Base


class PlayerSettings(Base):
    """Ustawienia Playera, jeden wiersz na użytkownika. Brak wiersza = wartości domyślne ze schematu."""

    __tablename__ = "player_settings"

    user_id = Column(String, primary_key=True)
    speed_percent = Column(Integer, nullable=False)
    pause_seconds = Column(Integer, nullable=False)
    repeat = Column(String(3), nullable=False)
