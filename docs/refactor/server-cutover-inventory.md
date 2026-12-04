# LAN to server product-path inventory (#198 B2)

This maps the current project-local production paths, not physical parity. No
legacy pairing, records or queue migration is planned. Do not remove LAN until
B1's #196 independent-network physical parity and #195 UI gates are met.

| LAN operation and direction | Current producer and consumer | Server equivalent and gap |
| --- | --- | --- |
| `call_incoming`, `call_status`, `call_info`: Source → Main | `features/calls/facade/call_facade.dart` and `features/sync/facade/message_router.dart` | Encrypted mailbox transport exists and strict v1 observation/status/info DTOs are unwired foundations. No production call payload integration, call-specific consent or delivery exists. |
| `call_rejected`: Main → Source | Call actions service → sync facade → call facade/native telephony | An unwired proposed command DTO exists, but no authorized server command or safe external-action execution. Freshness, role, consent, target and durable uncertain-result handling remain necessary. |
| `sms_incoming`, `sms_status`: Source → Main | SMS facade and legacy router | Typed SMS observations, a selected Source server dispatcher and in-progress foreground native ingress exist; Main receive/UI integration and physical parity remain open. |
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
payload. The selected server dispatcher uses the record-only seam, but native
ingress still depends on the legacy lifecycle as described below.

Source call and SMS observation Services provide explicit server-only
record-then-enqueue paths using the captured purpose lease, with
exact-message retry and no LAN fallback on failure. Local recording may already
have succeeded if enqueue fails. Call support is ringing only; call status and
caller-info parity and production lifecycle integration remain open. These
adapters do not establish physical delivery.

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
selected Source SMS event branch and foreground Android receiver acquisition are
being integrated as described below; remote role changes are not instantly
observed.
The Source permissions UI now exposes an account/device-scoped persistent
legacy/server SMS choice separately from the foreground SMS-purpose grant. The
selected server dispatcher, when a current lease is available, records once,
admits an encrypted outbox envelope and attempts its targeted POST without LAN
fallback.
Unreadable selection or account state intentionally blocks even legacy SMS
forwarding while the legacy peer has no account/device owner binding. Otherwise
an account switch could send the new account's SMS to the previous account's LAN
peer. No legacy-user data migration is introduced. The obsolete LAN queue is to
be retired safely after the #195 UI and #196 physical parity gates, without
migrating queued work. Recording can succeed despite failed admission or POST;
server acceptance is not Main delivery.
CI run 47091785879 passed all eight jobs at `8d78575` for the then-current UI
and selected route. Run 47095117700 passed 8/8 at `42d97ab`, including the
cross-instance work.

The in-progress foreground server SMS path has app-lifecycle Dart ingress and
an Android process receiver with epoch-scoped server acquisition and stale
event/stop checks. Legacy SMS selection guards prevent new legacy sends when
server is selected; already queued or in-flight work cannot be recalled by a
selection change. Focused local Dart and Android JVM tests exercise these
boundaries; physical proof remains pending. CI at `5e4b266`
reported 1,699 passed, zero skipped and 91.0867% aggregate coverage, but the
quality gate failed because declaration-only `source_sms_transport.dart` was
missing from source evidence. Exact-head run 47091785879 at `8d78575` passed
all eight jobs with 1,710 mobile tests passed, zero skipped, 91.098074%
aggregate coverage, no missing sources and `collection_complete=true`. At
`42d97ab`, run 47095117700 passed 8/8, including Android JVM and release APK;
mobile QA recorded 1,716 passed, zero skipped, 91.113563% aggregate coverage,
no missing sources and `collection_complete=true`. Recovery from a new Dart
engine in the same Android process, LAN retirement and physical proof remain
open. Foreground consent
withdrawal, uncertain POSTs, restart/retry authority, Main receive/history UI
and #196 physical parity remain open. Preference writes and session changes are
not atomic. No automatic retry or background consent is implied.

The #256 foreground lease is local to Source; Main cannot treat it as proof of
remote current consent. Production polling requires an explicit bounded
Source-purpose assertion and Main's own trust, session and freshness checks.
Already accepted envelopes are not implicitly recalled by withdrawing a lease.
Event updates must be distinguished from new events. A trusted facade must
decrypt and validate product data, encrypt local fields, and check current
purpose-specific consent, session, role, trust, capability and freshness before
the DAO transaction; ACK follows only an accepted or idempotent commit.
Legacy history and identity stay intact without implicit migration or reset.

