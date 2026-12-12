#!/usr/bin/env bash
set -euo pipefail

# This helper is invoked from the candidate checkout root by tools/qa/verify.
if [[ $# != 1 ]]; then
  echo "Usage: bash tools/qa/server.sh {server-build|server-container|infrastructure}" >&2
  exit 2
fi
case "$1" in
  server-build|server-container|infrastructure) check=$1 ;;
  *) echo "Unknown check: $1" >&2; exit 2 ;;
esac

: "${QA_CANDIDATE:?QA_CANDIDATE is required}"
: "${QA_BASE:?QA_BASE is required}"
: "${QA_MERGE_BASE:?QA_MERGE_BASE is required}"
: "${QA_EVIDENCE:?QA_EVIDENCE is required}"
[[ "$QA_EVIDENCE" = /* && -d "$QA_EVIDENCE" ]] || {
  echo "QA_EVIDENCE must be an existing absolute directory" >&2; exit 2;
}
[[ "$(git rev-parse HEAD)" == "$QA_CANDIDATE" ]] || {
  echo "Candidate does not match HEAD" >&2; exit 2;
}
[[ "$(git merge-base "$QA_CANDIDATE" "$QA_BASE")" == "$QA_MERGE_BASE" ]] || {
  echo "Invalid merge base" >&2; exit 2;
}

case "$check" in
  infrastructure)
    exec bash tools/qa/server_infrastructure.sh
    ;;
  server-container)
    exec bash tools/qa/server_container.sh
    ;;
  server-build)
    version=$(java -version 2>&1 | head -n 1)
    [[ "$version" =~ \"21([.\"]|$) ]] || {
      echo "Server build requires JDK 21" >&2; exit 1;
    }
    printf '%s\n' "$version" > "$QA_EVIDENCE/java-version.txt"
    (
      cd apps/server
      if [[ -z "${DOCKER_HOST:-}" ]]; then
        context=$(docker context show)
        endpoint=$(docker context inspect "$context" --format '{{.Endpoints.docker.Host}}')
        case "$endpoint" in
          unix://*) export DOCKER_HOST="$endpoint" ;;
          *) echo "Active Docker context is not a local Unix socket" >&2; exit 1 ;;
        esac
        if [[ "$context" == colima && -z "${TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE:-}" ]]; then
          export TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE=/var/run/docker.sock
        fi
      fi
      ./gradlew clean build --no-build-cache
    )
    python3 - "$QA_EVIDENCE" <<'PY'
import hashlib
import pathlib
import shutil
import sys
import xml.etree.ElementTree as ET

evidence = pathlib.Path(sys.argv[1])
build = pathlib.Path("apps/server/build")
reports = list((build / "test-results").glob("**/TEST-*.xml"))
if not reports:
    sys.exit("No JUnit XML reports found")
total = 0
for report in reports:
    suite = ET.parse(report).getroot()
    total += int(suite.attrib.get("tests", "0"))
    if any(int(suite.attrib.get(key, "0")) for key in ("failures", "errors", "skipped")):
        sys.exit("JUnit reports contain failures, errors or skipped tests")
if not total:
    sys.exit("No server tests executed")
jacoco = build / "reports/jacoco/test/jacocoTestReport.xml"
html = build / "reports/jacoco/test/html"
if not jacoco.is_file() or not html.is_dir():
    sys.exit("JaCoCo XML/HTML reports are missing")
jars = [p for p in (build / "libs").glob("*.jar") if not p.name.endswith("-plain.jar")]
if len(jars) != 1:
    sys.exit("Expected exactly one boot JAR")
jar = jars[0]
shutil.copy2(jar, evidence / jar.name)
(evidence / "boot-jar.sha256").write_text(
    f"{hashlib.sha256(jar.read_bytes()).hexdigest()}  {jar.name}\n"
)
shutil.copytree(build / "test-results", evidence / "test-results")
shutil.copytree(build / "reports", evidence / "reports")
print(f"JUnit: {total} tests, zero failures/errors/skips; reports and boot JAR saved")
PY
    ;;
esac
