# CLAUDE.md

## Start Emulators

```bash
docker compose up -d --wait

# if develop with parallel
./scripts/gen-env-test.sh
docker compose up --env-file=.env.test -d --wait
```

## Run Tests

```bash
export $(cat .env.test | xargs)
uv run pytest packages/core/        # Core tests (no emulator needed)
uv run pytest packages/firestore/   # Firestore tests (emulator required)
uv run pytest packages/rtdb/        # RTDB tests (emulator required)
uv run pytest packages/postgres/    # PostgreSQL tests (Docker required)
uv run pytest packages/mysql/       # MySQL tests (MySQL required)
uv run pytest packages/mongo/       # MongoDB tests (Docker required)
uv run pytest packages/dynamodb/    # DynamoDB tests (Docker required)
uv run pytest packages/tavern/src/  # Tavern unit tests (no emulator needed)
uv run pytest packages/tavern/examples/sqlite/  # Tavern E2E tests (no emulator needed)
uv run pytest packages/             # All tests
```

## Lint

```bash
uv run ruff check packages/
```
