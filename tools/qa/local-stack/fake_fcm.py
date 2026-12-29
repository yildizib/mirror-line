"""Check the fake FCM send endpoint: wake shape, rejections, simulated failures, limits and reset."""

import hashlib
import json
import socket
import threading
import time
import urllib.error
import urllib.request
from collections import namedtuple
from pathlib import Path
from uuid import uuid4

PROJECT = "demo-mirrorline-qa"
SEND_PATH = f"/v1/projects/{PROJECT}/messages:send"
BEARER = f"qa-bearer-{uuid4().hex}"
ISSUED_SECRETS = [BEARER]  # every token and the bearer used here; the log check must not find any of them
SEND_TEMPLATE = "/v1/projects/{project}/messages:send"
KNOWN_KEY_NAMES = {
    "message", "token", "data", "wake", "notification", "android", "apns", "webpush", "fcm_options",
    "topic", "condition", "title", "body", "category", "priority", "collapse_key", "ttl",
}
FCM_ERROR = "type.googleapis.com/google.firebase.fcm.v1.FcmError"
FIXTURE = Path(__file__).resolve().parents[1] / "fake-fcm" / "wake-request.json"
MAX_BODY_BYTES = 8 * 1024
MAX_RECORDS = 200
MAX_TOKEN_RULES = 100
SENDER_TIMEOUT_SECONDS = 3
SIMULATED_TIMEOUT_SECONDS = 5
STALLED_BODY_LIMIT_SECONDS = 10  # sun.net.httpserver.maxReqTime in compose.yaml

Reply = namedtuple("Reply", "status headers body")


def call(url, *, method="GET", body=None, headers=None, timeout=4):
    request = urllib.request.Request(url, data=body, headers=headers or {}, method=method)
    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
    try:
        with opener.open(request, timeout=timeout) as response:
            return Reply(response.status, response.headers, response.read())
    except urllib.error.HTTPError as error:
        return Reply(error.code, error.headers, error.read())


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def synthetic_token():
    token = f"qa-{uuid4().hex}"
    ISSUED_SECRETS.append(token)
    return token


def key_label(key):
    """The name the fake records for an extra key: known FCM names as-is, anything else only as a hash."""
    return key if key in KNOWN_KEY_NAMES else "unknown#" + hashlib.sha256(key.encode()).hexdigest()[:12]


def short_hash(token):
    return "sha256:" + hashlib.sha256(token.encode()).hexdigest()[:12]


def wake_body(token, edit=None):
    ISSUED_SECRETS.append(token)
    body = json.loads(FIXTURE.read_text())
    body["message"]["token"] = token
    if edit is not None:
        edit(body)
    return json.dumps(body).encode()


def post_send(send, body=None, *, authorization=f"Bearer {BEARER}", method="POST", path=SEND_PATH, timeout=4):
    headers = {"Content-Type": "application/json"}
    if authorization is not None:
        headers["Authorization"] = authorization
    return call(f"http://{send}{path}", method=method, body=body, headers=headers, timeout=timeout)


def control_call(control, method, payload=None):
    body = None if payload is None else json.dumps(payload).encode()
    headers = {"Content-Type": "application/json"} if payload is not None else {}
    return call(f"http://{control}/_control", method=method, body=body, headers=headers)


def requests_view(control):
    reply = call(f"http://{control}/_requests")
    require(reply.status == 200, f"GET /_requests returned {reply.status}")
    return json.loads(reply.body)


def last_record(control):
    return requests_view(control)["requests"][-1]


def records_for(control, token):
    return [record for record in requests_view(control)["requests"] if record["tokenHash"] == short_hash(token)]


def reset_records(control):
    require(call(f"http://{control}/_requests", method="DELETE").status == 204, "DELETE /_requests failed")


def reset_rules(control):
    require(control_call(control, "DELETE").status == 204, "DELETE /_control failed")


def error_details(reply):
    return json.loads(reply.body)["error"].get("details", [])


