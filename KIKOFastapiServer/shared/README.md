# Wspólny kod mikroserwisów

## `maia_srs` – spaced repetition (SM-2)

Jeden algorytm powtórek dla `code-cards-microservice` (fiszki) i `sentences-microservice` (zdania).

| Plik | Zawartość |
|---|---|
| `algorithm.py` | sam algorytm: oceny, odstępy, `ease` (czysty Python, bez bazy i HTTP) |
| `progress.py` | zapis postępu na obiekcie z bazy: `apply_review`, `reset_progress`, `next_intervals` |

Obiekt z bazy musi mieć pola: `due_at` (`null` = nowy), `interval_days`, `ease_factor`,
`repetitions`, `lapses`, `last_reviewed_at`.

Opis ocen i odstępów: `../code-cards-microservice/README.md`.

### Skąd serwisy biorą ten kod

- **Docker:** `Dockerfile` serwisu kopiuje `shared/maia_srs` do obrazu, dlatego w `docker-compose.yml`
  te dwa serwisy budują się z kontekstu całego katalogu `KIKOFastapiServer` (`context: .`).
  Co trafia do kontekstu, określa `../.dockerignore` (bez baz i plików `.env`).
- **Lokalnie:** ustaw `PYTHONPATH=../shared`. Testy mają to już w `pytest.ini`.

Po zmianie algorytmu przebuduj oba serwisy: `docker compose up -d --build code_cards sentences`.

### Testy

```powershell
cd KIKOFastapiServer/shared
..\code-cards-microservice\.venv\Scripts\python.exe -m pytest
```
