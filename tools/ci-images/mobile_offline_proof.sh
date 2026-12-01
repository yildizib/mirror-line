#!/bin/bash
# Historical evidence only: superseded by the source-free environment-image
# design. This script is not copied into or run during image creation.
# Run in a fresh, writable checkout; the manual diagnostic permits network access.
set -euo pipefail
test "$(uname -m)" = x86_64
: "${SOURCE_SHA:?Set SOURCE_SHA to the reviewed full source commit SHA}"
[[ "$SOURCE_SHA" =~ ^[0-9a-f]{40}$ ]]
test "$(git rev-parse --show-toplevel)" = "$PWD"
test "$(git rev-parse --is-shallow-repository)" = false
test "$(git rev-parse --absolute-git-dir)" = "$(git rev-parse --path-format=absolute --git-common-dir)"
test "$(git rev-parse HEAD)" = "$SOURCE_SHA"
test -z "$(git status --porcelain --untracked-files=all)"
test -w . && test -w apps/mobile
if git config --local --get-regexp '(^http\..*\.extraheader$|^credential\.|^remote\..*\.url$)' |
   grep -Ei '(extraheader|credential\.|://[^/]*@)' >/dev/null; then
  echo "checkout contains local credential configuration" >&2
  exit 1
fi
: "${BASE_SHA:?Set BASE_SHA to the reviewed full base commit SHA}"
[[ "$BASE_SHA" =~ ^[0-9a-f]{40}$ ]]
git cat-file -e "$BASE_SHA^{commit}"
git merge-base --is-ancestor "$BASE_SHA" HEAD
: "${RUNNER_TEMP:?Set RUNNER_TEMP to a writable temporary directory}"
test -d "$RUNNER_TEMP"
test -w "$RUNNER_TEMP"
git diff --name-only "$BASE_SHA" "$SOURCE_SHA" -- apps/mobile/lib >/dev/null
ruby -rpsych -rjson -e 'abort "missing Psych/JSON" unless defined?(Psych) && defined?(JSON)'
test -f apps/mobile/pubspec.yaml
test ! -e apps/mobile/pubspec.lock
test ! -e apps/mobile/.dart_tool
test ! -e apps/mobile/build
cd apps/mobile
python3 /opt/ci/mobile_sqlite_assets.py seed \
  --hashes "$PUB_CACHE/hosted/pub.dev/sqlite3-3.9.2/lib/src/hook/asset_hashes.dart" \
  --assets /opt/sqlite-assets --project .
flutter pub get
trap 'status=$?; if test -d coverage; then tar -czf "$RUNNER_TEMP/mobile-quality-evidence.tar.gz" coverage || status=1; fi; exit "$status"' EXIT
dart format --set-exit-if-changed lib/ test/
dart analyze --fatal-infos
flutter analyze --no-pub
python3 -m unittest discover -s ../../tools/ci
python3 -m unittest discover -s ../../tools/mobile-quality
flutter test --no-pub test/core/config/server_config_test.dart --dart-define-from-file=config/local.json --dart-define=EXPECTED_API_URL=http://localhost/
flutter test --no-pub test/core/config/server_config_test.dart --dart-define-from-file=config/local.json --dart-define=SERVER_HOST=10.0.2.2 --dart-define=EXPECTED_API_URL=http://10.0.2.2/
flutter test --no-pub test/core/config/server_config_test.dart --dart-define-from-file=config/production.json
flutter test --no-pub test/core/config/server_config_test.dart --dart-define-from-file=config/local.json --dart-define=MIRRORLINE_API_BASE_URL=https://example.test:8443 --dart-define=EXPECTED_API_URL=https://example.test:8443/
export BASE_SHA RUNNER_TEMP
python3 /opt/ci/mobile_sqlite_assets.py quality \
  --workflow ../../.github/workflows/ci.yml --project .
mkdir -p coverage
for mode in debug release; do
  flutter build apk "--$mode" --no-pub --dart-define-from-file=config/production.json \
    --verbose 2>&1 | tee "coverage/gradle-$mode.log"
done
