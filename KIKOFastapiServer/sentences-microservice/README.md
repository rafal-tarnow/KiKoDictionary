## Run


Development enviroment run:
source .venv/bin/activate

uvicorn main:app --host 0.0.0.0 --port 8003 \
  --ssl-keyfile /home/rafal/fastapi_ssl/server.key \
  --ssl-certfile /home/rafal/fastapi_ssl/server.crt
  
## Deploy server

## Add new package
source .venv/bin/activate



## How to install app on new server
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
cd systemd_files
chmod +x install_systemd_service.sh
./install_systemd_service.sh
sudo systemctl enable --now maia-sentences.service

sudo systemctl start maia-sentences.service
sudo systemctl stop maia-sentences.service
sudo systemctl status maia-sentences.service
sudo systemctl restart maia-sentences.service

## Install and Configure migrations
1. source .venv/bin/activate
2. pip install alembic
3. alembic init migrations
4. edit file alembic.init and change:
from:
#sqlalchemy.url = driver://user:pass@localhost/dbname
to:
sqlalchemy.url = sqlite:///./sentences.db
5. edit file: alembic/env.py
change line from:
target_metadata = None
to:
import os
import sys
sys.path.append(os.path.dirname(os.path.dirname(__file__)))
from database import Base
from models.sentence import Sentence
target_metadata = Base.metadata
6. alembic revision --autogenerate -m "Add user_id to sentences and migrate data"

### Wygenerowanie nowej migracji dla utworzenia tabeli  user_profiles
krok 1. source .venv/bin/activate
krok 2. jezeli utworzono nowa tabele w modelach to w pliku migrations/env.py dodać linie from src.db.models.user_profile import UserProfile
, w tym pliku dodajemy wszyskie importy z tabelami zeby alembic wiedzial jakie tabele sa potrzebne
krok 3. alembic revision --autogenerate -m "Add dual 
language support"
krok 4. przejrzec plik migracji czy wszystko dobrze cat ./migrations/versions/872780760451_add_user_profile_table_with_user_native_.py
krok 5. zastosowac migracje:  run alembic upgrade head

## Powtórki (spaced repetition)
Algorytm (SM-2) jest wspólny z Code Cards: `../shared/maia_srs` (opis: `../shared/README.md`).
Tutaj są tylko: wybór zdań do sesji i zapis postępu (`crud/sentence_review.py`, `routers/review.py`).

| Metoda | Ścieżka | Opis |
|---|---|---|
| GET | `/api/sentences/review?limit=20` | zdania do nauki: najpierw zaległe, potem nowe (od góry listy) |
| GET | `/api/sentences/review/stats` | `total`, `due_count`, `new_count`, `next_due_at` |
| POST | `/api/sentences/{id}/review` | `{"rating": "good"}` (again / hard / good / easy) |
| POST | `/api/sentences/{id}/reset-progress` | zdanie znowu „nowe” |

- Zdania bez oryginału albo bez tłumaczenia nie trafiają do nauki.
- Edycja treści nie zmienia postępu. `/community` nie pokazuje cudzego postępu, a sklonowane zdanie zaczyna jako nowe.
## Player
Lista zdań do odsłuchania (`crud/player.py`, `routers/player.py`), wspólna dla wszystkich urządzeń użytkownika.
Tabela `player_items` trzyma tylko odnośnik do zdania i kolejność; głos czyta aplikacja.
Ustawienia Playera są w `player_settings` (jeden wiersz na użytkownika, brak wiersza = domyślne).

| Metoda | Ścieżka | Opis |
|---|---|---|
| GET | `/api/sentences/player` | cała lista w kolejności odtwarzania i ustawienia |
| PATCH | `/api/sentences/player/settings` | `speed_percent`, `pause_seconds`, `pause_auto` (cisza dobierana do zdania przez aplikację), `repeat` (`all`/`one`/`off`); pominięte zostają |
| PUT | `/api/sentences/player/{id}` | dodaje na koniec; `added: false`, gdy zdanie już jest |
| DELETE | `/api/sentences/player/{id}` | zdejmuje z listy (zdanie zostaje) |
| POST | `/api/sentences/player/{id}/reorder` | `{"prev_id": .., "next_id": ..}` jak na liście zdań |

## Uruchomienie i testy
- Uruchomienie poza Dockerem wymaga `PYTHONPATH=../shared`.
- Testy: `pip install -r requirements.txt -r requirements-dev.txt`, potem `pytest`.