The unwired call status and information DTOs use canonical JSON, a
Source-signed call-observation purpose and a deadline within ten minutes of
observation. Incoming sequence is zero; status/info use sequences 1 through
2147483647. The Source outbox captures a call-observation lease, allocates a
scoped v15 sequence and atomically stores the encrypted envelope with bounded
contention retries. Generic enqueue rejects these call types. Native lifecycle
integration is not wired; exact-head CI on `336d40b` passed 8/8.

On Main, unwired scan/stage Facades validate signed ciphertext, canonical
payload, caller-provided role/trust policy and session/freshness fences before
admitting encrypted pending updates. A Source-signed purpose does not prove
current remote consent. Pending staging alone neither grants ACK nor advances
a cursor. The v17 index binds incoming encrypted history to a local keyed call
scope; v18 provides scoped checkpoint and per-message consumed-proof tables.
The schema itself permits placeholder text and does not enforce encryption;
the canonical metadata wrappers and local encryption are tested separately.

The read-only projection captures index, incoming history, checkpoint and
pending rows in one SQLite transaction. It validates the captured ciphertext
and folds contiguous Source sequences, continuing from a checkpoint when one
exists. An unwired compaction Facade validates the entire snapshot and selects the
longest contiguous pending prefix after the checkpoint. It reports an empty
prefix as `blockedGap` and a committed prefix with later gaps as
`compactedWithGap`, leaving higher pending rows untouched. It creates bound
encrypted checkpoint/proofs; a guarded Base transaction compares exact rows,
updates the checkpoint and removes only selected pending rows. The Base
primitive checks ciphertext format, not its metadata or fold correctness; its
Facade supplies those checks. The 1,024 consumed-proof owner cap applies
backpressure without eviction. The caller supplies async role/trust policy and
a synchronous session fence. `compactedPolicyChanged` reports policy loss
observed after commit; remote revocation is not atomic with SQLite.

An unwired staging variant returns an opaque Facade-owned call routing scope
only after accepted or idempotent durable staging and a post-commit policy and
session check. Resolution checks the original Facade, owner, captured fence and
expiry. A caller must supply a session-bound fence: callback identity alone
cannot establish an account epoch. The scope grants no ACK, compaction or cursor
authority. Delegated QA passed; production coordination remains open.

An unwired single-scope compaction Service resolves that routing scope through
its originating Facade, then delegates to the compaction Facade using current
owner/Main/Source policy and the captured session fence. Compaction outcomes,
including gaps, backpressure and post-commit policy change, remain explicit;
this operation does not ACK or advance a cursor. Delegated mobile QA passed;
production scheduling and mixed-mailbox coordination remain open.

An unwired exact ACK Facade verifies a scanned update's signed DTO, current
caller policy and exact durable consumed proof, checkpoint, incoming history and
replay tombstone before requesting ACK. Pending alone cannot authorize ACK;
lost ACK can be retried with retained proof. Staging rejects a different message
ID attempting to reuse a consumed or checkpointed sequence. Delegated mobile
QA passed for these individual slices; their latest exact-head CI is pending.

An unwired Service selects one status/info item from a fresh unified scan and
uses that Facade's exact consumed-proof ACK path. Unrelated items do not grant
page-completion or cursor authority. Session and caller policy are checked after
HTTP, although remote revocation cannot be atomic with an ACK already sent.
Delegated QA passed; shared-cursor coordination and production routing remain
open.

An unwired one-item Facade inspection revalidates a scanned call update and
its local consumed evidence without mailbox ACK or SQLite mutation. Missing
or incomplete evidence is unresolved; malformed local rows can fail closed by
throwing. Current policy and session are checked after evidence verification.
A verified local result grants neither remote ACK nor cursor authority.
Delegated mobile QA passed; general mixed-page completion remains open.

