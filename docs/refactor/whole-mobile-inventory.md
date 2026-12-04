# Whole mobile inventory (issue #253)

Snapshot of `apps/mobile/lib` at the start of C1/C2. Paths below are evidence
of responsibilities and entry points, not a complete conditional or transitive
import/export graph. The full closure and composition audit remain open.

| Area | Representative paths and responsibility |
| --- | --- |
| App shell | `app/app.dart`, `app/authenticated_app_shell.dart`, `app/primary_app_shell.dart`: application startup, authenticated routing and primary shell; `app/localization/` supplies locale wiring. |
| Account | `features/account/facade/account_session_facade.dart`, `ui_service/account_controller.dart`, `ui/`: session and account screens. |
| Calls | `features/calls/facade/call_facade.dart`, `ui_service/call_group_provider.dart`, `ui/`: call data, actions and grouped views. |
| Home | `features/home/facade/source_permissions_facade.dart`, `ui_service/home_feed_provider.dart`, `ui/`: source status and main feed. |
| Key lifecycle | `features/key_lifecycle/base/`, `facade/key_lifecycle_facade.dart`, `ui_service/key_lifecycle_controller.dart`: key lifecycle and its presentation state. |
| Notifications | `features/notifications/facade/notification_facade.dart`, `ui_service/notification_group_provider.dart`, `ui/`: notification data and views. |
| Pairing | `features/pairing/facade/pairing_facade.dart`, `facade/server_pairing_facade.dart`, `ui_service/`, `ui/`: legacy and server pairing. |
| Permissions | `features/permissions/facade/permission_status_facade.dart`, `service/`, `ui_service/`, `ui/`: permissions status and onboarding. |
| Settings | `features/settings/facade/`, `service/`, `ui_service/settings_controller.dart`, `ui/`: settings capabilities, actions and screens. |
| SMS | `features/sms/base/`, `facade/`, `ui_service/`, `ui/`: SMS persistence/actions and threads. |
| Sync | `features/sync/base/`, `facade/`, `service/`, `ui_service/`, `ui/`: relay, synchronization and connection presentation. `src/sync/facade/` also exists. |

## Core classification and unresolved boundaries

`core/config/server_config.dart`, `core/data/database.dart`, `core/platform/`,
`core/security/` and `core/telephony/` provide configuration, storage, platform
or cryptography capabilities and are Base candidates. `core/services/` mixes
platform-facing services with migration and verification responsibilities; each
needs a caller and ownership review before moving it. The shared visual theme is
UI code and now lives in `ui/core/theme.dart`; `shared/widgets/` and
`shared/presentation/` also require a separate responsibility review.

Composition providers are distributed in feature facades and app shell; their
transitive imports, conditional imports and exports have not been exhaustively
mapped. Call/SMS/Home grouped feed and pagination UI services retain known
read-model and facade shortcuts (see `tasks.md`, C1). UI, UI-service, Service,
Facade and Base edges across all ten areas still require the whole-graph audit;
this inventory does not certify their compliance. Native callbacks and external
packages are also outside this snapshot. Existing LAN evidence is scoped in
`lan-inventory.md`.
