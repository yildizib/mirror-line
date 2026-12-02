# Legacy transport inventory (#198)

Snapshot of the production references in this branch. This is an inventory,
not authorization to remove transport or data. The old LAN system has no users;
no legacy pairing, queue or record migration is planned. Preserve unrelated
account/device identity, keys, consent and notification history.

## Active mobile paths

- `apps/mobile/lib/features/calls/facade/call_facade.dart` and
  `apps/mobile/lib/features/sms/facade/sms_facade.dart` obtain
  `SyncFacade.sendOrQueue` and use the legacy message protocol for call and SMS
  events and actions. Their screens and providers still use sync state.
- `apps/mobile/lib/features/notifications/facade/notification_facade.dart`
  also has a legacy `sendOrQueue` path. The separately consented foreground
  server relay uses `features/sync/facade/notification_relay_coordinator.dart`
  and `encrypted_relay_facade.dart`; it does not by itself prove full
  notification, call or SMS parity.
- `features/sync/facade/sync_facade.dart` owns the legacy socket adapter,
  reconnect and pairing-message dispatch. `features/sync/base/legacy_lan/`
  contains TCP, UDP beacons and subnet discovery;
  `features/sync/base/peer_discovery_coordinator.dart` and
  `features/sync/base/force_connect_strategy.dart` coordinate discovery.
- `features/pairing/facade/legacy_pairing_dispatch.dart` forwards incoming LAN
  pairing events to `pairing_facade.dart`; `peer_facade.dart` still supplies
  local peer state. `features/pairing/ui_service/role_selection_controller.dart`
  also serves Source activation, so it is not a dead screen-only dependency.
- `features/settings/ui/settings_screen.dart` retains Force Connect,
  connection diagnostics and local peer controls. Main Settings pairing now
  reaches the server route through `app/authenticated_app_shell.dart` and
  `features/pairing/ui/approved_pairing_flow.dart`; the former LAN pairing and
  role-selection screens were removed. `pairing/ui_service/pairing_controller.dart`
  remains in production source, but its old screen entry is gone; its local
  identity provider is still referenced by `test/pairing_facade_e2e_test.dart`.
  Test-only references are not proof of a production navigation entry.

## Permissions and local data

`android/app/src/main/AndroidManifest.xml` declares network, Wi-Fi and multicast
permissions; `ios/Runner/Info.plist` declares local-network usage. Audit each
actual consumer and platform requirement before any removal: Internet and
network state also support server communication. The retained web scaffold is
not a supported product target.

`core/data/database.dart` defines `peer`, `known_network` and `offline_queue`;
`features/sync/base/known_network_dao.dart` and `queue_dao.dart` still use the
latter two. `core/services/local_storage_migration.dart` also references the
queue. Their eventual removal requires a fresh-install and existing-install
schema audit; unrelated `notification_event`, account, key and relay data are
not legacy transport data and must be preserved. No reset or migration of old
LAN users is needed.

## Server and infrastructure to retain

The server `pairing/PairingController.kt`, `PairingFacade.kt` and
`PairingRepository.kt` implement server-mediated pairing. The
`pairing_sessions` and `pairings` tables are used by pairing, key lifecycle and
mailbox admission/filtering. `sync/RelayAdmissionFacade.kt` and
`RelayEnvelopePersistenceRepository.kt` implement signed envelope admission,
recipient pull and ACK. `relay_envelopes` and `relay_replay_tombstones` support
mailbox delivery and replay retention; `shared/SyncRetentionJobs.kt` and
`push/PushWakeRepository.kt` depend on them. These are not LAN tables.
`infra/vps/compose.yml` exposes Caddy UDP 443; it is not a LAN beacon port.

## Deletion gate

Before deleting LAN transport, discovery, permissions, tables or promises,
#196 requires reproducible two-physical-device evidence on independent
networks for supported pairing, forwarding and recovery, including all
applicable T5/T8/T11/T12 paths; #195 replacement UI must also be accepted.
Mock push and synthetic/foreground relay tests do not establish this parity.
Real production push provisioning and evidence remain tracked separately in
#197. Apply the repository's analysis, build, test, coverage and no-skips gates
and verify identity, keys and history remain intact.