An unwired SMS evidence inspection validates one scanned signed DTO against
its exact encrypted projection and replay tombstone, then rechecks captured
SQLite rows and current policy. It neither ACKs nor authorizes cursor progress.
Incoming-call `processObservation` now uses indexed admission to commit encrypted
history, the Main call index and replay evidence together before ACK. Existing
generic call projections are not migrated or backfilled; a replay missing its
index conflicts. An unwired incoming-call evidence inspection validates the
signed call, indexed encrypted history and replay tombstone in a scoped snapshot,
then rechecks the captured rows and current policy. It grants no ACK or cursor
authority. Delegated mobile QA passed; page/cursor and production coordination
remain open.

An unwired fresh single-page census inspects mixed owned items in raw order and
returns volatile local evidence counts; unowned items block. It neither ACKs nor
returns a cursor or receipt capability, and local evidence is not page or
cursor-completion authority. Delegated mobile QA passed; mixed-page coordination
and production routing remain open.

An unwired exact stored-observation ACK selects one incoming call or SMS from
a fresh page and rechecks durable evidence and current policy immediately
before the request. A no-selection result does not prove a previous ACK; lost
responses remain uncertain. It returns no cursor or page-completion authority.
Delegated mobile QA passed; mixed-page coordination remains open.

An unwired one-selected-update operation combines fresh-page staging, scoped
compaction and exact consumed-proof ACK. Gap, backpressure and post-commit
policy changes remain explicit; a previously consumed selected item can be
ACKed despite another gap only after its own proof is verified. The operation
returns no cursor or page-completion authority. Delegated mobile QA passed;
mixed-page coordination, retention and product caller wiring remain open.

The existing `processObservation` ACK tail now uses exact stored call/SMS
proof verification at the mailbox request boundary after local commit. Missing,
corrupt or swapped local evidence and withdrawn authority fail closed. Remote
ACK outcome can remain uncertain after a lost response or post-request denial;
this change does not add cursor recovery or product wiring.

The explicit full-device reset now clears local history and relay state,
including linked call structures and local relay identity metadata, in one
SQLite transaction before secure keys are cleared. The separate history-only
DAO reset preserves relay transport/replay and identity metadata. This does
not change logout or ordinary owner retention, recall server in-flight messages,
or make SQLite and secure-key clearing one atomic operation.

An unwired unified scan performs one raw mailbox pull and preserves every item
in order as an opaque Facade-owned receipt binding, classified by untrusted
type metadata within the 50-item page bound. It does not stage, ACK or CAS a
cursor; delegated mobile QA passed and exact-head CI remains pending.

An unwired read-only lookahead can retain a bounded volatile chain of unified
mailbox pages. Page/item/conservative retained-byte, cursor-cycle, expiry,
session and unowned-type failures expose no partial chain. Its result grants no
stage, ACK or cursor-commit authority; mailbox membership may change after
ACK. The byte accounting does not bound a single HTTP response before parsing.
Delegated QA passed; coordinator and production routing remain open.

An unwired Service can process a complete captured lookahead in raw order
without another pull: incoming call/SMS use existing durable processing and
ACK, while call updates are only staged. Captured pages are immutable; their
single-use processing capability is bound to the exact Facade and original
policy/session guards. Partial failure requires a fresh scan from the durable
cursor; no continuation is returned or committed. Delegated QA includes distinct
receipts and changed server membership after a lost ACK response. Durable
ACK-intent recovery and unified cursor coordination remain open.

The shared mailbox keyset cursor is computed over currently visible rows; it
is safe as a completeness boundary only if earlier eligible entries cannot later
become visible behind it, or if another recovery mechanism handles them. A
PostgreSQL characterization of supported emergency rotation and signed recovery
shows an already accepted lower entry remains hidden after its key is revoked,
for both saved and fresh cursors. It does not establish monotonic visibility for
pairing/device transitions. Separate PostgreSQL tests of same-account signed
admissions observe the advisory transaction lock held through commit, ordered
cursor delivery, and a harmless rolled-back sequence gap. This does not claim
global sequence contiguity or cover other admission paths. Pairing/device
visibility and unified cursor policy remain open; production behavior is unchanged.

Supported HTTP enrollment, pairing and password-gated device revocation are
also characterized against PostgreSQL: an unexpired envelope from a revoked
Source remains hidden after a newly enrolled Source is paired, across bounded
saved and fresh cursor traversals. This is evidence for that API lifecycle,
not a schema-level terminal constraint or proof for all pairing/device states.
ACK/crash recovery and general cursor completeness remain open.

