#!/usr/bin/env bash
set -euo pipefail

# Generate .env.test with random ports to avoid conflicts across worktrees.
# Usage: ./scripts/gen-env-test.sh [output_path]

OUTPUT="${1:-.env.test}"

RAND=$((RANDOM % 10 + 1))
FIRESTORE_PORT=$((8080 + 50 * RAND))
FIREBASE_UI_PORT=$((4000 + 50 * RAND))
MONGO_PORT=$((27017 + 50 * RAND))
POSTGRES_PORT=$((5432 + 50 * RAND))
RTDB_PORT=$((9000 + 50 * RAND))
MYSQL_PORT=$((3306 + 50 * RAND))
DYNAMODB_PORT=$((8000 + 50 * RAND))

COMPOSE_PROJECT_NAME="db-test-helpers-${RAND}"

cat > "$OUTPUT" <<EOF
FIRESTORE_PORT=${FIRESTORE_PORT}
FIREBASE_UI_PORT=${FIREBASE_UI_PORT}
MONGO_PORT=${MONGO_PORT}
POSTGRES_PORT=${POSTGRES_PORT}
RTDB_PORT=${RTDB_PORT}
MYSQL_PORT=${MYSQL_PORT}
DYNAMODB_PORT=${DYNAMODB_PORT}
COMPOSE_PROJECT_NAME=${COMPOSE_PROJECT_NAME}
EOF

echo "Generated ${OUTPUT}:"
cat "$OUTPUT"
