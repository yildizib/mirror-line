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
- [ ] Inventory all active LAN/Wi-Fi readers, writers, entry points and
  transitive imports in sync, pairing, calls, SMS, notifications and Settings.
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
- [ ] Complete characterization of discovery, TCP authentication, pairing
  socket identity, role startup, cancellation and reconnection behavior.

### A2. Core and Base responsibilities

- [x] Document the current transport, discovery, storage, cryptography and
  native-bridge responsibility boundaries in [lan-inventory.md](lan-inventory.md).
- [x] Remove the Force Connect Base-to-UI-service reverse dependency; the
  strategy receives its diagnostics contract from the facade layer. Evidence:
  `force_connect_strategy_behavior_test.dart` (5 tests) and
  `force_connect_strategy_test.dart` (7 tests), under
  `apps/mobile/test/features/connection/`.
- [ ] Classify all remaining socket, beacon, scanner, native bridges, DAO and
  cryptography by responsibility; keep low-level work in Base.
- [ ] Preserve connection security, lifecycle and platform capability behavior;
  do not remove LAN or alter permissions in this stage.

### A3. Facade capability boundaries

- [x] Restrict pairing's current connection to the typed `PairingSocket`
  capability; retain the raw socket getter for tests only. Evidence:
  `apps/mobile/lib/features/pairing/facade/pairing_facade.dart` and
  `apps/mobile/test/features/pairing/facade/legacy_accept_boundary_test.dart`.
- [x] Guard production `lib/` against use of the test-only raw socket getter,
  with negative fixtures. Evidence: `apps/mobile/test/architecture_boundaries_test.dart`.
- [ ] Expose typed LAN transport, pairing, peer and persistence capabilities
  through facades without leaking socket, DAO or native handles upward.
- [ ] Preserve the current role/key identity, queue and disconnect semantics.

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
- [ ] Move remaining product-facing role, discovery/status and reconnect
  orchestration to Service over facades, without a transport cutover. Beacon
  and discovery timers, socket authentication, generation fencing and transport
  teardown remain facade-owned transport/security lifecycle responsibilities.
- [ ] Preserve queue admission, ordering, encryption, TTL, retry, duplicate and
  failure behavior for call, SMS and notification events.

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
- [ ] Complete all remaining live LAN action/status UI-service boundaries,
  including notification send, connection and Settings; do not re-export
  lower-layer facades or base implementations.
- [ ] Complete and verify native dispatcher and consent composition; keep
  account transitions, permission actions and cancellation behavior unchanged.
- [ ] Verify remaining UI services do not call listeners or native bridges.

### A6. UI boundaries and regression gates

- [ ] Route each affected LAN action/status entry through UI service contracts;
  same-layer shared visual components and framework code remain UI dependencies.
  Whole-screen read-model conversion remains #253.
- [x] Add scoped direct, relative, conditional and transitive export checks for
  the migrated UI services above. Evidence: `architecture_boundaries_test.dart`.
- [x] Guard migrated calls, SMS, Settings and diagnostics UI entry imports with
  scoped allowed UI-service symbols. Evidence: `architecture_boundaries_test.dart`.
- [x] Guard the Home connection-status import and migrated SMS connection-status
  contract. Evidence: `apps/mobile/test/architecture_boundaries_test.dart`.
- [x] Exercise equal and older timestamps through authenticated transport and
  verified-product dispatch. Evidence: focused loopback test in
  `apps/mobile/test/features/sync/facade/sync_facade_coverage_test.dart`.
- [ ] Extend checks to each remaining migrated path; keep not-yet-migrated
  paths explicit rather than asserting whole-app conformance.
- [ ] Exercise affected discovery, connection, queue and product-event behavior
  with meaningful tests; preserve unrelated identity and stored data.

### A7. Roadmap and delivery

- [x] Record the three-stage roadmap. Evidence: [plan.md](plan.md).
- [x] Run local mobile format, fatal-info Dart and Flutter analysis, full tests
  and debug APK build. Local results: 447 formatted files with no changes;
  both analyzers clean; 1,481 tests passed with zero failures or skips;
  aggregate coverage 89.778%; debug APK built. Graph update completed.