def has_fcm_error(reply, error_code):
    return any(
        detail.get("@type") == FCM_ERROR and detail.get("errorCode") == error_code
        for detail in error_details(reply)
    )


def wait_for_health(control, timeout=60):
    deadline = time.monotonic() + timeout
    while True:
        try:
            reply = call(f"http://{control}/_health", timeout=2)
            if reply.status == 200 and json.loads(reply.body) == {"status": "UP"}:
                return
        except OSError:
            pass
        require(time.monotonic() < deadline, "fake FCM did not become healthy")
        time.sleep(0.5)


def expect_rejection(send, control, label, status, verdict, extra=(), **kwargs):
    reply = post_send(send, **kwargs)
    record = last_record(control)
    require(
        reply.status == status
        and record["verdict"] == verdict
        and record["status"] == status
        and record["extraFields"] == list(extra)
        and record["tokenHash"] is None,
        f"{label}: expected {status} {verdict} with extra {list(extra)}, got {reply.status} {record}",
    )
    return reply


def check_accepted_wake(send, control):
    token = synthetic_token()
    reply = post_send(send, wake_body(token))
    require(reply.status == 200, f"valid wake returned {reply.status}")
    name = json.loads(reply.body)["name"]
    require(name.startswith(f"projects/{PROJECT}/messages/"), f"unexpected message name {name}")
    record = last_record(control)
    require(
        record["verdict"] == "accepted"
        and record["status"] == 200
        and record["bearerOk"] is True
        and record["tokenHash"] == short_hash(token)
        and record["extraFields"] == []
        and record["method"] == "POST"
        and record["path"] == SEND_TEMPLATE,
        f"accepted record mismatch: {record}",
    )
    raw = call(f"http://{control}/_requests").body.decode()
    require(token not in raw and BEARER not in raw, "a token or bearer value appeared in the request records")
    print("PASS: a valid wake body is accepted and recorded with a short token hash and no secret", flush=True)


def drop_data(body):
    body["message"].pop("data")


def check_malformed_requests(send, control):
    token = synthetic_token()
    reply = expect_rejection(send, control, "GET", 405, "rejected-method", method="GET")
    require(reply.headers.get("Allow") == "POST", "GET must advertise POST in Allow")
    wrong_path = f"/v1/projects/{PROJECT}/messages:other"
    expect_rejection(send, control, "wrong path", 404, "rejected-path", path=wrong_path, body=wake_body(token))
    for label, authorization in (("no bearer", None), ("basic scheme", "Basic abc"), ("empty bearer", "Bearer ")):
        expect_rejection(send, control, label, 401, "rejected-bearer", authorization=authorization,
                         body=wake_body(token))
    expect_rejection(send, control, "oversized body", 413, "rejected-size", body=b"{" + b" " * MAX_BODY_BYTES + b"}")
    expect_rejection(send, control, "not JSON", 400, "rejected-json", body=b"{")
    expect_rejection(send, control, "duplicate key", 400, "rejected-json",
                     body=b'{"message":{"token":"a","token":"b","data":{"wake":"1"}}}')
    expect_rejection(send, control, "array root", 400, "rejected-shape", body=b"[]")
    expect_rejection(send, control, "top-level extra", 400, "rejected-extra-field", ["notification"],
                     body=wake_body(token, lambda body: body.update(notification={"title": "private"})))
    expect_rejection(send, control, "message extra", 400, "rejected-extra-field", ["message.notification"],
                     body=wake_body(token, lambda body: body["message"].update(notification={})))
    expect_rejection(send, control, "data extra", 400, "rejected-extra-field", ["message.data.category"],
                     body=wake_body(token, lambda body: body["message"]["data"].update(category="x")))
    expect_rejection(send, control, "wake value", 400, "rejected-shape",
                     body=wake_body(token, lambda body: body["message"]["data"].update(wake="2")))
    expect_rejection(send, control, "missing data", 400, "rejected-shape", body=wake_body(token, drop_data))
    for label, bad_token in (("empty token", ""), ("token with space", "a b"), ("token too long", "t" * 4097)):
        expect_rejection(send, control, label, 400, "rejected-shape", body=wake_body(bad_token))
    print("PASS: malformed, unauthenticated, wrong-route and oversized requests are rejected and recorded", flush=True)


