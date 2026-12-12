#!/usr/bin/env bash
set -euo pipefail

: "${QA_CANDIDATE:?QA_CANDIDATE is required}"
: "${QA_BASE:?QA_BASE is required}"
: "${QA_MERGE_BASE:?QA_MERGE_BASE is required}"
: "${QA_EVIDENCE:?QA_EVIDENCE is required}"
[[ "$QA_EVIDENCE" = /* && -d "$QA_EVIDENCE" ]] || {
  echo "QA_EVIDENCE must be an existing absolute directory" >&2; exit 2
}
[[ $(git rev-parse HEAD) == "$QA_CANDIDATE" ]] || {
  echo "Candidate does not match HEAD" >&2; exit 2
}
[[ $(git merge-base "$QA_CANDIDATE" "$QA_BASE") == "$QA_MERGE_BASE" ]] || {
  echo "Invalid merge base" >&2; exit 2
}

docker_env=$(python3 tools/qa/server_docker.py) || exit 1
eval "$docker_env"
if docker compose version >/dev/null 2>&1; then
  compose=(docker compose)
elif command -v docker-compose >/dev/null 2>&1 && docker-compose version >/dev/null 2>&1; then
  compose=(docker-compose)
else
  echo "Docker Compose is unavailable" >&2
  exit 1
fi

run_id=$(python3 -c 'import uuid; print(uuid.uuid4().hex)')
image="mirrorline-qa-builder:$run_id"
volume="mirrorline-qa-gradle-$run_id"
work=$(mktemp -d "$QA_EVIDENCE/infra-work.XXXXXXXX")
cleanup() {
  local result=$?
  local container containers
  trap - EXIT
  # A terminated Docker CLI can leave its --rm container running. The volume
  # name is unique to this run, so only containers using it are eligible.
  containers=$(docker ps -aq --filter "volume=$volume") || result=1
  for container in $containers; do
    docker rm -f "$container" >/dev/null || result=1
  done
  if docker image inspect "$image" >/dev/null 2>&1; then
    docker image rm "$image" >/dev/null || echo "WARN: image cleanup failed: $image" >&2
  fi
  if docker volume inspect "$volume" >/dev/null 2>&1; then
    docker volume rm "$volume" >/dev/null || echo "WARN: volume cleanup failed: $volume" >&2
  fi
  rm -rf -- "$work" || echo "WARN: temporary directory cleanup failed: $work" >&2
  exit "$result"
}
trap cleanup EXIT

# Never adopt an existing image or volume, even in the unlikely event of a collision.
if docker image inspect "$image" >/dev/null 2>&1 || docker volume inspect "$volume" >/dev/null 2>&1; then
  trap - EXIT
  rmdir "$work"
  echo "Generated Docker resource name already exists" >&2
  exit 1
fi
: > "$work/empty.env"
printf 'candidate=%s\nbase=%s\nmerge_base=%s\n' \
  "$QA_CANDIDATE" "$QA_BASE" "$QA_MERGE_BASE" > "$QA_EVIDENCE/infrastructure-candidate.txt"
docker version > "$QA_EVIDENCE/infrastructure-docker-version.txt"
"${compose[@]}" version > "$QA_EVIDENCE/infrastructure-compose-version.txt"

# An empty environment and explicit env file prevent host secrets and .env
# values from entering the synthetic Compose models.
env -i PATH="$PATH" HOME="$HOME" DOCKER_HOST="$DOCKER_HOST" \
  MIRRORLINE_DOMAIN=mirrorline.example.test POSTGRES_DB=mirrorline \
  POSTGRES_USER=mirrorline POSTGRES_PASSWORD=ci-only-password \
  MIRRORLINE_PAIRING_CODE_HMAC_KEY=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA \
  "${compose[@]}" --env-file "$work/empty.env" -f infra/vps/compose.yml config --quiet
env -i PATH="$PATH" HOME="$HOME" DOCKER_HOST="$DOCKER_HOST" \
  "${compose[@]}" --env-file "$work/empty.env" -f infra/local/compose.yml config --quiet
python3 apps/server/scripts/test_docker_build_local.py
bash infra/vps/scripts/test-backup-restore.sh

export MIRRORLINE_BUILDER_IMAGE="$image" MIRRORLINE_GRADLE_VOLUME="$volume"
echo "Cold builder bootstrap"
apps/server/scripts/docker-build-local.sh
image_id=$(docker image inspect "$image" --format '{{.Id}}')
printf 'builder_image=%s\nbuilder_image_id=%s\ngradle_volume=%s\n' \
  "$image" "$image_id" "$volume" > "$QA_EVIDENCE/infrastructure-resources.txt"
echo "Warm builder reuse"
apps/server/scripts/docker-build-local.sh
echo "Explicit dependency refresh"
apps/server/scripts/docker-build-local.sh --refresh
[[ "$image_id" == "$(docker image inspect "$image" --format '{{.Id}}')" ]]
docker volume inspect "$volume" >/dev/null
jar=apps/server/build/libs/mirrorline-server-0.1.0-SNAPSHOT.jar
[[ -r "$jar" && -O "$jar" ]]
cp "$jar" "$QA_EVIDENCE/infrastructure-boot.jar"
python3 - "$QA_EVIDENCE/infrastructure-boot.jar" <<'PY'
import hashlib
import pathlib
import sys

jar = pathlib.Path(sys.argv[1])
jar.with_suffix(".sha256").write_text(
    f"{hashlib.sha256(jar.read_bytes()).hexdigest()}  {jar.name}\n"
)
PY
echo "Infrastructure checks passed; cleaning run-owned resources"
