#!/usr/bin/env python3
"""Isolated, synthetic equivalent of the server container CI job."""
import json
import os
from pathlib import Path
import re
import signal
import socket
import subprocess
import sys
import threading
import time
import urllib.parse
import urllib.request
import uuid
import server_docker

ROOT = Path.cwd()
EVIDENCE = Path(os.environ["QA_EVIDENCE"])
run_id = uuid.uuid4().hex
project = "mirrorlineqa" + run_id
image = "mirrorline-server-qa:" + run_id
override = EVIDENCE / "local-compose-override.yml"
results = EVIDENCE / "container-results.txt"
env = os.environ.copy()
env["MIRRORLINE_LOCAL_IMAGE"] = image
env["COMPOSE_PROJECT_NAME"] = project
compose_started = False
image_created = False
image_id = None


def run(args, timeout=300, extra_env=None, capture=False, progress=False):
    start = time.monotonic()
    print(f"START {args[0]} ({timeout}s timeout)", flush=True)
    process = None
    output = []

    def read_output():
        with process.stdout:
            for line in process.stdout:
                if capture:
                    output.append(line)
                if progress:
                    step = re.match(r"Step (\d+/\d+) :", line)
                    if step:
                        print(f"BUILD step {step.group(1)}", flush=True)
                    elif re.search(r"\b(downloading|pulling|download complete)\b", line, re.I):
                        print("BUILD download activity", flush=True)

    try:
        process = subprocess.Popen(
            args, cwd=ROOT, env=extra_env or env,
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, start_new_session=True,
        )
        reader = threading.Thread(target=read_output, daemon=True)
        reader.start()
        deadline = time.monotonic() + timeout
        while True:
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise subprocess.TimeoutExpired(args, timeout)
            try:
                process.wait(timeout=min(remaining, 30 if progress else remaining))
                break
            except subprocess.TimeoutExpired:
                if not progress:
                    raise
                print(f"BUILD running elapsed={time.monotonic()-start:.0f}s", flush=True)
        reader.join(timeout=10)
    except subprocess.TimeoutExpired:
        os.killpg(process.pid, signal.SIGTERM)
        try:
            process.wait(timeout=30)
        except subprocess.TimeoutExpired:
            os.killpg(process.pid, signal.SIGKILL)
            process.wait()
        reader.join(timeout=10)
        print(f"TIMEOUT after {timeout}s", flush=True)
        raise RuntimeError(f"{args[0]} timed out") from None
    except BaseException:
        if process is not None:
            os.killpg(process.pid, signal.SIGTERM)
            try:
                process.wait(timeout=30)
            except subprocess.TimeoutExpired:
                os.killpg(process.pid, signal.SIGKILL)
                process.wait()
        raise
    print(f"END {args[0]} exit={process.returncode} elapsed={time.monotonic()-start:.1f}s", flush=True)
    if process.returncode:
        # External tools may print credentials or account email; never retain raw output.
        raise RuntimeError(f"{args[0]} failed (exit {process.returncode}; output suppressed)")
    return "".join(output).strip() if capture else ""


def build_timeout():
    value = os.environ.get("QA_CONTAINER_BUILD_TIMEOUT", "1800")
    if not value.isdecimal() or not 300 <= int(value) <= 3600:
        raise RuntimeError("QA_CONTAINER_BUILD_TIMEOUT must be 300–3600 seconds")
    return int(value)


def port():
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        return sock.getsockname()[1]


def request(url, payload=None):
    body = None if payload is None else json.dumps(payload).encode()
    req = urllib.request.Request(url, data=body, headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=15) as response:
        return response.status, response.read()


def smoke(http_port, mail_port):
    base = f"http://127.0.0.1:{http_port}"
    mail = f"http://127.0.0.1:{mail_port}"
    deadline = time.monotonic() + 90
    while True:
        try:
            status, _ = request(base + "/actuator/health/readiness")
            if status == 200:
                break
        except (OSError, ValueError):
            pass
        if time.monotonic() >= deadline:
            raise RuntimeError("Readiness timed out after 90s")
        time.sleep(2)

    email = "qa-" + uuid.uuid4().hex + "@example.test"
    password = "SyntheticQAOnly123!"
    assert request(base + "/v1/auth/register", {"email": email, "password": password})[0] == 202

    def message_link(path, excluded=None):
        deadline = time.monotonic() + 30
        while time.monotonic() < deadline:
            _, data = request(mail + "/api/v1/messages")
            for message in json.loads(data)["messages"]:
                if message["ID"] == excluded or not any(
                    recipient["Address"] == email for recipient in message["To"]
                ):
                    continue
                _, data = request(mail + "/api/v1/message/" + message["ID"])
                text = json.loads(data)["Text"]
                match = re.search(re.escape(base + "/v1/auth/" + path) + r"#[A-Za-z0-9_-]+", text)
                if match:
                    return message["ID"], urllib.parse.urldefrag(match.group())
            time.sleep(1)
        raise RuntimeError("Expected synthetic mail link not received")

    first, (page, token) = message_link("verify-email")
    status, html = request(page)
    assert status == 200 and b"verification-form" in html
    assert request(page, {"token": token})[0] == 204
    assert request(base + "/v1/auth/forgot-password", {"email": email})[0] == 202
    _, (page, token) = message_link("reset-password", first)
    status, html = request(page)
    assert status == 200 and b"reset-form" in html
    new_password = "SyntheticNewQA456!"
    assert request(page, {"token": token, "password": new_password})[0] == 204
    status, data = request(base + "/v1/auth/login", {"email": email, "password": new_password})
    assert status == 200 and json.loads(data)["enrollment"]["userId"]
    for locale, title in (("en", "Terms and Conditions"), ("tr", "Kullanım Koşulları")):
        status, data = request(base + "/v1/legal/terms?locale=" + locale)
        doc = json.loads(data)
        assert status == 200 and doc["version"] == 1 and doc["locale"] == locale
        assert doc["title"] == title and doc["body"].strip()
    print("PASS readiness, registration, mail verification, reset, login and TR/EN legal")