def check_rejections_spare_simulated_failures(send, control):
    reset_rules(control)
    require(control_call(control, "POST", {"behavior": "503", "count": 1}).status == 200, "could not set 503 rule")
    token = synthetic_token()
    expect_rejection(send, control, "invalid JSON with a rule set", 400, "rejected-json", body=b"{")
    expect_rejection(send, control, "missing bearer with a rule set", 401, "rejected-bearer",
                     authorization=None, body=wake_body(token))
    require(post_send(send, wake_body(token)).status == 503, "a rejected request consumed the simulated 503")
    require(post_send(send, wake_body(token)).status == 200, "the rule kept applying after its count")
    print("PASS: rejected requests do not consume simulated failures", flush=True)


def check_simulated_responses(send, control):
    reset_rules(control)
    unregistered = synthetic_token()
    require(control_call(control, "POST", {"behavior": "unregistered", "token": unregistered}).status == 200,
            "could not set UNREGISTERED rule")
    reply = post_send(send, wake_body(unregistered))
    require(reply.status == 404 and has_fcm_error(reply, "UNREGISTERED"),
            f"UNREGISTERED reply was {reply.status} {reply.body!r}")
    require(post_send(send, wake_body(unregistered)).status == 200, "UNREGISTERED rule kept applying")

    reset_rules(control)
    failing, healthy = synthetic_token(), synthetic_token()
    require(control_call(control, "POST", {"behavior": "503", "token": failing, "count": 2}).status == 200,
            "could not set token 503 rule")
    require(post_send(send, wake_body(healthy)).status == 200, "another token was affected by the token rule")
    for _ in range(2):
        reply = post_send(send, wake_body(failing))
        require(reply.status == 503 and has_fcm_error(reply, "UNAVAILABLE"), f"503 reply was {reply.status}")
    require(post_send(send, wake_body(failing)).status == 200, "503 rule kept applying after its count")

    reset_rules(control)
    require(control_call(control, "POST", {"behavior": "429"}).status == 200, "could not set global 429 rule")
    quota = post_send(send, wake_body(synthetic_token()))
    require(quota.status == 429 and quota.headers.get("Retry-After") == "1" and has_fcm_error(quota, "QUOTA_EXCEEDED"),
            f"429 reply was {quota.status} headers {dict(quota.headers)}")
    require(post_send(send, wake_body(synthetic_token())).status == 200, "global 429 kept applying after its count")

    reset_rules(control)
    precedence = synthetic_token()
    require(control_call(control, "POST", {"behavior": "429", "count": 1}).status == 200, "could not set global rule")
    require(control_call(control, "POST", {"behavior": "503", "token": precedence, "count": 1}).status == 200,
            "could not set precedence rule")
    require(post_send(send, wake_body(precedence)).status == 503, "token rule did not win over the global rule")
    require(post_send(send, wake_body(synthetic_token())).status == 429, "global rule did not apply to other tokens")
    print("PASS: UNREGISTERED, 503 and 429 replies match the sender's parse rules, "
          "with per-token precedence", flush=True)