- [ ] Verify owned-package coverage, exact-head CI and applicable physical
  acceptance independently; aggregate local coverage is not a per-package gate.

## B — Server cutover and LAN retirement (#198)

### B1. Retirement prerequisites

These gates apply before LAN deletion (B9–B11), not before implementing and
unit-testing the server path (B2–B8).

- [ ] Obtain #196 physical two-Android-device independent-network pairing,
  synchronization and recovery evidence; synthetic tests are not this gate.
- [ ] Obtain #195 replacement UI acceptance and applicable physical checks.

### B2. Supported-path inventory

- [ ] Map each live LAN producer, consumer, message type and user-visible
  action to its explicitly consented server equivalent and ownership layer.

### B3. Typed product envelopes

- [ ] Define and validate call, SMS and notification envelopes, explicit role,
  target and consent constraints, and capability-specific unavailable states.

### B4. Durable outbound delivery

- [ ] Implement encrypted durable outbox admission, bounded retention and exact
  idempotent retry under the authorized session and consent policy.

### B5. Inbound replay and ACK

- [ ] Authenticate and decrypt before dispatch; atomically persist local SQLite
  effects with replay evidence and ACK only after the required commit.
- [ ] For external call/SMS platform actions, durably claim before dispatch,
  represent uncertain outcomes and never replay uncertain actions automatically;
  platform side effects cannot share a SQLite transaction.
- [ ] Verify expiry, replay conflict, lost responses, session changes and
  retry/rollback without duplicate product actions or data exposure.

### B6. Time-sensitive actions

- [ ] Define safe freshness and authorization for call/SMS actions; reject stale,
  duplicate, revoked, wrong-role or wrong-device commands instead of executing
  them late, and test at the actual facade boundary.

### B7. No silent LAN fallback

- [ ] Make the selected server path authoritative; server errors must not
  silently send product events or actions through legacy LAN.

### B8. Wake and recovery

- [ ] Verify content-free mock wake and deterministic recovery under the approved
  lifecycle/consent policy. Production credentials and physical push are #197.

### B9. Legacy transport removal

- [ ] After B1, remove only replaced LAN discovery, UDP/subnet scan, direct TCP,
  reconnect and related UI with their production references and tests updated.

### B10. Permissions and dependencies

- [ ] Remove only permissions and packages proven exclusive to retired paths;
  retain internet, native product capabilities and OS behavior still in use.

### B11. Data and identity

- [ ] Inventory storage readers/writers before removing obsolete tables or
  fields. Preserve account/device identity, keys, trust, consent and history;
  no legacy data migration or implicit reset.

### B12. Delivery evidence

- [ ] Run server/mobile/infrastructure checks as applicable, exact-head CI and
  the physical acceptance matrix; document observed gaps before closing #198.

## C — Whole mobile architecture (#253)

### C1. Whole-app inventory

Call/SMS/Home grouped feed and pagination UI services still import domain
models and facade providers; these read-model shortcuts are not covered by the
initial #252 action boundary and remain open for this whole-app sweep.

- [ ] Inventory app shell and all ten feature areas, including conditional and
  transitive import/export dependencies and their composition roots.

### C2. Core classification

- [ ] Classify `core` by responsibility: platform, IO and crypto into Base;
  product orchestration into Service; visual code into the UI layer.

### C3. Base and facade

- [ ] Confine low-level operations to Base and expose typed facade capabilities;
  do not introduce behavior changes or data resets.

### C4. Service

- [ ] Move product and lifecycle orchestration to Service over facades.

### C5. UI service

- [ ] Replace all UI-service → Facade/Base shortcuts and lower-layer re-exports
  with Service contracts and presentation-ready view models.

### C6. UI and theme

- [ ] Move shared theme/presentation from `lib/core/theme` to `lib/ui/core`.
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
