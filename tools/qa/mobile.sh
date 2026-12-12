#!/usr/bin/env bash
set -euo pipefail
: "${QA_EVIDENCE:?QA_EVIDENCE is required}"
: "${QA_MERGE_BASE:?QA_MERGE_BASE is required}"
: "${QA_CANDIDATE:?QA_CANDIDATE is required}"
root=$(pwd -P)
case "${1:-}" in
  mobile-analyze)
    cd apps/mobile
    flutter pub get
    dart format --set-exit-if-changed lib/ test/
    dart analyze --fatal-infos
    flutter analyze
    printf 'format and analysis passed\n' > "$QA_EVIDENCE/result.txt"
    ;;
  mobile-test)
    cd apps/mobile
    flutter pub get
    dart --packages=.dart_tool/package_config.json run \
      "$root/tools/mobile-quality/collect_empty_source_evidence.dart" lib \
      "$QA_EVIDENCE/empty-source-evidence.json"
    flutter test --coverage --machine > "$QA_EVIDENCE/test-results.jsonl"
    mkdir -p "$QA_EVIDENCE/coverage"
    cp coverage/lcov.info "$QA_EVIDENCE/coverage/lcov.info"
    git -C "$root" diff --name-only "$QA_MERGE_BASE" "$QA_CANDIDATE" -- apps/mobile/lib > "$QA_EVIDENCE/changed-files.txt"
    python3 "$root/tools/mobile-quality/check_mobile_quality.py" \
      --tests "$QA_EVIDENCE/test-results.jsonl" \
      --coverage "$QA_EVIDENCE/coverage/lcov.info" \
      --changed "$QA_EVIDENCE/changed-files.txt" --source-root lib \
      --empty-source-evidence "$QA_EVIDENCE/empty-source-evidence.json" \
      --output "$QA_EVIDENCE/quality-summary.json"
    ;;
  mobile-build)
    cd apps/mobile
    flutter build apk --debug
    cp build/app/outputs/flutter-apk/app-debug.apk "$QA_EVIDENCE/app-debug.apk"
    shasum -a 256 "$QA_EVIDENCE/app-debug.apk" > "$QA_EVIDENCE/app-debug.apk.sha256"
    ;;
  wireframe)
    cd tools/mobile-wireframe
    npm ci
    npm run build
    npm run validate
    npm test
    printf 'wireframe checks passed\n' > "$QA_EVIDENCE/result.txt"
    ;;
  *)
    echo "usage: bash tools/qa/mobile.sh {mobile-analyze|mobile-test|mobile-build|wireframe}" >&2
    exit 2
    ;;
esac
