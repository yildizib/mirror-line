# Mobile layers and LAN cutover plan

This plan separates three changes that have different acceptance gates. The
current LAN/Wi-Fi transport remains a live product path until the server path
has demonstrated the required parity. No stage authorizes a device reset or
legacy-data migration as a shortcut.

## Layer contract

Dependencies point inward: **UI → UI service → Service → Facade → Base**.

- **Base** owns low-level platform access, sockets, discovery, persistence,
  cryptography and protocol IO. It does not make product presentation choices.
- **Facade** exposes typed capability and data boundaries over Base. It owns
  the rules required to use those capabilities safely.
- **Service** coordinates product operations and lifecycle across facades;
  it does not expose sockets, DAOs or platform handles to UI services.
- **UI service** exposes presentation state, user actions and view models. It
  calls Service rather than facade or base implementations.
- **UI** renders and forwards user intent through UI services. Shared visual
  widgets and framework libraries are same-layer dependencies; lower-layer
  domain types and providers must be presented through the UI-service contract.

Imports and exports, including conditional and relative directives, must not
bypass the boundary. An apparently permitted UI-service import is also a
shortcut if it re-exports a lower-layer API. Composition roots may assemble
implementations but must remain wiring-only; a UI or UI-service file cannot
become a composition root to evade the contract.

Classify `lib/core` by responsibility, not its present directory name:
platform/IO/crypto belong in Base; product orchestration belongs in Service;
visual theme and presentation belong in the UI layer. Move modules only when
needed for the relevant stage; directory renaming alone does not establish a
boundary.

## A — Preserve LAN while refactoring (#252)

1. Characterize the reachable LAN/Wi-Fi path before moving it: discovery,
   authenticated TCP, pairing handshake and socket identity, role-based
   startup, Force Connect, reconnection and lifecycle cancellation.
2. Preserve queued message encoding, ordering, retry, expiry, deduplication and
   failure semantics for call, SMS and notification traffic. Preserve the
   consented server notification path alongside it.
3. Keep LAN/OS mechanics in Base, expose narrowly typed Facades, and move
   lifecycle and product coordination into Services. Scope this stage to live
   LAN transport-dependent action/status paths: call reject, SMS reply,
   notification send, pairing, connection and Settings operations. Route affected UI services
   through those Services and affected UI through UI services; remove direct
   imports and re-exports that bypass these layers.
4. Gate each migrated path with import/export checks and behavior regressions.
   The #252 check covers the paths migrated in this stage, not the entire app.
   Record remaining paths explicitly instead of treating the first seam as a
   completed whole-app migration. Unrelated call/SMS/Home read-model grouping,
   pagination and whole-screen view-model conversion remain in #253.
5. Run the applicable full mobile QA and exact-head CI specified by #252.
   Preserve installed identity, pairing, keys, consent, data and queue behavior.

## B — Server cutover and LAN retirement (#198)

Introduce typed, consented call, SMS and notification envelopes and the
necessary server-backed delivery and action paths. Preserve durable encrypted
outbox, exact retry, replay protection, ACK and scoped persistence. For local
SQLite effects, persist the effect and replay evidence atomically; external
call/SMS platform actions cannot share that transaction, so persist a durable
claim, represent uncertain outcomes, and never replay them automatically. Do not
silently fall back to LAN on a server failure. Time-sensitive call and SMS
actions must reject stale, duplicate or unauthorized commands rather than
performing them late; verify role, session, consent and device capabilities.
Use content-free mock wake and deterministic provider substitution for tests;
production push credentials, deployment and physical delivery are #197.

Server implementation and deterministic testing can proceed before physical
acceptance. Removing LAN discovery, direct transport, its old UI, and the
permissions, dependencies and storage proven obsolete after replacement
requires both #196's physical two-Android-device independent-network pairing
and supported-path parity evidence, and #195's accepted replacement UI.
The current synthetic fixtures are useful tests, not those gates. Verify each
reader and writer before removal; preserve account/device identity, keys,
consent and notification history. No legacy record or queue migration is
planned, and no app reset is authorized. Physical acceptance, operational
production push and deployment remain separately tracked by #196 and #197.

## C — Whole mobile architecture (#253)

After B, inventory the application shell and all ten feature areas, classify
remaining core modules, and enforce the same direct and transitive import/export
contract across the entire mobile app. Move shared theme and presentation from
`lib/core/theme` to `lib/ui/core`; after that move UI must not import
`lib/core/theme`. UI services expose their view models.
Keep the app composition root wiring-only. Preserve behavior and run affected
regressions, full mobile QA, coverage and exact-head CI before completion.

