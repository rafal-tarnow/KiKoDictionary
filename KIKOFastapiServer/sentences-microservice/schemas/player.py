from typing import Literal

from pydantic import BaseModel, ConfigDict, Field

from schemas.sentence import MySentence


class PlayerList(BaseModel):
    """Cała lista Playera w kolejności odtwarzania (bez stron - odtwarzacz potrzebuje jej w całości)."""

    sentences: list[MySentence]


Repeat = Literal["all", "one", "off"]  # cała lista w kółko, jedno zdanie w kółko, lista raz


class PlayerSettingsPublic(BaseModel):
    """Wartości domyślne obowiązują, dopóki użytkownik niczego nie zmieni."""

    model_config = ConfigDict(from_attributes=True)

    speed_percent: int = 100  # 100 = zwykłe tempo czytania
    pause_seconds: int = 2  # cisza między zdaniami
    pause_auto: bool = False  # True = ciszę dobiera aplikacja do długości zdania (zamiast pause_seconds)
    repeat: Repeat = "all"


class PlayerSettingsUpdate(BaseModel):
    """Pominięte pola zostają bez zmian."""

    speed_percent: int | None = Field(None, ge=50, le=200)
    pause_seconds: int | None = Field(None, ge=0, le=60)
    pause_auto: bool | None = None
    repeat: Repeat | None = None


class PlayerPublic(PlayerList):
    settings: PlayerSettingsPublic


class PlayerAddResult(BaseModel):
    added: bool  # False = zdanie już było na liście
