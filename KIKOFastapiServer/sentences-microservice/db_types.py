from datetime import datetime, timezone

from sqlalchemy import DateTime
from sqlalchemy.types import TypeDecorator


class UTCDateTime(TypeDecorator):
    """
    SQLite nie zapisuje strefy czasowej, więc po odczycie datetime jest "naiwny".
    Ten typ zapisuje i zwraca zawsze UTC - API oddaje wtedy datę z "Z", a aplikacja
    poprawnie liczy, za ile zdanie wróci do powtórki.
    """

    impl = DateTime(timezone=True)
    cache_ok = True

    def process_bind_param(self, value, dialect):
        return None if value is None else _as_utc(value)

    def process_result_value(self, value, dialect):
        return None if value is None else _as_utc(value)


def _as_utc(value: datetime) -> datetime:
    if value.tzinfo is None:
        return value.replace(tzinfo=timezone.utc)
    return value.astimezone(timezone.utc)


def utc_now() -> datetime:
    return datetime.now(timezone.utc)
