# LAN to server product-path inventory (#198 B2)

This maps the current project-local production paths, not physical parity. No
legacy pairing, records or queue migration is planned. Do not remove LAN until
B1's #196 independent-network physical parity and #195 UI gates are met.

| LAN operation and direction | Current producer and consumer | Server equivalent and gap |
| --- | --- | --- |
| `call_incoming`, `call_status`, `call_info`: Source → Main | `features/calls/facade/call_facade.dart` and `features/sync/facade/message_router.dart` | Encrypted mailbox transport exists and strict v1 observation/status/info DTOs are unwired foundations. No production call payload integration, call-specific consent or delivery exists. |
| `call_rejected`: Main → Source | Call actions service → sync facade → call facade/native telephony | An unwired proposed command DTO exists, but no authorized server command or safe external-action execution. Freshness, role, consent, target and durable uncertain-result handling remain necessary. |
| `sms_incoming`, `sms_status`: Source → Main | SMS facade and legacy router | No typed server SMS event/status or authorized production integration. |
| `sms_outgoing`: Main → Source | SMS actions service → legacy router → SMS facade/native send | An unwired DTO and pure admission policy check explicit trusted context and caller-supplied freshness; no real consent source, server command integration or durable external-action claim/recovery exists. Never silently send twice after uncertain outcome. |
| `notification_mirrored`: Source → Main | Notification facade and legacy router | `RelayNotificationPayload` and explicitly consented foreground `NotificationRelayCoordinator` support a selected-app encrypted path. It is not background/full-parity evidence. |
| `notification_removed`: legacy Source → Main | The native listener only clears its local dedup cache and does not forward removals; the legacy router still accepts this type, and both native and received removal handlers intentionally keep history. See `android/app/src/main/kotlin/io/github/yildizib/mirrorline/notifications/MirrorLineNotificationListener.kt`, `features/sync/facade/message_router.dart` and `features/notifications/facade/notification_facade.dart` (issue #59). | No active product equivalent is needed: preserve history. Remove the obsolete no-op LAN route with legacy transport in B9; no server removal DTO or deletion behavior is implied. |
| Pairing handshake and discovery | Pairing facade/dispatch, UDP discovery and socket manager | Server pairing gateway/facade and compared trust exist; the former LAN transport remains live. |
| ACK, ping/pong and queue | LAN socket protocol and `LegacyOutboundFacade`/sync queue | Server mailbox uses a different signed opaque envelope, recipient pull/ACK and replay retention; these are not equivalent transport control frames. |

Server `RelayAdmissionFacade` verifies signed metadata, same-account active
paired devices and key versions while storing opaque ciphertext. It cannot
inspect product payloads or infer consent. Mobile `EncryptedRelayFacade` and
key lifecycle facades provide cryptography and replay foundations, not an
implicit grant for each product operation. Current notification foreground
consent must not be reused as call/SMS consent. Freshness, trusted session,
role, target, explicit purpose-specific consent and capability must be checked
from trusted context before a product event or command is accepted.

The call observation v1 domain policy is intentionally unwired. It neither
sends or receives events nor authorizes call rejection, SMS or any OS action.
The sender/receiver freshness window and real consent/capability sources must
be selected and wired in later work. Production push and physical evidence
remain separate #197 and #196 gates.

## B5 observation persistence boundary

Current `call_event` and `sms_message` tables lack account/device owner columns,
and their DAOs replace an existing row with the same global ID. Their read
methods are unscoped. The deterministic
`apps/mobile/test/features/sync/base/legacy_observation_storage_boundary_test.dart`
characterizes both properties; it does not simulate account authentication.
Consequently these legacy DAOs must not be used as the commit target for
server observations merely by routing a decrypted envelope to the LAN handler.

The notification path is narrower: `SyncPersistenceDao.completeNotificationInbox`
commits an owner-scoped notification and replay tombstone in one SQLite
transaction, with session checks around commit; the mailbox ACK follows commit.
Generic `EncryptedRelayFacade.pullNext` instead durably claims an external
dispatch and records uncertain outcomes, and is not an atomic history insert.

A v13 foundation now creates separate, initially empty call and SMS relay
observation tables without moving or altering legacy history. An unwired DAO
primitive scopes reads by owner account/device and commits the encrypted
projection and replay tombstone together. It has no mailbox ACK or product
dispatch. Schema upgrade and scoped/rollback tests cover the storage boundary.
The DAO provides an unwired encrypt-and-commit entry point using the local
database key, with a real encrypt/decrypt and withdrawal rollback test. Its
lower-level ciphertext entry point checks only the format marker, which is not
proof of cryptographic validity. A future trusted caller must validate and
authorize product data before admission.
The DAO provides bounded keyset reads and explicit owner-scoped projection
retention/clear. Existing notification-only scoped history and legacy global
history operations do not count or delete projections; their user-facing
scope has not been expanded. Explicit full-device reset removes projections.

`EncryptedRelayFacade.enqueue` requires a supplied call/SMS authorization hook;
`flushOutbox` requires it for the reserved types it sends, including at the
send request boundary. A queued row can still have no expiry before server
receipt. These hooks do not themselves supply real consent, session generation
or freshness.
A purpose-specific coordinator must bind the current session
generation, role, target, trusted peer, separate consent and capability, with
bounded freshness at both admission and every send/retry attempt.
An unwired captured-lease and single-message guard now fence purpose, target,
expiry and the specific captured grant. An unwired exact observation lookup
and single-row flush now fence account, sender, recipient, type and message ID;
the caller must provide and maintain its guard. An unwired Source outbox Service
registers only newly enqueued IDs with their captured lease in memory; restart
does not attach a new grant to orphaned rows. A synchronous in-memory captured
lease/deadline fence runs within the outbox transaction; it does not perform
network, OS or account resolution and does not make consent/session changes
fully atomic. An unwired, guarded local cleanup removes at most 100 matching
outbox rows per call, using local admission age (10 minutes for call, 24 hours
for SMS) and retaining replay digests. New tombstones use local cleanup time
for the existing eight-day replay retention; this is not a server receipt.
Clock rollback can delay cleanup. Cleanup is not coordinated atomically with
an in-flight POST, and already server-accepted envelopes are not recalled.
Targeted observation flush and cleanup for the same owner are now serialized
within one Dart isolate, including separate facade instances; same-owner
callback reentry fails fast. Generic outbox flush, other isolates/processes,
automatic cleanup and production lifecycle coordination remain open.
Generic outbox flush now skips the two exact incoming observation types even
with caller authorization, so these rows use the targeted guarded path. Other
call/SMS command and status types retain their existing guarded generic path.
The native incoming SMS Facade now exposes a record-only entry that preserves
the existing local SQLite history and returns the typed saved event without
dispatch. Its existing native entry still records and then sends one LAN
payload. Server transport selection and lifecycle composition are not wired.

Unwired Source call and SMS observation Services now provide explicit
server-only record-then-enqueue paths using the captured purpose lease, with
exact-message retry and no LAN fallback on failure. Local recording may already
have succeeded if enqueue fails. Call support is ringing only; status and
caller-info parity, native event selection and production lifecycle/provider
composition remain open. These adapters do not establish physical delivery.

Before inbound observation wiring, scoped history UI and account-transition
behavior still need integration.
An unwired single-message typed observation processor verifies/decrypts,
requires caller-supplied current authorization, commits encrypted local data
and replay evidence atomically, and ACKs only after accepted/idempotent commit.
Its opaque scan token binds the mailbox receipt to the scanned envelope and
originating facade; callers cannot supply a replacement receipt to the processor.
The focused fixture uses real two-client keys and simulated HTTP mailbox;
it does not establish physical delivery or real consent. Generic
`pullNext` skips all `mirrorline.call.*` and `mirrorline.sms.*` types before claim,
dispatch or ACK, including unknown future versions. An unwired,
single-page scan returns unverified opaque tokens and its continuation.
An unwired bounded coordinator connects it to the v14 owner-scoped cursor:
each page advances by guarded revision compare-and-set only after its relevant
observations commit and ACK. Tests include a full unrelated page followed by an
observation, lost ACK/restart, cursor conflicts and cycles within one run.
Resetting a cursor retains its revision. A destructive database reset restarts
revision, so a caller must fence its captured session generation. Cycle checks
are invocation-local; cycles spanning bounded invocations remain unresolved.
The production Source purpose resolver captures an opaque authenticated-session
fence and synchronously withdraws leases on local account invalidation. The
native server event route remains unwired; remote role changes are not instantly
observed.
The #256 foreground lease is local to Source; Main cannot treat it as proof of
remote current consent. Production polling requires an explicit bounded
Source-purpose assertion and Main's own trust, session and freshness checks.
Already accepted envelopes are not implicitly recalled by withdrawing a lease.
Event updates must be distinguished from new events. A trusted facade must
decrypt and validate product data, encrypt local fields, and check current
purpose-specific consent, session, role, trust, capability and freshness before
the DAO transaction; ACK follows only an accepted or idempotent commit.
Legacy history and identity stay intact without implicit migration or reset.

The unwired call status and information DTOs also require canonical JSON, a
Source-signed call-observation purpose and a deadline within 10 minutes of
observation. No production sender or receiver handles them, so this does not
establish status or caller-info parity. The guarded Source outbox accepts status
and info under the call-observation lease, applies call retention and excludes
them from generic flush. It does not connect native events or receive updates.
The prelaunch DTO schema requires incoming sequence 0 and explicit status/info
sequences from 1 through 2147483647, with strict canonical decoding.
Locally verified, unwired Source admission adds a v15 per-owner/Source/peer counter
keyed by a local-key HMAC of the call scope. It admits the counter and encrypted
outbox row in one synchronously guarded SQLite transaction, with bounded
contention retries; generic enqueue rejects these call types. Production
lifecycle integration remains open; exact-head CI on `336d40b` passed 8/8. Before
launch, add a Main-side scoped call index and bounded encrypted pending updates
for updates arriving before incoming. Define a
deterministic per-field/status merge with terminal-state rules, and commit the
merge and replay evidence together under session fencing before ACK. Verify
reordering, retries and physical-device behavior before claiming parity.

An unwired Main status/info scan and staging Facade verifies signed ciphertext,
canonical payload, caller-provided role/trust policy and session/freshness
fences before encrypted pending admission. It neither ACKs nor advances a
cursor. Delegated mobile QA passed; exact-head CI, retention, late conflicting
updates, production receive and physical parity remain open. A Source-signed
purpose does not prove current remote consent.

The unwired Main projection now captures checkpoint, index, incoming history
and pending rows in one SQLite transaction. It validates the checkpoint and
continues with contiguous pending updates; without one it retains the existing
incoming-based fold. Delegated mobile QA passed; exact-head CI is pending.
Writer, compaction, pending deletion, replay and production ACK remain open.

An unwired v18 reader validates an exact checkpoint and its linked incoming
history from one SQLite snapshot, then restores immutable fold state. Delegated
mobile QA passed; the caller owns asynchronous role/trust checks. Consumed-proof
retention has no timestamp or bound yet, and owner purge must coordinate
checkpoint, index and history. Writer, compaction, replay, ACK/cursor, UI and
production/LAN integration remain open; exact-head CI is pending.

Unwired Main staging can recognize a matching synthetic v18 consumed proof as
idempotent after validating encrypted scope and checkpoint/incoming bindings,
then comparing the captured rows inside its guarded transaction. Delegated QA
passed; no compaction writer or pending deletion creates those proofs yet.
ACK/cursor, retention, owner purge and production routing remain open, and
exact-head CI is pending.

An unwired Main compaction Facade validates a single scoped snapshot, folds
contiguous updates and encrypts checkpoint and consumed proofs before the Base
CAS transaction. Pending tokens are checked against the callId-derived token.
The caller supplies async role/trust authorization and a synchronous session
fence; `compactedPolicyChanged` reports a policy loss observed after commit.
Remote revocation is not atomic with SQLite. The 1,024-proof owner cap applies
backpressure without eviction. Delegated QA passed; ACK/cursor, UI/native/LAN,
production, retention, owner purge and exact-head CI remain open.

An unwired Base compaction transaction now verifies exact captured rows and
atomically inserts consumed proofs, writes a checkpoint and removes selected
pending rows. Its 1,024-proof owner cap applies backpressure without eviction.
Base validates ciphertext format only; the unwired Facade above validates
encrypted metadata and fold first. Delegated QA passed; exact-head CI,
ACK/cursor, production routing, retention and coordinated owner purge remain open.

The additive v18 schema supplies scoped Main checkpoint and consumed-message
proof tables with separate canonical wrappers; delegated mobile QA passed.
The schema itself does not enforce encryption; local crypto is tested separately.
No writer, compaction, replay integration, owner purge, retention, ACK,
cursor or production/LAN wiring is supplied. Exact-head CI remains pending.

An unwired pure incremental call fold can advance an immutable state through
contiguous bounded batches; delegated mobile QA passed. It does not persist a
checkpoint or supply authenticated scope, replay evidence, compaction or ACK;
exact-head CI and production/physical validation remain open.

An unwired read-only Main projection of indexed incoming calls and matching
pending updates passed delegated mobile QA; exact-head CI remains open. The
caller owns role/trust checks; this adds no receive, ACK, UI or native wiring.
Index, history and pending rows are now captured in one SQLite transaction;
remote trust, retention and production drain policy remain separate work.

An unwired scoped pending-call Facade reader and extended digest/creation-time
ciphertext binding passed delegated mobile QA; exact-head CI remains open. It
validates the entire snapshot under a synchronous session fence; the caller
still owns role/trust checks.
No receive, merge, ACK, UI or native integration is supplied.

An unwired local pending-update wrapper binds encrypted call status/info to
scope, token, message metadata and canonical payload before SQLite staging;
delegated mobile QA passed. It adds no receive, merge or ACK path. Callers
must derive the token and validate decrypted metadata against the stored row.

An unwired Main call scope token has been added for a future local index; its
purpose-separated keyed derivation passed local mobile QA. It adds no index,
receive path, or call parity. Exact-head CI remains open.

An unwired Main fold change rejects update snapshots with gaps in the Source
sequence prefix; delegated mobile QA passed. This does not decide durable
pending storage or mailbox ACK policy.

An unwired, locally verified pure Main call update fold handles a complete
supplied snapshot of at most 64 updates, ordered by Source sequence. Exact
duplicates are harmless;
conflicting payloads at one sequence and invalid status transitions fail. Null
info fields retain the corresponding current value. This bound is not a
lifetime or compaction policy. The fold does not authenticate, persist, receive
or ACK updates and has no native or UI wiring. Durable gap staging, late
contradictions and compaction remain open. The initial fold head passed CI 8/8;
the new gap rule awaits exact-head CI.

The unwired incoming call/SMS observation DTOs carry a Source-signed purpose
declaration and bounded expiry (10 minutes for calls, 24 hours for SMS).
Their v1 wire shape was revised before any production sender or receiver was
connected; no old observation format is accepted or migrated. Incoming payloads
require the app encoder's exact compact JSON byte representation, rejecting
duplicate keys, whitespace and alternative escapes. A future non-Dart sender
must produce the same representation or introduce an explicit new version.
The receiver rejects an event more than five minutes ahead of the server receipt
and checks expiry before commit and ACK. A Source declaration is not proof of a
real grant or current remote consent; Source Service enforcement is still needed.
Main must validate its own session, roles and trusted sender. Withdrawal prevents
future authorized sends but does not recall an envelope already accepted by the
server; the recipient may process it within its signed validity window.

An unwired Main observation policy now captures an opaque account-session
fence and rechecks Main/Source device roles and trusted sender before handling
observations. Its signed purpose is only a Source declaration; it does not
prove live remote consent. No production mailbox polling is enabled by it.
An explicit, unwired Main `checkNow` Service now composes the policy with the
bounded Facade coordinator. It holds the provider lifetime, captures a fresh
session fence per invocation, rejects concurrent scans for the same owner and
returns distinct completion/continuation/reset/superseded states. No UI or
background caller invokes it. The current authorization callback can perform
network role/key checks before and after encrypted projection, while the
projection SQLite transaction uses only a captured synchronous session and
deadline fence. This does not atomically detect a remote role/trust revocation.
The observation cursor CAS/reset performs network-capable authorization before
DAO admission and repeats it after mutation. Its SQLite transaction uses only
the captured synchronous session fence, while revision CAS rejects a concurrent
advance during the precheck. This does not atomically detect remote role/trust
revocation. Call and SMS pages are consumed together, so both
scoped histories need a truthful presentation path before user-visible receive.

Unwired read-only Main call and SMS history Facades and Services can page their
separate owner-scoped projections under opaque session fences and an active
Main role. A Facade-internal shared reader applies the common session, role,
owner and ciphertext checks; public call and SMS types remain separate. These
records do not join legacy action-bearing call groups or SMS reply threads.
The prelaunch local encrypted projection wraps each call/SMS payload with its
owner, Source, message ID, type and observed time; the reader rejects row
mismatch, wrong-table type or swapped ciphertext. This changes no wire DTO or
schema and needs no migration.
An unwired UI-service now maps these pages into separate read-only call and
SMS lists. Missing Service dependencies fail closed, and explicit clear
invalidates pending results and clears both lists. A local account mutation stream
now automatically clears the lists and invalidates pending results. The provider
still has no UI consumer, and remote role changes are not instantly observed.
The Service composition supplies session-bound readers through Facade providers
that own DAO and key dependencies. Disposing the provider does not invalidate a
captured reader while its authenticated session remains active.
Route, visible status and receive wiring remain open. Physical-device acceptance
remains a separate gate.

The unwired v16 Main pending-update primitive locally passed QA and stages
encrypted updates
with replay evidence atomically, limited to 64 per call and 1024 per owner.
Authenticated freshness and encrypted-wrapper binding remain caller duties.
Pending rows are not automatically evicted; retention and scoped owner purge
are open. Future draining must preserve replay idempotence after pending
removal. Full reset clears them. This primitive does not wire receive, merge,
ACK, UI, native behavior, or establish physical-device parity. Exact-head CI
on `7002297` passed 8/8.

The unwired v17 indexed incoming-call path derives a Main-local opaque token
and commits encrypted history, the scoped index and replay evidence together.
It does not wire receive, pending merge, ACK, UI or native behavior; index
retention and scoped owner purge remain open. Delegated local mobile QA passed;
exact-head CI remains open.
