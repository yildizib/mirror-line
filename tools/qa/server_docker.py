#!/usr/bin/env python3
"""Resolve and pin one local Docker endpoint without connecting to an engine."""
import os
from pathlib import Path
import shlex
import stat
import subprocess
import sys
from urllib.parse import urlsplit

STRATEGY = "org.testcontainers.dockerclient.EnvironmentAndSystemPropertyClientProviderStrategy"


def local_endpoint(endpoint):
    parsed = urlsplit(endpoint)
    if (parsed.scheme != "unix" or parsed.netloc or parsed.query or parsed.fragment
            or not parsed.path.startswith("/") or "%" in parsed.path):
        raise ValueError("Docker endpoint must be an absolute local Unix socket")
    try:
        mode = Path(parsed.path).stat().st_mode
    except OSError as exc:
        raise ValueError("Docker Unix socket is not accessible") from exc
    if not stat.S_ISSOCK(mode):
        raise ValueError("Docker endpoint is not a Unix socket")
    return os.path.realpath(parsed.path)


def bind(environment):
    env = environment.copy()
    for key in ("DOCKER_TLS_VERIFY", "DOCKER_CERT_PATH", "TESTCONTAINERS_HOST_OVERRIDE",
                "JAVA_TOOL_OPTIONS", "JDK_JAVA_OPTIONS", "_JAVA_OPTIONS",
                "GRADLE_OPTS", "JAVA_OPTS"):
        if env.get(key):
            raise ValueError(f"{key} is not permitted for local QA")
    strategy = env.get("TESTCONTAINERS_DOCKER_CLIENT_STRATEGY")
    if strategy and strategy != STRATEGY:
        raise ValueError("Conflicting Testcontainers Docker strategy")
    override = env.get("TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE")
    if override and override != "/var/run/docker.sock":
        raise ValueError("Unexpected Testcontainers container socket override")

    metadata_env = env.copy()
    metadata_env.pop("DOCKER_HOST", None)
    metadata_env.pop("DOCKER_CONTEXT", None)

    def metadata(*args):
        result = subprocess.run(
            ["docker", "context", *args], env=metadata_env, stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL, text=True, timeout=15, check=True,
        )
        return result.stdout.strip()

    context = env.get("DOCKER_CONTEXT") or metadata("show")
    if not context or context.startswith("-") or "\n" in context:
        raise ValueError("Invalid Docker context")
    endpoint = metadata("inspect", context, "--format", "{{.Endpoints.docker.Host}}")
    actual = local_endpoint(endpoint)
    explicit = env.get("DOCKER_HOST")
    if explicit and local_endpoint(explicit) != actual:
        raise ValueError("DOCKER_HOST conflicts with the active Docker context")
    env["DOCKER_HOST"] = endpoint
    env.pop("DOCKER_CONTEXT", None)
    env["TESTCONTAINERS_DOCKER_CLIENT_STRATEGY"] = STRATEGY
    if context == "colima" and not override:
        env["TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE"] = "/var/run/docker.sock"
    return env


def main():
    try:
        env = bind(os.environ)
    except (ValueError, subprocess.SubprocessError, OSError) as exc:
        print(f"Docker local boundary: {exc}", file=sys.stderr)
        return 1
    for key in ("DOCKER_HOST", "TESTCONTAINERS_DOCKER_CLIENT_STRATEGY",
                "TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE"):
        if key in env:
            print(f"export {key}={shlex.quote(env[key])}")
    print("unset DOCKER_CONTEXT")
    return 0


if __name__ == "__main__":
    sys.exit(main())
