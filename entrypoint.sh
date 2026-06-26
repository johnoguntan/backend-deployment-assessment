#!/bin/sh
# =============================================================================
# entrypoint.sh
# -----------------------------------------------------------------------------
# The MuchToDo app loads configuration from a .env file (via viper). viper's
# AutomaticEnv + Unmarshal does not reliably populate the config struct from
# raw environment variables alone, so we write a .env file from the container
# environment at startup. This mirrors how the app is run locally and removes
# all ambiguity. Then we exec the binary passed as CMD.
# =============================================================================
set -e

cat > /app/.env <<EOF
PORT=${PORT:-8080}
MONGO_URI=${MONGO_URI}
DB_NAME=${DB_NAME:-much_todo_db}
JWT_SECRET_KEY=${JWT_SECRET_KEY:-change-me-please-use-a-long-random-secret}
JWT_EXPIRATION_HOURS=${JWT_EXPIRATION_HOURS:-72}
ENABLE_CACHE=${ENABLE_CACHE:-false}
REDIS_ADDR=${REDIS_ADDR:-}
REDIS_PASSWORD=${REDIS_PASSWORD:-}
LOG_LEVEL=${LOG_LEVEL:-INFO}
LOG_FORMAT=${LOG_FORMAT:-json}
EOF

exec "$@"
