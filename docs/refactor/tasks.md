# Mobile refactor tasks

The stages and dependency direction are defined in [plan.md](plan.md). A check
mark requires observed evidence. Open tasks are not complete merely because a
related foundation or a synthetic test exists.

## A — Live LAN five-layer refactor (#252)

### A1. Inventory and characterize

- [x] Record the current LAN producers, consumers, entry points and layer
  responsibilities. Evidence: [lan-inventory.md](lan-inventory.md); this
  scoped map does not certify the complete transitive inventory below.
- [x] Inventory the project-local Dart import/export/part closure of the
  listed production LAN entry roots (244 files), including conditional URIs.
  Evidence: [lan-inventory.md](lan-inventory.md); external packages and native
  dynamic callbacks remain outside this textual graph.
- [x] Inventory the reachable project-local Dart LAN readers, writers and entry
  roots for sync, pairing, calls, SMS, notifications and Settings. Evidence:
  [lan-inventory.md](lan-inventory.md). Native dynamic callbacks and external
  packages are outside the textual closure and are not certified by this item.
- [x] Characterize the extracted Force Connect strategy and its facade-owned
  diagnostics contract. Evidence: 5 tests in
  `apps/mobile/test/features/connection/force_connect_strategy_behavior_test.dart`
  and 7 in `apps/mobile/test/features/connection/force_connect_strategy_test.dart`.
- [x] Characterize multi-item queue drain behavior for a false send result and
  a thrown send error with encrypted SQLite rows and an authenticated loopback
  peer. Evidence: `apps/mobile/test/features/sync/legacy_queue_drain_order_test.dart`
  (2 tests). A throw continues to later rows; false stops the current drain.
- [x] Characterize the authenticated LAN timestamp replay boundary: two valid
  frames with equal timestamps dispatch, while a frame one millisecond older
  is rejected. Evidence: focused authenticated loopback test in
  `apps/mobile/test/features/sync/facade/sync_facade_coverage_test.dart`.
