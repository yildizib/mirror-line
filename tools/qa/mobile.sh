#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "$0")/../.." && pwd -P)
cd "$root"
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
  java -version 2>&1 | tee "$QA_EVIDENCE/java-version.txt"
  java -version 2>&1 | grep -Eq 'version "21([.+"]|$)' || {
    echo "Java 21 is required" >&2
    return 1
  }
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
    : "${JAVA_HOME:?JAVA_HOME must select Java 21}"
    cd apps/mobile
    flutter doctor -v > "$QA_EVIDENCE/flutter-doctor.txt"
    flutter pub get
    flutter build apk --debug --dart-define-from-file=config/production.json
    cd "$root"
    save_apk debug
    cd apps/mobile/android
    ./gradlew --version
    ./gradlew :app:testDebugUnitTest
    cp -R app/build/reports/tests/testDebugUnitTest "$QA_EVIDENCE/jvm-test-report"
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
    npm ci
    npx playwright install chromium
    npm run build
    npm run validate
    npm test
    cp -R build "$QA_EVIDENCE/build"
    cp -R coverage "$QA_EVIDENCE/coverage"
    ;;
  release-dry-run)
    : "${QA_RELEASE_VERSION:?QA_RELEASE_VERSION is required}"
    version=${QA_RELEASE_VERSION#v}
    [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || {
      echo "Release version must be x.y.z or vx.y.z" >&2
      exit 1
    }
    declared=$(sed -n 's/^version: \([^+]*\)+\([0-9][0-9]*\)$/\1 \2/p' apps/mobile/pubspec.yaml)
    [[ "$declared" = "$version "* ]] || {
      echo "pubspec version/build does not match requested version" >&2
      exit 1
    }
    flutter_version
    java_version
    cd apps/mobile
    flutter doctor -v > "$QA_EVIDENCE/flutter-doctor.txt"
    flutter pub get
    flutter build apk --release --dart-define-from-file=config/production.json
    cd "$root"
    apk="$QA_EVIDENCE/mirrorline-v$version.apk"
    cp apps/mobile/build/app/outputs/flutter-apk/app-release.apk "$apk"
    shasum -a 256 "$apk" > "$apk.sha256"
    printf 'candidate: %s\nversion: %s\npubspec: %s\nprerelease: false\nsigning: debug key; not suitable for distribution\npublished: false\n' \
      "$QA_CANDIDATE" "$version" "$declared" > "$QA_EVIDENCE/release-metadata.txt"
    ;;
  mobile-test)
    echo "mobile-test is not implemented: full CI coverage collector and gates are required" >&2
    exit 1
    ;;
  *)
    echo "usage: bash tools/qa/mobile.sh {mobile-analyze|mobile-test|mobile-build|wireframe|release-dry-run}" >&2
    exit 2
    ;;
esac
