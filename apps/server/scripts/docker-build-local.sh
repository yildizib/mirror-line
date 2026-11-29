#!/bin/sh
set -eu

usage() {
    echo "Usage: $0 [--refresh]"
}

refresh=
case "${1-}" in
    "") ;;
    --refresh) refresh=--refresh-dependencies ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
esac
if [ "$#" -gt 1 ]; then
    usage >&2
    exit 2
fi

workers=${MIRRORLINE_GRADLE_WORKERS:-2}
case "$workers" in
    *[!0-9]*|"") echo "MIRRORLINE_GRADLE_WORKERS must be a positive integer" >&2; exit 2 ;;
esac
case "$workers" in
    *[1-9]*) ;;
    *) echo "MIRRORLINE_GRADLE_WORKERS must be a positive integer" >&2; exit 2 ;;
esac

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P)
server_dir=$(CDPATH= cd -- "$script_dir/.." && pwd -P)
uid=$(id -u)
gid=$(id -g)
image=${MIRRORLINE_BUILDER_IMAGE:-mirrorline-server-builder:local}
volume=${MIRRORLINE_GRADLE_VOLUME:-mirrorline-server-gradle-local-$uid}
jvmargs=${MIRRORLINE_GRADLE_JVMARGS:--Xmx1g -XX:MaxMetaspaceSize=512m}
memory=${MIRRORLINE_BUILDER_MEMORY:-}

if ! docker image inspect "$image" >/dev/null 2>&1; then
    docker build --tag "$image" --file "$script_dir/Dockerfile.builder" "$script_dir"
fi
# Only the root of this dedicated volume is changed, never the checkout.
docker run --rm --user 0:0 \
    --mount "type=volume,source=$volume,target=/gradle-home" \
    "$image" sh -c 'chown "$1" /gradle-home' sh "$uid:$gid"

set -- --no-daemon "--max-workers=$workers" "-Dorg.gradle.jvmargs=$jvmargs" \
    -Pkotlin.compiler.execution.strategy=in-process \
    --init-script /workspace/scripts/local-builder.init.gradle verifyLocalBootJar
if [ -n "$refresh" ]; then
    set -- "$@" "$refresh"
fi
set -- --rm --user "$uid:$gid" \
    --mount "type=bind,source=$server_dir,target=/workspace" \
    --mount "type=volume,source=$volume,target=/gradle-home" \
    --workdir /workspace \
    --env GRADLE_USER_HOME=/gradle-home \
    --env HOME=/tmp \
    "$image" ./gradlew "$@"
if [ -n "$memory" ]; then
    set -- "--memory=$memory" "--memory-swap=$memory" "$@"
fi
docker run "$@"