- [x] Characterize the exercised discovery, TCP authentication, pairing
  socket identity, role startup, cancellation and reconnection paths. Evidence:
  [LAN characterization matrix](lan-inventory.md#characterization-matrix).
  This does not claim exhaustive native or physical-network coverage.

### A2. Core and Base responsibilities

- [x] Document the current transport, discovery, storage, cryptography and
  native-bridge responsibility boundaries in [lan-inventory.md](lan-inventory.md).
- [x] Remove the Force Connect Base-to-UI-service reverse dependency; the
  strategy receives its diagnostics contract from the facade layer. Evidence:
  `force_connect_strategy_behavior_test.dart` (5 tests) and
  `force_connect_strategy_test.dart` (7 tests), under
  `apps/mobile/test/features/connection/`.
- [x] Classify the inventoried reachable transport, discovery, native bridge,
  DAO and cryptography responsibilities. Evidence: the responsibility table in
  [lan-inventory.md](lan-inventory.md); it is not a full external/native audit.
- [x] Exercise the scoped connection security and lifecycle regressions without
  removing LAN or changing its platform permissions. Evidence: the
  [characterization matrix](lan-inventory.md#characterization-matrix); actual
  platform and physical-device acceptance remain separate.

### A3. Facade capability boundaries

- [x] Restrict pairing's current connection to the typed `PairingSocket`
  capability; retain the raw socket getter for tests only. Evidence:
  `apps/mobile/lib/features/pairing/facade/pairing_facade.dart` and
  `apps/mobile/test/features/pairing/facade/legacy_accept_boundary_test.dart`.
- [x] Guard production `lib/` against use of the test-only raw socket getter,
  with negative fixtures. Evidence: `apps/mobile/test/architecture_boundaries_test.dart`.
- [x] Expose the migrated pairing connection, verified inbound product and
  terminal queue-failure paths through typed Facade capabilities. Evidence:
  `pairing_socket.dart`, `verified_product_event.dart`,
  `legacy_queue_failure_event.dart` and the corresponding matrix tests.
- [x] Exercise the scoped role/key identity, queue and disconnect regressions.
  Evidence: [LAN characterization matrix](lan-inventory.md#characterization-matrix).
- The Facade-to-Base scanner test seam still uses `SocketManager`/`SecretKey`,
  and SyncFacade retains a test-only raw socket getter; neither is an upward
  Service/UI capability in the guarded production paths. Scanner tests rely on
  encrypted callbacks and exact socket ownership across ACK, disconnect and
  replacement races. Do not claim every Facade signature is opaque or merely
  hide these types; retire the legacy scanner seam under B9 after parity.

### A4. Product services

- [x] Route legacy pairing actions through `LegacyPairingService`. Evidence:
  `apps/mobile/test/features/pairing/ui_service/legacy_pairing_controller_boundary_test.dart`
  (3 tests) and `apps/mobile/test/pairing_facade_e2e_test.dart` (15 tests).
- [x] Route call reject and SMS reply actions and foreground notification Check
  through their Service boundaries. Evidence: 20 focused call, SMS, notification
  and architecture tests, including `legacy_sms_action_boundary_test.dart`.
- [x] Move Device Reset orchestration into one Settings Service operation,
  preserving stop → queue → history → calls/SMS/notifications → peer → identity
  order and stopping on failure. Evidence: 62 focused tests passed, including
  `apps/mobile/test/features/settings/history_settings_route_test.dart`.
- [x] Verify the timestamp replay boundary before dispatch of authenticated
  product events in the focused loopback test in
  `apps/mobile/test/features/sync/facade/sync_facade_coverage_test.dart`.
- [x] Route the inventoried product-facing role, connection status and manual
  reconnect actions through Services. Evidence: `legacy_pairing_service.dart`,
  `legacy_sync_service.dart`, and the scoped architecture tests. Beacon and
  discovery timers, socket authentication, generation fencing and transport
  teardown remain Facade-owned transport/security lifecycle responsibilities.
- [x] Characterize the shared LAN queue admission, drain ordering, encrypted
  storage, TTL, retry, dedupe and terminal-failure components. Evidence: the
  [LAN characterization matrix](lan-inventory.md#characterization-matrix).
  This component evidence is not an exhaustive end-to-end combination for
  each call, SMS and notification message type.

### A5. UI-service boundaries

- [x] Apply Service-only UI-service boundaries to pairing actions, call actions,
  SMS actions and foreground notification Check. Evidence: scoped assertions in
  `apps/mobile/test/architecture_boundaries_test.dart` and the focused tests above.
- [x] Guard migrated Source activation, foreground relay, connection status and
  Settings action/status UI-service imports. Evidence: scoped assertions in
  `apps/mobile/test/architecture_boundaries_test.dart`.
- [x] Delegate the Settings Device Reset UI-service action to the single Service
  operation. Evidence: `apps/mobile/lib/features/settings/ui_service/settings_controller.dart`
  and the Device Reset success and failure tests in `history_settings_route_test.dart`.
- [x] Route SMS and Home connection status through the shared sync Service and
  separate UI-service providers. Evidence:
  `apps/mobile/test/features/sync/ui_service/connection_status_consumers_test.dart`
  and the scoped architecture assertions.
- [x] Route Watched Apps selected-package loading and changes through the
  foreground relay Service. The selection limits the packages eligible for
  consented notification sending. Evidence: focused Watched Apps and foreground
  relay tests (13 passed), including
  `apps/mobile/test/features/settings/watched_apps_capability_test.dart` and
  `apps/mobile/test/features/settings/ui_service/foreground_notification_relay_controller_test.dart`.
- [x] Compose native events, verified incoming product events and queue-failure
  callbacks through Services at the production root. Evidence: `apps/mobile/lib/main.dart`,
  `apps/mobile/test/features/sync/service/native_product_event_service_test.dart`,
  `apps/mobile/test/features/sync/service/legacy_queue_failure_service_test.dart`
  and `apps/mobile/test/features/sync/facade/sync_facade_coverage_test.dart`.
- [x] Route the inventoried production-reachable LAN action/status UI-service
  paths through Services, including pairing, connection, Settings, call and
  SMS actions and notification-related composition. Evidence: the scoped
  architecture tests and focused tests above. This does not certify unrelated
  imports within shared history or settings controllers.
- [x] Compose native dispatcher and foreground consent boundaries and exercise
  their scoped cancellation and lifecycle cases. Evidence: native-event and
  foreground relay tests above; this is not physical Android acceptance.
- [x] Check feature UI services for direct Base, network and telephony imports.
  Evidence: `apps/mobile/test/architecture_boundaries_test.dart`; the check is
  limited to those imports, not whole-app Service-only conformance.
- [ ] Complete unrelated history read models and local notification display
  boundaries in #253, permission flows in #195/#253 and server flows in the
  applicable #195/#198 work; these are outside the scoped LAN claim above.

### A6. UI boundaries and regression gates

- [x] Route the inventoried production-reachable LAN action/status UI entries
  through UI-service contracts. Evidence: the scoped architecture tests and
  [LAN inventory](lan-inventory.md); whole-screen read-model conversion
  remains #253.
- [x] Add scoped direct, relative, conditional and transitive export checks for
  the migrated UI services above. Evidence: `architecture_boundaries_test.dart`.
- [x] Guard migrated calls, SMS, Settings and diagnostics UI entry imports with
  scoped allowed UI-service symbols. Evidence: `architecture_boundaries_test.dart`.
- [x] Guard the Home connection-status import and migrated SMS connection-status
  contract. Evidence: `apps/mobile/test/architecture_boundaries_test.dart`.
- [x] Guard selected-package load/selection and Device Reset UI-service actions
  against direct watched-app, sync and peer facade access, with negative
  fixtures. Evidence: `apps/mobile/test/architecture_boundaries_test.dart`.
- [x] Exercise equal and older timestamps through authenticated transport and
  verified-product dispatch. Evidence: focused loopback test in
  `apps/mobile/test/features/sync/facade/sync_facade_coverage_test.dart`.
- [x] Exercise scoped discovery, connection, queue and product-event behavior
  with the focused tests in the [LAN characterization matrix](lan-inventory.md#characterization-matrix).
  This is not an exhaustive device or message-combination acceptance claim.
- [ ] Extend architecture checks beyond the scoped LAN entries as part of #253;
  local history, notification display, permissions and server paths retain their
  respective open work and are not covered by the LAN action/status claim.

### A7. Roadmap and delivery

- [x] Record the three-stage roadmap. Evidence: [plan.md](plan.md).
- [x] Run local mobile format, fatal-info Dart and Flutter analysis, full tests
  and debug APK build. Local results: 447 formatted files with no changes;
  both analyzers clean; 1,481 tests passed with zero failures or skips;
  aggregate coverage 89.778%; debug APK built. Graph update completed.
- [x] Verify #254 exact-head CI: head `9ecdad3`, run `46976199524`, eight
  successful jobs. Aggregate local coverage is not a per-package gate.
- [ ] Verify owned-package coverage and applicable physical acceptance
  independently; #196 physical and #195 UI acceptance remain B1 gates.

## B — Server cutover and LAN retirement (#198)

### B1. Retirement prerequisites

These gates apply before LAN deletion (B9–B11), not before implementing and
unit-testing the server path (B2–B8).

- [ ] Obtain #196 physical two-Android-device independent-network pairing,
  synchronization and recovery evidence; synthetic tests are not this gate.
- [ ] Obtain #195 replacement UI acceptance and applicable physical checks.

### B2. Supported-path inventory

- [x] Map the inventoried LAN producers, consumers, message types and actions
  to existing server paths or explicit gaps. Evidence:
  [server-cutover-inventory.md](server-cutover-inventory.md). This is not a
  claim that every server equivalent or consent flow exists.
- [x] Classify legacy `notification_removed` as an intentional no-op: native
  removal is not forwarded and the receiving handler preserves history. No
  server product equivalent is needed; retire the legacy no-op route in B9.
  Evidence: native listener, message router and notification facade, linked in
  [server-cutover-inventory.md](server-cutover-inventory.md).

### B3. Typed product envelopes

- [x] Define an unwired v1 call-incoming observation DTO and fail-closed
  context policy with bounded decoding and explicit freshness parameters.
  Evidence: `apps/mobile/test/features/calls/domain/relay_call_observation_test.dart`.
  This does not establish a real consent source, production delivery or OS action.
- [x] Define unwired versioned SMS incoming, outgoing and status DTOs with
  bounded strict decoding. Evidence: focused
  `apps/mobile/test/features/sms/domain/relay_sms_payload_test.dart` (5 tests).
  This does not establish SMS authorization, delivery or native execution.
- [x] Define unwired v1 call status, information and rejection DTOs with
  bounded strict decoding. Evidence:
  `apps/mobile/test/features/calls/domain/relay_call_updates_test.dart`.
  Status and information now require canonical JSON, a signed call-observation
  purpose declaration and a deadline within 10 minutes of observation. They
  remain unwired and do not establish status or caller-info parity. The
  rejection DTO is a proposed command, not execution authorization.
- [x] Add a required signed purpose declaration and bounded `notAfter` to the
  prelaunch call/SMS incoming observation DTOs. Reject duplicate JSON keys,
  wrong purpose, expired observations and Source times too far ahead of server
  acceptance before projection or ACK. Evidence: DTO and encrypted relay
  facade tests. A declaration is not a verified #256 grant or live remote
  consent; production Source/MAIN policy wiring remains open.

- [ ] Define and validate call, SMS and notification envelopes, explicit role,
  target and consent constraints, and capability-specific unavailable states.

### B3a. Purpose-specific consent prerequisite

Tracked as [#256](https://github.com/yildizib/mirror-line/issues/256),
separate from #195's broader screen acceptance. #198 cannot treat an OS grant
or the notification lease as call/SMS authorization.

- [x] Define distinct, explicit Source-side consent purposes for
  call observation, SMS observation and remote SMS/reject commands before
  wiring those purposes to production relay. OS permission, pairing, Source
  role and notification relay consent are separate facts and do not grant
  product consent. Command purposes must not be implied by observation consent.
  Evidence: merged #256 / PR #257; four independent default-off purposes.
- [x] Add an explicit grant and withdrawal entry to the production Source
  settings flow. `apps/mobile/lib/app/primary_app_shell.dart` already opens
  `features/permissions/ui/role_permissions_route.dart` from Source Status and
  Role Settings; use that established entry with a dedicated UI-service over a
  Service-owned consent policy, rather than treating permission actions as the
  grant. Show each purpose and its unavailable state truthfully in EN/TR.
  Evidence: #257 route and UI-service tests.
- [x] Keep grants scoped to purpose, account, Source device, trusted Main and
  a revocable generation. Start fail-closed; user withdrawal or changed session,
  role, device, trust or relevant capability invalidates in-flight work. Define
  the approved foreground/background and restart lifetime before persistence or
  automatic resumption; an in-memory foreground-only lease is the conservative
  initial option, not an approved background policy. Do not reuse the existing
  notification-specific lease. Evidence: #257 foreground-only lease and
  lifecycle tests. This local Source lease is not remote consent evidence for
  Main.
- [x] Fence the production Source purpose resolver with an opaque authenticated
  session capture and synchronously withdraw leases on local account mutation.
  Native server event routing remains unwired; this does not establish remote
  role-change detection or production delivery.
- [ ] Service orchestration must revalidate current purpose consent, role,
  trusted peer, account and relevant OS capability at enqueue, retry and just
  before an external action. Facades receive typed guarded capabilities and
  retain crypto, durable claim/replay and ACK responsibilities; UI-service does
  not access a platform bridge. Test grant/withdrawal, unavailable permissions,
  session/role/trust changes, late completions and separate purpose isolation.
  User withdrawal must block subsequent retry and dispatch; already accepted
  server envelopes cannot be recalled implicitly.

### B4. Durable outbound delivery

- [x] Audit the generic encrypted outbox before call/SMS production wiring:
  the former admission guard was optional, generic flush lacked purpose
  rechecks, and a stored row may have no expiry before server receipt.
- [x] Require an explicit caller-supplied authorization hook for call/SMS
  message types at enqueue and every send/retry, including the mailbox request
  boundary. Missing, false or throwing hooks leave the row unsent. Evidence:
  `apps/mobile/test/features/sync/encrypted_relay_facade_test.dart`. This
  hook is not a real consent source, session-generation check or TTL policy.
- [x] Add an unwired captured Source purpose lease and single-observation
  Service guard for purpose, target Main, captured generation, expiry and first
  message ID. Evidence: captured-lease and observation-guard tests. This is
  the guard primitive used by the adapter below; old-row retention remains
  open.
- [x] Add an unwired exact-row observation outbox lookup and targeted facade
  flush for call/SMS incoming types. Match owner, peer, type and message ID;
  recheck pending row and digest after key work and immediately before POST.
  Evidence: real SQLite/two-client key and simulated mailbox tests in
  `encrypted_relay_facade_test.dart`, including lost response and purge race.
  The Service registry and in-memory transaction fence are recorded below;
  retention remains open. No native product path calls this method.
- [x] Add an unwired Source observation Service adapter that encodes a
  validated call/SMS DTO, matches the captured lease to the facade owner and
  target, and registers only its own returned message ID with the same
  in-memory guard for targeted retry. Restart or regrant cannot recreate a
  guard for an orphan row through this Service. Evidence: real SQLite,
  two-key and simulated mailbox tests in `encrypted_relay_facade_test.dart`.
  An in-memory transaction fence and local orphan cleanup are recorded below;
  production lifecycle integration and native wiring remain open.
- [x] Fence observation outbox admission inside the SQLite transaction with
  a synchronous captured lease, purpose, target, bound message ID and deadline
  check before and after insertion. A failed check rolls back; asynchronous
  account, OS and trust resolution stays outside the transaction. Evidence:
  real SQLite rollback and Service withdrawal tests. This narrows races but
  does not make external session changes and SQLite atomic; automatic orphan
  retention remains open.
- [x] Add unwired owner-scoped orphan cleanup for incoming call/SMS outbox
  rows: at most 100 per transaction, using local admission age, replay
  tombstones and a synchronous owner fence. Evidence: real SQLite tests in
  `sync_persistence_dao_test.dart` and the simulated accepted/lost-response
  test in `encrypted_relay_facade_test.dart`. Automatic lifecycle integration
  and in-flight POST coordination remain open; cleanup cannot recall a
  server-accepted envelope.
- [x] Serialize only targeted observation flush and owner-scoped cleanup for
  the same owner within one Dart isolate, including different facade instances.
  Reentrant same-owner callbacks fail fast. Evidence: real SQLite and simulated
  HTTP race tests in `encrypted_relay_facade_test.dart`. Generic `flushOutbox`,
  other isolates/processes and automatic lifecycle cleanup remain open; server
  acceptance cannot be recalled.
- [x] Keep exact incoming call/SMS observations out of generic `flushOutbox`,
  even when a generic caller supplies an authorization callback. Those pending
  rows use only targeted guarded flush, closing this same-isolate cleanup
  bypass. Other generic call/SMS types and notification behavior retain their
  existing paths. Evidence: mixed outbox and blocked-POST tests in
  `encrypted_relay_facade_test.dart`. Cross-isolate/process coordination and
  production lifecycle integration remain open.
- [x] Split the native incoming SMS Facade's local recording from transport
  dispatch without changing the existing native→SQLite→LAN behavior. The new
  record-only entry returns the saved typed message and sends nothing; the
  legacy entry still sends exactly one LAN payload after persistence. Evidence:
  real SQLite ordering, failure and retry tests in `sms_facade_coverage_test.dart`.
  The selected Source SMS route now uses this seam; its foreground ingress
  and remaining lifecycle limits are described under B7.
- [x] Add unwired server-only Source incoming call and SMS Service adapters.
  Each records the local event, then enqueues a typed observation under the
  captured purpose lease; retry targets only that admitted message and failures
  never select LAN. Local recording can succeed when enqueue fails. Call scope
  is ringing only; subsequent status and caller-info parity remains open.
  Evidence: Source SMS adapter and call Facade focused tests. The selected SMS
  dispatcher now composes this adapter; call event selection and native
  ingress and lifecycle integration remain open.
- [x] Extend the guarded Source outbox to accept call status and info under the
  call-observation lease, apply call retention and exclude them from generic
  flush. Native event selection and update receive wiring remain open.
- [x] Verify the unwired Source call sequence admission: a v15
  owner/peer-scoped counter uses a local-key HMAC call token, and the DAO
  admits the counter and encrypted outbox row in one guarded transaction.
  Incoming starts at 0; status/info use the next value, with bounded retries
  on contention. Generic enqueue rejects these call types. Local mobile QA
  passed; native events and receive updates are not wired.
- [ ] Bind the hook through a purpose-specific Service with current session
  generation, role, target, trust, explicit consent, capability and freshness;
  prevent indefinite pre-receipt outbox retention.
- [ ] Implement encrypted durable outbox admission, bounded retention and exact
  idempotent retry under the authorized session and consent policy. Call/SMS
  production wiring depends on approved B3a consent and lifetime policy; an
  unwired DTO or OS permission alone cannot authorize it.

### B5. Inbound replay and ACK

| Task | Owner | Criteria | Completion evidence | Status |
| --- | --- | --- | --- | --- |
| B5.H1 | Developer | H1–H3 | Main entry and read-only scoped history in #275 | Tamamlandı |
| B5.H2 | Tester | H1–H3 | Independent route, owner and pagination regressions for #275 | Tamamlandı |
| B5.H3 | Reviewer and Architect | H1–H3 | Candidate review against layer contract for #275 | Tamamlandı |
| B5.H4 | PO and Developer | H1–H3 | PR #275 merged as 5164da1f4 | Tamamlandı |

| Task | Owner | Scope | Status |
| --- | --- | --- | --- |
| B5.D1 | Developer | K1–K4; 1,889 tests, analyzers, format and debug APK passed | Tamamlandı |
| B5.D2 | Tester | Independent ordering, failure and budget checks | Tamamlandı |
| B5.D3 | Reviewer and Architect | K1–K4 candidate reviewed; legacy guard restored | Tamamlandı |
| B5.D4 | PO and Developer | PO accepted; exact-head CI and merge pending | Sürüyor |


- [x] Characterize the legacy call/SMS SQLite histories: both lack account and
  device owner columns, and equal IDs replace earlier rows. Evidence:
  `apps/mobile/test/features/sync/base/legacy_observation_storage_boundary_test.dart`.
  Do not commit relay observations through these unscoped DAOs; design a
  separate owner-scoped projection with atomic replay evidence first.
- [x] Add an unwired v13 call/SMS observation projection with separate empty
  owner-scoped tables and a DAO transaction for encrypted payload, replay
  tombstone and inbox removal. Preserve all legacy call/SMS rows during schema
  upgrade. Evidence: `apps/mobile/test/features/sync/base/relay_observation_storage_test.dart`
  and `apps/mobile/test/database_migration_test.dart`. This does not decrypt,
  authorize, ACK, or present product events.
- [x] Add bounded owner-scoped keyset reads and separate owner-scoped
  projection purge. Explicit full-device reset includes these tables while
  existing notification-only Settings history and legacy global history
  actions retain their established scope. Evidence: real SQLite projection
  and Settings regression tests.
- [x] Add an unwired DAO entry point that encrypts validated observation
  plaintext with the local database key before the atomic projection/replay
  transaction; guard before and after encryption and in the transaction.
  Real encrypt/decrypt and withdrawal rollback test passes. This is not a
  typed mailbox pull or ACK, and the caller still must validate and authorize.
- [x] Keep all call/SMS product types out of generic inbound claim/dispatch/ACK.
  Add an unwired, non-mutating single-page observation scanner with caller
  continuation through a mixed 50-message mailbox page. Returned metadata is
  unverified until processed; coordinator traversal and cursor use remain open. Evidence:
  `apps/mobile/test/features/sync/observation_mailbox_scan_test.dart`.
- [x] Add an unwired facade processor for observations returned by its own
  mailbox scan. An opaque token binds the fetched envelope to its receipt;
  signed decrypt, strict product decoding and repeated caller authorization
  precede encrypted projection and replay commit, then ACK. Wrong-facade and
  fabricated-receipt attempts are rejected. Evidence: focused real-key and
  simulated-mailbox tests in `encrypted_relay_facade_test.dart`. The caller
  still owes a real consent policy and production composition.
- [x] Add an unwired owner-scoped v14 observation cursor primitive with guarded
  revision compare-and-set and reset-without-revision-reuse. Evidence:
  `apps/mobile/test/features/sync/base/observation_mailbox_cursor_test.dart`.
  Session-generation fencing across destructive reset remains a caller duty.
- [x] Add an unwired bounded page coordinator with mandatory guards, guarded
  cursor CAS after relevant commit/ACK, invalid-cursor reset and per-invocation
  cycle detection. Evidence: `encrypted_relay_facade_test.dart` and
  `observation_mailbox_scan_test.dart` use simulated HTTP; the former uses real
  two-client keys. Cycle detection across bounded invocations remains open.
- [x] Add an unwired Main observation policy Service over facades. Capture an
  opaque account-session fence for each scan; recheck the active Main and
  Source roles, exact signed sender key version, owner, recipient, purpose and
  bounded freshness at request and authorization boundaries. The callback
  receives facade-owned verified identity, not a Base envelope. Evidence:
  `main_observation_policy_service_test.dart` and the real-key facade tests.
  A signed Source purpose is not proof of live remote consent, and production
  polling and scoped history presentation remain open.
- [x] Add an unwired, read-only Main call observation history Facade and
  Service. Read bounded owner-scoped encrypted projection pages under an opaque
  session fence and active Main role; expose typed Source provenance without
  legacy call actions. Bind local encrypted call/SMS payloads to owner, sender,
  message ID, type and time before storage, and reject mismatched or swapped
  ciphertext on read. Evidence: real SQLite/local-crypto history and storage
  tests. Production UI and receive wiring remain open;
  the prelaunch local wrapper requires no migration.
- [x] Add the corresponding unwired, read-only Main SMS observation history
  Facade and Service with bounded keyset pages, exact owner/Source and local
  ciphertext binding, active Main and captured session checks. Evidence: real
  SQLite/local-crypto parity tests in `main_sms_observation_history_test.dart`.
  It does not join legacy SMS threads or enable reply, UI or polling.
- [x] Add an unwired read-only Main history UI-service with separate call and
  SMS presentation lists and bounded continuation through their Services.
  Explicit clear invalidates pending results and clears both lists; missing
  Service dependencies fail closed. Evidence: real SQLite/crypto pagination,
  transition and UI-service tests, plus the scoped architecture guard. The
  provider still has no UI consumer; routes, visible status and receive wiring
  remain open;
  the lists do not join legacy action or reply threads.
- [x] Clear Main observation history synchronously on local account mutation
  through the account mutation stream, invalidating pending results. Remote
  role changes are not instantly observed, and the provider has no UI consumer.
- [x] Compose Main history Services through Facade providers that own DAO and
  key dependencies. Reads remain session-bound; disposing a provider does not
  invalidate a captured reader while its authenticated session remains active.
  The provider has no UI consumer and receive wiring remains open.
- [x] Verify exact-head CI for the SMS-only read-only UI-service at `f44de18`.
  Its Facade/Service captures the authenticated current Main owner, reads 50
  items per page and clears on local session invalidation, late results and
  disposal. Local QA passed 12/12 real-SQLite Facade and 6/6 controller tests,
  full mobile tests, analyzers and debug APK. CI run 47097140072 attempt 2 at
  `8be29198` passed all eight jobs; mobile QA recorded 1,726 passed, zero skipped
  and 91.119756% aggregate coverage. It has no UI consumer; the actual
  route/screen is #195, and receive, ACK and physical acceptance remain open.
- [x] Verify exact-head CI for the call-only authenticated Main read-only
  Facade → Service → UI-service slice. Local QA passed 1,739/1,739 mobile
  tests, 18/18 focused architecture tests, formatting (530 unchanged), fatal
  Dart/Flutter analysis, debug APK and graph update; raw LCOV was 91.1259%
  (not CI aggregate coverage). CI run 47101213120 attempt 2 passed 8/8 at
  `57009106`: 1,739 passed, zero skipped, 91.155029% aggregate coverage and
  complete source collection. It has no #195 UI route or receive/ACK
  integration and does not establish physical parity.
- [x] Verify exact-head CI for the Source-scoped opaque SMS
  presentation key. Local QA passed 1,741/1,741 mobile tests, 26/26 focused
  tests, formatting, analyzers and debug APK. Run 47104303918 passed 8/8 at
  `bb35271`: 1,763 passed, zero skipped, 91.185117% aggregate coverage, no
  missing sources and complete collection. It does not provide a visible Source
  name, UI, receive or ACK integration.
- [x] Verify the Source display label resolver and exact-head CI.
  Focused local tests passed 62/62, as did formatting and analyzers. An earlier
  full run on the same code passed 1,743 tests; the subsequent full local rerun
  was blocked by SDK cache sandbox access. CI run 47106354234 passed 8/8 at
  `74227d0e`: 1,766 passed, zero skipped, 91.194969% aggregate coverage, no
  missing sources and complete collection. No UI, receive or ACK integration
  is implied.
- [x] Verify the scoped production Main foreground `checkNow` lifecycle,
  using a fresh owned relay scope and account/session guards. A fresh process
  stays disarmed even with persisted tokens; resume can pull only while armed.
  Earlier local focused
  lifecycle/receive/app/architecture tests passed 32/32, and a real two-key
  encrypted SQLite lost-ACK fixture passed 1/1; format (534 unchanged), fatal
  Dart/Flutter analysis, debug APK and diff check passed. Full local coverage
  was blocked by Flutter SDK cache write access outside the project. CI run
  47108790120 attempt 2 passed 8/8 at `367268e8`; mobile QA recorded 1,773
  passed, zero skipped, 91.194890% aggregate coverage and complete source
  collection. The subsequent process-local disarm fix passed exact-head CI run
  47112979558 at `7e4e5db7` (8/8); mobile QA recorded 1,781 passed, zero
  skipped, 91.201967% aggregate coverage, no missing sources and complete
  collection. Unknown items remain blockers; restart recovery, parity,
  LAN retirement, #195 UI and #196 physical proof remain open.
- [x] Verify the payload-free authenticated-session-committed
  signal and coalesced foreground Main receive. Only same-process successful
  login or key-installed enrollment arms it; any session mutation, including
  refresh, disarms it. A later resume may pull while armed; pending, failure and
  logout do not arm it, and duplicate enrollment is guarded. Focused account,
  foreground and receive tests passed 64/64 across four files serially, the real
  two-key encrypted SQLite
  lost-ACK fixture passed 1/1, and formatting (534 unchanged), fatal
  Dart/Flutter analysis, debug APK and diff check passed. Full local coverage
  was blocked by SDK cache access. Exact-head CI run 47112979558 at
  `7e4e5db7` passed 8/8, with 1,781 mobile tests passed, zero skipped,
  91.201967% aggregate coverage and complete source collection. Restart
  recovery, parity, #195 UI, #196 physical proof and legacy retirement remain
  open.
- [x] Consolidate the duplicate call/SMS projection read guards into one
  Facade-internal scoped reader while keeping typed public Facades and Services.
  Preserve owner/session/active-Main fences, ciphertext metadata binding,
  keyset ordering and all-or-nothing pages. Evidence: both real SQLite/local
  crypto suites and cross-type wrong-table rejection tests. No UI or receive
  path is enabled by this refactor.
- [x] Compose an explicit, unwired Main observation `checkNow` Service over
  the existing Facade and Main policy. Capture fresh account authority for each
  bounded scan and reject concurrent same-owner checks. Each pull starts at
  null; quiescent means a fresh empty page, and blockers and budget exhaustion
  remain explicit. The Service does not read or mutate the shared cursor.
  Evidence: provider, session ABA and real SQLite/empty mailbox tests in
  `main_observation_receive_service_test.dart`. No UI, background polling or
  LAN fallback is connected. Scoped UI visibility remains open.
- [x] Separate full asynchronous Main role, trust, session and freshness checks
  from the observation projection SQLite transaction. A captured account
  session revision and bounded receipt/deadline form a required synchronous
  in-memory admission guard at transaction entry and each write boundary;
  denial rolls back projection and replay evidence, and full authorization
  repeats after commit before ACK. Evidence: account mutation-intent, real
  SQLite rollback/idempotency and Facade lost-ACK tests. This local fence does
  not atomically observe remote role/trust revocation.
- [x] Move observation cursor CAS/reset network-capable checks outside the
  SQLite transaction; retain a required captured synchronous owner/session
  admission fence inside CAS and reset, with rollback and logout/relogin ABA
  tests. Asynchronous authorization runs before DAO admission and again after
  cursor mutation; revision CAS still rejects a concurrent advance during the
  precheck. Evidence: real SQLite same-DAO concurrency, rollback and facade
  generation/ACK tests. Remote role/trust revocation is not atomic with SQLite.
- [ ] Before observation receive wiring, integrate scoped history UI and
  account-transition behavior; encrypt and validate actual product data in a
  trusted facade, and cover late results, claimed/ACK conflicts and concurrent
  replay.
- [x] Define the prelaunch call DTO sequence schema: incoming is 0, while
  status/info require explicit values from 1 through 2147483647; decoding is
  strict and canonical. This does not allocate sequences or establish parity.
- [x] Verify the pure, unwired Main call update fold and its tests with full
  applicable QA. It sorts a complete supplied snapshot of at most 64 updates
  by Source sequence, accepts exact duplicates, rejects conflicting sequences
  and invalid status transitions, and retains each incoming/current info field
  when its update is null. It performs no authentication, persistence, receive,
  ACK, native or UI wiring; the bound is not a lifetime or compaction policy.
- [x] Verify the unwired Main call scope token: purpose-separated keyed opaque
  identifiers bind account, Main, Source and call ID. This only prepares a
  future local index; it does not implement persistence, receive or parity.
- [x] Verify the pure Main call fold rejects snapshots with sequence gaps:
  updates must be a contiguous prefix from 1. This does not implement a
  durable pending queue or determine when mailbox updates may be ACKed.
- [x] Verify the unwired v16 Main pending-update staging foundation: bounded
  encrypted rows and replay evidence share a transaction. This does not wire
  receiving, merge, ACK, UI or native behavior. Pending retention and scoped
  owner purge remain open; no pending rows are automatically evicted. Future
  draining must preserve replay idempotence after removing pending rows.
- [x] Verify the unwired Main pending-update metadata wrapper and local
  encryption before SQLite staging. Scope-token derivation, authorization,
  receive, merge and ACK remain caller responsibilities and are not wired.
- [x] Verify the unwired Main pending-call reader and its extended encrypted
  row binding (digest and creation time). It derives the token and validates
  all rows under a captured synchronous session fence; async trust/role
  authorization and receive, merge, ACK and UI wiring remain open.
- [x] Verify unwired v17 indexed incoming-call projection: encrypted history,
  opaque Main call index and replay evidence commit atomically. Receive, pending
  merge, ACK, retention and native parity remain open.
- [x] Verify unwired read-only Main indexed call projection: validate and
  decrypt scoped incoming history, then fold validated contiguous pending
  updates. Async role/trust authorization and receive/ACK remain caller-owned.
- [x] Verify the unwired Main status/info scan and authenticated staging path.
  It checks signature, canonical DTO, caller-provided Main-side role/trust
  policy and session/freshness fences before encrypted pending admission. It
  does not ACK, advance a cursor or wire production receive. Source consent is
  not proven remotely. Retention, late contradictions and ACK policy remain
  open.
- [x] Verify the pure, unwired incremental Main call checkpoint fold. It
  advances contiguous batches from an immutable prior state under the same
  transition rules as the full fold. It carries no authenticated scope or
  durable replay evidence; SQLite checkpointing/compaction and ACK remain open.
- [x] Verify the additive v18 Main checkpoint and consumed-proof schema and
  canonical metadata-bound ciphertext wrappers. The schema permits placeholder
  text and does not enforce encryption; local crypto is tested separately. It
  does not write checkpoints, compact pending rows, send ACKs or advance
  cursors. Per-owner purge and replay-proof retention remain open; existing LAN
  is unchanged.
- [x] Verify the unwired read-only v18 checkpoint reader: one exact scoped
  SQLite snapshot binds checkpoint to indexed incoming history, and the
  Facade decrypts and validates metadata, token and captured session before
  restoring immutable fold state. Caller-owned async role/trust checks remain
  required; existing projection and production routing are unchanged.
- [x] Verify unwired checkpoint-aware Main projection: one scoped SQLite
  snapshot captures index, history, checkpoint and pending rows. It validates
  encrypted metadata and resumes contiguous pending updates from a checkpoint;
  absent checkpoint retains the existing incoming-based fold.
- [x] Verify unwired consumed-proof stage idempotence: a synthetic v18
  consumed row is accepted only after encrypted proof, checkpoint, incoming
  history and scoped metadata validation, with the captured rows rechecked in
  the guarded admission transaction. Pending plus proof or orphan proof fails
  closed. This adds no compaction writer, pending deletion, ACK or cursor work.
- [x] Verify the unwired Base Main-call compaction transaction: exact captured
  index/history, checkpoint CAS, contiguous pending rows and tombstones are
  checked before proof insert, checkpoint update and exact pending deletion.
  The 1,024 consumed-proof owner cap applies backpressure without eviction.
  Base checks ciphertext format only; authenticated Facade orchestration must
  validate encrypted metadata and fold before invoking it. ACK, cursor,
  retention and coordinated owner purge remain open.
- [x] Verify unwired Main call compaction Facade over one captured snapshot.
  It validates incoming/checkpoint/pending ciphertext and scoped token, folds
  contiguous updates, encrypts checkpoint/proofs and invokes guarded Base CAS.
  Pending row tokens must equal the callId-derived token. Caller supplies async
  Main role/trust policy and a captured synchronous session fence; a policy
  change observed after commit returns `compactedPolicyChanged`. Remote policy
  revocation is not atomic with SQLite. Base retains its 1,024-proof owner cap.
- [x] Verify unwired exact ACK for a consumed Main call update: pending-only
  staging never grants ACK. The Facade revalidates exact consumed proof,
  checkpoint, incoming history, replay tombstone, signed DTO and caller policy
  before the request; lost ACK is retryable with retained proof. A different
  message ID cannot reuse a consumed/checkpointed sequence. Shared mailbox
  cursor, mixed-page coordination, production/UI/native/LAN remain unwired.
- [x] Verify unwired mixed-page cursor barrier: observation scan preserves a
  raw status/info presence marker, and drain returns `blockedCallUpdate` rather
  than CAS-advancing the shared cursor when either is present. Existing call/SMS
  observations can commit and ACK; retry remains idempotent. A unified
  mixed-mailbox coordinator and production routing remain open.
- [x] Verify unwired unified mailbox scan: one raw pull preserves every item's
  order, opaque Facade-owned receipt binding and type classification within
  the 50-item page bound. Metadata is untrusted; scanning does not stage, ACK
  or CAS a cursor, and the existing mixed-page barrier remains in place.
- [x] Verify the unwired single-page mixed observation Service: process owned
  incoming call/SMS observations and stage call updates in raw page order;
  unknown/unrelated items stop the page without a continuation. Update pages
  remain blocked. Its continuation is volatile, it performs no cursor CAS or
  update ACK/compaction, and it is not connected to production routing.
- [x] Verify unwired, read-only bounded mailbox lookahead. It retains an
  immutable volatile page/item/cursor chain only on complete scans; page, item,
  conservative byte, cycle, expiry, session and unowned-type failures return
  no partial pages. A result never authorizes stage, ACK or cursor CAS. The
  retained-byte accounting does not bound one HTTP response before parsing.
- [x] Verify unwired processing of a complete captured lookahead in raw order.
  The immutable pages carry a single-use processing capability bound to the
  exact Facade and original policy/session guard callbacks. Incoming call/SMS
  use existing durable processing and ACK; call updates are staged only. No
  cursor continuation is returned or committed. After partial failure a fresh
  scan from the durable cursor is required; compaction and update ACK remain
  separate operations.
- [x] Verify unwired contiguous-prefix call compaction: validate the full
  captured pending snapshot, then compact only the longest sequence prefix
  following the checkpoint. Empty prefix returns `blockedGap`; a committed
  prefix with later pending gaps returns `compactedWithGap`. Post-commit
  policy loss retains `compactedPolicyChanged` priority. Higher pending rows
  remain untouched; no ACK/cursor or production routing is added.
- [x] Verify an unwired single consumed-update ACK Service: one fresh unified
  page permits an explicit status/info selection bound to its exact Facade and
  receipt. Durable consumed proof is required; the result grants no page or
  cursor authority. Session and caller policy are rechecked after HTTP; a remote
  ACK may already have committed when withdrawal is observed.
- [x] Verify an unwired staged-call routing scope: a separate staging API
  returns opaque Facade-owned routing data only for accepted or idempotent
  durable stages after a policy/session recheck. Resolution checks owner,
  originating Facade, captured fence and expiry. The caller must capture a
  session-bound fence; callback identity alone does not prove an account epoch.
  This scope grants no ACK, compaction or cursor authority.
- [x] Verify an unwired single-scope call compaction Service. It resolves one
  Facade-owned verified routing scope with its captured fence, then delegates
  to the compaction Facade with current owner/Main/Source policy. It preserves
  all compaction outcomes and grants no ACK or cursor authority.
- [x] Characterize supported emergency rotation and mailbox cursors with real
  PostgreSQL: an accepted lower entry remains hidden after signed recovery
  revokes its key, for both a saved higher cursor and a fresh null cursor.
  Focused Testcontainers and full clean server build, ktlint, Docker non-root
  and artifact checks passed. No production cursor behavior changed.
- [x] Characterize same-account concurrent relay admission against PostgreSQL:
  independent transactions prove the second signed admission waits on the
  first account advisory lock through commit; committed rows appear in cursor
  order, and rollback leaves a harmless sequence gap. Three focused repeats,
  full clean server build/ktlint/tests and Docker non-root/JAR checks passed.
  This does not claim global sequence contiguity or lifecycle visibility.
- [x] Characterize supported revoke and re-enrollment mailbox visibility with
  real PostgreSQL and HTTP APIs: an unexpired old Source envelope remains hidden
  after password-gated revocation and pairing a newly enrolled device, across
  all pages from both saved and fresh cursors. Focused Testcontainers, full
  clean server build/ktlint/tests and Docker non-root/JAR checks passed. This
  does not establish a schema-level terminal invariant or general cursor safety.
- [ ] Establish shared-cursor visibility safety for supported pairing/device
  transitions and any admission paths outside the characterized account lock.
  The emergency case does not prove monotonic visibility generally; a filtered
  keyset cursor alone is not a proof of completeness.
- [x] Verify unwired read-only consumed-call evidence inspection for one exact
  scanned status/info update. Current policy/session and durable proof are
  rechecked; missing evidence is unresolved and malformed rows may throw. A
  verified result does not ACK the receipt or authorize cursor advancement.
- [x] Verify unwired one-item SMS durable evidence inspection. Exact scoped
  history and replay tombstone are captured, the encrypted wrapper and signed
  canonical payload are checked, then the complete rows and current policy are
  rechecked. This read-only result grants no ACK or cursor authority.
- [x] Route incoming call observations through the indexed admission DAO:
  encrypted history, opaque Main call index and replay evidence commit together
  before ACK. SMS retains its existing admission path. Missing index on an old
  generic call projection causes replay conflict; this slice adds no migration.
- [x] Verify unwired incoming-call evidence inspection: one scoped snapshot
  binds the opaque index, encrypted history and replay tombstone to the exact
  signed call, then rechecks captured rows and current policy after decryption.
  Missing evidence is unresolved; malformed evidence fails closed. This grants
  no ACK, cursor or page-completion authority.
- [x] Verify an unwired fresh single-page local-evidence census. It examines
  owned mixed items in raw order and reports volatile counts; unknown items
  block. The result grants no ACK, cursor, receipt or page-completion authority.
- [x] Verify an unwired exact stored-observation ACK for one fresh-page call
  or SMS selection. Durable evidence and current policy are rechecked at the
  request boundary; no selection does not establish a prior ACK. No cursor or
  page-completion authority is returned, and a lost response remains uncertain.
- [x] Verify an unwired one-selected-update stage, scoped compaction and exact
  ACK operation from a fresh page. Gap, backpressure and post-commit policy
  change remain explicit; an already consumed selected update may be ACKed
  despite another gap only after exact proof verification. No cursor or page
  completion authority is returned.
- [x] Block observation cursor advancement on raw unknown or unrelated mailbox
  items. Owned call/SMS observations may be processed and ACKed first, but the
  durable cursor stays put. A fresh retry can proceed after the unowned item is
  independently removed. This barrier does not wire product receive.
- [x] Recheck exact durable call/SMS evidence at the `processObservation` ACK
  request boundary after local admission. Corrupt, missing or swapped evidence
  and withdrawn policy fail closed. A lost response or post-request denial can
  still leave the remote ACK outcome uncertain; no cursor policy is added.
- [x] Use bounded fresh-null pulls for Main `checkNow`: after each owned ACK,
  repull the mailbox head without reading or changing the shared cursor. Empty
  means quiescent at that instant; unowned or call-update items block. The older
  cursor-based Facade drain remains a separate characterization path.
- [x] Clear local relay state and history in one SQLite transaction for the
  explicit full-device reset before secure-key clearing. The separate history-only
  DAO reset retains relay transport/replay and identity metadata. Logout and
  ordinary owner history cleanup are unchanged. Server in-flight messages and
  cross-store key-clear failure are outside this transaction.
- [ ] Establish call status and information parity before launch. Connect and
  verify the existing unwired Source admission and Main stage/index/fold,
  compaction and exact-ACK slices through a safe mixed-mailbox coordinator.
  Resolve gaps, late contradictory statuses, retention and coordinated owner
  purge; verify cursor handling, reordering, retries and physical devices before
  claiming parity. Production routing and legacy LAN retirement remain open.
- [ ] Authenticate and decrypt before dispatch; atomically persist local SQLite
  effects with replay evidence and ACK only after the required commit.
- [ ] For external call/SMS platform actions, durably claim before dispatch,
  represent uncertain outcomes and never replay uncertain actions automatically;
  platform side effects cannot share a SQLite transaction.
- [ ] Verify expiry, replay conflict, lost responses, session changes and
  retry/rollback without duplicate product actions or data exposure.

### B6. Time-sensitive actions

- [x] Define an unwired, fail-closed SMS outgoing admission policy that checks
  signed type, current same-account Main-to-Source session, target, trust,
  separate SMS consent/capability and caller-supplied freshness limits.
  Evidence: `apps/mobile/test/features/sms/domain/relay_sms_action_policy_test.dart`.
  This does not supply a real consent source, durable action claim or native send.
- [ ] Define safe freshness and authorization for call/SMS actions; reject stale,
  duplicate, revoked, wrong-role or wrong-device commands instead of executing
  them late, and test at the actual facade boundary.

### B7. No silent LAN fallback

- [x] Correlate Android incoming call generations before server routing:
  PR [#280](https://github.com/yildizib/mirror-line/pull/280) merged as
  `154a251c1`; exact-head [CI](https://github.com/yildizib/mirror-line/actions/runs/47286306830)
  passed 8/8. Native callbacks use process-local opaque tokens, and the Dart
  consumer retains at most two admitted call associations. A deleted call row
  cannot be updated or forwarded from stale memory after device reset. Posted
  callbacks from a destroyed Service are fenced. Unknown or evicted generations
  fail closed. Android JVM tests cover the Service dispatch/onDestroy boundary;
  physical telephony, call-log behavior, and OS-managed restart remain open.
  No call transport selection or production server ingress is implied.
- [x] Add an independent Source call transport preference foundation scoped to
  the authenticated account and active Source device. PR #281 merged as
  `59776589a`; [exact-head CI](https://github.com/yildizib/mirror-line/actions/runs/47290191353)
  passed 8/8. Distinguish missing
  selection from invalid data or storage errors: a later production caller must
  retain the existing legacy authorization guard for missing selection, and
  fail closed on invalid/error. Explicit server selection never grants consent
  or permits LAN fallback. Selection, UI, native dispatch and call parity remain
  separate work; test session changes, ABA and same-scope write ordering.
  Preferences IO and session changes are not cross-store atomic; serialization
  in this slice is limited to one Dart isolate. An isolate-wide revision
  invalidates captured choices when any writer starts. Reads fail closed while
  any call preference write is pending, including a write for another scope;
  a stalled writer therefore also delays new reads in that isolate. Overlapping
  same-scope writes use invocation-ordered intents, including while an older
  operation is still resolving its authenticated scope.

- [ ] Connect the foreground incoming call ring to the selected server route,
  with the separate call-observation grant, current session/role, trusted Main,
  OS capability, captured generation and guarded SQLite admission. Explicit
  server selection never falls back to LAN. Server-owned caller-info and status
  updates are held; call parity, background/restart receive and physical-device
  acceptance remain open. Legacy tokenless input continues under the existing
  local Source and queue guard; ambiguous tokenless follow-ups cannot attach to
  a tokened episode. A single strict versioned installation policy replaces the
  unwired v1 preference, without migration of v1 (which had no product caller).
  With no signed-in owner, a valid policy with no server choices preserves the
  old Source guard; any server choice, corruption or read error blocks routing.
  Selecting the last server scope back to legacy restores that legacy route.
  Policy writes are serialized across scopes within the UI Dart isolate only;
  other-isolate/process writers are unsupported. Preference persistence and
  account changes are not one transaction. Committed records or accepted HTTP
  requests cannot be recalled by later withdrawal.

- [x] Characterize native SMS aggregation before choosing event identity. The
  owner JVM test shows two identical same-sender deliveries at 0 and 699 ms
  become one concatenated `hellohello` emission at 1399 ms; deliveries after
  each 700 ms quiet flush produce separate emissions. Different senders have
  separate pending buffers. Withdrawing an old epoch cancels its pending work
  and its stale callbacks cannot emit into the new epoch. This is a synthetic
  owner-level characterization, not proof of Android broadcast identity,
  physical-device parity, stable IDs or idempotency. Event cardinality is
  already lost within the quiet window; identity and safe production handling
  remain open. Local QA: focused `SmsReceiverOwnerTest` and full Android JVM
  tests passed; Dart formatting checked 539 files with no changes, fatal-info
  Dart and Flutter analysis passed, all 1,792 Flutter tests passed, and the
  debug APK built. Exact code-head CI `c79d132c`:
  [run 47187454947](https://github.com/yildizib/mirror-line/actions/runs/47187454947)
  passed 8/8 with 1,878 mobile tests, zero skipped, 91.376547% aggregate
  coverage, complete sources, Android JVM and release APK.

- [x] Verify the additive v19 Source-scoped encrypted SMS capture foundation.
  It is not wired to native events, delivery, retry or retention. Legacy SMS
  rows are not copied or attributed. The table is encrypted at insertion and is
  not part of the one-time legacy plaintext migration; its checkpoint indices
  remain unchanged. Explicit full-device reset removes these captures before
  local key clearing. Native event identity, production capacity policy,
  retention and restart retry policy remain open before production wiring.
  Local QA:
  19 focused and 1,773 full mobile tests passed; Dart formatting, fatal-info
  Dart/Flutter analysis and debug APK passed. Exact code-head CI `43fe8ce`:
  [run 47150306032](https://github.com/yildizib/mirror-line/actions/runs/47150306032)
  passed 8/8 with 1,802 mobile tests, zero skipped, 91.249742% aggregate
  coverage, Android JVM and release APK.

- [x] Verify unwired Source SMS capture capacity admission with explicit
  per-Source and device-wide limits and typed backpressure without eviction.
  Callers can supply different limits, so a common enforced policy/version is
  required before claiming a device-wide bound. No product limits, retention
  or user-facing recovery are selected. Local QA: 13 focused and 1,779 full
  mobile tests passed, with clean formatting, fatal-info Dart/Flutter analysis
  and debug APK. Exact code-head CI `98a7f052`:
  [run 47154872562](https://github.com/yildizib/mirror-line/actions/runs/47154872562)
  passed 8/8 with 1,808 mobile tests, zero skipped, 91.249587% aggregate
  coverage, Android JVM and release APK.

| Task | Owner | Criteria | Completion evidence | Status |
| --- | --- | --- | --- | --- |
| B7.W1 | Developer | W1–W3 | Fixture a95706ca, full local suite 1,882 passed | Tamamlandı |
| B7.W2 | Tester | W1–W3 | Independent fixture 4/4 passed | Tamamlandı |
| B7.W3 | Reviewer and Architect | W1–W3 | Reviewer and Architect accepted a95706ca | Tamamlandı |
| B7.W4 | PO and Developer | W1–W3 | PR #273 merged as fcd9dc662; CI 8/8 | Tamamlandı |

- [ ] Validate the narrow Source SMS selection and dispatcher foundation. A
  foreground-scoped, content-free warning reports a missing server route
  before recording. A separate warning reports an unconfirmed outcome when the
  current server route throws; it makes no claim about recording or delivery.
  Both expire on ingress invalidation and late errors cannot warn a new owner.
  Local QA for this slice: 40 focused and 1,792 full tests passed, formatting
  (539 files), Dart and Flutter analysis and debug APK passed. Exact code-head
  CI `72ea3efb`:
  [run 47184900483](https://github.com/yildizib/mirror-line/actions/runs/47184900483)
  passed 8/8 with 1,868 mobile tests, zero skipped, 91.366906% aggregate
  coverage, complete sources, Android JVM and release APK. Delivery and
  physical-device parity remain unverified.
  Earlier local QA passed:
  36 focused and 1,788 full tests (zero failures), formatting (539 files, zero
  changes), fatal-info Dart and Flutter analysis, and a debug APK build.
  Prior head `d63ebf65` passed 8/8 in
  [CI run 47181409044](https://github.com/yildizib/mirror-line/actions/runs/47181409044):
  1,864 tests, zero skipped, 91.367321% coverage, complete sources and release
  APK. An account/device-scoped persistent legacy/server choice is separate from consent
  and exposed in the Source permissions UI. The selected server route captures
  a foreground SMS-purpose lease and uses one record, encrypted enqueue and
  targeted POST; selection or server errors do not fall back to LAN. If the
  selection or account cannot be read, even legacy SMS forwarding is blocked.
  This fail-closed behavior is intentional while the legacy peer has no
  account/device owner binding. An account switch could otherwise send a new
  account's SMS to the previous account's LAN peer. No legacy-user data
  migration is introduced. Retire the obsolete LAN queue safely after the #195
  UI and #196 physical parity gates; do not migrate its queued work. Local
  recording may succeed before a server failure; POST is not Main delivery.
  If the relay provider is unavailable, the current path fails closed. Do not
  move recording before relay readiness into the ownerless global `sms_message`
  table: it lacks an account-switch/withdrawal transaction fence. The no-migration
  decision covers legacy pairing, records and queues; a new server-only additive
  table is not categorically prohibited but is outside this narrow slice. QA and
  #195/#196 acceptance remain open.
  Code head `8d78575` passed 8/8 CI; LAN retirement and product parity remain
  open.
- [x] Verify the missing-preference fail-closed Source SMS flow on the exact
  head. A missing account/device preference is unselected and permits no native
  record, send or ingress; EN/TR presents two explicit choices, while actual
  role or storage errors hide the controls. Focused local tests passed 47/47,
  including account A → B with real preference storage and a fake native
  boundary; fatal Dart analysis and formatting passed. Explicit legacy selection
  still carries the ownerless peer risk; #195/#196 parity remains open. CI run
  47129664017 at `9651183e` passed 8/8, including Android JVM and release APK;
  1,788 tests passed, zero skipped, with 91.186766% aggregate coverage.
- [x] Verify the fail-closed guard for historical owner-unbound
  legacy `sms_incoming` queue rows: reconnect flush must hold them without
  sending to a newly selected peer or explicitly marking/deleting them.
  Exact-head CI run
  47115793537 at `6de57906` passed 8/8, including Android JVM and release APK;
  mobile QA recorded 1,782 passed, zero skipped and 91.193999% aggregate
  coverage. TTL and queue-capacity pressure remain open until safe LAN queue
  retirement after the #195 and #196 gates; holding rows is not offline
  delivery parity.
- [x] Verify the Dart native ingress extraction on the exact PR head. Handler
  ownership is now app-lifecycle scoped and independent of legacy `SyncFacade`;
  product events and legacy network-change subscriptions use separate paths.
  Focused tests cover registration, teardown and delivery without a LAN facade.
  Exact-head CI run 47091785879 passed 8/8 at `8d78575`.
- [ ] Verify the in-progress foreground server SMS ingress and Android receiver
  ownership on the exact PR head. The receiver uses an epoch to reject stale
  server events/stops, and legacy SMS selection guards prevent new legacy sends
  when server transport is selected. Focused local Dart and Android JVM tests
  cover these boundaries. Exact-head run 47095117700 at `42d97ab` passed 8/8,
  including Android JVM and release APK; mobile QA recorded 1,716 passed,
  zero skipped, 91.113563% aggregate coverage, no missing sources and
  `collection_complete=true`. Physical evidence remains open.
  Selection changes cannot recall a legacy send or queued work already in
  flight. A failed native stop keeps old events fail-closed; the pending-stop
  token survives Service and ProviderContainer instances within one Dart isolate.
  Recovery on a distinct engine in the same Android process passed the controlled Android lifecycle tests. Real-device acceptance remains open.

  | Task | Owner | Criteria | Dependency | Completion evidence | Status |
  | --- | --- | --- | --- | --- | --- |
  | B7.E1 | Developer | K1–K3 | Architecture decision | f324082 + fixture f1fad317, local mobile QA | Tamamlandı |
  | B7.E2 | Tester | K1–K3 | Fixed revision | Java 21 JVM suite passed 11/11, zero skipped | Tamamlandı |
  | B7.E3 | Reviewer and Mimar | K1–K3 | Fixed revision | Reviewer and Mimar accepted fixture f1fad317 | Tamamlandı |
  | B7.E4 | PO and Developer | K1–K3 | B7.E2–E3 | f90f4d37, [CI 8/8](https://github.com/yildizib/mirror-line/actions/runs/47238012995) | Tamamlandı |


  B7.E1 — Candidate 16442ddb/a5a6d697/70968b64/7235b687 returned to Developer: Reviewer and Mimar require evidence through the registered bridge handler and lifecycle listener. Closed on fixture f1fad317 with independent JVM and architecture review.

  Foreground consent loss, POST uncertainty, process restart and retry
  authority, Main receive/history UI and physical parity remain open.
- [x] Resolve and verify the mobile-quality collection gate on the exact head.
  CI run 47087241985 at `5e4b266` reported 1,699 passed, zero skipped and
  91.0867% aggregate coverage, but failed collection completeness because the
  declaration-only `source_sms_transport.dart` was missing from source evidence.
  The corrected gate passed in run 47091785879 at `8d78575`: 1,710 tests
  passed, zero skipped, 91.098074% aggregate coverage, no missing sources and
  `collection_complete=true`. All eight CI jobs passed.

- [x] Exercise selected foreground notification offline, lost-response and retry
  without LAN queue admission in the two-client test. Evidence: focused
  `apps/mobile/test/acceptance/two_client_notification_relay_test.dart`.
  This uses a server substitute and does not establish physical parity.
- [ ] Make the selected server path authoritative; server errors must not
  silently send product events or actions through legacy LAN.

### B8. Wake and recovery

- [ ] Verify content-free mock wake and deterministic recovery under the approved
  lifecycle/consent policy. Production credentials and physical push are #197.

### B9. Legacy transport removal

- [x] Remove the unused `PairingController.sendPairingRequest` entry and its
  sole service delegation, `LegacyPairingService.send`. Retained facade and
  handshake paths are unchanged; the remaining LAN retirement stays open.

- [ ] After B1, remove only replaced LAN discovery, UDP/subnet scan, direct TCP,
  reconnect and related UI with their production references and tests updated.
  Retire the A3 legacy scanner-handshake injection seam as part of this removal.

### B10. Permissions and dependencies

- [ ] Remove only permissions and packages proven exclusive to retired paths;
  retain internet, native product capabilities and OS behavior still in use.

### B11. Data and identity

- [ ] Inventory storage readers/writers before removing obsolete tables or
  fields. Preserve account/device identity, keys, trust, consent and history;
  no legacy data migration or implicit reset. Durable session commit and
  restart recovery remain open: the process-local foreground grant starts
  disarmed and persisted tokens alone do not authorize automatic receive.
  The v1 token, device association and registered keys occupy separate secure
  records. `SecureKeyValueStore` defines no transaction, compare-and-swap or
  crash-atomicity contract. Durable eligibility requires all session mutators
  to share a generation and writer fence; until that is established, retain
  process-local disarm. Do not attribute ownerless legacy records to a Source.

### B12. Delivery evidence

- [x] Verify the first B2/B3/B7 slice locally: Dart formatting and fatal-info
  Dart/Flutter analysis clean; 1,492 mobile tests passed with zero skips;
  aggregate line coverage 89.841%, changed call DTO 97.101% and SMS DTO 100%;
  debug APK built. This is foundation and regression evidence, not server
  product delivery or physical parity.
- [x] Verify the added call-update DTO, SMS action policy and server signature
  binding test locally: Dart formatting and both analyzers clean; 1,497 mobile
  tests passed with zero skips; aggregate coverage 89.885%, new call-update
  DTO 100% and SMS action policy 96.296%; debug APK built. Full server Gradle
  build, integration tests and coverage passed using Colima's Docker socket;
  the server image built and its non-root readable JAR check passed. These
  tests do not establish live product forwarding or physical parity.
- [x] Verify the B5 legacy-storage characterization with the whole mobile
  suite: 1,498 tests passed, zero skipped; Dart formatting and fatal-info
  Dart/Flutter analysis clean. Existing debug APK and server checks remain
  valid because this slice changes only a mobile test and documentation.
- [x] Verify the unwired v13 observation projection and schema upgrades:
  1,506 mobile tests passed, zero skipped, aggregate coverage 89.923%; changed
  database source 96.970% and sync DAO 91.152%. Dart formatting, fatal-info
  Dart/Flutter analysis, debug APK and graph update passed. The v12 test
  expectation found by the whole suite was fixed before this clean rerun.
- [x] Verify bounded projection history and call/SMS send guards: 1,510 mobile
  tests passed, zero skipped, aggregate coverage 89.932%; changed sync DAO
  91.363% and encrypted relay facade 90.332%. Formatting, fatal-info Dart and
  Flutter analysis, debug APK and graph update passed. Independent review
  caught and corrected a notification-only Settings history scope mismatch.
- [x] Verify the local encryption entry point: 1,511 mobile tests passed,
  zero skipped, aggregate coverage 89.936%; changed sync DAO 91.322%.
  Formatting, fatal-info Dart/Flutter analysis, debug APK and graph update
  passed. Typed pull, ACK and production consent remain open.
- [x] Verify generic bypass guard and mixed-page scan: 1,514 mobile tests
  passed, zero skipped, aggregate coverage 89.945%; changed encrypted relay
  facade 90.805%. Formatting, fatal-info Dart/Flutter analysis, debug APK and
  graph update passed. This scan is not product delivery or physical proof.
- [x] Verify the unwired observation processor: 1,514 mobile tests passed,
  zero skipped, aggregate coverage 89.966%; changed encrypted relay facade
  91.795%. Formatting, fatal-info Dart/Flutter analysis, debug APK and graph
  update passed. This does not certify production consent, cursor, UI history
  or physical parity.
- [x] Verify merged #256 consent base with the #198 branch: 1,524 mobile
  tests passed, zero skipped, aggregate coverage 90.031%; formatting,
  fatal-info Dart/Flutter analysis, debug APK and graph update passed.
  Production receiver consent, cursor and physical proof remain open.
- [x] Verify the unwired v14 observation cursor primitive: 1,528 mobile
  tests passed, zero skipped, aggregate coverage 90.042%; changed database
  97.170% and sync DAO 91.613%. Formatting, fatal-info Dart/Flutter analysis,
  debug APK and graph update passed. Page coordination and physical proof
  remain open.
- [x] Verify the unwired bounded observation coordinator: 1,531 mobile
  tests passed, zero skipped, aggregate coverage 90.058%; changed relay
  facade 92.343%. Formatting, fatal-info Dart/Flutter analysis, debug APK
  and graph update passed. Production policy and physical proof remain open.
- [x] Verify bounded signed observation declarations and expiry: 1,534 mobile
  tests passed, zero skipped, aggregate coverage 90.080%; changed call DTO
  97.590%, SMS DTO 100% and relay facade 92.568%. Formatting, fatal-info
  Dart/Flutter analysis, debug APK and graph update passed. Production Source
  grant enforcement, Main policy and physical parity remain open.
- [x] Verify the unwired captured Source lease guard: 1,539 mobile tests
  passed, zero skipped, aggregate coverage 90.104%; changed consent Service
  95.798% and new guard 100%. Formatting, fatal-info Dart/Flutter analysis,
  debug APK and graph update passed. End-to-end outbox admission and physical
  proof remain open.
- [x] Verify exact-row observation flush: 1,539 mobile tests passed, zero
  skipped, aggregate coverage 90.120%; changed sync DAO 91.730% and relay
  facade 93.082%. Formatting, fatal-info Dart/Flutter analysis, debug APK
  and graph update passed. The Service adapter and physical proof remain open.
- [x] Verify the unwired Source observation adapter: 1,539 mobile tests
  passed, zero skipped, aggregate coverage 90.123%; changed adapter 97.059%
  and relay facade 93.111%. Formatting, fatal-info Dart/Flutter analysis,
  debug APK and graph update passed. Transaction fencing, retention and
  physical proof remain open.
- [x] Verify synchronous SQLite admission fencing: 1,540 mobile tests
  passed, zero skipped, aggregate coverage 90.150%; changed consent Service
  96.212%, sync DAO 91.793%, relay facade 93.182% and lease guard 100%.
  Formatting, fatal-info Dart/Flutter analysis, debug APK and graph update
  passed. Bounded orphan retention and physical proof remain open.
- [x] Verify scoped local orphan cleanup: 1,545 mobile tests passed, zero
  skipped, aggregate coverage 90.161%; changed sync DAO 92.159% and relay
  facade 93.279%. Formatting, fatal-info Dart/Flutter analysis, debug APK
  and graph update passed. Automatic lifecycle integration, in-flight POST
  coordination and physical proof remain open.
- [x] Verify the unwired Main observation policy: 1,549 mobile tests passed,
  zero skipped, aggregate coverage 90.221%; changed account facade 97.552%,
  relay facade 93.426% and new Main Service 98.611%. Formatting, fatal-info
  Dart/Flutter analysis, debug APK and graph update passed. Production
  composition, scoped history and physical proof remain open.
- [x] Verify targeted Source cleanup coordination and read-only Main call
  history: 1,557 mobile tests passed, zero skipped, aggregate coverage
  90.294%; changed relay facade 93.678%, sync DAO 92.234%, stored wrapper
  100%, history Facade 98.667% and Service 100%. Formatting, fatal-info
  Dart/Flutter analysis, debug APK and graph update passed. General outbox
  coordination, UI presentation, production receive and physical proof remain
  open.
- [x] Verify generic observation bypass closure and read-only Main SMS history:
  1,564 mobile tests passed, zero skipped, aggregate coverage 90.336%; changed
  relay facade 93.690%, SMS history Facade 98.684% and Service 100%.
  Formatting, fatal-info Dart/Flutter analysis, debug APK and graph update
  passed. UI presentation, production receive and physical proof remain open.
- [x] Verify the behavior-preserving SMS record seam and shared history guard:
  1,569 mobile tests passed, zero skipped, aggregate coverage 90.331%; changed
  SMS Facade 95.035%, both typed history Facades 100%, internal reader 100%.
  Formatting, fatal-info Dart/Flutter analysis, debug APK and graph update
  passed. Explicit transport selection, production receive, UI and physical
  proof remain open.
- [x] Verify the explicit unwired Main receive Service: 1,573 mobile tests
  passed, zero skipped, aggregate coverage 90.355%; new Service 100%.
  Formatting, fatal-info Dart/Flutter analysis, debug APK and graph update
  passed. Projection/cursor transaction fencing, production caller, scoped
  UI visibility and physical proof remained open at that checkpoint.
- [x] Verify observation projection transaction fencing: 1,578 mobile tests
  passed, zero skipped, aggregate coverage 90.361%; changed account Facade
  97.619%, sync DAO 92.262% and relay Facade 93.738%. Formatting, fatal-info
  Dart/Flutter analysis, debug APK and graph update passed. Cursor CAS/reset
  fencing, remote revocation window, production UI and physical proof remain
  open.
- [x] Verify observation cursor transaction fencing: 1,587 mobile tests passed,
  zero skipped, aggregate coverage 90.383%; changed sync DAO 92.289% and relay
  Facade 93.762%. Formatting, fatal-info Dart/Flutter analysis, debug APK and
  graph update passed; exact-head CI was 8/8 green. Remote revocation,
  production UI/receive and physical proof remain open.
- [x] Verify the unwired Source call/SMS adapters and Main history UI-service:
  1,594 mobile tests passed, zero skipped, aggregate coverage 90.400%; new
  call/SMS Services and fail-closed provider dependencies reached 100% line
  coverage, UI-service 92.708%. Formatting, fatal-info Dart/Flutter analysis,
  debug APK and graph update passed. Independent review found that production
  history exposure still requires automatic account/session invalidation;
  production route, status parity, receive wiring and physical proof remain open.
- [x] Verify call update DTO validity and local account invalidation fencing:
  1,600 mobile tests passed, zero skipped, aggregate coverage 90.433%; changed
  call update DTO 100%, Source purpose Service 97.959%, account Facade 97.655%,
  Main history UI-service 92.929%. Formatting, fatal-info Dart/Flutter analysis,
  debug APK and graph update passed. Synchronous listener reentry at refresh
  and token mutation intent is covered. This does not establish call update
  delivery, UI route exposure, remote role change detection or physical parity.
- [x] Verify guarded call update outbox and Main history Service composition:
  1,602 mobile tests passed, zero skipped, aggregate coverage 90.459%; changed
  Source observation guard 100%, outbox Service 97.674%, DAO 92.308%, relay
  Facade 93.785%, history Facade composition 100%. Formatting, fatal-info
  Dart/Flutter analysis, debug APK and graph update passed. Real SQLite
  retention boundaries, owner isolation, exact encrypted retry, generic
  outbound/inbound exclusion, and Service architecture checks passed. Native
  call updates, Main merge/ACK, UI route and physical proof remain open.
- [x] Verify prelaunch call sequence DTOs: 1,604 mobile tests passed, zero
  skipped, aggregate coverage 90.456%; incoming call DTO 97.727% and call
  status/info DTO 100%. Formatting, fatal-info Dart/Flutter analysis, debug APK
  and graph update passed. Durable Source allocation and Main update projection
  remain open; this schema alone does not establish ordering or delivery.
- [x] Verify unwired Source call sequence admission: 1,614 mobile tests passed,
  zero skipped, aggregate coverage 90.493%; changed call token 94.737%,
  KeyStore 80.220%, sync DAO 92.912%, relay Facade 93.675%, outbox Service
  97.101%. Formatting, fatal-info Dart/Flutter analysis, debug APK and graph
  update passed. Controlled concurrent key creation, failed-write retry,
  account-scoped counter admission/rollback, and decoded concurrent update
  sequence assertions passed. Native status delivery, Main merge/ACK, UI
  route and independent-device parity remain open. Exact-head CI on `336d40b`
  passed 8/8.
- [x] Verify the pure Main call update fold: 1,621 mobile tests passed, zero
  skipped, aggregate coverage 90.528%; the new fold reached 100% line
  coverage. Formatting, fatal-info Dart/Flutter analysis, debug APK and graph
  update passed. Permutations, sequence-versus-time ordering, per-field null
  semantics, status conflicts and a 64-entry snapshot bound passed. The fold
  is unwired and only valid for the complete supplied set; incremental
  persistence, gap/compaction policy, Main receive/ACK and physical proof
  remain open. Exact-head CI on `d701ef6` passed 8/8.
- [x] Verify Main call scope token derivation: delegated QA passed 1,624 mobile
  tests, zero skipped, aggregate coverage 90.528%; the changed token module
  reached 93.333% line coverage. Formatting, fatal-info Dart/Flutter analysis,
  debug APK, graph update and diff check passed. Main and Source derivations
  are purpose-separated and valid multibyte call IDs remain accepted. This
  adds no Main index, persistence, receive, ACK or physical evidence; exact-head
  CI for this slice remains open.
- [x] Verify contiguous-prefix Main fold: delegated QA passed 1,625 mobile
  tests, zero skipped, aggregate coverage 90.529%; the fold reached 100% line
  coverage. Formatting, fatal-info Dart/Flutter analysis, debug APK, graph
  update and diff check passed. Gaps are rejected before status/info apply;
  durable pending, late contradictions and ACK policy remain open. Exact-head
  CI on `43f1bb6` passed 8/8.
- [x] Verify unwired v16 Main pending staging: delegated QA passed 31 focused
  tests and 1,627 randomized mobile tests, zero skipped; aggregate coverage
  90.572%, database 97.458% and sync DAO 93.353%. Formatting, fatal-info
  Dart/Flutter analysis, debug APK, graph update and diff check passed. The
  scoped encrypted pending row, replay tombstone and inbox removal share a
  guarded SQLite transaction with call/owner capacity limits. Production
  authentication, Main index/merge, retention/purge, receive/ACK and physical
  proof remain open; exact-head CI on `7002297` passed 8/8.
- [x] Verify metadata-bound Main pending encryption: delegated QA passed 29
  focused DAO tests and 1,628 randomized mobile tests, zero skipped; aggregate
  coverage 90.603%, sync DAO 93.444%. Formatting, fatal-info Dart/Flutter
  analysis, debug APK, graph update and diff check passed. Scope, token,
  message type/ID, sequence and deadline are inside the local ciphertext and
  checked against row metadata on read. Authenticated token derivation,
  production receive, merge, ACK, retention and physical proof remain open;
  exact-head CI for this slice remains open.
- [x] Verify scoped Main pending-call reads: delegated QA passed 34 focused
  tests and 1,633 randomized mobile tests, zero skipped; aggregate coverage
  90.625%, new reader 93.750%, sync DAO 93.548%. Formatting, fatal-info
  Dart/Flutter analysis, debug APK, graph update and diff check passed. The
  Facade re-derives the token from decrypted call ID, checks every row's
  encrypted metadata and rejects the whole snapshot on corruption or local
  session loss. Full async trust/role policy, receive, merge, ACK, retention
  and physical proof remain open; exact-head CI on `1bdded3` passed 8/8.
- [x] Verify unwired v17 incoming-call index: delegated QA passed 34 focused
  DAO/migration tests and 1,635 randomized mobile tests, zero skipped;
  aggregate coverage 90.661%, sync DAO 93.934%, database 97.581%. Formatting,
  fatal-info Dart/Flutter analysis, debug APK, graph update and diff check
  passed. Main-local token, encrypted incoming history, opaque index, replay
  evidence and inbox removal commit together under a synchronous fence.
  Receive, pending merge, ACK, retention/purge and physical parity remain
  open; exact-head CI for this slice remains open.
- [x] Verify read-only Main indexed call projection: delegated QA passed 36
  focused tests and 1,640 randomized mobile tests, zero skipped; aggregate
  coverage 90.671%, new projection 91.667%, sync DAO 93.998%. Formatting,
  fatal-info Dart/Flutter analysis, debug APK, graph update and diff check
  passed. Exact indexed incoming ciphertext and bounded pending updates are
  fully validated before a contiguous fold returns. Indexed history and
  pending updates are separate reads; a future concurrent drain requires a
  stable snapshot or revision fence before production exposure. Async trust/
  role checks, receive, ACK, retention and physical parity remain open;
  exact-head CI for this slice remains open.
- [x] Verify one-transaction Main projection snapshot: index, linked history
  and scoped pending rows are read under one SQLite transaction before decrypt.
  A two-connection test accepts either SQLite writer locking or a concurrent
  commit; it verifies the captured and subsequent views, not that a concurrent
  commit occurred. The snapshot follows SQLite transaction isolation; it does
  not add remote trust, receive, ACK, UI or retention behavior. Delegated QA:
  13 focused and 1,643 full mobile tests passed, zero skipped; aggregate
  coverage 90.6399%, projection 91.6667%, pending reader 92.5373% and sync DAO
  93.3278%. Formatting, fatal-info Dart and Flutter analyses, debug APK, graph
  update and diff check passed. Exact-head CI remains pending.
- [x] Verify unwired Main call-update authenticated staging: delegated QA
  passed 37 focused and 1,643 randomized full mobile tests, zero skipped;
  aggregate coverage 90.6775%, encrypted relay Facade 94.3598% and policy
  97.4684%. Formatting, fatal-info Dart and Flutter analyses, debug APK, graph
  update and diff check passed. The separate staging path sends no ACK and
  does not establish production receive or physical-device parity; exact-head
  CI remains pending.
- [x] Verify pure incremental call checkpoint fold: delegated QA passed 11
  focused and 1,646 randomized mobile tests, zero skipped; aggregate coverage
  90.6831%, fold 49/49 lines (100%). Formatting, fatal-info Dart and Flutter
  analyses, debug APK, graph update and diff check passed. Persistence, scope
  binding, replay evidence, compaction, ACK and production wiring remain open;
  exact-head CI remains pending.
- [x] Verify v18 checkpoint/proof foundation: delegated QA passed 38 focused
  and 1,650 randomized mobile tests, zero skipped; aggregate coverage 90.7304%,
  new wrapper 123/125 lines (98.4%) and database 129/132 lines (97.7273%).
  Formatting, fatal-info Dart and Flutter analyses, debug APK, graph update and
  diff check passed. Writer, compaction, replay integration, owner purge,
  retention, ACK/cursor and production/physical parity remain open; exact-head
  CI remains pending.
- [x] Verify read-only checkpoint reader: delegated QA passed 51 focused and
  1,658 full mobile tests, zero skipped; aggregate coverage 90.7395%, reader
  59/63 lines (93.6508%) and fold 62/63 lines (98.4127%). Formatting,
  fatal-info Dart and Flutter analyses, debug APK, graph update and diff check
  passed. Consumed-proof retention timestamp/bounds and coordinated owner purge
  of checkpoint/index/history remain undecided. Writer, compaction, replay,
  ACK/cursor, UI, production/LAN and physical parity remain open; exact-head CI
  remains pending.
- [x] Verify checkpoint-aware Main projection: delegated QA passed 25 focused
  and 1,662 randomized mobile tests, zero skipped; aggregate coverage 90.7520%,
  projection 40/43 lines (93.0233%), checkpoint reader 74/80 (92.5%) and sync
  DAO 1,155/1,236 (93.4466%). Formatting, fatal-info Dart and Flutter analyses,
  debug APK, graph update and diff check passed. Writer, compaction, pending
  deletion, replay, ACK/cursor, UI and production/LAN remain open; exact-head
  CI remains pending.
- [x] Verify consumed-proof stage idempotence: delegated QA passed 35 focused
  and 1,663 randomized mobile tests, zero skipped; aggregate coverage 90.7909%,
  sync DAO 1,269/1,351 lines (93.9304%). Formatting, fatal-info Dart and
  Flutter analyses, debug APK, graph update and diff check passed. Consumed rows
  are synthetic in this test: compaction writer, pending deletion, ACK/cursor,
  retention, owner purge and production wiring remain open; exact-head CI is
  pending.
- [x] Verify Base-only atomic Main-call compaction: delegated QA passed 48
  focused and 1,666 randomized mobile tests, zero skipped; aggregate coverage
  90.8220%, sync DAO 1,384/1,470 lines (94.1497%). Formatting, fatal-info Dart
  and Flutter analyses, debug APK, graph update and diff check passed. Valid
  encrypted fixture projection equivalence, checkpoint create/advance, CAS,
  rollback, restart, higher pending preservation and cap backpressure passed.
  A 15-test focused rerun passed after adding guard-denial rollback checks
  after proof insert, checkpoint write and pending deletion. The two-writer
  test uses the same DAO admission coordinator; it does not
  establish cross-isolate or cross-process writer behavior. Production caller
  authorization, ACK/cursor, routing, retention and owner purge remain open;
  exact-head CI is pending.
- [x] Verify unwired Main compaction Facade and pending-token scope check:
  delegated QA passed 70 focused and 1,675 randomized mobile tests, zero
  skipped; aggregate coverage 90.8418%, new Facade 71/75 lines (94.6667%) and
  pending reader 67/71 (94.3662%). Formatting, fatal-info Dart and Flutter
  analyses, debug APK, graph update and diff check passed. Caller-provided async
  policy cannot atomically detect remote revocation during SQLite commit.
  ACK/cursor, UI/native/LAN/production, owner purge, retention and physical
  parity remain open; exact-head CI is pending.
- [x] Verify exact consumed-update ACK and compacted-sequence conflict:
  delegated QA passed 39 focused and 1,675 randomized mobile tests, zero
  skipped; aggregate coverage 90.8514%, sync DAO 1,449/1,539 lines (94.1520%)
  and relay Facade 667/709 (94.0762%). Formatting, fatal-info Dart and Flutter
  analyses, debug APK, graph update and diff check passed. Tests cover pending
  rejection, consumed ACK, lost-response retry and pre-request revocation.
  Shared cursor, mixed-page coordinator, retention/owner purge, production and
  physical parity remain open; exact-head CI is pending.
- [x] Verify mixed-page shared-cursor barrier: delegated QA passed 12 focused
  and 1,675 randomized mobile tests, zero skipped; aggregate coverage 90.8551%,
  relay Facade 675/717 lines (94.1423%) and receive Service 52/52 (100%).
  Formatting, fatal-info Dart and Flutter analyses, debug APK, graph update and
  diff check passed. Status/info pages return `blockedCallUpdate` without a
  cursor CAS; mixed-page retry and existing observation idempotence are covered.
  Unified coordination, production/UI/native/LAN and retention remain open;
  exact-head CI is pending.
- [x] Verify read-only unified mailbox scan: delegated QA passed 9 focused
  and 1,676 randomized mobile tests, zero skipped; aggregate coverage 90.8676%,
  relay Facade 706/748 lines (94.3850%). Formatting, fatal-info Dart and Flutter
  analyses, debug APK, graph update and diff check passed. All item types and
  order are retained with opaque receipt binding; type metadata is untrusted.
  The scan does not stage, ACK or advance a cursor. Mixed-page coordination,
  retention, production routing and physical parity remain open; exact-head CI
  is pending.
- [x] Verify the unwired single-page mixed observation Service: delegated QA
  passed 13 focused and 1,676 full mobile tests; analyses, debug APK, coverage
  and graph checks passed. Update-before-incoming, gap staging, partial ACK
  retry, unowned blockers and session/role withdrawal are covered. Cursor CAS,
  update ACK, lookahead, production routing and physical parity remain open.
- [x] Verify read-only bounded unified mailbox lookahead: delegated QA passed
  15 focused and 1,684 full mobile tests, zero skipped; aggregate coverage
  90.8771%. Analyses, debug APK, graph update and diff check passed. A full
  50-item page followed by update-before-incoming, distinct receipt bindings,
  limits and changed server membership are covered. Lookahead does not decrypt
  sequence data, establish delivery or authorize cursor advancement. Production
  coordinator, retention and physical parity remain open; exact-head CI is
  pending.
- [x] Verify captured-page processing: delegated QA passed 10 focused and
  1,684 full mobile tests, zero skipped; aggregate coverage 90.8923%. Analyses,
  debug APK, graph update and diff check passed. The server substitute uses
  distinct receipts and purges the exact ACKed item even on lost response; the
  fresh scan observes changed page membership. Update-before-incoming, SMS,
  single-use/owner/session/policy fences and no processing-time pull or cursor
  CAS are covered. Durable ACK-intent recovery, unified cursor coordination,
  retention, production routing and physical parity remain open; exact-head
  CI is pending.
- [x] Verify contiguous-prefix call compaction: delegated QA passed 28 focused
  and 1,689 full mobile tests, zero skipped; aggregate coverage 90.9051%.
  Formatting, analyses, debug APK, graph update and diff check passed. Coverage
  includes [1,3] prefix then [2,3], blocked gap, checkpoint overlap, corrupt
  later row, policy loss and a 64-row batch. ACK/cursor, retention, production
  routing and physical parity remain open; exact-head CI is pending.
- [x] Verify single consumed-update ACK Service: delegated QA passed 2 focused
  real SQLite/crypto tests and 1,689 full mobile tests, zero skipped; aggregate
  coverage 90.9115% and Service coverage 25/26 lines. Analyses, debug APK,
  graph update and diff check passed. Tests cover [1,3] prefix proof versus
  pending gap, exact receipt, mixed unowned item, lost ACK with purge, foreign
  item and post-request policy/session withdrawal. Shared cursor coordination,
  retention, owner purge, production routing and physical parity remain open;
  exact-head CI is pending.
- [x] Verify staged-call routing scope: delegated QA passed 2 focused real-key
  SQLite tests and 1,689 full mobile tests, zero skipped; aggregate coverage
  90.9079%. Analyses, debug APK, graph update and diff check passed. Tests cover
  accepted/idempotent/conflict, wrong owner/Facade/fence, expiry, forged payload
  and post-commit policy withdrawal with durable idempotent retry. Production
  routing, unified cursor, retention, owner purge and physical parity remain
  open; exact-head CI is pending.
- [x] Verify single-scope compaction Service: delegated QA passed 2 focused
  real SQLite/crypto tests and 1,689 full mobile tests, zero skipped; aggregate
  coverage 90.9274%, Service 5/5 lines. Analyses, debug APK, graph update and
  diff check passed. Tests cover [1,3] then [2,3], missing incoming, scope and
  fence rejection, corrupt pending, policy loss and 1,024-proof backpressure;
  stale CAS remains covered by the existing compaction Facade test. Shared
  cursor coordination, retention, owner purge, production routing and physical
  parity remain open; exact-head CI is pending.
- [x] Verify consumed-update evidence inspection: delegated QA passed 35
  focused and 1,689 full mobile tests, zero skipped; aggregate coverage
  90.9346%, relay Facade 740/783 lines. Format, analyses, debug APK, graph and
  diff checks passed. Pending/missing proof, structural corruption, post-DAO
  policy withdrawal and no inspection ACK/SQLite write are covered. General
  cursor completion, ACK/crash recovery, retention and production remain open;
  exact-head CI is pending.
- [x] Verify SMS evidence inspection: delegated QA passed 35 focused and 1,689
  full mobile tests, zero skipped; aggregate coverage 90.9599%, DAO 1481/1569
  and relay Facade 795/839 lines. Format, analyses, debug APK, graph and diff
  checks passed. Scope, missing/corrupt/swapped rows, signature, snapshot race,
  post-snapshot policy loss, expiry and no inspection write/ACK are covered.
  Cursor completion, ACK/crash recovery, retention and production remain open;
  exact-head CI is pending.
- [x] Verify incoming-call evidence inspection: delegated QA passed 35 focused
  and 1,689 full mobile tests, zero skipped; format, analyses, debug APK, graph
  and diff checks passed. Missing and corrupt rows, ciphertext swap, scoped
  policy withdrawal, snapshot race and no inspection writes/ACK are covered.
  Unified cursor/page completion, retention and production remain open.
- [x] Verify mixed local-evidence census: delegated QA passed 9 focused and
  1,689 full mobile tests. Mixed order, consumed and pending-gap updates,
  unowned blockers, policy/session loss and no census write/ACK are covered.
  Cursor completion, ACK/crash recovery, retention and production remain open.
- [x] Verify exact stored call/SMS ACK: delegated QA passed 35 focused and
  1,689 full mobile tests, zero skipped, with coverage gate passing. Exact
  receipt selection, missing or changed evidence, policy loss and retained or
  purged lost-ACK retry are covered. Cursor/page completion, retention and
  production remain open; exact-head CI is pending.
- [x] Verify selected update integration: delegated QA passed 35 focused and
  1,689 full mobile tests, zero skipped, with quality gates passing. Prefix
  gaps, proof recovery, capacity, revocation, lost response and unchanged
  cursor are covered. Mixed-page cursor coordination, retention and product
  caller wiring remain open; exact-head CI is pending.
- [x] Verify unowned raw-page cursor barrier: delegated QA passed 10 focused and
  1,686 full mobile tests, zero skipped, with quality gates passing. Notification
  and unknown call/SMS types block CAS across owned ACK purge/retry; recovery
  after independent unowned purge processes remaining owned data. Unified
  mixed-page coordination, retention and product wiring remain open.
- [x] Verify observation ACK evidence recheck: delegated QA passed 35 focused
  and 1,686 full mobile tests, zero skipped, with quality gates passing. Tests
  cover token-time evidence corruption, missing tombstone, ciphertext swap and
  policy/session withdrawal plus idempotent lost-ACK retry. Cursor recovery,
  retention, product wiring and physical acceptance remain open.
- [x] Verify conservative Main receive: delegated QA passed 6 focused and
  1,686 full mobile tests, zero skipped, with quality gates passing. Real-key
  51-item purge/repack, lost ACK and restart, unchanged preexisting cursor,
  no-progress, blockers and policy/session loss are covered. Product wiring,
  update gap resolution, retention and physical acceptance remain open.
- [x] Verify explicit device data reset: delegated QA passed 60 focused and
  1,688 full mobile tests. Two-owner SQLite data, transactional rollback,
  history-only preservation and runtime Facade wiring are covered. One prior
  randomized run hit an unrelated LAN listener failure; its isolated file and
  the subsequent full run passed. Retention, server in-flight handling and
  cross-store key-clear recovery remain open.
- [ ] Run server/mobile/infrastructure checks as applicable, exact-head CI and
  the physical acceptance matrix; document observed gaps before closing #198.

## C — Whole mobile architecture (#253)

### C1. Whole-app inventory

The Home feed list uses Service-provided records for its three sources and
UI-only presentation models; the scoped boundary is covered in
`apps/mobile/test/architecture_boundaries_test.dart`. The legacy Calls group
list and detail use CallHistoryService
and presentation models; their scoped guard and regressions are in
`apps/mobile/test/architecture_boundaries_test.dart` and
`apps/mobile/test/features/calls/`. In the legacy SMS tab and thread, candidate
`b418412a` routes reads and deletes through SmsHistoryService and presents
thread rows through the UI service. The scoped guard covers five entry
files. Whole-app conditional import and export enforcement remains open under C8.

- [x] Inventory Dart source dependencies for the app shell and all ten feature
  areas, including conditional and transitive import/export dependencies. Evidence:
  [whole-mobile-inventory.md](whole-mobile-inventory.md) and the generated
  [Dart dependency inventory](mobile-dependency-inventory.md) and
  [transitive closure](mobile-dependency-closure.md). Native callbacks,
  external package internals and runtime overrides remain outside this static
  source inventory; composition purity and enforcement remain C7/C8 work.
- [x] Inventory distributed composition-site candidates and lexical owners.
  Evidence: [composition inventory](mobile-composition-inventory.md), including
  syntactic provider/override/access/constructor candidates, empty files and
  independent broad-search review rows. Ambiguous receiver, type and ownership
  bindings remain review items; C7 and C8 are not certified by this inventory.

### C2. Core classification

- [x] Classify `core` by responsibility: platform, IO and crypto into Base;
  product orchestration into Service; visual code into the UI layer. Evidence:
  [core classification](whole-mobile-inventory.md#core-responsibility-classification);
  mixed migration and notification responsibilities still need boundary work.

### C3. Base and facade

- [ ] Confine low-level operations to Base and expose typed facade capabilities;
  do not introduce behavior changes or data resets.

### C4. Service

- [ ] Move product and lifecycle orchestration to Service over facades.

### C5. UI service

- [ ] Replace all UI-service → Facade/Base shortcuts and lower-layer re-exports
  with Service contracts and presentation-ready view models.

### C6. UI and theme

- [x] Move the shared theme from `lib/core/theme/theme.dart` to
  `lib/ui/core/theme.dart`. Evidence: #274; scoped location and lower-layer
  import guard in `apps/mobile/test/architecture_boundaries_test.dart`.
- [ ] Review the remaining shared presentation code for its UI-layer home.
- [ ] Make UI depend on UI services and same-layer UI code only; UI must not
  import `lib/core/theme` after the move.

### C7. Composition

- [ ] Keep the app composition root wiring-only and eliminate bypasses through
  constructors, re-exports or service locators.

### C8. Whole-app architecture gate

- [ ] Enforce direct and transitive import/export rules across the complete
  app graph, with tests that prove common bypasses are detected.

### C9. Behavior and preservation

- [ ] Run feature and route regressions; preserve account, device, keys,
  pairing, consent and local history without changing user behavior.

### C10. Delivery

- [ ] After #198 cutover, pass full mobile formatting, analysis, tests, debug APK,
  >=80% owned-package coverage, zero failures/skips and exact-head CI.
