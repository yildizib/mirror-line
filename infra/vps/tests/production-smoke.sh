#!/bin/sh
set -eu

if [ "$#" -ne 1 ] || [ -z "$1" ]; then
    echo "Usage: $0 VERIFIED_RUNTIME_IMAGE_TAG" >&2
    exit 2
fi
case "$1" in -*) echo "Invalid image tag" >&2; exit 2;; esac

tests_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
vps_dir=$(CDPATH= cd -- "$tests_dir/.." && pwd)
mkdir -p "$tests_dir/.scratch"
chmod 700 "$tests_dir/.scratch"
scratch=$(mktemp -d "$tests_dir/.scratch/run.XXXXXXXX")
project="mirrorlineqa$(openssl rand -hex 12)"
export QA_IMAGE="$1"
export MIRRORLINE_DOMAIN=localhost POSTGRES_DB=mirrorlineqa POSTGRES_USER=mirrorlineqa
export POSTGRES_PASSWORD=synthetic-qa-password
export MIRRORLINE_PAIRING_CODE_HMAC_KEY=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
export FIREBASE_SERVICE_ACCOUNT_FILE="$scratch/firebase.json"
export QA_SCRATCH="$scratch"
started=0

if docker compose version >/dev/null 2>&1; then
    compose_plugin=1
elif command -v docker-compose >/dev/null 2>&1; then
    compose_plugin=0
else
    echo "Docker Compose is required" >&2
    exit 1
fi