### B7 foreground SMS receiver ownership (#198)

K1. Replacing the Flutter engine withdraws its server SMS grant and pending
server events while preserving the legacy receiver owner. A newly attached
engine can start ingress after the normal permission and consent checks.
K2. After a same-engine Dart restart, pending old starts must be rejected
before receiver registration. The foreground SMS grant may resume on a
distinct engine. Android cannot identify the originating isolate of a call
first received after restart, so the PO chose to disarm same-engine SMS
registration across restart. Activity recreation alone does not restart Dart.
K3. Reattaching an Activity to a live engine preserves its grant. Late
destruction cannot remove the replacement engine or cancel its grant.
Other telephony capabilities remain available through an isolate restart.

### B7 Source SMS warning acceptance (#198)

A Source user with server SMS selected sees a content-free pre-record warning
when the selected route is unavailable (W1), or an unconfirmed-result warning
when the send fails (W2). Neither failure sends to LAN. Invalidating ownership
clears both warnings and a late result must not publish them for a new owner
(W3). Verify the production dispatch, UI service and permissions route
together, with platform and network boundaries substituted. The architect
identified separate service and widget tests that did not cover that chain.

### B5 Main SMS history integration (#198)

The authenticated Main user can open server SMS history from the existing
Inbox SMS filter (H1). The page reads the scoped SMS UI service, preserves
Source identity when addresses match and uses its bounded pagination (H2).
A role or account change clears visible data and late pages cannot restore
the old account's content (H3). Present loading, empty and recoverable error
states in English and Turkish. The architect chose a read-only destination
because the legacy thread route uses addresses and can send replies.

Physical phone checks are deferred by the product owner. Automated acceptance
and preservation of account, key, consent and history data still apply.

### B5 Main foreground call-update receive

K1: an authorized status/info update at the mailbox head can progress
through scoped staging, compaction and durable-proof ACK. Read again from
the head before dispatching following observations.
K2: stop on unknown ownership, missing sequence, conflict or lost authority
without acknowledging a later event or advancing the shared cursor.
K3: bound reads over the entire foreground operation, including any recheck.
A receipt confirmed as acknowledged cannot repeatedly consume the budget.
K4: lost ACK stops this operation. A later attempt must verify the signed
item, current authority and exact durable proof before retrying the ACK.
Keep the exact owner-bound receipt from scan through staging, compaction
and ACK within an attempt. After an uncertain outcome stop. A new foreground
check obtains fresh authority and examines its own current head. Retry an ACK
only when the same signed receipt has exact durable proof. A different head is
a new item. The existing facade drain keeps its established page semantics.

### B7 Android incoming call lifecycle prerequisite

Before routing a foreground Source call through the server, correlate Android
callbacks belonging to the same observed incoming call episode. Create an
opaque token for a new observed ringing episode and retain it across debounce
and scheduled callbacks. A delayed terminal result for A must retain A's token
after B begins. The token conveys no consent or transport choice; unresolved
or outgoing events must not acquire authority from the current call.
Preserve existing routing. Android JVM tests exercise the Service's posted
call-log result dispatch and destruction fence, including a replacement Service;
they do not establish physical telephony or call-log behavior. Physical-device
checks are deferred. A bounded in-process association retains at most the active
and previous call; unknown or evicted generations cannot update another call.
A device-history reset can remove a call before the asynchronous reload; a
transactional exact-row check blocks later correlated updates in that interval.
The transaction and a later external LAN send do not form one atomic operation.


### B7 foreground Source incoming call ring (#198)

An explicit call transport selection and a separate foreground call-observation
consent are independent. A server-selected incoming ring uses the captured
session, route revision, trusted Main and OS capability; missing or stale
consent never selects LAN. Server-owned follow-up status and caller information
are not sent or passed to the legacy handler in this slice. A valid local
installation policy with no server choices permits existing signed-out legacy
Source behavior. Unknown, corrupt or unreadable policy fails closed. Returning
all configured scopes to legacy restores that ownerless legacy behavior.

One strict v2 policy value is read and updated under a process-local Dart-isolate
queue. Android's default DataStore commits one set operation; cross-isolate or
cross-process writers are outside this slice. No v1 preference migration is
needed because the v1 foundation had no product caller. Physical parity,
status/info delivery, automatic background/restart reception and LAN retirement
remain separate work.
