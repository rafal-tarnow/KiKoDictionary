# Code Cards microservice (port 8006)

Fiszki do nauki programowania: **talie → karty**. Pytanie i odpowiedź to
**Markdown** (z blokami kodu ```` ```python ```` itd.). Backend przechowuje surowy tekst,
a renderuje go aplikacja Flutter (sekcja **PROGRAMMING → Code Cards** w drawerze,
`client/maia_flutter_client/lib/features/code_cards`).

Kolejność talii i kart ustawia się przeciąganiem (drag & drop) albo „na górę / na koniec”.
Tryb nauki to **spaced repetition** (wariant SM-2 z ocenami jak w Anki).

Serwis nie ma własnych użytkowników — weryfikuje tokeny JWT wystawione przez
`auth-microservice` (ten sam `SECRET_KEY` / `ALGORITHM`, claim `sub` = ID usera).

## Architektura

```
src/
├── main.py                 # create_app(): middleware, routery, handlery błędów
├── core/                   # konfiguracja, JWT, wyjątki domenowe -> HTTP
├── db/                     # Base, sesja (async), typy (UTC), modele ORM (Deck, Card)
├── repositories/           # dostęp do danych (SQL) – bez logiki biznesowej
├── services/               # logika biznesowa: talie, karty, sesja nauki, sortowanie
├── schemas/                # kontrakty API (Pydantic) – request / response
└── api/                    # routery FastAPI (cienkie), zależności (DI), health
migrations/                 # Alembic (schemat bazy)
../shared/maia_srs/         # algorytm powtórek, wspólny z sentences-microservice
tests/                      # pytest + httpx, baza SQLite w pamięci
```

Przepływ żądania: `router → service → repository → DB`. Serwisy rzucają wyjątki
domenowe (`src/core/exceptions.py`), a `exception_handlers.py` zamienia je na
odpowiedzi `{"detail": ..., "error_code": ...}`.

Sortowanie działa jak w `projects-microservice` (`position: float`, średnia sąsiadów,
przenumerowanie przy zbyt małej przerwie) — patrz `src/services/ordering.py`.
Karty są wyświetlane od największej pozycji, więc nowa karta trafia na górę listy.
W tej samej kolejności (od góry) sesja nauki podaje nowe karty.

### Powtórki (spaced repetition, `../shared/maia_srs`)

Po odsłonięciu odpowiedzi użytkownik ocenia kartę:

| Ocena | Znaczenie | Efekt |
|---|---|---|
| `again` | nie pamiętałem | karta wraca za 10 min, licznik od zera; nauczona karta: `lapses + 1`, `ease − 0.2` |
| `hard` | z trudem | krótszy odstęp, `ease − 0.15` |
| `good` | pamiętałem | odstęp × `ease` |
| `easy` | bez wysiłku | odstęp × `ease` × 1.3, `ease + 0.15` |

Odstępy dla `good`: 1 dzień → 6 dni → 15 → 38 → … (`ease` startuje od 2.5, minimum 1.3).
Nowa karta: hard 12 h, good 1 dzień, easy 4 dni. Druga powtórka: 3 / 6 / 8 dni.
Pola karty: `due_at` (`null` = nowa), `interval_days`, `ease_factor`, `repetitions`,
`lapses`, `last_reviewed_at`. Edycja treści nie zmienia postępu; `reset-progress` go zeruje.

## API (`/api/v1`, wymagany nagłówek `Authorization: Bearer <access_token>`)

| Metoda | Ścieżka | Opis |
|---|---|---|
| GET | `/decks` | lista talii (z `card_count`, `due_count`, `new_count`, `next_due_at`) |
| POST | `/decks` | nowa talia (`name`, `description?`, `color?` `#RRGGBB`, `code_language?` np. `python`) |
| GET / PATCH / DELETE | `/decks/{id}` | odczyt / częściowa edycja / usunięcie (razem z kartami) |
| POST | `/decks/{id}/reorder` | `{"prev_id": 1, "next_id": 2}` |
| GET | `/decks/{id}/cards?page=1&per_page=10` | jedna strona kart, najnowsze na górze: `{data, page, per_page, total, total_pages}` (`per_page` max 100) |
| POST | `/decks/{id}/cards` | nowa karta (`question`, `answer` – Markdown, `at_top?`); domyślnie na górze listy, `at_top: false` → na końcu |
| GET / PATCH / DELETE | `/decks/{id}/cards/{card_id}` | odczyt / edycja / usunięcie |
| POST | `/decks/{id}/cards/{card_id}/reorder` | `{"prev_id": 1, "next_id": 2}` (karta nad / pod nowym miejscem; na granicy strony wystarczy jedna) |
| POST | `/decks/{id}/cards/{card_id}/move-to-top` · `/move-to-bottom` | na początek / koniec talii |
| POST | `/decks/{id}/cards/{card_id}/reset-progress` | karta znowu „nowa” |
| GET | `/decks/{id}/review?limit=20` | karty do nauki: najpierw zaległe, potem nowe; każda z `next_intervals` (sekundy dla again/hard/good/easy) |
| POST | `/decks/{id}/cards/{card_id}/review` | `{"rating": "good"}` → nowy stan karty + podgląd kolejnych odstępów |
| GET | `/health/live`, `/health/ready` | liveness / readiness (sprawdza bazę) |

Swagger: http://127.0.0.1:8006/docs

Limity (`src/core/config.py`): pytanie 10 000 znaków, odpowiedź 50 000, 200 talii
na usera, 2000 kart w talii, sesja nauki max 100 kart.

## Pierwsze uruchomienie lokalnie (Windows)

```powershell
cd KIKOFastapiServer/code-cards-microservice
Copy-Item .env.example .env        # uzupełnij SECRET_KEY taki sam jak w auth
py -m venv .venv
poetry env use .\.venv\Scripts\python.exe   # WAŻNE: inaczej poetry może instalować do globalnego Pythona
poetry install
$env:PYTHONPATH = "../shared"     # wspólny algorytm powtórek (maia_srs)
poetry run alembic upgrade head
poetry run uvicorn src.main:app --host 127.0.0.1 --port 8006 --reload
```

## Testy

```powershell
poetry run pytest
```

## Docker

Serwis jest w `../docker-compose.yml` jako `code_cards` (kontener `maia-code-cards`).
Baza: `../databases/code_cards.db`. Przy starcie kontenera automatycznie wykonuje się
`alembic upgrade head` (pierwszy start tworzy bazę).

```bash
docker compose up -d --build code_cards
```

Dostęp z internetu: w panelu Cloudflare Zero Trust dodaj do tunelu
public hostname `dev-code.rafal-kruszyna.org` → `http://code_cards:8006`.

## Migracje bazy

1. Zmień / dodaj model w `src/db/models/` (nowy model zaimportuj w `src/db/models/__init__.py`).
2. `poetry run alembic revision --autogenerate -m "opis zmiany"`
3. Przejrzyj wygenerowany plik w `migrations/versions/` (typ `UTCDateTime` zamień na `sa.DateTime(timezone=True)`).
4. `poetry run alembic upgrade head`