The observation drain also preserves a raw unowned-type marker. Owned call/SMS
items can be processed and ACKed before `blockedUnowned`, but that page never
advances the shared cursor. A fresh retry can continue after independent removal
of the unowned item. Delegated mobile QA passed; this is not product wiring or
unified mixed-page coordination.

The observation drain now preserves a raw status/info marker and returns
`blockedCallUpdate` without shared-cursor CAS when either is present; existing
observations can commit/ACK and retry idempotently. This unwired safety barrier
does not provide a unified mixed-page coordinator. Retention, coordinated owner
purge, production receive/routing, UI/native integration,
legacy LAN retirement and physical-device parity remain open. No production
sender or receiver handles these status/info paths yet.

An unwired pure incremental fold advances immutable call state through
contiguous bounded batches. It supplies no authentication, persistence, replay
proof or ACK by itself; its validation and delegated QA remain useful to the
unwired projection and compaction Facades.

An unwired scoped pending-call Facade reader and extended digest/creation-time
ciphertext binding passed delegated mobile QA; exact-head CI remains open. It
validates the entire snapshot under a synchronous session fence; the caller
still owns role/trust checks.
No receive, merge, ACK, UI or native integration is supplied.

An unwired local pending-update wrapper binds encrypted call status/info to
scope, token, message metadata and canonical payload before SQLite staging;
delegated mobile QA passed. It adds no receive, merge or ACK path. Callers
must derive the token and validate decrypted metadata against the stored row.

The purpose-separated Main call scope token passed local mobile QA and is used
by the unwired index and validation paths above. It does not by itself add a
production receive path or establish call parity.

An unwired Main fold change rejects update snapshots with gaps in the Source
sequence prefix; delegated mobile QA passed. This does not decide durable
pending storage or mailbox ACK policy.

An unwired, locally verified pure Main call update fold handles a complete
supplied snapshot of at most 64 updates, ordered by Source sequence. Exact
duplicates are harmless;
conflicting payloads at one sequence and invalid status transitions fail. Null
info fields retain the corresponding current value. This bound is not a
lifetime or compaction policy. The fold does not authenticate, persist, receive
or ACK updates and has no native or UI wiring. Policy for durable gaps and
late contradictions remains open. The initial fold and gap-rule heads passed
exact-head CI 8/8 (`d701ef6` and `43f1bb6`, respectively).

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
session fence per invocation and rejects concurrent scans for the same owner.
Each bounded pull starts at the mailbox head and does not access the shared
cursor; quiescent denotes one fresh empty pull, not delivery completion. The
older cursor-based Facade drain remains a separate characterization path. No UI
or background caller invokes `checkNow`. The current authorization callback
can perform network role/key checks before and after encrypted projection, while the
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
An SMS-only read-only UI-service at `f44de18` captures the authenticated
current Main owner within its Facade/Service, pages 50 items and clears on
local session invalidation, late results and disposal. Local focused tests
(12/12 real-SQLite Facade, 6/6 controller), full mobile QA, analyzers and debug
APK passed; exact-head CI remains pending. It has no UI consumer; the actual
route/screen is #195, while receive, ACK and physical acceptance remain open.
Route, visible status and receive wiring remain open. Physical-device acceptance
remains a separate gate.

The unwired v16 Main pending-update primitive locally passed QA and stages
encrypted updates
with replay evidence atomically, limited to 64 per call and 1024 per owner.
Authenticated freshness and encrypted-wrapper binding remain caller duties.
Pending rows are not automatically evicted; retention and scoped owner purge
are open. The unwired compaction and consumed-proof replay paths above preserve
exact-message idempotence after pending removal. Full reset clears these rows.
This primitive does not wire receive, merge, ACK, UI, native behavior or
establish physical-device parity. Exact-head CI
on `7002297` passed 8/8.

The unwired v17 indexed incoming-call path derives a Main-local opaque token
and commits encrypted history, the scoped index and replay evidence together.
It does not wire receive, pending merge, ACK, UI or native behavior; index
retention and scoped owner purge remain open. Delegated local mobile QA passed;
exact-head CI remains open.
