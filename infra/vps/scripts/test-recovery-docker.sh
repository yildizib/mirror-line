#!/usr/bin/env bash
# Synthetic integration drill. Never connects to an existing deployment.
set -euo pipefail
: "${RECOVERY_SERVER_IMAGE:?Set RECOVERY_SERVER_IMAGE to a prebuilt, verified MirrorLine server image}"
root=$(cd "$(dirname "$0")/../../.." && pwd)
suffix="$(date +%s)-$$-${RANDOM}${RANDOM}"
prefix="mirrorline-recovery-qa-$suffix"
network="$prefix-net"
source_db="$prefix-source"
target_db="$prefix-target"
server="$prefix-server"
client="$prefix-client"
client_image="$prefix-client:local"
network_created=0
source_created=0
target_created=0
server_created=0
client_created=0
image_created=0
cleanup() {
  set +e
  [[ $server_created == 0 ]] || docker rm -f -v "$server" >/dev/null
  [[ $client_created == 0 ]] || docker rm -f -v "$client" >/dev/null
  [[ $source_created == 0 ]] || docker rm -f -v "$source_db" >/dev/null
  [[ $target_created == 0 ]] || docker rm -f -v "$target_db" >/dev/null
  [[ $network_created == 0 ]] || docker network rm "$network" >/dev/null
  [[ $image_created == 0 ]] || docker image rm "$client_image" >/dev/null
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

docker image inspect "$RECOVERY_SERVER_IMAGE" >/dev/null
docker network create --internal "$network" >/dev/null
network_created=1
# The one-use client is built locally; it has PostgreSQL 18 tools, age and Bash.
docker build -t "$client_image" - <<'EOF'
FROM postgres:18-alpine
RUN apk add --no-cache age bash
EOF
image_created=1
docker create --name "$client" --network "$network" \
  --tmpfs /custody:rw,noexec,nosuid,size=4m \
  --tmpfs /offhost:rw,noexec,nosuid,size=64m \
  --tmpfs /source-backup:rw,noexec,nosuid,size=64m \
  --tmpfs /tmp:rw,nosuid,size=128m \
  --mount "type=bind,src=$root/infra/vps/scripts,dst=/scripts,readonly" \
  --entrypoint sh "$client_image" -c 'sleep infinity' >/dev/null
client_created=1
docker start "$client" >/dev/null

start_db() {
  local name=$1
  docker create --name "$name" --network "$network" \
    -e POSTGRES_USER=qa_user -e POSTGRES_PASSWORD=synthetic_qa_only \
    -e POSTGRES_DB=qa_source postgres:18-alpine >/dev/null
  if [[ $name == "$source_db" ]]; then source_created=1; else target_created=1; fi
  docker start "$name" >/dev/null
  for _ in $(seq 1 90); do
    if docker exec "$name" pg_isready -h 127.0.0.1 -U qa_user -d qa_source >/dev/null 2>&1; then return; fi
    sleep 1
  done
  echo "PostgreSQL did not become ready: $name" >&2
  return 1
}
sql() {
  docker exec -i "$1" psql -X -v ON_ERROR_STOP=1 -U qa_user -d "$2" -At
}
client_exec() {
  docker exec -e PGHOST="$1" -e PGUSER=qa_user -e PGPASSWORD=synthetic_qa_only \
    -e PGDATABASE=qa_source "$client" "${@:2}"
}
start_db "$source_db"
docker create --name "$server" --network "$network" \
  -e SPRING_DATASOURCE_URL="jdbc:postgresql://$source_db:5432/qa_source" \
  -e SPRING_DATASOURCE_USERNAME=qa_user \
  -e SPRING_DATASOURCE_PASSWORD=synthetic_qa_only \
  -e JAVA_TOOL_OPTIONS=-Xmx256m \
  "$RECOVERY_SERVER_IMAGE" >/dev/null
server_created=1
docker start "$server" >/dev/null
ready=0
for _ in $(seq 1 120); do
  count=$(sql "$source_db" qa_source 2>/dev/null <<'SQL' || true
SELECT count(*) FROM flyway_schema_history WHERE success AND version IN ('1','2','3','4','5','6','7','8','9');
SQL
)
  if [[ $count == 9 ]]; then ready=1; break; fi
  if [[ $(docker inspect -f '{{.State.Running}}' "$server") != true ]]; then break; fi
  sleep 1
done
[[ $ready == 1 ]] || { echo "Flyway V1–V9 did not complete; inspect QA server logs before cleanup" >&2; exit 1; }
docker rm -f -v "$server" >/dev/null
server_created=0
sql "$source_db" qa_source <<'SQL'
INSERT INTO users(user_id) VALUES ('00000000-0000-4000-8000-000000000001');
INSERT INTO devices(device_id,user_id,role,status,platform,app_version,display_name)
VALUES ('00000000-0000-4000-8000-000000000002',
        '00000000-0000-4000-8000-000000000001','MAIN','ACTIVE','android','qa','synthetic');
SQL
docker exec "$client" sh -c 'umask 077; age-keygen -o /custody/identity; age-keygen -y /custody/identity > /custody/recipients; age-keygen -o /custody/wrong'
client_exec "$source_db" bash /scripts/backup.sh /custody/recipients /source-backup/backup.age
docker exec "$client" sh -c 'cp /source-backup/backup.age /offhost/backup.age; cmp /source-backup/backup.age /offhost/backup.age'
# Simulate loss of the source, not merely disconnecting it.
docker rm -f -v "$source_db" >/dev/null
source_created=0
start_db "$target_db"
if client_exec "$target_db" bash /scripts/restore.sh /custody/wrong /offhost/backup.age wrong_key; then
  echo "Wrong identity unexpectedly succeeded" >&2; exit 1
fi
docker exec "$client" sh -c 'head -c 64 /offhost/backup.age > /offhost/truncated.age'
if client_exec "$target_db" bash /scripts/restore.sh /custody/identity /offhost/truncated.age truncated; then
  echo "Truncated archive unexpectedly succeeded" >&2; exit 1
fi
client_exec "$target_db" bash /scripts/restore.sh /custody/identity /offhost/backup.age recovered
if client_exec "$target_db" bash /scripts/restore.sh /custody/identity /offhost/backup.age recovered; then
  echo "Existing database unexpectedly overwritten" >&2; exit 1
fi
result=$(sql "$target_db" recovered <<'SQL'
SELECT count(*) FROM flyway_schema_history WHERE success AND version IN ('1','2','3','4','5','6','7','8','9');
SELECT count(*) FROM users u JOIN devices d ON d.user_id=u.user_id
 WHERE u.user_id='00000000-0000-4000-8000-000000000001'
 AND d.device_id='00000000-0000-4000-8000-000000000002'
 AND d.display_name='synthetic';
SELECT count(*) FROM pg_constraint
 WHERE conrelid='public.devices'::regclass AND contype='f';
SQL
)
[[ $result == $'9\n1\n'* && ${result##*$'\n'} -gt 0 ]] || {
  echo "Restored migration, fixture, or foreign-key verification failed: $result" >&2; exit 1;
}
absent=$(sql "$target_db" postgres <<'SQL'
SELECT count(*) FROM pg_database WHERE datname IN ('wrong_key','truncated');
SQL
)
[[ $absent == 0 ]] || { echo "Failed authentication created a database" >&2; exit 1; }
docker create --name "$server" --network "$network" \
  -e SPRING_DATASOURCE_URL="jdbc:postgresql://$target_db:5432/recovered" \
  -e SPRING_DATASOURCE_USERNAME=qa_user \
  -e SPRING_DATASOURCE_PASSWORD=synthetic_qa_only \
  -e JAVA_TOOL_OPTIONS=-Xmx256m \
  "$RECOVERY_SERVER_IMAGE" >/dev/null
server_created=1
docker start "$server" >/dev/null
ready=0
for _ in $(seq 1 120); do
  if docker exec "$server" wget -qO- http://127.0.0.1:8080/actuator/health/readiness 2>/dev/null | grep -q '"status":"UP"'; then
    ready=1
    break
  fi
  if [[ $(docker inspect -f '{{.State.Running}}' "$server") != true ]]; then break; fi
  sleep 1
done
[[ $ready == 1 ]] || { echo "Application did not become ready on the restored database" >&2; exit 1; }
echo "Synthetic Docker backup/restore drill passed"
