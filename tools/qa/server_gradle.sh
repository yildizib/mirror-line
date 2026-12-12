#!/usr/bin/env bash
# Run from apps/server after the Docker boundary has been validated.
set -euo pipefail
umask 077
: "${QA_EVIDENCE:?QA_EVIDENCE is required}"
: "${HOME:?HOME is required}"
java_home=$(mktemp -d "$QA_EVIDENCE/testcontainers-home.XXXXXXXX")
case "$java_home" in
  *'"'*|*\\*|*$'\n'*|*$'\r'*) echo "Unsupported Java home path" >&2; exit 1 ;;
esac
export QA_TESTCONTAINERS_HOME="$java_home"
# Keep the pre-existing Gradle cache rather than moving it to the isolated home.
export GRADLE_USER_HOME="${GRADLE_USER_HOME:-$HOME/.gradle}"
# The guard has already rejected inherited JVM option variables. This reaches
# the wrapper, the Gradle JVM and every test JVM, not just the Gradle process.
export JAVA_TOOL_OPTIONS="-Duser.home=\"$java_home\""
init_script="$java_home/test-home.init.gradle"
cat > "$init_script" <<'GRADLE'
gradle.beforeProject { project ->
    project.tasks.withType(org.gradle.api.tasks.testing.Test).configureEach {
        systemProperty 'user.home', System.getenv('QA_TESTCONTAINERS_HOME')
    }
}
GRADLE
exec ./gradlew --no-daemon "-Duser.home=$java_home" --init-script "$init_script" \
  clean build --no-build-cache
