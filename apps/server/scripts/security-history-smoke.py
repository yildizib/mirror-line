#!/usr/bin/env python3
"""Isolated real HTTP + PostgreSQL smoke. Prints no credentials or response bodies."""

import json
import os
import secrets
import subprocess
import time
import urllib.error
import urllib.request
import uuid


suffix = uuid.uuid4().hex[:12]
network = f"audit128-{suffix}"
database = f"{network}-db"
server = f"{network}-server"
image = os.environ.get("AUDIT_QA_IMAGE", "mirrorline-server:audit-128-qa")
env = dict(os.environ)
env["POSTGRES_PASSWORD"] = secrets.token_urlsafe(32)
env["SPRING_DATASOURCE_PASSWORD"] = env["POSTGRES_PASSWORD"]
created = []


def docker(*args, stdin=None):
    return subprocess.check_output(
        ["docker", *args], input=stdin, text=True, env=env,
        stderr=subprocess.PIPE,
    ).strip()


def sql(statement):
    return docker(
        "exec", "-i", database, "psql", "-U", "mirrorline",
        "-d", "mirrorline", "-v", "ON_ERROR_STOP=1", "-At",
        stdin=statement,
    )


def request(path, expected=200, token=None, body=None, method=None):
    headers = {"Content-Type": "application/json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    req = urllib.request.Request(
        base + path, headers=headers,
        data=json.dumps(body).encode() if body is not None else None,
        method=method,
    )
    try:
        response = urllib.request.urlopen(req, timeout=10)
    except urllib.error.HTTPError as error:
        response = error
    data = response.read()
    assert response.status == expected, f"{req.method} {path}: {response.status}, expected {expected}"
    return json.loads(data) if data else None


