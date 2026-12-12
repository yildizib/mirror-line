# Security history and sessions (T7)

## API

All routes require a valid bearer session on an active device and account.
Pending enrollment devices cannot read security history. Main and Source devices
may read their own account's history; a client never supplies the owning user ID.

| Route | Response |
| --- | --- |
| `GET /v1/sessions?limit=50&before=<sessionId>&activeOnly=false` | Session array |
| `GET /v1/sessions/{sessionId}` | One session, or neutral `404 AUTH_SESSION_EXPIRED` |
| `DELETE /v1/sessions/{sessionId}` | `204`, or neutral `404 AUTH_SESSION_EXPIRED` |
| `GET /v1/sessions/last-login` | `{occurredAt, deviceId}`, both nullable |
| `POST /v1/auth/logout` | `204`; ends the calling session |
| `GET /v1/security-audit?limit=50&before=<eventId>` | Security event array |

Limits are 1–100. Arrays retain the existing sessions response shape. A full page
can be continued using its final item's identifier as `before`. Session ordering
is descending `(issuedAt, sessionId)`; the cursor is resolved within the caller's
account. Event ordering is descending `id`. An empty array ends pagination.
Repeated reads can observe newly committed events or changed session status;
these APIs do not claim a historical snapshot across pages.

Session fields are `sessionId`, `deviceId`, `issuedAt`, `lastUsedAt`, `expiresAt`,
`status`, `endedAt`, and `endReason`. Status is `ACTIVE`, `REVOKED`, or `EXPIRED`.
End reasons are `SIGN_OUT`, `USER_REVOKED`, `SECURITY_INVALIDATION`,
`DEVICE_REVOKED`, or `EXPIRED`. End fields are null while active.
List and detail also include `current`, derived from the authenticated caller's
session ID and active status; another session on the same device is not
necessarily current. Clients display successful login time separately from
last activity.

Security event fields are `id`, `eventType`, `result`, `deviceId`, `sessionId`,
`pairingSessionId`, `correlationId`, `reasonCode`, and `occurredAt`. Identifiers
and reason code may be null. Results are `SUCCESS`, `FAILURE`, or `DENIED`.
Timestamps are UTC ISO-8601 with `Z`. Responses expose neither authentication
token hashes nor device labels, addresses, email, key material, or content.
Mobile audit presentation allowlists event, result and reason codes and
canonical identifiers. Unrecognized codes become a neutral unknown state and
invalid identifiers are omitted. Diagnostics show stable codes and safe
correlation identifiers, not arbitrary response text, exceptions or
infrastructure addresses.

## Transaction and lifecycle semantics

V6 records `SESSION_CREATED` and updates the account's last-successful-login
timestamp **and device ID** in the same transaction as device-bound session
creation. Concurrent creation keeps the newest timestamp. Failed or rolled-back
login, enrollment authorization without a device session, and token refresh
cannot replace last login.

Access-token expiry requires refresh; it does not by itself end a refreshable
session. Session expiry is the authoritative session/refresh lifetime. Bearer
and refresh checks reject expired sessions and inactive accounts/devices
immediately. The maintenance job materializes expiry and administrative
invalidation; session reads also materialize account-local expiry. Ended sessions
cannot be reopened or mutated. Each first terminal transition creates exactly
one `SESSION_ENDED` event, including its reason.

`SecurityAuditPersistenceRepository.append(...)` joins the caller's transaction.
`FailureSecurityAuditService.append(...)` uses `REQUIRES_NEW` for durable rejected
decision evidence. Signatures and named/positional arguments remain compatible.
Lifecycle integrations can use `correlationId` for their operation UUID. No
arbitrary metadata parameter exists. PostgreSQL enforces event/reason allowlists
and stamps the timestamp. Adding a new reason/event requires a reviewed migration.

T6 key lifecycle uses the exact event literals `KEY_ROTATION_STARTED`,
`KEY_ROTATION_ACKNOWLEDGED`, `KEY_ROTATION_ACTIVATED`, `KEY_ROTATION_REJECTED`,
`KEY_ROTATION_RECOVERY_REQUIRED`, `KEY_ROTATION_RECOVERY_CONFIRMED`,
`KEY_ROTATION_OVERLAP_ENDED`, and `KEY_ROTATION_EMERGENCY`. Success transitions use `SUCCESS`; rejected requests
use `DENIED`. Its accepted reason-code literals are `AUTH_FORBIDDEN`,
`DEVICE_REVOKED`, `DEVICE_NOT_FOUND`, `KEY_VERSION_INVALID`,
`KEY_ROTATION_CONFLICT`, `KEY_ROTATION_NOT_DUE`, `KEY_CONTINUITY_INVALID`,
`KEY_ACK_NOT_REQUIRED`, `KEY_RECOVERY_REQUIRED`, `KEY_ACK_INVALID`, and
`KEY_ROTATION_NOT_FOUND`. The rotation UUID is `correlationId`; audit rows do
not contain public-key bytes, signatures, proofs, or private material.

Audit UUIDs deliberately have no foreign keys. A failed operation can reference
an uncommitted or locked entity without waiting for the enclosing transaction or
losing evidence when it rolls back. These references do not assert that an entity
still exists. The history query's account scope always comes from authentication.

Existing pairing state/proof events remain transactional with their decisions;
relay persistence appends redacted admission/replay-policy decisions. Full relay
HTTP authorization remains the relay task's responsibility.
When the server rejects an invalid pairing proof, it appends a redacted
proof-rejection event with identifiers, reason code and timestamp; it does not
store the proof value or pairing code.

## Retention and deployment

Events are immutable until `security_audit_expires_at(occurredAt)`, defined as
**one calendar year in UTC**, including PostgreSQL's leap-day adjustment. At the
exact expiry instant they cease to appear in history and become eligible for
deletion. Updates and truncation are prohibited. Early deletion is prohibited.
The maintenance worker deletes expired rows in batches of 1,000 and uses
`FOR UPDATE SKIP LOCKED`; rerunning or concurrent workers are safe.

`mirrorline.security-retention-delay-ms` defaults to 60,000. Session expiration
and administrative invalidation are also bounded in 1,000-row batches. No
client-facing retention or timestamp override exists. Database administrators
retain ordinary migration/DDL privileges; trigger enforcement is not a claim
of protection against a privileged database owner.

Migration V6 is intentionally reserved for this task. Fresh independent T7 test
databases can apply V1–V4 then V6, but **real deployment must apply T6 V5 before
V6**. Do not enable Flyway out-of-order mode to bypass deployment ordering.

## Reproducible QA

From `apps/server`:

```sh
./gradlew clean build --no-build-cache
docker build --tag mirrorline-server:audit-128-qa .
python3 scripts/security-history-smoke.py
```

For local Docker contexts such as Colima, supply `DOCKER_HOST` from
`docker context inspect --format '{{.Endpoints.docker.Host}}'` and
`TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE=/var/run/docker.sock` to Gradle. Tests must
actually run against PostgreSQL; unavailable Docker is a failure, not a skip.
The smoke harness uses isolated unique containers, a loopback-only random port,
ephemeral in-memory credentials, real HTTP, database checks, safe log assertions,
and cleanup of only its resources. It creates account/device fixtures through SQL
to isolate T7 from outbound email and then exercises actual login/refresh APIs.
