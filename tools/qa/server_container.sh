#!/usr/bin/env bash
set -euo pipefail
: "${QA_EVIDENCE:?QA_EVIDENCE is required}"
docker_env=$(python3 tools/qa/server_docker.py)
eval "$docker_env"
image="mirrorline-qa:$(python3 -c 'import uuid; print(uuid.uuid4().hex)')"
trap 'docker image rm "$image" >/dev/null 2>&1 || true' EXIT
docker build --tag "$image" apps/server || exit 1
user=$(docker image inspect "$image" --format '{{.Config.User}}') || exit 1
if [[ "$user" != mirrorline ]]; then
  echo "Expected mirrorline runtime user" >&2
  exit 1
fi
docker run --rm --entrypoint /bin/sh "$image" \
  -c 'test "$(id -u)" -ne 0 && test -r /app/app.jar' || exit 1
docker image inspect "$image" --format '{{.Id}} {{.Config.User}}' > "$QA_EVIDENCE/image.txt" || exit 1
printf 'non-root runtime and readable artifact verified\n' > "$QA_EVIDENCE/smoke.txt"