def resources():
    containers = run(
        ["docker", "ps", "-a", "--format", "{{.Names}}\t{{.State}}"],
        30, capture=True,
    )
    found = set()
    for line in containers.splitlines():
        name, separator, state = line.partition("\t")
        if not name.startswith(("mirrorline-recovery-qa-", "mirrorlineqa")):
            continue
        kind = "stopped-container" if separator and state in ("exited", "dead", "created") else "container"
        found.add((kind, name))
    specs = (
        ("network", ["docker", "network", "ls", "--format", "{{.Name}}"]),
        ("volume", ["docker", "volume", "ls", "--format", "{{.Name}}"]),
        ("image", ["docker", "image", "ls", "--format", "{{.Repository}}:{{.Tag}}"]),
    )
    found.update((kind, line) for kind, spec in specs for line in run(spec, 30, capture=True).splitlines()
                 if line.startswith(("mirrorline-recovery-qa-", "mirrorlineqa")))
    return found


def check_remaining(remaining):
    live = sorted(name for kind, name in remaining if kind in ("container", "network"))
    disk = sorted(name for kind, name in remaining if kind in ("image", "volume", "stopped-container"))
    if disk:
        print("WARN production/recovery disk resources: " + ", ".join(disk), file=sys.stderr)
    if live:
        raise RuntimeError("Production/recovery left QA container/network resources: " + ", ".join(live))


def main():
    global compose_started, image_created, image_id
    env.clear()
    env.update(server_docker.bind(os.environ))
    env["MIRRORLINE_LOCAL_IMAGE"] = image
    env["COMPOSE_PROJECT_NAME"] = project
    if subprocess.run(["docker", "compose", "version"], stdout=subprocess.DEVNULL,
                      stderr=subprocess.DEVNULL, env=env).returncode == 0:
        compose_cmd = ["docker", "compose"]
    else:
        run(["docker-compose", "version"], 15)
        compose_cmd = ["docker-compose"]
    http_port, mail_port = port(), port()
    while mail_port == http_port:
        mail_port = port()
    env["MIRRORLINE_LOCAL_PUBLIC_URL"] = f"http://127.0.0.1:{http_port}"
    env["QA_SYNTHETIC_DB_PASSWORD"] = uuid.uuid4().hex
    override.write_text(
        "services:\n  server:\n    environment:\n"
        "      SPRING_DATASOURCE_PASSWORD: ${QA_SYNTHETIC_DB_PASSWORD}\n"
        "    ports: !override\n"
        f'      - "127.0.0.1:{http_port}:8080"\n'
        "  postgres:\n    environment:\n"
        "      POSTGRES_PASSWORD: ${QA_SYNTHETIC_DB_PASSWORD}\n"
        "  mailpit:\n    ports: !override\n"
        f'      - "127.0.0.1:{mail_port}:8025"\n'
    )
    compose = compose_cmd + ["--project-name", project, "-f", "infra/local/compose.yml",
                             "-f", str(override)]
    run(["docker", "build", "--pull", "--no-cache", "--tag", image, "apps/server"],
        build_timeout(), progress=True)
    image_created = True
    image_id = run(["docker", "image", "inspect", image, "--format", "{{.Id}}"], 30, capture=True)
    user = run(["docker", "image", "inspect", image, "--format", "{{.Config.User}}"], 30, capture=True)
    if user != "mirrorline":
        raise RuntimeError("Unexpected image user")
    run(["docker", "run", "--rm", "--entrypoint", "/bin/sh", image,
         "-c", 'test "$(id -u)" -ne 0 && test -r /app/app.jar'], 60)
    compose_started = True
    try:
        run(compose + ["up", "--no-build", "-d"], 300)
        smoke(http_port, mail_port)
    finally:
        run(compose + ["down", "--volumes", "--remove-orphans"], 180)
        compose_started = False
    before = resources()
    try:
        run(["sh", "infra/vps/tests/production-smoke.sh", image], 900)
        recovery_env = env.copy()
        recovery_env["RECOVERY_SERVER_IMAGE"] = image
        run(["bash", "infra/vps/scripts/test-recovery-docker.sh"], 1200, recovery_env)
    finally:
        remaining = resources() - before
        check_remaining(remaining)
def cli():
    def interrupted(signum, _frame):
        raise RuntimeError(f"Interrupted by signal {signum}")

    signal.signal(signal.SIGTERM, interrupted)
    signal.signal(signal.SIGINT, interrupted)
    results.unlink(missing_ok=True)
    failed = False
    try:
        main()
    except Exception as exc:
        # Never print HTTP exceptions: URLs or response bodies can contain tokens.
        print(f"FAIL container verification: {type(exc).__name__}", file=sys.stderr)
        if isinstance(exc, RuntimeError):
            print(str(exc), file=sys.stderr)
        failed = True
    finally:
        if compose_started:
            print(f"FAIL cleanup required for Compose project {project}", file=sys.stderr)
            failed = True
        if image_created:
            try:
                run(["docker", "image", "rm", image], 60)
            except Exception:
                print(f"WARN image cleanup: {image}", file=sys.stderr)
    if failed:
        return 1
    results.write_text(f"image_id={image_id}\nnonroot=PASS\nlocal_smoke=PASS\n"
                       "production_smoke=PASS\nrecovery=PASS\n")
    print("PASS container verification")
    return 0


if __name__ == "__main__":
    sys.exit(cli())
