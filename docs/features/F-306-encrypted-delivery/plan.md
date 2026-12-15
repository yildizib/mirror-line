# V1-306 — Android encrypted delivery and sync

[Issue #306](https://github.com/yildizib/mirror-line/issues/306) ·
[ADR 0002](../../architecture/adr/0002-trust-and-delivery.md) ·
[Quality profile](../../quality-profile.md)

Prove a live synthetic Android Source → Primary event before integrating
SMS. Use an isolated PostgreSQL server and two Android emulators. Exercise
Primary → Companion with a local fixture. Physical checks remain Phase 11.

| Task | Depends on | Acceptance |
| --- | --- | --- |
| T1 Envelope contract | #303 | Valid shared vectors; changed authenticated metadata and invalid envelopes are rejected. |
| T2 Authority | T1 | Enrollment, role, consent, authority generation and recipient keys are checked before enqueue and fetch. Suspended or revoked links fail closed. |
| T3 Queue and ACK | T2 | Opaque PostgreSQL queue, batched paginated fetch, configurable retention (72 hours by default), and idempotent per-recipient ACK. |
| T4 Android delivery | T3 | A live event is verified, decrypted and durably committed on Primary before sending ACK. |
| T5 Restart and sync | T4 | Restart, reconnect and lost ACK do not duplicate effects. An isolated sync trigger exercises the fetch path; push carries only a wake signal. |
| T6 Hub and action status | T4 | Primary re-encrypts for authorized Companion fixtures. An uncertain operation is queried by ID without retrying its effects. Offline commands are never queued. |
| T7 Acceptance | T5, T6 | Exact candidate gate, emulator evidence, delivery and verified scoped cleanup. |

The T1 canonical header/signature-input vectors, JVM Ed25519 tamper test and
envelope validation pass `ktlintCheck`, `detekt`, and pairing-core JVM Kover.
The Android HPKE adapter passed an API 37 instrumentation round trip, including
rejection of a wrong recipient key and modified ciphertext. This test uses an
isolated key pair.

## Envelope contract

JSON transports one recipient envelope at a time. The authenticated header
binds the schema version, message ID, sender, recipient, authority generation,
recipient key ID, expiry, payload purpose and the permission identifier. This
lets the server check current consent without decrypting the payload. IDs use canonical lowercase
UUIDs and the HPKE recipient key ID is the lowercase SHA-256 fingerprint of
its public-key bytes. Payload purpose is part of the authorization check;
payload content stays encrypted. An action payload carries an operation ID,
separate from its transport message ID.

Use HPKE base mode with X25519/HKDF-SHA-256 and AES-128-GCM, with the canonical
header as associated data. Ed25519 signs the canonical header plus the exact
encapsulated key and ciphertext bytes. Fields are length-prefixed; the header
and signature use distinct purpose labels. Base64url without padding is the
JSON representation for binary fields. Validate the version and the current
sender and recipient authority before using an envelope. The crypto adapters
must verify the signature before attempting decryption.

A valid unexpired envelope for a currently authorized recipient may be
committed once. Changing the recipient, purpose or expiry invalidates its
signature. A failed verification, failed decrypt or failed local commit must
never produce an ACK. Repeated downloads of an already committed message may
return the same ACK without applying its effects again.

## Delivery authority integration

Keep X25519 encryption keys separate from the Phase 3 Ed25519 keys. Bind a
recipient encryption key to the account generation and enrolled device using
that device's existing signing key. Obtain keys only from the current
directory, never from an incoming envelope. A consent category in metadata is
necessary for server routing; after decryption, the receiver must check that
the payload operation matches that category before applying it.

Serialize authorization checks and queue writes with the existing account
lock so a committed generation change, suspension, or consent withdrawal
cannot race a new authorized write. Recheck on fetch; possession of a queue
cursor or previously valid credential does not confer access. Preserve Phase
3 signed validity checks when adding refresh for long-lived links.

### T2 verification checkpoint

Android persists the X25519 secret under an Android Keystore wrapping key,
scoped by account, device, generation and signing-key identity. Explicit
Source removal clears its delivery recipient keys; account recovery uses a
different key slot. The recipient-key HTTP endpoint verifies the enrolled
signer and current authority before writing the public key and signature.

The local Gradle gate passed, including 23 PostgreSQL-backed server and
architecture tests. API 37 instrumentation passed all five tests, including
recipient key persistence across store recreation and generation isolation.
HTTP tests covered wrong signer, generation mismatch, suspension, removal,
credential role mismatch and revoked authority after OTP recovery.

On two API 37 emulators using an isolated, verified account and PostgreSQL,
the delivery controls registered both devices' signed recipient keys. Before
Primary registration, Source saw that the peer key was unavailable. After
Primary registration both devices verified the other's key against their
pairing proofs. PostgreSQL contained two distinct device bindings, each with
a public key and signature. PIN-confirmed suspension hid delivery controls
on Primary and, after a status refresh, Source; the HTTP regression also
rejects lookup for suspended and removed links.

The PostgreSQL queue authorizes Source enqueue and Primary fetch under the
existing account and link locks. Enqueue verifies the signed event against
the current device IDs, generation, recipient key and Source category
consent. Fetch filters by current consent and lifecycle revisions, so
withdrawing and regranting consent does not reveal earlier events.

Self-verification: the 24 server JVM tests passed, including PostgreSQL HTTP
scenarios that verified duplicate enqueue and cursor pagination, filtered
withdrawn events, denied suspended and removed links on both paths, and
denied old Source and Primary credentials after OTP recovery. A correctly
signed event for the replacement recipient with a stale generation was
rejected; the current generation was accepted. `ktlintCheck`, `detekt`,
server and pairing-core Kover gates, and `:apps:android:assembleDebug` passed.
Server Kover measured 1,501/1,555 executable lines overall and 134/134
changed executable production lines in this checkpoint.

### T3 verification checkpoint

The current Primary can acknowledge an event with
`POST /api/v1/delivery/queue/{challenge}/{message}/ack`. ACK uses the same
recipient, generation, consent and lifecycle scope as fetch. Fetch leaves
an item pending until ACK; a repeat ACK succeeds without changing its
original acknowledgement timestamp. The encrypted row remains until expiry
to prevent an identical enqueue retry from making it visible again.

The server rejects signed expiries beyond its configurable retention
window (`mirrorline.delivery.retention-hours`, default 72). Expired events
are excluded from fetch and ACK; an hourly cleanup deletes expired rows.

Self-verification: all 25 server JVM tests passed. The PostgreSQL HTTP ACK
regression covered repeated fetch before ACK, rejection of a Source and
unrelated Primary, repeated ACK, retransmission after ACK, expiry, cleanup
and replay denial after cleanup. `ktlintCheck`, `detekt`, both Kover gates and
Android debug assembly passed. Server Kover measured 1,520/1,574 executable
lines overall and 28/28 changed executable production lines in this checkpoint.

### T4 verification checkpoint

The Android debug flow can send a synthetic `view-status` event from Source
sharing settings and fetch it from Primary's linked Source screen. Source
commits the signed HPKE envelope to its SQLite outbox before submitting it.
Primary checks the verified pairing identities, generation, Ed25519
signature, recipient key and decrypted event category, then commits the
status and envelope to SQLite before calling ACK. A repeated envelope for
the same message does not insert a second inbox record.

Self-verification used `MirrorLine306Source` and `MirrorLine306Primary`
(API 37, `emulator-5564` and `emulator-5566`), the isolated `mirrorline-306-db`
PostgreSQL fixture and the Android debug APK with SHA-256
`d451491519618caf25863b9d4e8b378355f25bbfc69ccf3a1c361df1936efe38`.
Only `view-status` consent was enabled. PostgreSQL started with no delivery
rows. Temporary fixture triggers rejected enqueue and then ACK; both
triggers and the fixture function were removed after verification.

| Check | Expected and observed |
| --- | --- |
| Enqueue failure | PostgreSQL had zero rows; reopening Source's SQLite database after force-stop showed one encrypted outbox row. |
| Source retry | The same message ID reached PostgreSQL, the stored envelope did not contain the fixture plaintext, and ACK was absent. |
| ACK failure | PostgreSQL still had no ACK; reopening Primary's SQLite database after force-stop showed exactly one inbox record with the same ID and decoded status. |
| Primary retry | The same event was ACKed, the durable inbox still had one row, the following sync was empty and the Source outbox was empty. |

`ktlintCheck`, `detekt`, pairing-core and server Kover gates, Android debug
assembly and Android test APK assembly passed. The local check finished
with 23 pairing-core JVM tests and 25 server JVM tests passing. The
pairing-core test rejects a status payload under a different signed
category or purpose. `adb -s emulator-5566 shell am instrument -w
io.github.yildizib.mirrorline.test/androidx.test.runner.AndroidJUnitRunner`
reported `OK (5 tests)`. The PostgreSQL fault demonstrates a failed ACK
write; it does not simulate loss of a successful ACK response or exercise
a push wake.

### T5 successful ACK response-loss checkpoint

Self-verification used candidate `c8a44e29e3a06ecbde78757fd602c9ff5d4911d7`,
the same debug APK as T4 and the two API 37 Android emulators. Source
sent a fresh encrypted status event. A loopback relay on the fixture API
port forwarded Primary's ACK to the unmodified server, read HTTP `204`,
then closed the emulator connection without sending any response bytes.
Primary reported that sync was unavailable. An independent PostgreSQL
query showed the ACK was committed, and reopening Primary's SQLite
database after force-stop showed exactly one record for the tested event.

With the relay disconnected, Primary could not refresh its Source links.
After restoring a direct connection to the fixture server, the normal
**Sync encrypted delivery** control reported **No pending device status**.
The PostgreSQL ACK timestamp matched exactly before and after sync,
there were zero pending queue rows, and all four existing SQLite rows
matched byte-for-byte, with exactly one row for the tested event.

The temporary relay and its backend listener were removed; the original
local fixture port was restored. This verifies reconnect through the
manual sync trigger. An isolated automatic wake and push payload
verification remain open.
