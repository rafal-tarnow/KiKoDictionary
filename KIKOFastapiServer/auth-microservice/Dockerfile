FROM python:3.12-slim

# pip jako root w kontenerze jest zamierzony (kontener = izolacja) - bez ostrzezenia przy budowaniu
ENV PIP_ROOT_USER_ACTION=ignore

WORKDIR /app

# Instalacja poetry
RUN pip install --no-cache-dir poetry

# Nie chcemy wirtualnych środowisk wewnątrz dockera, bo sam kontener to izolacja
RUN poetry config virtualenvs.create false

COPY pyproject.toml poetry.lock* ./

# Instalujemy zależności bez głównego pakietu (szybciej buduje cache)
RUN poetry install --only main --no-root

COPY . .

# Przy starcie kontenera schemat bazy jest dociągany do najnowszej migracji, potem startuje API (jak w sentences)
CMD ["sh", "-c", "alembic upgrade head && exec uvicorn src.main:app --host 0.0.0.0 --port 8002"]
