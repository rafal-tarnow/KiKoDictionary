from datetime import datetime
from typing import Annotated, ClassVar

from pydantic import AfterValidator, StringConstraints

from src.db.models import DEFAULT_DECK_COLOR
from src.schemas.common import ApiModel, PartialUpdateModel, optional_text, required_text

DeckName = required_text(max_length=100)
DeckDescription = optional_text(max_length=1000)
HexColor = Annotated[str, StringConstraints(pattern=r"^#[0-9A-Fa-f]{6}$", to_upper=True)]


def _blank_to_none(value: str | None) -> str | None:
    return value or None


# Identyfikator jezyka jak w blokach Markdown: python, dart, c++, c#, objective-c, ...
CodeLanguage = Annotated[
    Annotated[
        str,
        StringConstraints(strip_whitespace=True, to_lower=True, max_length=30, pattern=r"^[A-Za-z0-9+#._-]*$"),
    ]
    | None,
    AfterValidator(_blank_to_none),
]


class DeckCreate(ApiModel):
    name: DeckName
    description: DeckDescription = None
    color: HexColor = DEFAULT_DECK_COLOR
    code_language: CodeLanguage = None


class DeckUpdate(PartialUpdateModel):
    NULLABLE_FIELDS: ClassVar[frozenset[str]] = frozenset({"description", "code_language"})

    name: DeckName | None = None
    description: DeckDescription = None
    color: HexColor | None = None
    code_language: CodeLanguage = None


class DeckRead(ApiModel):
    id: int
    name: str
    description: str | None
    color: str
    code_language: str | None
    position: float
    card_count: int = 0
    due_count: int = 0
    new_count: int = 0
    # Najblizszy przyszly termin powtorki (None = nic nie czeka)
    next_due_at: datetime | None = None
    created_at: datetime
    updated_at: datetime