def check_timeout_is_bounded(send, control):
    reset_rules(control)
    slow, fast = synthetic_token(), synthetic_token()
    require(control_call(control, "POST", {"behavior": "timeout", "token": slow}).status == 200,
            "could not set timeout rule")
    outcome = {}

    def wait_past_sender_timeout():
        started = time.monotonic()
        try:
            post_send(send, wake_body(slow), timeout=SENDER_TIMEOUT_SECONDS)
            outcome["error"] = "the simulated timeout answered before the sender timeout"
        except OSError:
            outcome["elapsed"] = time.monotonic() - started

    worker = threading.Thread(target=wait_past_sender_timeout)
    worker.start()
    time.sleep(0.5)
    started = time.monotonic()
    fast_reply = post_send(send, wake_body(fast), timeout=2)
    require(fast_reply.status == 200, "another request waited for the simulated timeout")
    require(time.monotonic() - started < 1.5, "another request was slowed by the simulated timeout")
    worker.join(SIMULATED_TIMEOUT_SECONDS + 5)
    require(not worker.is_alive(), "the timed-out request did not finish")
    require("error" not in outcome, outcome.get("error", ""))
    require(SENDER_TIMEOUT_SECONDS <= outcome["elapsed"] < SENDER_TIMEOUT_SECONDS + 1.5,
            f"client waited {outcome['elapsed']:.2f}s, expected about {SENDER_TIMEOUT_SECONDS}s")
    record = records_for(control, slow)[-1]
    require(record["verdict"] == "simulated-timeout" and record["status"] is None,
            f"timeout record mismatch: {record}")
    print("PASS: a simulated timeout waits for the sender deadline without blocking other requests", flush=True)


def check_control_contract(send, control):
    reset_rules(control)
    invalid_controls = [
        {"behavior": "teapot"},
        {"behavior": "503", "count": 0},
        {"behavior": "503", "count": 101},
        {"behavior": "503", "count": 1.5},
        {"behavior": "503", "token": "bad token"},
        {"behavior": "503", "extra": 1},
        {"count": 1},
    ]
    for payload in invalid_controls:
        require(control_call(control, "POST", payload).status == 400, f"control accepted {payload}")
    require(control_call(control, "POST", {"behavior": "503", "note": "x" * 5000}).status == 413,
            "oversized control request was not rejected")
    require(call(f"http://{control}/_control").status == 405, "GET /_control was not refused")
    require(call(f"http://{control}/_nope").status == 404, "unknown control path was not refused")

    require(control_call(control, "POST", {"behavior": "503", "count": 5}).status == 200, "could not set 503 rule")
    require(control_call(control, "POST", {"behavior": "ok"}).status == 200, "ok did not clear the rule")
    require(post_send(send, wake_body(synthetic_token())).status == 200, "ok left a global rule in place")
    require(control_call(control, "POST", {"behavior": "503", "count": 5}).status == 200, "could not set 503 rule")
    reset_rules(control)
    require(post_send(send, wake_body(synthetic_token())).status == 200, "DELETE /_control left a rule in place")
    print("PASS: the control contract rejects invalid settings and clears rules by ok or DELETE", flush=True)


def check_token_rule_limit(control):
    reset_rules(control)
    for _ in range(MAX_TOKEN_RULES):
        require(control_call(control, "POST", {"behavior": "503", "token": synthetic_token()}).status == 200,
                "a token rule within the limit was refused")
    refused = control_call(control, "POST", {"behavior": "503", "token": synthetic_token()})
    require(refused.status == 409, f"token rule {MAX_TOKEN_RULES + 1} returned {refused.status}, expected 409")
    reset_rules(control)
    print(f"PASS: at most {MAX_TOKEN_RULES} token rules are kept; the next one is refused with 409", flush=True)


def check_stalled_body_is_closed(send):
    host, port = send.rsplit(":", 1)
    head = (
        f"POST {SEND_PATH} HTTP/1.1\r\nHost: fake-fcm\r\nAuthorization: Bearer {BEARER}\r\n"
        "Content-Type: application/json\r\nContent-Length: 100\r\n\r\n"
    ).encode()
    with socket.create_connection((host, int(port)), timeout=5) as sock:
        sock.sendall(head + b'{"mess')
        started = time.monotonic()
        sock.settimeout(STALLED_BODY_LIMIT_SECONDS + 5)
        try:
            data = sock.recv(4096)
        except socket.timeout as error:
            raise RuntimeError("a stalled request body was not closed") from error
    elapsed = time.monotonic() - started
    require(data == b"" or data[:10] in (b"HTTP/1.1 4", b"HTTP/1.1 5"),
            f"unexpected reply to a stalled body: {data[:40]!r}")
    require(elapsed <= STALLED_BODY_LIMIT_SECONDS + 2, f"a stalled body was held for {elapsed:.1f}s")
    print(f"PASS: a stalled request body is closed within {STALLED_BODY_LIMIT_SECONDS}s", flush=True)


