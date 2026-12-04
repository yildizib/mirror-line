# Whole mobile inventory (issue #253)

Snapshot at `develop` 2659a909f plus the Home feed changes. The generated
[dependency inventory](mobile-dependency-inventory.md) records all 313 Dart
files in `apps/mobile/lib`, all direct Dart import/export/part URIs (including
relative paths, conditional alternatives and show/hide combinators), and the
size of each project-local transitive closure. The generated
[closure inventory](mobile-dependency-closure.md) lists the reachable local
files for every source. Each row's outgoing edges can
be followed through the corresponding target row to inspect an import or export
chain. The list covers `main.dart`, the app shell, all ten feature directories,
`core`, `shared`, `ui`, `l10n` and `src`. It is a static union of alternatives,
not proof of runtime selection or architectural compliance. External package
internals, generated native/plugin code, reflection, runtime provider overrides
and native callbacks are outside this Dart-source graph.

## Composition entry points

These paths are relative to `apps/mobile/lib`; direct and transitive dependencies
for each are in the generated inventory. In addition to these named roots,
Riverpod provider declarations are distributed throughout features and can
compose dependencies inline. The [composition-site inventory](mobile-composition-inventory.md)
records syntactic candidates and lexical owners across all source files, plus
independently searched unresolved lines. It does not claim receiver resolution,
centralized constructors or a wiring-only shell.

| Entry point | Current responsibility |
| --- | --- |
| `main.dart` | Creates `ProviderScope`, overrides three event dispatchers and starts database/notification initialization. |
| `app/app.dart` | Application, initialization, account/session and routing composition. |
| `app/authenticated_app_shell.dart`, `app/primary_app_shell.dart`, `app/main_source_devices_route.dart` | Authenticated and role-specific shell and route wiring. |
| `features/account/facade/account_composition_provider.dart` | HTTP transport, account gateway, secure token/device stores, account and terms facades. |
| `features/key_lifecycle/facade/key_lifecycle_composition_provider.dart` | Key lifecycle transport, token store and facade. |
| `features/pairing/facade/source_enrollment_pairing_composition_provider.dart` | Source enrollment session, transport, vault and pairing facade. |
| `features/sync/facade/encrypted_relay_composition_provider.dart` | Encrypted relay persistence, compaction and facade providers. |
| `features/sync/facade/main_foreground_relay_composition.dart` | Foreground transport, authenticated session, keys, mailbox and relay. |
| `features/sync/facade/main_observation_history_composition_provider.dart` | Main call/SMS observation history facades and key loader. |
| `features/sync/facade/relay_mailbox_composition_provider.dart` | Mailbox transport, session token and facade. |
| `features/sync/facade/replay_retention_composition_provider.dart` | Replay retention facade wiring. |

The process root is `main.dart`: its three overrides connect legacy queue
failure, verified product and native product dispatcher providers to their
respective Service `dispatch` methods. `_initialize` also opens the database
and initializes notifications directly. `app/app.dart` is a UI/lifecycle entry,
not an exempt wiring-only root: it starts native ingress, consent and foreground
controllers, listens to account transitions and initial/streamed incoming URIs,
and watches locale state.

Two examples of inline composition outside files named `composition` are
`features/sync/service/main_observation_foreground_service.dart`, whose
provider combines account state, foreground relay, compactor and policy/receive
services, and `features/sync/service/source_sms_native_route_service.dart`,
whose provider combines encrypted relay, source consent, SMS facade and outbox
observation services. These are examples; ambiguous candidate bindings remain review items in the
composition inventory and are not treated as proven runtime edges.

On Android, `android/app/src/main/AndroidManifest.xml` declares `MainActivity`,
`MirrorLineService`, `MirrorLineNotificationListener`, `BootReceiver` and
`WatchdogReceiver`. The activity, boot/watchdog receivers and service can use
`runtime/MirrorLineEngine.kt`; that engine attaches `bridge/MirrorLineChannel.kt`.
Native service/listener events reach Dart through the channel and native ingress;
`main.dart` supplies the native product dispatcher implementation. See the
corresponding Kotlin files under `android/app/src/main/kotlin/io/github/yildizib/mirrorline/`
and `features/sync/service/native_event_ingress_service.dart`. This is a scoped
entry-point map, not an exhaustive audit of Android callbacks or iOS behavior.

The ten feature areas are `account`, `calls`, `home`, `key_lifecycle`,
`notifications`, `pairing`, `permissions`, `settings`, `sms` and `sync`.
Each is enumerated file by file in the generated inventory. Home feed and
the legacy SMS and Calls list/detail slices have scoped Service boundaries;
other presentation and composition paths require separate review. The inventory includes edges,
not an approval of the direction of those edges.

## Core responsibility classification

These are classifications and proposed boundary homes, not claims that files
have already moved or that mixed responsibilities can be moved safely as units.

| Current `lib/core` path | Observed responsibility | Boundary classification |
| --- | --- | --- |
| `config/server_config.dart` | Server endpoint configuration. | Base/configuration input. |
| `data/database.dart` | SQLite database, schema creation and upgrades. | Base/storage IO. |
| `platform/platform_capabilities.dart` | Platform and feature capability queries/results. | Base/platform capability; presentation of results remains above it. |
| `security/crypto_manager.dart` | Encryption, decryption, digest and verification primitives. | Base/crypto. |
| `security/key_store.dart` | Secure persisted identities, peer and local keys, migration state. | Base/secure storage; lifecycle sequencing still needs ownership review. |
| `security/local_storage_crypto.dart` | Local-field encryption/decryption and encoding. | Base/crypto. |
| `security/platform_secure_storage.dart` | Platform secure-storage configuration. | Base/platform storage. |
| `security/secure_key_value_store.dart` | Secure key/value contract and Flutter adapter. | Base/storage port and adapter. |
| `security/security_constants.dart` | Cryptographic and security constants. | Base/security constants. |
| `services/incoming_uri_source.dart` | Initial and streaming application link source. | Base/platform IO contract and adapter. |
| `services/local_storage_migration.dart` | Coordinates key preparation, checkpointed batching, SQLite transactions and encryption. | Mixed migration orchestration and Base IO/crypto: separate Service policy from Base operations only after ownership review. |
| `services/notification_service.dart` | Notification plugin, payload encoding and tap router. | Mixed Base/plugin IO and navigation-event coordination; UI navigation belongs above Base. |
| `services/permission_service.dart` | Platform permission queries, requests and settings intents. | Base/platform IO; product consent/onboarding orchestration belongs in Service. |
| `services/verification_code_service.dart` | Injectable verification-code contract and crypto-backed implementation. | Base/crypto adapter; caller ownership needs review. |
| `telephony/installed_apps_channel.dart` | Installed-app metadata/icon platform channel. | Base/native IO. |
| `telephony/telephony_channel.dart` | Native call/SMS/listener platform operations. | Base/native IO. |

`lib/ui/core/theme.dart` is the shared visual theme; it was relocated from
`lib/core/theme/theme.dart` in #274. `shared/widgets/` and
`shared/presentation/` remain separately located and need their own layer
review. The graph captures source directives, not behavior hidden in service
locators, generated native callbacks, or external dependencies; C3–C8 remain
open until their separate boundary audits and guards are complete.
