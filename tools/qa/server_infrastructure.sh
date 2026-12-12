#!/usr/bin/env bash
set -euo pipefail
: "${QA_EVIDENCE:?QA_EVIDENCE is required}"
docker_env=$(python3 tools/qa/server_docker.py)
eval "$docker_env"
if docker compose version >/dev/null 2>&1; then
  compose=(docker compose)
else
  docker-compose version >/dev/null
  compose=(docker-compose)
fi
: > "$QA_EVIDENCE/compose-validation.env"
env -i PATH="$PATH" HOME="$HOME" DOCKER_HOST="$DOCKER_HOST" \
  POSTGRES_PASSWORD=compose-validation-only \
  MIRRORLINE_DOMAIN=localhost \
  MIRRORLINE_PAIRING_CODE_HMAC_KEY=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA \
  "${compose[@]}" --env-file "$QA_EVIDENCE/compose-validation.env" \
  -f infra/vps/compose.yml config --quiet || exit 1
printf 'VPS Compose configuration validated with synthetic values\n' > "$QA_EVIDENCE/compose.txt"