try:
    assert docker("image", "inspect", image, "--format", "{{.Config.User}}") == "mirrorline"
    docker("run", "--rm", "--entrypoint", "/bin/sh", image,
           "-c", 'test "$(id -u)" -ne 0 && test -r /app/app.jar')
    print("PASS image is non-root and application artifact is readable")
    docker("network", "create", network)
    created.append(("network", network))
    docker("run", "-d", "--name", database, "--network", network,
           "-e", "POSTGRES_USER=mirrorline", "-e", "POSTGRES_DB=mirrorline",
           "-e", "POSTGRES_PASSWORD", "postgres:18-alpine")
    created.append(("container", database))
    docker("run", "-d", "--name", server, "--network", network,
           "-p", "127.0.0.1::8080",
           "-e", f"SPRING_DATASOURCE_URL=jdbc:postgresql://{database}:5432/mirrorline",
           "-e", "SPRING_DATASOURCE_USERNAME=mirrorline", "-e", "SPRING_DATASOURCE_PASSWORD",
           "-e", "MIRRORLINE_SECURITY_RETENTION_DELAY_MS=1000", image)
    created.append(("container", server))
    port = docker("port", server, "8080/tcp").rsplit(":", 1)[1]
    base = f"http://127.0.0.1:{port}"
    deadline = time.monotonic() + 90
    while True:
        try:
            if request("/actuator/health")["status"] == "UP":
                break
        except (OSError, AssertionError):
            if time.monotonic() >= deadline:
                raise RuntimeError("Server did not become healthy")
            time.sleep(0.5)
    versions = sql('SELECT string_agg(version,\',\' ORDER BY installed_rank) FROM flyway_schema_history WHERE success;')
    assert versions in ("1,2,3,4,6", "1,2,3,4,5,6"), versions
    print(f"PASS Flyway V{versions.replace(',', ',V')} and live HTTP health")

    password = secrets.token_urlsafe(24) + "Aa1"
    users = []
    for _ in range(2):
        user, device = str(uuid.uuid4()), str(uuid.uuid4())
        email = f"{uuid.uuid4().hex}@example.test"
        sql(f"""
        INSERT INTO users(user_id,email_normalized,password_hash,email_verified_at)
        VALUES ('{user}','{email}',crypt('{password}',gen_salt('bf',12)),CURRENT_TIMESTAMP);
        INSERT INTO devices(device_id,user_id,role,status,platform,app_version,display_name)
        VALUES ('{device}','{user}','MAIN','ACTIVE','android','qa','Smoke device');
        """)
        users.append((user, device, email))

    def login(index):
        user, device, email = users[index]
        return request("/v1/auth/login", body={"email": email, "password": password, "deviceId": device})["tokens"]

    first, other = login(0), login(1)
    token = first["accessToken"]
    before = request("/v1/sessions/last-login", token=token)
    assert before["deviceId"] == users[0][1] and before["occurredAt"].endswith("Z")
    request("/v1/auth/login", 401, body={"email": users[0][2], "password": "wrong"})
    assert request("/v1/sessions/last-login", token=token) == before
    print("PASS failed login preserves exact successful last-login timestamp/device")

    own = request("/v1/sessions?activeOnly=true&limit=1", token=token)[0]
    foreign = request("/v1/sessions", token=other["accessToken"])[0]
    request(f"/v1/sessions/{own['sessionId']}", token=token)
    request(f"/v1/sessions/{foreign['sessionId']}", 404, token=token)
    request(f"/v1/sessions/{foreign['sessionId']}", 404, token=token, method="DELETE")
    request(f"/v1/sessions/{uuid.uuid4()}", 404, token=token)
    for path in ("/v1/sessions", "/v1/sessions/last-login", "/v1/security-audit"):
        request(path, 401)
        request(path, 401, token="invalid")
    request("/v1/security-audit?limit=101", 400, token=token)
    events = request("/v1/security-audit?limit=1", token=token)
    assert len(events) == 1
    request(f"/v1/security-audit?before={events[0]['id']}", token=token)
    print("PASS account boundaries, neutral detail/revoke 404s, bearer rejection, and bounded pagination")

    rotated = request("/v1/auth/refresh", body={"refreshToken": first["refreshToken"]})
    request("/v1/auth/refresh", 401, body={"refreshToken": first["refreshToken"]})
    token = rotated["accessToken"]
    assert request("/v1/sessions/last-login", token=token) == before
    witness = login(0)["accessToken"]
    request("/v1/auth/logout", 204, token=token, method="POST")
    request("/v1/security-audit", 401, token=token)
    ended = request(f"/v1/sessions/{own['sessionId']}", token=witness)
    assert ended["endReason"] == "SIGN_OUT" and ended["endedAt"].endswith("Z")
    witness_session = request("/v1/sessions?activeOnly=true", token=witness)[0]
    request(f"/v1/sessions/{witness_session['sessionId']}", 204, token=witness, method="DELETE")
    request("/v1/sessions", 401, token=witness)
    print("PASS refresh rotation/replay rejection, sign-out evidence, revoke and immediate bearer invalidation")

    for session_id in (own["sessionId"], witness_session["sessionId"]):
        assert sql(f"SELECT count(*) FROM security_audit_events WHERE session_id='{session_id}' AND event_type='SESSION_ENDED';") == "1"
    audit_dump = sql("SELECT row_to_json(a)::text FROM security_audit_events a;")
    logs = docker("logs", server)
    for secret in (password, token, first["refreshToken"], other["accessToken"], users[0][2]):
        assert secret not in audit_dump and secret not in logs
    assert f"Successfully applied {len(versions.split(','))} migrations" in logs
    assert " ERROR " not in logs, "Server logged an error"
    assert "Started MirrorLineServerApplication" in logs
    assert sql("SELECT count(*) FROM pg_constraint WHERE conrelid='security_audit_events'::regclass AND contype='f';") == "0"
    print("PASS durable terminal events, FK-free failure boundary, startup logs and secret redaction")
finally:
    for kind, name in reversed(created):
        if kind == "container":
            docker("rm", "-f", name)
        else:
            docker("network", "rm", name)
    print("CLEANUP removed this run's containers and network")