compose() {
    set -- --project-name "$project" --env-file "$scratch/qa.env" \
        -f "$vps_dir/compose.yml" -f "$scratch/override.yml" "$@"
    if [ "$compose_plugin" -eq 1 ]; then
        docker compose "$@"
    else
        docker-compose "$@"
    fi
}
cleanup() {
    status=$?
    trap - EXIT HUP INT TERM
    if [ "$started" -eq 1 ]; then
        if [ "$status" -ne 0 ]; then
            echo "Synthetic QA Caddy logs (project $project):" >&2
            compose logs --no-color caddy >&2 || true
        fi
        if ! compose down --volumes --remove-orphans; then
            echo "Cleanup failed; inspect Compose project $project and $scratch" >&2
            exit 1
        fi
    fi
    rm -f "$scratch/qa.env" "$scratch/override.yml" "$scratch/key.pem" \
        "$scratch/firebase.json" "$scratch/root.crt" "$scratch/TlsProbe.class"
    rmdir "$scratch" || echo "Scratch retained: $scratch" >&2
    exit "$status"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

echo "Isolated QA project: $project"
echo "QA scratch: $scratch"
docker image inspect "$QA_IMAGE" >/dev/null
openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out "$scratch/key.pem" 2>/dev/null
python3 - "$scratch/key.pem" "$scratch/firebase.json" <<'PY'
import json, pathlib, sys
key = pathlib.Path(sys.argv[1]).read_text()
pathlib.Path(sys.argv[2]).write_text(json.dumps({
    "type": "service_account",
    "project_id": "synthetic-mirrorline-qa",
    "private_key_id": "synthetic",
    "private_key": key,
    "client_email": "synthetic@synthetic-mirrorline-qa.iam.gserviceaccount.com",
    "client_id": "123456789",
    "token_uri": "https://oauth2.googleapis.com/token",
}))
PY
chmod 644 "$scratch/firebase.json"
rm -f "$scratch/key.pem"
javac --release 17 -d "$scratch" "$tests_dir/TlsProbe.java"
chmod 755 "$scratch"
chmod 644 "$scratch/TlsProbe.class"
: > "$scratch/qa.env"
cat > "$scratch/override.yml" <<'YAML'
services:
  caddy:
    ports: !reset []
  server:
    image: ${QA_IMAGE}
    build: !reset null
    env_file: !reset []
    environment:
      JAVA_TOOL_OPTIONS: -Xmx256m
    volumes:
      - ${QA_SCRATCH}:/qa:ro
networks:
  edge:
    internal: true
YAML

compose config --quiet
started=1
compose up -d --no-build

# Health checks are bounded; no production credentials or delivery are used.
ready=0
for attempt in $(seq 1 90); do
    if compose exec -T server wget -qO- http://localhost:8080/actuator/health/readiness >/dev/null 2>&1; then
        ready=1
        break
    fi
    sleep 2
done
[ "$ready" -eq 1 ] || { echo "Server readiness timed out" >&2; exit 1; }
compose exec -T server sh -c \
    'test "$(id -u)" -ne 0 && test -r /app/app.jar && test -r /run/secrets/firebase-service-account.json'
for metric in mirrorline.maintenance.runs mirrorline.maintenance.last_success_epoch_seconds; do
    compose exec -T server wget -qO- "http://127.0.0.1:8080/actuator/metrics/$metric" |
        grep -Fq "\"name\":\"$metric\""
done

for service in caddy server postgres; do
    container=$(compose ps -q "$service")
    [ -n "$container" ] || { echo "Missing $service container" >&2; exit 1; }
    docker inspect --format '{{json .NetworkSettings.Ports}}' "$container" |
        python3 -c 'import json,sys; p=json.load(sys.stdin) or {}; sys.exit(any(v for v in p.values()))'
done
for service in caddy server; do
    container=$(compose ps -q "$service")
    docker inspect --format '{{json .HostConfig}}' "$container" | python3 -c '
import json, sys
c = json.load(sys.stdin)
assert c["ReadonlyRootfs"] and "ALL" in c["CapDrop"]
assert "no-new-privileges:true" in c["SecurityOpt"]
assert "/tmp" in (c["Tmpfs"] or {})
'
done

ca_ready=0
for attempt in $(seq 1 30); do
    if compose cp caddy:/data/caddy/pki/authorities/local/root.crt "$scratch/root.crt" >/dev/null 2>&1; then
        ca_ready=1
        break
    fi
    sleep 2
done
[ "$ca_ready" -eq 1 ] || { echo "Caddy test CA not available" >&2; exit 1; }
chmod 644 "$scratch/root.crt"
# The CA can exist before Caddy finishes issuing its localhost certificate.
tls_ready=0
for attempt in $(seq 1 30); do
    if compose exec -T server java -cp /qa TlsProbe /actuator/health/readiness 200; then
        tls_ready=1
        break
    fi
    sleep 2
done
[ "$tls_ready" -eq 1 ] || { echo "Caddy TLS readiness timed out" >&2; exit 1; }
for metric in mirrorline.maintenance.runs mirrorline.maintenance.last_success_epoch_seconds; do
    compose exec -T server java -cp /qa TlsProbe "/actuator/metrics/$metric" 404
done
compose exec -T server java -cp /qa TlsProbe /actuator/prometheus 404
compose exec -T server java -cp /qa TlsProbe /not-public 404

compose stop postgres
down=0
for attempt in $(seq 1 30); do
    if compose exec -T server java -cp /qa TlsProbe /actuator/health/readiness 503; then
        down=1
        break
    fi
    sleep 2
done
[ "$down" -eq 1 ] || { echo "Readiness remained UP without PostgreSQL" >&2; exit 1; }
compose exec -T server wget -T 10 -qO- http://127.0.0.1:8080/actuator/health/liveness |
    grep -q '"status":"UP"'
compose start postgres
recovered=0
for attempt in $(seq 1 90); do
    if compose exec -T server wget -T 10 -qO- http://127.0.0.1:8080/actuator/health/readiness 2>/dev/null |
        grep -q '"status":"UP"'; then
        recovered=1
        break
    fi
    sleep 2
done
[ "$recovered" -eq 1 ] || { echo "Readiness did not recover" >&2; exit 1; }
compose exec -T server java -cp /qa TlsProbe /actuator/health/readiness 200
echo "Production Compose/TLS smoke test passed."
