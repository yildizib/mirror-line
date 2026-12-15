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

### T5 isolated automatic wake checkpoint

The Android debug fixture accepts the `io.github.yildizib.mirrorline.debug.DELIVERY_WAKE`
broadcast only from a sender with `android.permission.DUMP` and only when
there are no extras. The collector receives `Unit`; the signed-in Primary
lists its own active links and uses the same verified receive path as manual
sync. The fixture is active only when `files/delivery-fixture.crt` is
provisioned in the debug app's private storage. That certificate is the
only trust anchor for its queue connections to `https://10.0.2.2:18443`;
normal HTTPS hostname validation remains enabled. The release APK does not
contain the debug wake action.

Self-verification used the T4 Source and Primary API 37 emulators and a
temporary TLS listener with an IP SAN for `10.0.2.2`. The listener forwarded
queue requests to the existing loopback PostgreSQL-backed fixture; it
recorded methods, status codes and negotiated TLS versions without logging
credentials or payloads. The Android debug APK SHA-256 was
`02e6b56d79fcda6b9c90785fecfdcf06428f744dd15ffc0b004e2708b2ccfd1e`.
After provisioning the fixture certificate and launching the signed-in
Primary on its home screen, the following commands exercised the boundary:

```sh
adb -s emulator-5566 shell am broadcast --receiver-foreground \
  -a io.github.yildizib.mirrorline.debug.DELIVERY_WAKE \
  -p io.github.yildizib.mirrorline --es event fixture-payload-must-be-rejected
adb -s emulator-5566 shell am broadcast --receiver-foreground \
  -a io.github.yildizib.mirrorline.debug.DELIVERY_WAKE \
  -p io.github.yildizib.mirrorline
```

| Check | Observed |
| --- | --- |
| Source queues a fresh event | HTTPS `POST` returned `202` over TLS 1.2. Primary had made no queue request. |
| Broadcast includes an event extra | No HTTPS queue request; the event remained pending in PostgreSQL. |
| Empty broadcast on Primary home | HTTPS fetch `200` and ACK `204`, both TLS 1.2, without pressing manual sync. SQLite held one record for the event. |
| Repeat after force-stopping and reopening Primary | HTTPS fetch `200`, no second ACK, original ACK timestamp unchanged, zero pending events, and SQLite remained at five rows with exactly one for the tested event. |

Local checks passed: `ktlintCheck`, `detekt`, both Kover gates, 23
pairing-core and 25 server JVM tests, debug and release builds, and
`OK (5 tests)` in API 37 instrumentation. The temporary TLS listener, key
and app-private certificates were removed. This evidence covers the isolated
wake signal and HTTPS queue transport; it does not exercise an FCM provider
or a wake when the debug app has no active Primary session.

### T6 Companion forwarding checkpoint

Self-verification used the API 37 Source and Primary fixtures
(`emulator-5564`, `emulator-5566`) and a separate, task-owned API 37
`MirrorLine306Companion` (`emulator-5570`). Source sent a fresh status
event through the normal app flow. Primary verified it, committed it to
SQLite and ACKed it on the PostgreSQL queue. The Companion instrumentation
fixture then read that exact committed Primary envelope.

The fixture provisioned the Primary identity and a possession-signed
Companion recipient binding through ADB. Primary resolved the live link,
verified the Source's signed consent and reverified the inbox envelope
before applying the Companion grant. Missing or suspended grants, a
stale grant revision, and absent Source permission all denied
forwarding. The authorized outgoing envelope retained the logical event
ID, had Primary as sender and Companion as recipient, and its HPKE
ciphertext differed from the Source envelope. Only the signed, sealed
envelope was copied to the Companion fixture for delivery.

`CompanionDeliveryFixtureTest#runCompanionFixture` passed its five
instrumentation invocations: `primary` on Primary, `companion` on the
Companion, `forward` on Primary with the PostgreSQL event `messageId`,
then `receive` on the Companion with `expectedBefore` values `0` and `1`.
The Companion rejected tampered ciphertext, verified Primary's
signature, decrypted the valid status and durably committed it. After
force-stop and replay of the same wire envelope, its SQLite record count
remained exactly one and both its receipt and the Primary inbox were
unchanged. Self-checks also passed `ktlintCheck`, `detekt`, both Kover
gates, 23 pairing-core and 25 server JVM tests, and debug and test APK
assembly. The default Android instrumentation run passed its five normal
tests and skipped the external fixture stage, as expected. Test APK SHA-256:
`589c59dfbe588c915d2de9ac136054229b4036ac535fe22c965c3c4e2c63ef30`.

The instrumentation stages take `-e companionFixture <stage>` with the
normal AndroidJUnitRunner. Copy `phase4-companion-primary.json` from
Primary to Companion before `companion`, then
`phase4-companion-recipient.json` back to Primary before `forward`.
Deliver `phase4-companion-envelope.json` to the Companion before
`receive`. All three fixture files use the respective app's private
`files` directory. This is an instrumented local Companion client; it
does not add public Companion enrollment or server routing. Action
status lookup remains open.

