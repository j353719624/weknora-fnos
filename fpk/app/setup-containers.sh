#!/bin/bash
# WeKnora standard-edition container bootstrap (ParadeDB + Redis + DocReader).
# Run AFTER the app is installed and started once (a lite-mode weknora.env exists).
# Creates three docker containers on the NAS host, then rewrites the app config
# to standard edition (postgres) and restarts the app.
#
# Usage (SSH to NAS):
#   sudo bash /vol2/@appcenter/weknora/setup-containers.sh
set -euo pipefail

APPC="${TRIM_APPDEST:-/vol2/@appcenter/weknora}"
APPCONF="${TRIM_PKGETC:-/vol2/@appconf/weknora}"
ENV_FILE="$APPCONF/weknora.env"
PGDATA="/vol1/1000/weknora/pgdata"
REDISDATA="/vol1/1000/weknora/redis-data"

[ -f "$ENV_FILE" ] || { echo "ERROR: $ENV_FILE not found — install/start the app first"; exit 1; }
command -v docker >/dev/null || { echo "ERROR: docker not available"; exit 1; }

# Pull images (daocloud mirror fallback if docker hub unreachable)
pull() {
  docker image inspect "$1" >/dev/null 2>&1 && return 0
  docker pull "$1" >/dev/null 2>&1 || docker pull "docker.m.daocloud.io/${1#docker.io/}" || { echo "ERROR: cannot pull $1"; exit 1; }
  docker tag "docker.m.daocloud.io/${1#docker.io/}" "$1" 2>/dev/null || true
}

gen_secret() { head -c 16 /dev/urandom | od -An -tx1 | tr -d ' \n'; }

PGPASS="$(gen_secret)"
RDISPASS="$(gen_secret)"

echo "== 1/3 ParadeDB (postgres 17 + BM25 + pgvector) =="
pull paradedb/paradedb:v0.25.11-pg17
docker rm -f weknora-pg >/dev/null 2>&1 || true
mkdir -p "$PGDATA"
docker run -d --name weknora-pg --restart unless-stopped \
  -p 127.0.0.1:15432:5432 \
  -e POSTGRES_USER=weknora -e POSTGRES_PASSWORD="$PGPASS" -e POSTGRES_DB=weknora \
  -v "$PGDATA":/var/lib/postgresql/data \
  paradedb/paradedb:v0.25.11-pg17 >/dev/null

echo "== 2/3 Redis =="
pull redis:7.0-alpine
docker rm -f weknora-redis >/dev/null 2>&1 || true
mkdir -p "$REDISDATA"
docker run -d --name weknora-redis --restart unless-stopped \
  -p 127.0.0.1:16379:6379 \
  -v "$REDISDATA":/data \
  redis:7.0-alpine redis-server --requirepass "$RDISPASS" --appendonly yes >/dev/null

echo "== 3/3 DocReader (scanned-PDF OCR) =="
pull ghcr.io/tencent/weknora/docreader:v0.9.1 2>/dev/null || \
  pull docker.m.daocloud.io/ghcr.io/tencent/weknora/docreader:v0.9.1 || \
  echo "WARN: docreader image unavailable — scanned-PDF OCR disabled, other formats unaffected"
if docker image inspect ghcr.io/tencent/weknora/docreader:v0.9.1 >/dev/null 2>&1; then
  docker rm -f weknora-docreader >/dev/null 2>&1 || true
  docker run -d --name weknora-docreader --restart unless-stopped \
    -p 127.0.0.1:50051:50051 \
    ghcr.io/tencent/weknora/docreader:v0.9.1 >/dev/null || true
fi

echo "== waiting for postgres =="
for i in $(seq 1 30); do
  docker exec weknora-pg pg_isready -U weknora >/dev/null 2>&1 && break
  sleep 2
done

echo "== rewriting app config to standard =="
KEEP_AES="$(grep '^SYSTEM_AES_KEY=' "$ENV_FILE" | cut -d= -f2-)"
KEEP_JWT="$(grep '^JWT_SECRET=' "$ENV_FILE" | cut -d= -f2-)"
KEEP_AES="${KEEP_AES:-$(gen_secret)}"; KEEP_JWT="${KEEP_JWT:-$(gen_secret)}"

cat > "$ENV_FILE" <<EOF
EDITION=standard
GIN_MODE=release
LOG_LEVEL=info
TZ=\${TRIM_SYS_TIMEZONE:-Asia/Shanghai}
DB_DRIVER=postgres
DB_HOST=127.0.0.1
DB_PORT=15432
DB_USER=weknora
DB_PASSWORD=$PGPASS
DB_NAME=weknora
RETRIEVE_DRIVER=postgres
REDIS_ADDR=127.0.0.1:16379
REDIS_PASSWORD=$RDISPASS
STORAGE_TYPE=local
LOCAL_STORAGE_BASE_DIR=\${FILES_DIR}
DOCREADER_ADDR=127.0.0.1:50051
DOCREADER_TRANSPORT=grpc
SYSTEM_AES_KEY=$KEEP_AES
JWT_SECRET=$KEEP_JWT
NEO4J_ENABLE=false
WEKNORA_SANDBOX_MODE=disabled
DISABLE_REGISTRATION=false
OLLAMA_BASE_URL=http://127.0.0.1:11434
OLLAMA_OPTIONAL=true
CONCURRENCY_POOL_SIZE=5
EOF
chmod 600 "$ENV_FILE"

echo "== restarting app =="
/usr/trim/bin/appcenter-cli restart weknora || true
echo "Done. Wait ~30s for migration, then open the app and register the first account."
