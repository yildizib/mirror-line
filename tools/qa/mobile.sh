#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "$0")/../.." && pwd -P)
cd "$root"
[[ $# -eq 1 ]] || { echo "exactly one check is required" >&2; exit 2; }
: "${QA_EVIDENCE:?QA_EVIDENCE must name an existing absolute directory}"
: "${QA_CANDIDATE:?QA_CANDIDATE is required}"
: "${QA_BASE:?QA_BASE is required}"
: "${QA_MERGE_BASE:?QA_MERGE_BASE is required}"
[[ "$QA_EVIDENCE" = /* && -d "$QA_EVIDENCE" ]] || {
  echo "QA_EVIDENCE must be an existing absolute directory" >&2
  exit 2
}

flutter_version() {
  flutter --version | tee "$QA_EVIDENCE/flutter-version.txt"
  flutter --version | grep -Eq '^Flutter 3\.47\.1([[:space:]]|$)' || {
    echo "Flutter 3.47.1 is required" >&2
    return 1
  }
}

java_version() {
  : "${JAVA_HOME:?JAVA_HOME must select Java 21}"
  [[ -x "$JAVA_HOME/bin/java" ]] || { echo "JAVA_HOME has no executable java" >&2; return 1; }
  "$JAVA_HOME/bin/java" -version 2>&1 | tee "$QA_EVIDENCE/java-version.txt"
  "$JAVA_HOME/bin/java" -version 2>&1 | grep -Eq 'version "21([.+"]|$)' || {
    echo "Java 21 is required" >&2
    return 1
  }
}

flutter_doctor_java() {
  flutter doctor -v > "$QA_EVIDENCE/flutter-doctor.txt"
  python3 - "$QA_EVIDENCE/flutter-doctor.txt" "$JAVA_HOME/bin/java" <<'PY'
import pathlib
import re
import sys
doctor = pathlib.Path(sys.argv[1]).read_text()
match = re.search(r"Java binary at:\s*(.+)", doctor)
if not match or pathlib.Path(match.group(1).strip()).resolve() != pathlib.Path(sys.argv[2]).resolve():
    raise SystemExit("Flutter-selected Java differs from JAVA_HOME; configure it outside this check")
PY
}

save_apk() {
  local name=$1 source="apps/mobile/build/app/outputs/flutter-apk/app-$1.apk"
  test -s "$source"
  cp "$source" "$QA_EVIDENCE/$name.apk"
  shasum -a 256 "$QA_EVIDENCE/$name.apk" > "$QA_EVIDENCE/$name.apk.sha256"
}

case "${1:-}" in
  mobile-analyze)
    flutter_version
    cd apps/mobile
    flutter pub get
    dart format --set-exit-if-changed lib/ test/
    dart analyze --fatal-infos
    flutter analyze
    ;;
  mobile-build)
    flutter_version
    java_version
    cd apps/mobile
    flutter_doctor_java
    flutter pub get
    flutter build apk --debug --dart-define-from-file=config/production.json
    cd "$root"
    save_apk debug
    cd apps/mobile/android
    ./gradlew --version
    ./gradlew :app:testDebugUnitTest
    cp -R ../build/app/reports/tests/testDebugUnitTest "$QA_EVIDENCE/jvm-test-report"
    cp -R ../build/app/test-results/testDebugUnitTest "$QA_EVIDENCE/jvm-test-results"
    cd ..
    flutter build apk --release --dart-define-from-file=config/production.json
    cd "$root"
    save_apk release
    ;;
  wireframe)
    node --version | tee "$QA_EVIDENCE/node-version.txt"
    [[ "$(node --version)" = v22.18.0 ]] || {
      echo "Node 22.18.0 is required" >&2
      exit 1
    }
    cd tools/mobile-wireframe
    export PLAYWRIGHT_BROWSERS_PATH=.playwright-browsers
    preserve_wireframe_evidence() {
      local status=$?
      trap - EXIT
      [[ ! -d build ]] || cp -R build "$QA_EVIDENCE/build" || status=1
      exit "$status"
    }
    trap preserve_wireframe_evidence EXIT
    npm ci
    npx playwright install chromium
    npm run build
    npm run validate
    npm test
    test -d build
    test -d build/coverage
    test -d build/playwright-report
    ;;
  release-dry-run)
    : "${QA_RELEASE_VERSION:?QA_RELEASE_VERSION is required}"
    requested=${QA_RELEASE_VERSION#v}
    [[ "$requested" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?(\+[0-9]+)?$ ]] || {
      echo "Release version must be x.y.z with optional prerelease and build" >&2
      exit 1
    }
    version=${requested%%+*}
    declared=$(sed -n 's/^version: \([^+]*\)+\([0-9][0-9]*\)$/\1+\2/p' apps/mobile/pubspec.yaml)
    if [[ "$requested" == *+* ]]; then
      [[ "$declared" == "$requested" ]] || {
        echo "pubspec version/build does not match requested version" >&2
        exit 1
      }
    elif [[ "$declared" != "$version"+* ]]; then
      echo "pubspec version/build does not match requested version" >&2
      exit 1
    fi
    prerelease=false
    [[ "$version" != *-* ]] || prerelease=true
    flutter_version
    java_version
    cd apps/mobile
    flutter_doctor_java
    grep -Eq 'signingConfig[[:space:]]*=[[:space:]]*signingConfigs\.getByName\("debug"\)' android/app/build.gradle.kts || {
      echo "Release signing configuration changed; inspect before recording signing metadata" >&2
      exit 1
    }
    flutter pub get
    flutter build apk --release --dart-define-from-file=config/production.json
    cd "$root"
    apk="$QA_EVIDENCE/mirrorline-v$version.apk"
    cp apps/mobile/build/app/outputs/flutter-apk/app-release.apk "$apk"
    shasum -a 256 "$apk" > "$apk.sha256"
    printf 'candidate: %s\nversion: %s\npubspec: %s\nprerelease: %s\nsigning: debug key; not suitable for distribution\npublished: false\n' \
      "$QA_CANDIDATE" "$version" "$declared" "$prerelease" > "$QA_EVIDENCE/release-metadata.txt"
    ;;
  mobile-test)
    flutter_version
    cd apps/mobile
    # Never reuse potentially stale or overwrite an existing coverage directory.
    if [[ -e coverage ]]; then
      echo "apps/mobile/coverage already exists; preserve or move it before running" >&2
      exit 1
    fi
    mkdir -p coverage/tooling-python-trace-interim
    collector_pid=
    cp test/fixtures/approved_screen_manifest.json "$QA_EVIDENCE/original-screen-manifest.json"
    cp test/coverage/all_lib_imports_test.dart "$QA_EVIDENCE/original-all-lib-imports.dart"
    preserve_mobile_evidence() {
      local status=$?
      trap - EXIT
      if [[ -n "$collector_pid" ]]; then
        kill "$collector_pid" 2>/dev/null || true
        wait "$collector_pid" 2>/dev/null || true
      fi
      cp test/fixtures/approved_screen_manifest.json "$QA_EVIDENCE/generated-screen-manifest.json" || status=1
      cp test/coverage/all_lib_imports_test.dart "$QA_EVIDENCE/generated-all-lib-imports.dart" || status=1
      cp "$QA_EVIDENCE/original-screen-manifest.json" test/fixtures/approved_screen_manifest.json || status=1
      cp "$QA_EVIDENCE/original-all-lib-imports.dart" test/coverage/all_lib_imports_test.dart || status=1
      cp -R coverage "$QA_EVIDENCE/coverage" || status=1
      exit "$status"
    }
    trap preserve_mobile_evidence EXIT
    flutter pub get
    tooling_root="$root/tools/mobile-quality"
    python3 -m unittest discover -s "$tooling_root"
    flutter test --no-pub test/core/config/server_config_test.dart --dart-define-from-file=config/local.json --dart-define=EXPECTED_API_URL=http://localhost/
    flutter test --no-pub test/core/config/server_config_test.dart --dart-define-from-file=config/local.json --dart-define=SERVER_HOST=10.0.2.2 --dart-define=EXPECTED_API_URL=http://10.0.2.2/
    flutter test --no-pub test/core/config/server_config_test.dart --dart-define-from-file=config/production.json
    flutter test --no-pub test/core/config/server_config_test.dart --dart-define-from-file=config/local.json --dart-define=MIRRORLINE_API_BASE_URL=https://example.test:8443 --dart-define=EXPECTED_API_URL=https://example.test:8443/
    python3 -m trace --count --missing --coverdir coverage/tooling-python-trace-interim \
      --file coverage/tooling-python-counts.dat --module unittest discover -s "$tooling_root"
    python3 -m trace --count --missing --coverdir coverage/tooling-python-trace-interim \
      --file coverage/tooling-python-counts.dat "$tooling_root/generate_acceptance_manifest.py" \
      ../../docs/stitch-wireframe/03_SCREEN_MANIFEST.md coverage/tooling-acceptance-manifest.json
    python3 -m trace --count --missing --coverdir coverage/tooling-python-trace-interim \
      --file coverage/tooling-python-counts.dat "$tooling_root/generate_all_lib_imports.py" \
      lib coverage/tooling_all_lib_imports_test.dart
    dart --enable-vm-service=0 --pause-isolates-on-exit \
      --packages=.dart_tool/package_config.json run \
      "$tooling_root/collect_empty_source_evidence_test.dart" lib \
      > coverage/tooling-collector-vm.log 2>&1 &
    collector_pid=$!
    for _ in $(seq 1 30); do
      grep -q 'The Dart VM service is listening on' coverage/tooling-collector-vm.log && break
      kill -0 "$collector_pid" 2>/dev/null || break
      sleep 1
    done
    collector_url=$(sed -n 's|.*listening on \(http://[^ ]*\).*|\1|p' coverage/tooling-collector-vm.log | head -n 1)
    [[ -n "$collector_url" ]] || { echo "Dart VM collector did not start" >&2; exit 1; }
    dart --packages=.dart_tool/package_config.json run \
      "$root/tools/qa/mobile_vm_collector.dart" "$collector_url" \
      coverage/tooling-collector-vm-source-report.json
    wait "$collector_pid"
    collector_pid=
    python3 "$tooling_root/generate_acceptance_manifest.py" \
      ../../docs/stitch-wireframe/03_SCREEN_MANIFEST.md test/fixtures/approved_screen_manifest.json
    python3 "$tooling_root/generate_all_lib_imports.py" lib \
      test/coverage/all_lib_imports_test.dart coverage/empty-source-evidence.json
    seed=$(python3 -c 'import secrets; print(secrets.randbelow(2147483647) + 1)')
    printf '%s\n' "$seed" > coverage/test-seed.txt
    test_status=0
    flutter test --no-pub --timeout 45s --coverage --machine \
      --test-randomize-ordering-seed "$seed" > coverage/test-results.jsonl || test_status=$?
    git -C "$root" diff --name-only "$QA_MERGE_BASE" "$QA_CANDIDATE" -- apps/mobile/lib > coverage/changed-files.txt
    quality_status=0
    python3 "$tooling_root/check_mobile_quality.py" \
      --tests coverage/test-results.jsonl --coverage coverage/lcov.info \
      --changed coverage/changed-files.txt --source-root lib \
      --empty-source-evidence coverage/empty-source-evidence.json \
      --output coverage/quality-summary.json || quality_status=$?
    [[ "$test_status" -eq 0 && "$quality_status" -eq 0 ]] || exit 1
    python3 -m trace --count --missing --coverdir coverage/tooling-python-trace-interim \
      --file coverage/tooling-python-counts.dat "$tooling_root/check_mobile_quality.py" \
      --tests coverage/test-results.jsonl --coverage coverage/lcov.info --source-root lib \
      --empty-source-evidence coverage/empty-source-evidence.json \
      --output coverage/tooling-quality-summary.json
    python3 -m trace --report --missing --file coverage/tooling-python-counts.dat \
      --coverdir coverage/tooling-python-trace
    python3 "$root/tools/qa/mobile_tooling_coverage.py" coverage "$tooling_root"
    ;;
  *)
    echo "usage: bash tools/qa/mobile.sh {mobile-analyze|mobile-test|mobile-build|wireframe|release-dry-run}" >&2
    exit 2
    ;;
esac