### T6 uncertain action status checkpoint

Self-verification used `OperationStatusFixtureTest` with a loopback HTTP
Source and a synthetic append-only effect log. Source received one action
request, recorded its effect, and closed the connection without returning
response headers. Primary observed an uncertain result. The first status
query returned `503`; the next two returned completed.

The fixture independently asserted the complete request trace:
`POST`, `GET`, `GET`, `GET`, all with the same `operationId`. The effect log
contained exactly one entry both immediately after the lost response and
after the final query. Source records every submission in this fixture,
so server deduplication cannot hide an accidental resubmission. The
listener and effect log are cleaned up by the test.

`ktlintCheck`, `detekt`, `:apps:pairing-core:jvmTest` and
`:apps:pairing-core:koverVerify` passed; all 24 pairing-core JVM tests
passed. This is an isolated protocol fixture using a synthetic effect.
It does not expose an Android action endpoint, execute SMS or other
external actions, or exercise queuing from an offline client.

### T6 offline command checkpoint

Self-verification used two regressions. The JVM action fixture stopped
the Source listener before Primary attempted a command. The connection
was refused, the result was `Offline`, and the synthetic effect log was
empty. After rebinding Source to the same loopback port, a lookup of
the same `operationId` returned `Unknown`. Source saw exactly one `GET`,
zero `POST` requests and zero effect records. The test uses the same
Primary fixture instance across the disconnection.

The PostgreSQL HTTP regression enrolled both devices, registered their
recipient keys and granted Source consent for the action category.
The server rejected the signed Primary-to-Source command with `403`.
It also rejected an action envelope in the otherwise authorized
Source-to-Primary event route. Fetch before a fresh status event was
empty; the fresh event was accepted and fetched, while a direct SQL
query found zero rows for the rejected command's message ID. No action
handler or operating-system side effect was used.

`ktlintCheck`, `detekt`, pairing-core and server Kover gates passed.
All 25 pairing-core JVM tests and all 26 server JVM tests passed.

### T7 exact-candidate verification

Self-review and local verification were performed by one agent.

- Candidate: `d27777b8ffa1046e1f1b2dbe79b6ac0402ad6fc4`.
- Target `origin/develop` and merge base:
  `bd5a3dddccc572afdf1eb01e781a4ac0f054cb08`.
- Environment: macOS 27.2.1 arm64, Microsoft OpenJDK 21.0.12.1,
  Gradle 9.7.1 and Colima Docker 29.5.2.
- `tools/qa/verify --candidate <candidate> --base <base> --evidence <external-directory>`
  ran from a clean detached checkout. Whitespace, Java, Gradle,
  quality, and build-and-test all returned exit code 0; `source_unchanged`
  was `true`.
- The local Git directory retains the manifest, command logs, coverage
  XMLs and Android instrumentation evidence under
  `qa-evidence/306-d27777b8ffa1046e1f1b2dbe79b6ac0402ad6fc4/`.
  Manifest SHA-256:
  `9b3f9c0fffc1bfb1a0e4c62b0403aa60e82edeb6794e20e097069cc5815f0107`.

| JVM module | Tests passed | Overall executable lines | Changed executable lines |
| --- | ---: | ---: | ---: |
| Server (including PostgreSQL and architecture) | 26 | 1,520/1,574 | 234/235 |
| Account core | 22 | 206/206 | No changed executable lines |
| Pairing core | 25 | 274/280 | 71/74 |

The changed `PairingRepositories.kt` interface declaration has no
executable Kover record. JVM coverage does not measure the changed
Android app or Compose client code; the emulator walkthroughs and
instrumentation are the evidence for those paths.

| Exact detached artifact | SHA-256 |
| --- | --- |
| Android debug APK | `413c037c5df9329bab35f4de6fb6024529b8036227ee10f3f267bbcd0af9a625` |
| Server boot JAR | `f564ddd1f0d985cd163099619950c5fa2289277061b982b795f027e76212f5af` |
| Android instrumentation APK | `cf8a88de717e44b5af99a72939ab29590fc831a9ed0e589a428fc1ea18441a4e` |

The detached debug and instrumentation APK builds were installed on
`MirrorLine306Source` and `MirrorLine306Primary` (API 37). Five normal
instrumentation tests passed on each; the separately scripted Companion
fixture was skipped as designed. Every ZIP member in both detached APKs
matched the corresponding previously exercised APK, although the full
archive hashes differed. Production sources are unchanged since the
isolated HTTPS wake walkthrough. The server artifact hash matches the
JAR used in the earlier live checks.

### Phase 4 acceptance

**T7 local gate: PASS.** Phase 4 is accepted for Android delivery with
the isolated wake fixture. The fixture demonstrated a data-free signal,
HTTPS fetch and ACK, and one durable receipt after repeat wake and
reconnect. Live FCM integration and provider validation are tracked in
[#307](https://github.com/yildizib/mirror-line/issues/307), independently
of Phase 5 Android SMS. Physical validation remains in Phase 11.