def check_recorded_fields_hide_secrets(send, control):
    token, path_token, method_token, key_token = (synthetic_token() for _ in range(4))
    expect_rejection(send, control, "token in path", 404, "rejected-path",
                     path=f"{SEND_PATH}/{path_token}", body=wake_body(token))
    require(last_record(control)["path"] == "other", "a token in the path was recorded")
    expect_rejection(send, control, "token as method", 405, "rejected-method",
                     method=method_token, body=wake_body(token))
    require(last_record(control)["method"] == "other", "a token used as the method was recorded")
    expect_rejection(send, control, "token as key name", 400, "rejected-extra-field", [key_label(key_token)],
                     body=wake_body(token, lambda body: body.update({key_token: {}})))
    many_keys = {f"unused-{index}": 1 for index in range(10)}
    reply = post_send(send, wake_body(token, lambda body: body.update(many_keys)))
    record = last_record(control)
    require(reply.status == 400 and record["extraFieldCount"] == 10 and len(record["extraFields"]) == 8,
            f"extra keys were not capped: {record}")
    raw = call(f"http://{control}/_requests").body.decode()
    for secret in (path_token, method_token, key_token):
        require(secret not in raw, "a token placed in the path, method or key name appeared in the records")
    print("PASS: tokens in the path, method or key names are not recorded, and extra keys are capped at 8", flush=True)


def check_logs_hold_no_secret(read_logs):
    logs = read_logs()
    for secret in ISSUED_SECRETS:
        require(len(secret) < 8 or secret not in logs, "fake FCM container logs contain a token or the bearer value")
    require("Authorization" not in logs and "Bearer " not in logs,
            "fake FCM container logs contain an Authorization header")
    print("PASS: fake FCM container logs hold no token, bearer value or Authorization header", flush=True)


def check_record_limit(send, control):
    reset_records(control)
    token = synthetic_token()
    for _ in range(MAX_RECORDS + 5):
        require(post_send(send, wake_body(token)).status == 200, "a valid wake failed during the record-limit check")
    view = requests_view(control)
    entries = view["requests"]
    require(len(entries) == MAX_RECORDS, f"kept {len(entries)} records, expected {MAX_RECORDS}")
    require(view["dropped"] == 5, f"dropped {view['dropped']} records, expected 5")
    require(all(later["seq"] == earlier["seq"] + 1 for earlier, later in zip(entries, entries[1:])),
            "retained records are not consecutive")
    print(f"PASS: the record store keeps the newest {MAX_RECORDS} requests and reports dropped ones", flush=True)


def check_reset(send, control):
    reset_records(control)
    view = requests_view(control)
    require(view == {"dropped": 0, "requests": []}, f"reset left records: {view}")
    reset_rules(control)
    require(post_send(send, wake_body(synthetic_token())).status == 200, "reset left the service in a failing state")
    print("PASS: DELETE /_requests and DELETE /_control reset records and simulated behavior", flush=True)


def verify_fake_fcm(send, control, read_logs):
    """read_logs returns the fake's container output, which must not contain any secret used above."""
    wait_for_health(control)
    reset_records(control)
    reset_rules(control)
    check_accepted_wake(send, control)
    check_malformed_requests(send, control)
    check_recorded_fields_hide_secrets(send, control)
    check_rejections_spare_simulated_failures(send, control)
    check_simulated_responses(send, control)
    check_timeout_is_bounded(send, control)
    check_control_contract(send, control)
    check_token_rule_limit(control)
    check_stalled_body_is_closed(send)
    check_record_limit(send, control)
    check_reset(send, control)
    reset_rules(control)
    check_logs_hold_no_secret(read_logs)
