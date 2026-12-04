# Mobile Dart dependency inventory (#253)

Generated from every Dart file under `apps/mobile/lib` using the Dart Analyzer
AST. Each row lists direct import/export/part URI alternatives and show/hide combinators, with relative
and `package:mirrorline/` URIs resolved to `lib/` paths. The transitive count
is the union of all reachable project-local alternatives, including export
chains and parts; cycles exclude the starting file. Conditional alternatives
are shown together, not as a claim they coexist on a particular platform.

Reproduce from `apps/mobile` after `flutter pub get`:

```sh
dart --packages=.dart_tool/package_config.json run ../../docs/refactor/generate_mobile_inventory.dart
```

A dash means no URI directives. External `dart:` and package URIs are listed
but not traversed. Generated files already present in `lib` are included;
native code, dynamic callbacks, external package internals and runtime provider
overrides are outside this static source graph. Re-run after source changes.

Files: 312; local direct edges: 1009.

## `lib/app/app.dart`

Reachable local files: 279.

- import: `lib/features/sync/ui_service/foreground_sms_ingress_controller.dart`
- import: `lib/features/sync/ui_service/main_observation_foreground_controller.dart`
- import: `lib/features/sync/ui_service/native_event_ingress_controller.dart`
- import: `dart:async`
- import: `lib/features/permissions/ui_service/source_purpose_consent_controller.dart`
- import: `package:flutter/material.dart`
- import: `lib/l10n/app_localizations.dart`
- import: `package:flutter_localizations/flutter_localizations.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/app/localization/locale_service.dart`
- import: `lib/ui/core/theme.dart`
- import: `lib/core/config/server_config.dart`
- import: `lib/core/services/incoming_uri_source.dart`
- import: `lib/app/primary_app_shell.dart`
- import: `lib/features/account/domain/account_action_link.dart`
- import: `lib/features/account/ui/account_action_screen.dart`
- import: `lib/features/account/ui/forgot_password_route.dart`
- import: `lib/features/account/ui/startup_screens.dart`
- import: `lib/features/account/ui_service/account_controller.dart`
- import: `lib/features/account/ui_service/account_controller_provider.dart`
- import: `lib/features/settings/ui_service/appearance_preference_controller.dart`
- import: `lib/features/sync/ui_service/replay_retention_provider.dart`

## `lib/app/authenticated_app_shell.dart`

Reachable local files: 263.

- import: `dart:async`
- import: `package:flutter/material.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `package:flutter/scheduler.dart`
- import: `lib/app/primary_app_shell.dart`
- import: `lib/app/main_source_devices_route.dart`
- import: `lib/features/account/domain/account_failure.dart`
- import: `lib/features/account/domain/account_models.dart`
- import: `lib/features/account/ui/key_lifecycle_screen.dart`
- import: `lib/features/account/ui/account_device_screens.dart`
- import: `lib/features/account/ui/security_screens.dart`
- import: `lib/features/account/ui_service/account_controller_provider.dart`
- import: `lib/features/account/ui_service/account_controller.dart`
- import: `lib/features/account/ui_service/authenticated_session_controller.dart`
- import: `lib/features/home/ui/home_screen.dart`
- import: `lib/features/key_lifecycle/ui_service/key_lifecycle_controller_provider.dart`
- import: `lib/features/pairing/ui/approved_pairing_flow.dart`
- import: `lib/features/pairing/ui_service/source_enrollment_pairing_provider.dart`
- import: `lib/features/permissions/ui/role_permissions_route.dart`
- import: `lib/features/settings/ui/approved_settings_screens.dart`
- import: `lib/features/settings/ui/appearance_settings_route.dart`
- import: `lib/features/settings/ui/history_settings_route.dart`
- import: `lib/features/settings/ui/language_settings_route.dart`
- import: `lib/features/settings/ui/main_notification_preferences_route.dart`
- import: `lib/features/settings/ui/passive_diagnostics_route.dart`
- import: `lib/features/settings/ui/release_information_route.dart`
- import: `lib/features/sync/ui/relay_test_route.dart`
- import: `lib/features/sync/ui/main_sms_history_route.dart`
- import: `lib/shared/widgets/approved_components.dart`

## `lib/app/localization/locale_preference_facade.dart`

Reachable local files: 1.

- import: `lib/app/localization/locale_preference_store.dart`

## `lib/app/localization/locale_preference_store.dart`

Reachable local files: 0.

- import: `package:shared_preferences/shared_preferences.dart`

## `lib/app/localization/locale_service.dart`

Reachable local files: 5.

- import: `dart:ui`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/app/localization/locale_preference_facade.dart`
- import: `lib/l10n/app_localizations.dart`

## `lib/app/main_source_devices_route.dart`

Reachable local files: 35.

- import: `package:flutter/material.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/account/ui/account_device_screens.dart`
- import: `lib/features/account/ui/security_screens.dart`
- import: `lib/features/account/ui_service/source_removal_controller.dart`
- import: `lib/features/home/ui/main_screens.dart`
- import: `lib/shared/widgets/approved_components.dart`

## `lib/app/primary_app_shell.dart`

Reachable local files: 263.

- import: `lib/features/home/ui_service/home_feed_provider.dart`
- import: `dart:async`
- import: `package:flutter/material.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/account/domain/account_action_link.dart`
- import: `lib/features/account/domain/account_failure.dart`
- import: `lib/features/account/domain/account_models.dart`
- import: `lib/features/account/ui/account_screens.dart`
- import: `lib/features/account/ui/startup_screens.dart`
- import: `lib/features/account/ui/forgot_password_route.dart`
- import: `lib/features/account/ui/terms_document_screen.dart`
- import: `lib/features/account/ui_service/account_controller_provider.dart`
- import: `lib/features/account/ui_service/device_enrollment_controller.dart`
- import: `lib/app/authenticated_app_shell.dart`
- import: `lib/features/pairing/ui/source_self_unpair_route.dart`
- import: `lib/features/pairing/ui/approved_pairing_flow.dart`
- import: `lib/features/pairing/ui_service/source_enrollment_pairing_provider.dart`
- import: `lib/features/pairing/ui_service/source_role_activation_controller.dart`
- import: `lib/features/home/ui/source_status_route.dart`
- import: `lib/features/home/ui/source_privacy_overview_screen.dart`
- import: `lib/features/permissions/ui/role_permissions_route.dart`
- import: `lib/features/permissions/ui/source_permission_onboarding_route.dart`
- import: `lib/features/permissions/ui/main_notification_onboarding_route.dart`
- import: `lib/features/settings/ui/approved_settings_screens.dart`
- import: `lib/features/settings/ui/language_settings_route.dart`
- import: `lib/features/settings/ui/history_settings_route.dart`
- import: `lib/features/settings/ui/reliability_settings_route.dart`
- import: `lib/features/settings/ui/passive_diagnostics_route.dart`
- import: `lib/features/settings/ui/release_information_route.dart`
- import: `lib/features/settings/ui/watched_apps_screen.dart`
- import: `lib/features/settings/ui/foreground_notification_relay_route.dart`
- import: `lib/features/sync/ui/relay_test_route.dart`
- import: `lib/l10n/app_localizations.dart`
- import: `lib/shared/widgets/approved_components.dart`

## `lib/core/config/server_config.dart`

Reachable local files: 0.

- import: `package:flutter/foundation.dart`

## `lib/core/data/database.dart`

Reachable local files: 5.

- import: `package:flutter/foundation.dart`
- import: `package:path/path.dart`
- import: `package:path_provider/path_provider.dart`
- import: `lib/core/services/local_storage_migration.dart`
- import: `package:sqflite/sqflite.dart`

## `lib/core/platform/platform_capabilities.dart`

Reachable local files: 0.

- import: `package:flutter/foundation.dart`

## `lib/core/security/crypto_manager.dart`

Reachable local files: 0.

- import: `dart:convert`
- import: `dart:math`
- import: `dart:typed_data`
- import: `package:crypto/crypto.dart`
- import: `package:cryptography/cryptography.dart`

## `lib/core/security/key_store.dart`

Reachable local files: 2.

- import: `dart:async`
- import: `dart:convert`
- import: `package:cryptography/cryptography.dart`
- import: `lib/core/security/crypto_manager.dart`
- import: `lib/core/security/platform_secure_storage.dart`

## `lib/core/security/local_storage_crypto.dart`

Reachable local files: 1.

- import: `package:cryptography/cryptography.dart`
- import: `lib/core/security/crypto_manager.dart`

## `lib/core/security/platform_secure_storage.dart`

Reachable local files: 0.

- import: `package:flutter_secure_storage/flutter_secure_storage.dart`

## `lib/core/security/secure_key_value_store.dart`

Reachable local files: 0.

- import: `package:flutter_secure_storage/flutter_secure_storage.dart`

## `lib/core/security/security_constants.dart`

Reachable local files: 0.

—

## `lib/core/services/incoming_uri_source.dart`

Reachable local files: 0.

- import: `package:app_links/app_links.dart`

## `lib/core/services/local_storage_migration.dart`

Reachable local files: 4.

- import: `dart:convert`
- import: `package:cryptography/cryptography.dart`
- import: `lib/core/security/local_storage_crypto.dart`
- import: `lib/core/security/key_store.dart`
- import: `package:sqflite/sqflite.dart`

## `lib/core/services/notification_service.dart`

Reachable local files: 0.

- import: `dart:convert`
- import: `package:flutter/foundation.dart`
- import: `package:flutter_local_notifications/flutter_local_notifications.dart`

## `lib/core/services/permission_service.dart`

Reachable local files: 1.

- import: `package:permission_handler/permission_handler.dart`
- import: `lib/core/platform/platform_capabilities.dart`

## `lib/core/services/verification_code_service.dart`

Reachable local files: 1.

- import: `lib/core/security/crypto_manager.dart`

## `lib/core/telephony/installed_apps_channel.dart`

Reachable local files: 1.

- import: `package:flutter/services.dart`
- import: `lib/core/platform/platform_capabilities.dart`

## `lib/core/telephony/telephony_channel.dart`

Reachable local files: 1.

- import: `dart:async`
- import: `package:flutter/services.dart`
- import: `lib/core/platform/platform_capabilities.dart`

## `lib/features/account/base/account_api_gateway.dart`

Reachable local files: 1.

- import: `lib/features/account/base/account_http_transport.dart`

## `lib/features/account/base/account_http_transport.dart`

Reachable local files: 0.

—

## `lib/features/account/base/io_account_http_transport.dart`

Reachable local files: 3.

- import: `dart:async`
- import: `dart:convert`
- import: `dart:io`
- import: `dart:typed_data`
- import: `package:flutter/foundation.dart`
- import: `lib/core/config/server_config.dart`
- import: `lib/features/account/base/account_api_gateway.dart`
- import: `lib/features/account/base/account_http_transport.dart`

## `lib/features/account/base/secure_account_token_store.dart`

Reachable local files: 5.

- import: `dart:convert`
- import: `lib/core/security/platform_secure_storage.dart`
- import: `lib/core/security/secure_key_value_store.dart`
- import: `lib/features/account/domain/account_models.dart`
- import: `lib/features/account/facade/account_device_association_store.dart`
- import: `lib/features/account/facade/account_token_store.dart`

## `lib/features/account/domain/account_action_link.dart`

Reachable local files: 0.

—

## `lib/features/account/domain/account_failure.dart`

Reachable local files: 0.

—

## `lib/features/account/domain/account_models.dart`

Reachable local files: 0.

—

## `lib/features/account/domain/terms_document.dart`

Reachable local files: 0.

—

## `lib/features/account/facade/account_composition_provider.dart`

Reachable local files: 22.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/account/base/secure_account_token_store.dart`
- import: `lib/features/account/base/account_api_gateway.dart`
- import: `lib/features/account/base/io_account_http_transport.dart`
- import: `lib/features/account/facade/account_session_facade.dart`
- import: `lib/features/account/facade/device_enrollment_facade.dart`
- import: `lib/features/account/facade/terms_document_facade.dart`

## `lib/features/account/facade/account_device_association_store.dart`

Reachable local files: 0.

—

## `lib/features/account/facade/account_session_facade.dart`

Reachable local files: 6.

- import: `dart:async`
- import: `lib/features/account/base/account_api_gateway.dart`
- import: `lib/features/account/domain/account_failure.dart`
- import: `lib/features/account/domain/account_models.dart`
- import: `lib/features/account/facade/account_device_association_store.dart`
- import: `lib/features/account/facade/account_token_store.dart`

## `lib/features/account/facade/account_token_store.dart`

Reachable local files: 1.

- import: `lib/features/account/domain/account_models.dart`

## `lib/features/account/facade/device_enrollment_facade.dart`

Reachable local files: 15.

- import: `dart:convert`
- import: `package:cryptography/cryptography.dart`
- import: `lib/features/account/domain/account_failure.dart`
- import: `lib/features/account/domain/account_models.dart`
- import: `lib/features/account/facade/account_session_facade.dart`
- import: `lib/features/key_lifecycle/base/device_key_vault.dart`
- import: `lib/features/key_lifecycle/base/key_rotation_crypto.dart`
- import: `lib/features/sync/base/protocol_v1/canonical_json.dart`

## `lib/features/account/facade/terms_document_facade.dart`

Reachable local files: 4.

- import: `lib/features/account/base/account_api_gateway.dart`
- import: `lib/features/account/domain/account_failure.dart`
- import: `lib/features/account/domain/terms_document.dart`

## `lib/features/account/ui/account_action_screen.dart`

Reachable local files: 31.

- import: `dart:async`
- import: `package:flutter/material.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/account/domain/account_action_link.dart`
- import: `lib/features/account/domain/account_failure.dart`
- import: `lib/features/account/ui/widgets/auth_widgets.dart`
- import: `lib/features/account/ui_service/account_controller_provider.dart`
- import: `lib/features/account/ui_service/account_controller.dart`
- import: `lib/l10n/app_localizations.dart`

## `lib/features/account/ui/account_device_screens.dart`

Reachable local files: 8.

- import: `package:flutter/material.dart`
- import: `lib/features/account/domain/account_models.dart`
- import (show localActivityTime): `lib/features/account/ui/security_screens.dart`
- import: `lib/shared/widgets/approved_components.dart`

## `lib/features/account/ui/account_screens.dart`

Reachable local files: 6.

- import: `package:flutter/material.dart`
- import: `lib/features/account/ui/widgets/auth_widgets.dart`
- import: `lib/l10n/app_localizations.dart`
- import (show approvedText): `lib/shared/widgets/approved_components.dart`

## `lib/features/account/ui/forgot_password_route.dart`

Reachable local files: 34.

- import: `package:flutter/material.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/account/domain/account_action_link.dart`
- import: `lib/features/account/domain/account_failure.dart`
- import: `lib/features/account/ui/account_action_screen.dart`
- import: `lib/features/account/ui/account_screens.dart`
- import: `lib/features/account/ui_service/account_controller_provider.dart`

## `lib/features/account/ui/key_lifecycle_screen.dart`

Reachable local files: 19.

- import: `package:flutter/material.dart`
- import: `lib/features/key_lifecycle/ui_service/key_lifecycle_controller.dart`
- import: `lib/shared/widgets/approved_components.dart`

## `lib/features/account/ui/security_screens.dart`

Reachable local files: 6.

- import: `package:flutter/material.dart`
- import: `lib/features/account/ui/widgets/auth_widgets.dart`
- import: `lib/shared/widgets/approved_components.dart`

## `lib/features/account/ui/startup_screens.dart`

Reachable local files: 6.

- import: `package:flutter/material.dart`
- import: `lib/features/account/ui/widgets/auth_widgets.dart`
- import: `lib/shared/widgets/approved_components.dart`

## `lib/features/account/ui/terms_document_screen.dart`

Reachable local files: 29.

- import: `package:flutter/material.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/account/domain/account_failure.dart`
- import: `lib/features/account/domain/terms_document.dart`
- import: `lib/features/account/ui/widgets/auth_widgets.dart`
- import: `lib/features/account/ui_service/terms_document_controller.dart`
- import: `lib/l10n/app_localizations.dart`

## `lib/features/account/ui/widgets/auth_widgets.dart`

Reachable local files: 4.

- import: `package:flutter/material.dart`
- import: `lib/ui/core/theme.dart`
- import: `lib/l10n/app_localizations.dart`

## `lib/features/account/ui_service/account_controller.dart`

Reachable local files: 7.

- import: `dart:async`
- import: `lib/features/account/domain/account_failure.dart`
- import: `lib/features/account/domain/account_models.dart`
- import: `lib/features/account/facade/account_session_facade.dart`

## `lib/features/account/ui_service/account_controller_provider.dart`

Reachable local files: 24.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/account/facade/account_composition_provider.dart`
- import: `lib/features/account/ui_service/account_controller.dart`

## `lib/features/account/ui_service/authenticated_session_controller.dart`

Reachable local files: 134.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/account/domain/account_failure.dart`
- import: `lib/features/home/ui_service/home_feed_provider.dart`
- import: `lib/features/account/domain/account_models.dart`
- import: `lib/features/account/ui_service/account_controller_provider.dart`
- import: `lib/features/key_lifecycle/ui_service/key_lifecycle_controller_provider.dart`
- import: `lib/features/pairing/facade/source_enrollment_pairing_composition_provider.dart`
- import: `lib/features/pairing/ui_service/source_enrollment_pairing_provider.dart`
- import: `lib/features/sync/ui_service/relay_test_controller.dart`

## `lib/features/account/ui_service/device_enrollment_controller.dart`

Reachable local files: 23.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/account/domain/account_failure.dart`
- import: `lib/features/account/domain/account_models.dart`
- import: `lib/features/account/facade/account_composition_provider.dart`
- import: `lib/features/account/facade/device_enrollment_facade.dart`

## `lib/features/account/ui_service/source_removal_controller.dart`

Reachable local files: 25.

- import: `dart:async`
- import: `dart:math`
- import: `package:flutter/foundation.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/account/domain/account_failure.dart`
- import: `lib/features/account/domain/account_models.dart`
- import: `lib/features/account/facade/account_composition_provider.dart`
- import: `lib/features/account/facade/account_session_facade.dart`
- import: `lib/features/account/ui_service/account_controller_provider.dart`

## `lib/features/account/ui_service/source_self_unpair_controller.dart`

Reachable local files: 135.

- import: `dart:async`
- import: `dart:math`
- import: `package:flutter/foundation.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/account/facade/account_composition_provider.dart`
- import: `lib/features/account/facade/account_session_facade.dart`
- import: `lib/features/account/ui_service/account_controller_provider.dart`
- import: `lib/features/account/ui_service/authenticated_session_controller.dart`

## `lib/features/account/ui_service/terms_document_controller.dart`

Reachable local files: 23.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/account/domain/account_failure.dart`
- import: `lib/features/account/domain/terms_document.dart`
- import: `lib/features/account/facade/account_composition_provider.dart`
- import: `lib/features/account/facade/terms_document_facade.dart`

## `lib/features/calls/base/call_event_dao.dart`

Reachable local files: 7.

- import: `package:flutter/foundation.dart`
- import: `lib/core/data/database.dart`
- import: `lib/features/calls/domain/call_event.dart`
- import: `lib/core/security/key_store.dart`
- import: `lib/core/security/local_storage_crypto.dart`
- import: `package:sqflite/sqflite.dart`

## `lib/features/calls/domain/call_event.dart`

Reachable local files: 0.

—

## `lib/features/calls/domain/main_call_update_fold.dart`

Reachable local files: 2.

- import: `dart:convert`
- import: `lib/features/calls/domain/relay_call_observation.dart`
- import: `lib/features/calls/domain/relay_call_updates.dart`

## `lib/features/calls/domain/relay_call_observation.dart`

Reachable local files: 0.

- import: `dart:convert`

## `lib/features/calls/domain/relay_call_updates.dart`

Reachable local files: 1.

- import: `dart:convert`
- import: `lib/features/calls/domain/relay_call_observation.dart`

## `lib/features/calls/facade/call_facade.dart`

Reachable local files: 61.

- import: `dart:async`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `package:logger/logger.dart`
- import: `lib/features/calls/base/call_event_dao.dart`
- import: `lib/features/calls/domain/call_event.dart`
- import: `lib/shared/presentation/message_presentation_extensions.dart`
- import: `lib/features/sync/base/legacy_lan/message_protocol.dart`
- import: `lib/app/localization/locale_service.dart`
- import: `lib/core/services/notification_service.dart`
- import: `lib/core/telephony/telephony_channel.dart`
- import: `lib/features/sync/facade/sync_facade.dart`
- import: `lib/features/sync/base/transport_ports.dart`
- import: `package:uuid/uuid.dart`

## `lib/features/calls/service/call_history_service.dart`

Reachable local files: 63.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/calls/domain/call_event.dart`
- import: `lib/features/calls/facade/call_facade.dart`
- import: `lib/features/settings/facade/history_change_signal.dart`

## `lib/features/calls/service/legacy_call_action_service.dart`

Reachable local files: 62.

- import: `dart:async`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/calls/facade/call_facade.dart`
- import: `lib/features/sync/facade/sync_facade.dart`

## `lib/features/calls/ui/call_group_detail_screen.dart`

Reachable local files: 72.

- import: `package:flutter/material.dart`
- import: `lib/l10n/app_localizations.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/ui/core/theme.dart`
- import (show CallGroup, CallPresentation, callGroupsProvider): `lib/features/calls/ui_service/call_group_provider.dart`
- import: `lib/features/calls/ui_service/call_actions_controller.dart`
- import: `lib/shared/widgets/selectable_list_scaffold.dart`

## `lib/features/calls/ui/calls_screen.dart`

Reachable local files: 74.

- import: `package:flutter/material.dart`
- import: `lib/l10n/app_localizations.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/ui/core/theme.dart`
- import: `lib/features/calls/ui/call_group_detail_screen.dart`
- import (show CallGroup, CallPresentation, callGroupsPaginatedProvider): `lib/features/calls/ui_service/call_group_provider.dart`
- import: `lib/features/calls/ui_service/call_actions_controller.dart`
- import: `lib/shared/widgets/empty_state.dart`
- import: `lib/shared/widgets/selectable_list_scaffold.dart`

## `lib/features/calls/ui/widgets/call_card.dart`

Reachable local files: 8.

- import: `package:flutter/material.dart`
- import: `lib/features/calls/domain/call_event.dart`
- import: `lib/shared/presentation/message_presentation_extensions.dart`
- import: `lib/ui/core/theme.dart`
- import: `lib/l10n/app_localizations.dart`

## `lib/features/calls/ui_service/call_actions_controller.dart`

Reachable local files: 63.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/calls/service/legacy_call_action_service.dart`

## `lib/features/calls/ui_service/call_group_provider.dart`

Reachable local files: 66.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/calls/service/call_history_service.dart`
- import: `lib/app/localization/locale_service.dart`
- import: `lib/l10n/app_localizations.dart`
- import: `lib/shared/pagination/grouped_paginated_notifier.dart`
- import: `lib/shared/pagination/paginated_list_state.dart`

## `lib/features/home/facade/source_permissions_facade.dart`

Reachable local files: 3.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `package:permission_handler/permission_handler.dart`
- import: `lib/core/platform/platform_capabilities.dart`
- import (show PermissionState, PermissionStatusFacade, SystemPermissionStatusGateway, permissionStatusFacadeProvider): `lib/features/permissions/facade/permission_status_facade.dart`

## `lib/features/home/ui/home_feed_screen.dart`

Reachable local files: 118.

- import: `package:flutter/material.dart`
- import: `lib/l10n/app_localizations.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/ui/core/theme.dart`
- import: `lib/features/calls/ui/call_group_detail_screen.dart`
- import: `lib/features/home/ui_service/home_feed_provider.dart`
- import: `lib/shared/presentation/message_presentation_extensions.dart`
- import: `lib/features/notifications/ui/notification_event_detail_route.dart`
- import: `lib/features/sms/ui/sms_thread_screen.dart`
- import: `lib/shared/widgets/date_header.dart`
- import: `lib/shared/widgets/empty_state.dart`
- import: `lib/shared/widgets/approved_components.dart`

## `lib/features/home/ui/home_screen.dart`

Reachable local files: 178.

- import: `package:flutter/material.dart`
- import: `lib/l10n/app_localizations.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/notifications/domain/notification_event.dart`
- import: `lib/ui/core/theme.dart`
- import: `lib/features/calls/ui/calls_screen.dart`
- import: `lib/features/sync/ui/widgets/connection_banner.dart`
- import: `lib/features/home/ui/home_feed_screen.dart`
- import: `lib/features/home/ui_service/home_connection_status_provider.dart`
- import: `lib/features/notifications/ui_service/notification_group_provider.dart`
- import: `lib/features/notifications/ui/notification_group_detail_screen.dart`
- import: `lib/features/notifications/ui/notifications_screen.dart`
- import: `lib/features/settings/ui/settings_screen.dart`
- import: `lib/features/sms/ui/sms_screen.dart`
- import: `lib/features/sms/ui/sms_thread_screen.dart`
- import: `lib/features/notifications/ui_service/notification_navigation_service.dart`
- import: `lib/shared/widgets/approved_components.dart`

## `lib/features/home/ui/main_screens.dart`

Reachable local files: 7.

- import: `package:flutter/material.dart`
- import: `lib/features/account/ui/security_screens.dart`
- import: `lib/shared/widgets/approved_components.dart`

## `lib/features/home/ui/source_privacy_overview_screen.dart`

Reachable local files: 7.

- import: `package:flutter/material.dart`
- import: `lib/features/permissions/ui/permission_screens.dart`
- import: `lib/shared/widgets/approved_components.dart`

## `lib/features/home/ui/source_screens.dart`

Reachable local files: 136.

- import: `package:flutter/material.dart`
- import: `lib/features/permissions/ui/permission_screens.dart`
- import: `lib/features/home/ui/source_privacy_overview_screen.dart`
- import (show SourcePermissionFact): `lib/features/home/ui_service/source_status_provider.dart`
- import: `lib/shared/widgets/approved_components.dart`

## `lib/features/home/ui/source_status_route.dart`

Reachable local files: 139.

- import: `package:flutter/material.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/home/ui/source_screens.dart`
- import: `lib/features/home/ui_service/source_status_provider.dart`
- import: `lib/features/permissions/ui/permission_screens.dart`
- import: `lib/features/settings/ui_service/settings_controller.dart`
- import: `lib/features/settings/ui/secure_storage_recovery.dart`
- import: `lib/shared/widgets/approved_components.dart`

## `lib/features/home/ui/splash_screen.dart`

Reachable local files: 179.

- import: `dart:async`
- import: `package:flutter/material.dart`
- import: `lib/l10n/app_localizations.dart`
- import: `lib/ui/core/theme.dart`
- import: `lib/features/home/ui/home_screen.dart`

## `lib/features/home/ui_service/home_connection_status_provider.dart`

Reachable local files: 63.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/sync/service/legacy_sync_service.dart`

## `lib/features/home/ui_service/home_feed_provider.dart`

Reachable local files: 93.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/calls/domain/call_event.dart`
- import: `lib/features/notifications/domain/notification_event.dart`
- import: `lib/features/sms/domain/sms_message.dart`
- import: `lib/features/calls/facade/call_facade.dart`
- import: `lib/features/notifications/facade/notification_facade.dart`
- import: `lib/features/sms/facade/sms_facade.dart`
- import: `lib/features/settings/facade/history_change_signal.dart`
- import: `lib/shared/pagination/paginated_list_state.dart`
- export (show notificationFacadeProvider): `lib/features/notifications/facade/notification_facade.dart`
- export: `lib/features/settings/facade/settings_gateways.dart`

## `lib/features/home/ui_service/source_status_provider.dart`

Reachable local files: 130.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/home/facade/source_permissions_facade.dart`
- import: `lib/features/account/ui_service/account_controller_provider.dart`
- import: `lib/features/settings/ui_service/settings_controller.dart`
- export (show SourcePermission, sourcePermissionsFacadeProvider): `lib/features/home/facade/source_permissions_facade.dart`
- export (show PermissionState): `lib/features/permissions/facade/permission_status_facade.dart`
- export (show SettingsActionResult): `lib/features/settings/ui_service/settings_controller.dart`
- import (show PermissionState): `lib/features/permissions/facade/permission_status_facade.dart`

## `lib/features/key_lifecycle/base/device_key_vault.dart`

Reachable local files: 7.

- import: `dart:async`
- import: `dart:convert`
- import: `package:cryptography/cryptography.dart`
- import: `package:flutter_secure_storage/flutter_secure_storage.dart`
- import: `lib/core/security/secure_key_value_store.dart`
- import: `lib/features/key_lifecycle/base/key_rotation_crypto.dart`
- import: `lib/features/key_lifecycle/domain/key_lifecycle_models.dart`

## `lib/features/key_lifecycle/base/key_lifecycle_gateway.dart`

Reachable local files: 2.

- import: `lib/features/account/base/account_http_transport.dart`
- import: `lib/features/key_lifecycle/domain/key_lifecycle_models.dart`

## `lib/features/key_lifecycle/base/key_lifecycle_schedule.dart`

Reachable local files: 0.

- import: `dart:async`

## `lib/features/key_lifecycle/base/key_rotation_crypto.dart`

Reachable local files: 5.

- import: `dart:convert`
- import: `package:crypto/crypto.dart`
- import: `package:cryptography/cryptography.dart`
- import: `lib/features/key_lifecycle/domain/key_lifecycle_models.dart`
- import: `lib/features/sync/base/protocol_v1/protocol_crypto.dart`

## `lib/features/key_lifecycle/domain/key_lifecycle_models.dart`

Reachable local files: 0.

—

## `lib/features/key_lifecycle/facade/key_lifecycle_composition_provider.dart`

Reachable local files: 20.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/account/base/secure_account_token_store.dart`
- import: `lib/features/account/base/io_account_http_transport.dart`
- import: `lib/features/account/base/account_http_transport.dart`
- import: `lib/features/account/facade/account_token_store.dart`
- import: `lib/features/key_lifecycle/base/device_key_vault.dart`
- import: `lib/features/key_lifecycle/base/key_lifecycle_gateway.dart`
- import: `lib/features/key_lifecycle/facade/key_lifecycle_facade.dart`
- import: `lib/features/key_lifecycle/domain/key_lifecycle_models.dart`

## `lib/features/key_lifecycle/facade/key_lifecycle_facade.dart`

Reachable local files: 11.

- import: `dart:convert`
- import: `dart:typed_data`
- import: `package:cryptography/cryptography.dart`
- import: `lib/features/key_lifecycle/base/device_key_vault.dart`
- import: `lib/features/key_lifecycle/base/key_lifecycle_gateway.dart`
- import: `lib/features/key_lifecycle/base/key_lifecycle_schedule.dart`
- import: `lib/features/key_lifecycle/base/key_rotation_crypto.dart`
- import: `lib/features/key_lifecycle/domain/key_lifecycle_models.dart`
- import: `lib/features/sync/base/protocol_v1/protocol_crypto.dart`
- import: `lib/features/sync/base/protocol_v1/signed_envelope.dart`
- import: `package:uuid/uuid.dart`

## `lib/features/key_lifecycle/ui_service/key_lifecycle_controller.dart`

Reachable local files: 12.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/key_lifecycle/domain/key_lifecycle_models.dart`
- import: `lib/features/key_lifecycle/facade/key_lifecycle_facade.dart`

## `lib/features/key_lifecycle/ui_service/key_lifecycle_controller_provider.dart`

Reachable local files: 22.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/key_lifecycle/facade/key_lifecycle_composition_provider.dart`
- import: `lib/features/key_lifecycle/ui_service/key_lifecycle_controller.dart`

## `lib/features/notifications/base/notification_event_dao.dart`

Reachable local files: 7.

- import: `package:flutter/foundation.dart`
- import: `lib/core/data/database.dart`
- import: `lib/features/notifications/domain/notification_event.dart`
- import: `lib/core/security/key_store.dart`
- import: `lib/core/security/local_storage_crypto.dart`
- import: `package:sqflite/sqflite.dart`

## `lib/features/notifications/domain/notification_event.dart`

Reachable local files: 0.

—

## `lib/features/notifications/domain/relay_notification_payload.dart`

Reachable local files: 0.

- import: `dart:convert`

## `lib/features/notifications/facade/notification_facade.dart`

Reachable local files: 88.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/account/domain/account_models.dart`
- import: `lib/features/account/facade/account_composition_provider.dart`
- import: `package:logger/logger.dart`
- import: `lib/features/notifications/base/notification_event_dao.dart`
- import: `lib/features/notifications/domain/notification_event.dart`
- import: `lib/features/sync/base/legacy_lan/message_protocol.dart`
- import: `lib/core/services/notification_service.dart`
- import: `lib/features/settings/facade/watched_apps_facade.dart`
- import: `lib/features/sync/facade/sync_facade.dart`
- import: `lib/features/sync/base/transport_ports.dart`
- import: `package:uuid/uuid.dart`

## `lib/features/notifications/service/foreground_notification_check_service.dart`

Reachable local files: 116.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/notifications/facade/notification_facade.dart`
- import: `lib/features/sync/service/notification_relay_service.dart`

## `lib/features/notifications/ui/notification_event_detail_route.dart`

Reachable local files: 94.

- import: `package:flutter/material.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import (show localActivityTime): `lib/features/account/ui/security_screens.dart`
- import: `lib/features/notifications/ui_service/notification_detail_provider.dart`
- import: `lib/shared/widgets/approved_components.dart`

## `lib/features/notifications/ui/notification_group_detail_screen.dart`

Reachable local files: 96.

- import: `package:flutter/material.dart`
- import: `lib/l10n/app_localizations.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/notifications/domain/notification_event.dart`
- import: `lib/ui/core/theme.dart`
- import: `lib/features/notifications/ui_service/notification_group_provider.dart`
- import: `lib/shared/widgets/selectable_list_scaffold.dart`

## `lib/features/notifications/ui/notifications_screen.dart`

Reachable local files: 129.

- import: `package:flutter/material.dart`
- import: `lib/l10n/app_localizations.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/ui/core/theme.dart`
- import: `lib/features/notifications/ui_service/notification_group_provider.dart`
- import: `lib/features/notifications/ui/notification_group_detail_screen.dart`
- import: `lib/shared/widgets/empty_state.dart`
- import: `lib/shared/widgets/approved_components.dart`
- import: `lib/features/notifications/ui_service/foreground_notification_check_controller.dart`
- import: `lib/shared/widgets/selectable_list_scaffold.dart`

## `lib/features/notifications/ui_service/foreground_notification_check_controller.dart`

Reachable local files: 117.

- import: `package:flutter/foundation.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/notifications/service/foreground_notification_check_service.dart`

## `lib/features/notifications/ui_service/notification_detail_provider.dart`

Reachable local files: 89.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/notifications/domain/notification_event.dart`
- import: `lib/features/notifications/facade/notification_facade.dart`

## `lib/features/notifications/ui_service/notification_group_provider.dart`

Reachable local files: 92.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/notifications/domain/notification_event.dart`
- import: `lib/features/notifications/facade/notification_facade.dart`
- import: `lib/features/settings/facade/history_change_signal.dart`
- import: `lib/shared/pagination/grouped_paginated_notifier.dart`
- import: `lib/shared/pagination/paginated_list_state.dart`
- export (show NotificationFacade, notificationFacadeProvider): `lib/features/notifications/facade/notification_facade.dart`

## `lib/features/notifications/ui_service/notification_navigation_service.dart`

Reachable local files: 1.

- import: `package:flutter/foundation.dart`
- import: `lib/core/services/notification_service.dart`

## `lib/features/pairing/base/compared_peer_store.dart`

Reachable local files: 11.

- import: `lib/features/key_lifecycle/base/device_key_vault.dart`
- import: `lib/features/pairing/base/server_pairing_gateway.dart`
- import: `lib/features/pairing/domain/server_pairing_models.dart`
- import: `lib/features/sync/base/protocol_v1/canonical_json.dart`

## `lib/features/pairing/base/legacy_pairing_handshake_adapter.dart`

Reachable local files: 6.

- import: `package:cryptography/cryptography.dart`
- import: `lib/features/sync/base/legacy_lan/message_protocol.dart`
- import: `lib/features/sync/base/legacy_lan/socket_manager.dart`

## `lib/features/pairing/base/pairing_endpoint_selector.dart`

Reachable local files: 2.

- import: `lib/features/sync/base/connection_endpoint_guard.dart`

## `lib/features/pairing/base/peer_dao.dart`

Reachable local files: 7.

- import: `package:flutter/foundation.dart`
- import: `lib/core/data/database.dart`
- import: `lib/features/pairing/domain/peer.dart`
- import: `lib/core/security/key_store.dart`
- import: `lib/core/security/local_storage_crypto.dart`
- import: `package:sqflite/sqflite.dart`

## `lib/features/pairing/base/server_pairing_gateway.dart`

Reachable local files: 1.

- import: `lib/features/pairing/base/server_pairing_transport.dart`

## `lib/features/pairing/base/server_pairing_idempotency_key_provider.dart`

Reachable local files: 0.

- import: `dart:math`

## `lib/features/pairing/base/server_pairing_proof_signer.dart`

Reachable local files: 7.

- import: `dart:convert`
- import: `package:cryptography/cryptography.dart`
- import: `lib/features/pairing/base/server_pairing_gateway.dart`
- import: `lib/features/pairing/domain/server_pairing_models.dart`
- import: `lib/features/sync/base/protocol_v1/protocol_crypto.dart`

## `lib/features/pairing/base/server_pairing_transport.dart`

Reachable local files: 0.

—

## `lib/features/pairing/domain/local_pairing_identity.dart`

Reachable local files: 3.

- import: `lib/core/security/crypto_manager.dart`
- import: `lib/features/sync/base/connection_endpoint_guard.dart`

## `lib/features/pairing/domain/pairing_identity_guard.dart`

Reachable local files: 0.

—

## `lib/features/pairing/domain/pairing_runtime_state.dart`

Reachable local files: 1.

- import: `lib/features/pairing/domain/peer.dart`

## `lib/features/pairing/domain/peer.dart`

Reachable local files: 0.

—

## `lib/features/pairing/domain/server_pairing_models.dart`

Reachable local files: 0.

- import: `dart:convert`

## `lib/features/pairing/facade/camera_permission_facade.dart`

Reachable local files: 0.

- import: `package:flutter/foundation.dart`
- import: `package:permission_handler/permission_handler.dart`

## `lib/features/pairing/facade/legacy_pairing_dispatch.dart`

Reachable local files: 61.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/pairing/facade/pairing_facade.dart`
- import: `lib/features/sync/base/legacy_lan/pairing_socket.dart`

## `lib/features/pairing/facade/pairing_facade.dart`

Reachable local files: 61.

- import: `dart:async`
- import: `dart:convert`
- import: `package:cryptography/cryptography.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `package:logger/logger.dart`
- import: `lib/features/pairing/base/legacy_pairing_handshake_adapter.dart`
- import: `lib/features/pairing/domain/peer.dart`
- import: `lib/features/sync/base/legacy_lan/message_protocol.dart`
- import: `lib/features/sync/base/legacy_lan/peer_discovery.dart`
- import: `lib/features/sync/base/legacy_lan/socket_manager.dart`
- import: `lib/features/sync/base/legacy_lan/pairing_socket.dart`
- import: `lib/core/security/crypto_manager.dart`
- import: `lib/core/security/key_store.dart`
- import: `lib/core/security/security_constants.dart`
- import: `lib/features/pairing/facade/peer_facade.dart`
- import: `lib/features/pairing/domain/pairing_runtime_state.dart`
- import: `lib/features/pairing/domain/pairing_identity_guard.dart`
- import: `lib/features/pairing/base/pairing_endpoint_selector.dart`
- import: `lib/features/sync/facade/sync_facade.dart`
- import: `lib/features/sync/base/connection_endpoint_guard.dart`
- import: `lib/l10n/app_localizations.dart`
- import: `package:uuid/uuid.dart`

## `lib/features/pairing/facade/peer_facade.dart`

Reachable local files: 15.

- import: `dart:convert`
- import: `package:cryptography/cryptography.dart`
- import: `package:device_info_plus/device_info_plus.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/pairing/base/peer_dao.dart`
- import: `lib/features/pairing/domain/peer.dart`
- import: `lib/features/sync/base/legacy_lan/peer_discovery.dart`
- import: `lib/core/security/crypto_manager.dart`
- import: `lib/core/services/verification_code_service.dart`
- import: `lib/core/security/key_store.dart`
- import: `lib/features/pairing/domain/pairing_identity_guard.dart`
- import: `lib/features/pairing/domain/local_pairing_identity.dart`
- import: `package:uuid/uuid.dart`

## `lib/features/pairing/facade/server_pairing_facade.dart`

Reachable local files: 16.

- import: `dart:convert`
- import: `lib/features/account/domain/account_models.dart`
- import: `lib/features/account/facade/account_token_store.dart`
- import: `lib/features/pairing/base/compared_peer_store.dart`
- import: `lib/features/pairing/base/server_pairing_gateway.dart`
- import: `lib/features/pairing/base/server_pairing_idempotency_key_provider.dart`
- import: `lib/features/pairing/base/server_pairing_proof_signer.dart`
- import: `lib/features/pairing/domain/server_pairing_models.dart`
- import: `lib/features/sync/base/protocol_v1/canonical_json.dart`
- import: `lib/features/sync/base/protocol_v1/protocol_crypto.dart`

## `lib/features/pairing/facade/source_enrollment_pairing_composition_provider.dart`

Reachable local files: 30.

- import: `package:cryptography/cryptography.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/account/base/account_http_transport.dart`
- import: `lib/features/account/base/io_account_http_transport.dart`
- import: `lib/features/account/domain/account_models.dart`
- import: `lib/features/account/facade/account_composition_provider.dart`
- import: `lib/features/account/facade/account_token_store.dart`
- import: `lib/features/key_lifecycle/base/device_key_vault.dart`
- import: `lib/features/key_lifecycle/base/key_rotation_crypto.dart`
- import: `lib/features/pairing/base/compared_peer_store.dart`
- import: `lib/features/pairing/base/server_pairing_gateway.dart`
- import: `lib/features/pairing/base/server_pairing_proof_signer.dart`
- import: `lib/features/pairing/base/server_pairing_transport.dart`
- import: `lib/features/pairing/domain/server_pairing_models.dart`
- import: `lib/features/pairing/facade/server_pairing_facade.dart`

## `lib/features/pairing/service/legacy_pairing_service.dart`

Reachable local files: 62.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/pairing/facade/pairing_facade.dart`
- import: `lib/features/pairing/facade/peer_facade.dart`
- import: `lib/features/sync/facade/sync_facade.dart`
- import: `lib/features/sync/facade/connection_status_facade.dart`

## `lib/features/pairing/ui/approved_pairing_flow.dart`

Reachable local files: 28.

- import: `dart:async`
- import: `dart:convert`
- import: `package:flutter/material.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `package:mobile_scanner/mobile_scanner.dart`
- import: `lib/features/pairing/ui/pairing_flow_screens.dart`
- import: `lib/features/pairing/ui_service/pairing_flow_presenter.dart`
- import: `lib/features/pairing/ui_service/camera_permission_controller.dart`
- import: `lib/shared/widgets/approved_components.dart`

## `lib/features/pairing/ui/pairing_flow_screens.dart`

Reachable local files: 6.

- import: `package:flutter/material.dart`
- import: `lib/shared/widgets/approved_components.dart`
- import: `package:flutter/services.dart`
- import: `lib/ui/core/theme.dart`
- import: `package:qr_flutter/qr_flutter.dart`

## `lib/features/pairing/ui/source_self_unpair_route.dart`

Reachable local files: 139.

- import: `package:flutter/material.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/account/ui_service/source_self_unpair_controller.dart`
- import: `lib/shared/widgets/approved_components.dart`

## `lib/features/pairing/ui_service/camera_permission_controller.dart`

Reachable local files: 1.

- import: `package:flutter/foundation.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/pairing/facade/camera_permission_facade.dart`
- export (show CameraPermissionState): `lib/features/pairing/facade/camera_permission_facade.dart`

## `lib/features/pairing/ui_service/pairing_controller.dart`

Reachable local files: 63.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/pairing/service/legacy_pairing_service.dart`

## `lib/features/pairing/ui_service/pairing_flow_presenter.dart`

Reachable local files: 18.

- import: `dart:async`
- import: `dart:convert`
- import: `package:flutter/foundation.dart`
- import: `lib/features/pairing/domain/server_pairing_models.dart`
- import: `lib/features/pairing/ui_service/server_pairing_controller.dart`

## `lib/features/pairing/ui_service/role_selection_controller.dart`

Reachable local files: 63.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/pairing/service/legacy_pairing_service.dart`

## `lib/features/pairing/ui_service/server_pairing_controller.dart`

Reachable local files: 17.

- import: `lib/features/pairing/domain/server_pairing_models.dart`
- import: `lib/features/pairing/facade/server_pairing_facade.dart`

## `lib/features/pairing/ui_service/source_enrollment_pairing_provider.dart`

Reachable local files: 33.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/pairing/domain/server_pairing_models.dart`
- import: `lib/features/pairing/facade/source_enrollment_pairing_composition_provider.dart`
- import: `lib/features/pairing/ui_service/pairing_flow_presenter.dart`
- import: `lib/features/pairing/ui_service/server_pairing_controller.dart`

## `lib/features/pairing/ui_service/source_role_activation_controller.dart`

Reachable local files: 63.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/pairing/service/legacy_pairing_service.dart`

## `lib/features/permissions/facade/permission_status_facade.dart`

Reachable local files: 2.

- import: `package:flutter/foundation.dart`
- import: `package:flutter/services.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `package:permission_handler/permission_handler.dart`
- import: `lib/core/telephony/telephony_channel.dart`
- import: `lib/core/platform/platform_capabilities.dart`

## `lib/features/permissions/service/source_purpose_consent_service.dart`

Reachable local files: 30.

- import: `dart:async`
- import: `dart:convert`
- import: `package:crypto/crypto.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/account/domain/account_models.dart`
- import: `lib/features/account/domain/account_failure.dart`
- import: `lib/features/account/facade/account_composition_provider.dart`
- import: `lib/features/key_lifecycle/facade/key_lifecycle_composition_provider.dart`
- import: `lib/features/permissions/facade/permission_status_facade.dart`

## `lib/features/permissions/ui/main_notification_onboarding_route.dart`

Reachable local files: 12.

- import: `dart:async`
- import: `package:flutter/material.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/permissions/ui/permission_screens.dart`
- import: `lib/features/permissions/ui_service/main_notification_onboarding_controller.dart`
- import: `lib/features/permissions/ui_service/permission_status_controller.dart`

## `lib/features/permissions/ui/permission_screens.dart`

Reachable local files: 6.

- import: `package:flutter/material.dart`
- import: `lib/shared/widgets/approved_components.dart`

## `lib/features/permissions/ui/role_permissions_route.dart`

Reachable local files: 46.

- import: `dart:async`
- import: `package:flutter/material.dart`
- import: `lib/features/permissions/ui_service/source_purpose_consent_controller.dart`
- import: `lib/features/permissions/ui_service/source_sms_transport_controller.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/permissions/ui_service/permission_status_controller.dart`
- import: `lib/shared/widgets/approved_components.dart`

## `lib/features/permissions/ui/source_permission_onboarding_route.dart`

Reachable local files: 134.

- import: `package:flutter/material.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/permissions/ui/permission_screens.dart`
- import: `lib/features/permissions/ui_service/permission_status_controller.dart`
- import: `lib/features/settings/ui_service/settings_controller.dart`
- import: `lib/shared/widgets/approved_components.dart`

## `lib/features/permissions/ui_service/main_notification_onboarding_controller.dart`

Reachable local files: 3.

- import: `package:flutter/foundation.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/permissions/facade/permission_status_facade.dart`

## `lib/features/permissions/ui_service/permission_status_controller.dart`

Reachable local files: 3.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/permissions/facade/permission_status_facade.dart`
- export (show PermissionActionResult, PermissionKind, PermissionState, permissionStatusFacadeProvider): `lib/features/permissions/facade/permission_status_facade.dart`

## `lib/features/permissions/ui_service/source_purpose_consent_controller.dart`

Reachable local files: 31.

- import: `dart:async`
- import: `package:flutter/foundation.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/permissions/service/source_purpose_consent_service.dart`

## `lib/features/permissions/ui_service/source_sms_transport_controller.dart`

Reachable local files: 37.

- import: `dart:async`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/sync/service/foreground_sms_ingress_service.dart`
- import: `lib/features/sync/domain/source_sms_transport.dart`
- import: `lib/features/sync/service/source_sms_transport_service.dart`
- export: `lib/features/sync/domain/source_sms_transport.dart`

## `lib/features/settings/base/appearance_preference_store.dart`

Reachable local files: 0.

- import: `package:shared_preferences/shared_preferences.dart`

## `lib/features/settings/base/notification_preference_store.dart`

Reachable local files: 0.

- import: `package:shared_preferences/shared_preferences.dart`

## `lib/features/settings/base/release_information_adapter.dart`

Reachable local files: 0.

- import: `dart:convert`
- import: `dart:io`
- import: `package:android_intent_plus/android_intent.dart`
- import: `package:package_info_plus/package_info_plus.dart`

## `lib/features/settings/facade/appearance_preference_facade.dart`

Reachable local files: 1.

- import: `package:flutter/material.dart`
- import: `lib/features/settings/base/appearance_preference_store.dart`

## `lib/features/settings/facade/diagnostics_facade.dart`

Reachable local files: 89.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/app/localization/locale_service.dart`
- import: `lib/features/calls/facade/call_facade.dart`
- import: `lib/features/notifications/facade/notification_facade.dart`
- import: `lib/features/sms/facade/sms_facade.dart`
- import: `package:uuid/uuid.dart`

## `lib/features/settings/facade/history_change_signal.dart`

Reachable local files: 0.

- import: `package:flutter_riverpod/flutter_riverpod.dart`

## `lib/features/settings/facade/local_history_facade.dart`

Reachable local files: 99.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/account/domain/account_models.dart`
- import: `lib/features/account/facade/account_composition_provider.dart`
- import: `lib/features/account/facade/account_token_store.dart`
- import: `lib/features/calls/facade/call_facade.dart`
- import: `lib/features/notifications/facade/notification_facade.dart`
- import: `lib/features/sms/facade/sms_facade.dart`
- import: `lib/features/sync/base/sync_persistence_dao.dart`
- import: `lib/features/sync/domain/sync_persistence_models.dart`
- import: `lib/features/settings/facade/history_change_signal.dart`

## `lib/features/settings/facade/local_storage_facade.dart`

Reachable local files: 6.

- import: `dart:io`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/core/data/database.dart`

## `lib/features/settings/facade/notification_preference_facade.dart`

Reachable local files: 2.

- import: `dart:convert`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/core/services/notification_service.dart`
- import: `lib/features/settings/base/notification_preference_store.dart`

## `lib/features/settings/facade/release_information_facade.dart`

Reachable local files: 1.

- import: `lib/features/settings/base/release_information_adapter.dart`
- import: `package:pub_semver/pub_semver.dart`

## `lib/features/settings/facade/settings_gateways.dart`

Reachable local files: 7.

- import: `dart:typed_data`
- import: `lib/features/pairing/domain/peer.dart`
- import: `lib/core/security/key_store.dart`
- import: `lib/core/services/permission_service.dart`
- import: `lib/core/telephony/installed_apps_channel.dart`
- import: `lib/core/platform/platform_capabilities.dart`

## `lib/features/settings/facade/settings_platform_facade.dart`

Reachable local files: 2.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/core/telephony/telephony_channel.dart`
- import: `lib/core/platform/platform_capabilities.dart`

## `lib/features/settings/facade/watched_apps_facade.dart`

Reachable local files: 2.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/core/telephony/installed_apps_channel.dart`
- import: `package:shared_preferences/shared_preferences.dart`
- import: `lib/core/platform/platform_capabilities.dart`

## `lib/features/settings/service/foreground_relay_controller_service.dart`

Reachable local files: 61.

- import: `package:flutter/foundation.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/sync/service/foreground_notification_consent_service.dart`
- import: `lib/features/settings/service/foreground_relay_service.dart`

## `lib/features/settings/service/foreground_relay_service.dart`

Reachable local files: 60.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/settings/facade/watched_apps_facade.dart`
- import: `lib/features/sync/facade/notification_relay_coordinator.dart`
- import: `lib/features/sync/service/notification_relay_service.dart`

## `lib/features/settings/service/legacy_settings_service.dart`

Reachable local files: 103.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/calls/facade/call_facade.dart`
- import: `lib/features/sms/facade/sms_facade.dart`
- import: `lib/features/notifications/facade/notification_facade.dart`
- import: `lib/features/settings/facade/local_history_facade.dart`
- import: `lib/features/settings/facade/settings_gateways.dart`
- import: `lib/features/pairing/domain/peer.dart`
- import: `lib/features/pairing/facade/peer_facade.dart`
- import: `lib/features/settings/facade/diagnostics_facade.dart`
- import: `lib/features/sync/facade/sync_facade.dart`

## `lib/features/settings/ui/appearance_settings_route.dart`

Reachable local files: 12.

- import: `package:flutter/material.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/settings/ui/approved_settings_screens.dart`
- import: `lib/features/settings/ui_service/appearance_preference_controller.dart`
- import: `lib/shared/widgets/approved_components.dart`

## `lib/features/settings/ui/approved_settings_screens.dart`

Reachable local files: 8.

- import: `package:flutter/material.dart`
- import: `lib/features/account/ui/security_screens.dart`
- import: `lib/features/account/ui/widgets/auth_widgets.dart`
- import: `lib/features/permissions/ui/permission_screens.dart`
- import: `lib/shared/widgets/approved_components.dart`

## `lib/features/settings/ui/diagnostics_screen.dart`

Reachable local files: 109.

- import: `package:flutter/material.dart`
- import: `lib/l10n/app_localizations.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/ui/core/theme.dart`
- import: `lib/features/settings/ui_service/legacy_settings_controller.dart`
- import: `lib/features/sync/ui_service/connection_status_provider.dart`
- import: `lib/shared/widgets/empty_state.dart`

## `lib/features/settings/ui/foreground_notification_relay_route.dart`

Reachable local files: 134.

- import: `package:flutter/material.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/settings/ui_service/foreground_notification_relay_controller.dart`
- import: `lib/features/settings/ui_service/settings_controller.dart`
- import: `lib/shared/widgets/approved_components.dart`

## `lib/features/settings/ui/history_settings_route.dart`

Reachable local files: 135.

- import: `dart:async`
- import: `package:flutter/material.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/account/ui/widgets/auth_widgets.dart`
- import: `lib/features/settings/ui/approved_settings_screens.dart`
- import: `lib/features/settings/ui_service/settings_controller.dart`
- import: `lib/shared/widgets/approved_components.dart`

## `lib/features/settings/ui/language_settings_route.dart`

Reachable local files: 12.

- import: `package:flutter/material.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/app/localization/locale_service.dart`
- import: `lib/features/settings/ui/approved_settings_screens.dart`

## `lib/features/settings/ui/legacy_connection_copy.dart`

Reachable local files: 64.

- import: `lib/features/sync/ui_service/connection_status_provider.dart`
- import: `lib/l10n/app_localizations.dart`

## `lib/features/settings/ui/main_notification_preferences_route.dart`

Reachable local files: 54.

- import: `package:flutter/material.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/permissions/ui/role_permissions_route.dart`
- import: `lib/features/permissions/ui_service/permission_status_controller.dart`
- import: `lib/features/settings/ui/approved_settings_screens.dart`
- import: `lib/features/settings/ui_service/notification_preference_controller.dart`
- import: `lib/shared/widgets/approved_components.dart`

## `lib/features/settings/ui/passive_diagnostics_route.dart`

Reachable local files: 9.

- import: `package:flutter/material.dart`
- import: `package:flutter/services.dart`
- import: `lib/features/account/ui/widgets/auth_widgets.dart`
- import: `lib/features/settings/ui/approved_settings_screens.dart`
- import: `lib/shared/widgets/approved_components.dart`

## `lib/features/settings/ui/release_information_route.dart`

Reachable local files: 12.

- import: `package:flutter/material.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/settings/ui/approved_settings_screens.dart`
- import: `lib/features/settings/ui_service/release_information_controller.dart`
- import: `lib/shared/widgets/approved_components.dart`

## `lib/features/settings/ui/reliability_settings_route.dart`

Reachable local files: 136.

- import: `package:flutter/material.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/account/ui/widgets/auth_widgets.dart`
- import: `lib/features/permissions/ui_service/permission_status_controller.dart`
- import: `lib/features/settings/ui/approved_settings_screens.dart`
- import: `lib/features/settings/ui_service/settings_controller.dart`
- import: `lib/shared/widgets/approved_components.dart`

## `lib/features/settings/ui/secure_storage_recovery.dart`

Reachable local files: 130.

- import: `package:flutter/material.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/settings/ui_service/legacy_settings_controller.dart`
- import (show settingsControllerProvider): `lib/features/settings/ui_service/settings_controller.dart`
- import: `lib/l10n/app_localizations.dart`

## `lib/features/settings/ui/settings_action_feedback.dart`

Reachable local files: 129.

- import: `package:flutter/material.dart`
- import: `lib/features/settings/ui_service/settings_controller.dart`
- import: `lib/l10n/app_localizations.dart`

## `lib/features/settings/ui/settings_screen.dart`

Reachable local files: 145.

- import: `package:flutter/material.dart`
- import: `lib/l10n/app_localizations.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/app/localization/locale_service.dart`
- import: `lib/ui/core/theme.dart`
- import: `lib/features/sync/ui_service/connection_status_provider.dart`
- import: `lib/features/settings/ui/legacy_connection_copy.dart`
- import: `lib/features/settings/ui/diagnostics_screen.dart`
- import: `lib/features/settings/ui/history_settings_route.dart`
- import: `lib/features/settings/ui/approved_settings_screens.dart`
- import (show settingsControllerProvider): `lib/features/settings/ui_service/settings_controller.dart`
- import: `lib/features/settings/ui_service/legacy_settings_controller.dart`
- import: `lib/features/settings/ui/watched_apps_screen.dart`
- import: `lib/features/settings/ui/settings_action_feedback.dart`
- import: `lib/features/settings/ui/secure_storage_recovery.dart`
- import: `lib/shared/widgets/approved_components.dart`

## `lib/features/settings/ui/watched_apps_screen.dart`

Reachable local files: 132.

- import: `dart:typed_data`
- import: `package:flutter/material.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/account/ui/widgets/auth_widgets.dart`
- import: `lib/features/settings/ui_service/settings_controller.dart`
- import: `lib/l10n/app_localizations.dart`
- import: `lib/shared/widgets/approved_components.dart`

## `lib/features/settings/ui_service/appearance_preference_controller.dart`

Reachable local files: 2.

- import: `package:flutter/material.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/settings/facade/appearance_preference_facade.dart`

## `lib/features/settings/ui_service/foreground_notification_consent_controller.dart`

Reachable local files: 2.

- import: `package:flutter/foundation.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/sync/service/foreground_notification_consent_service.dart`

## `lib/features/settings/ui_service/foreground_notification_relay_controller.dart`

Reachable local files: 62.

- import: `package:flutter/foundation.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/settings/service/foreground_relay_controller_service.dart`

## `lib/features/settings/ui_service/legacy_settings_controller.dart`

Reachable local files: 104.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/settings/service/legacy_settings_service.dart`

## `lib/features/settings/ui_service/notification_preference_controller.dart`

Reachable local files: 3.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/settings/facade/notification_preference_facade.dart`
- export (show NotificationPreferenceKind, NotificationPreferences): `lib/features/settings/facade/notification_preference_facade.dart`

## `lib/features/settings/ui_service/release_information_controller.dart`

Reachable local files: 2.

- import: `package:flutter/foundation.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/settings/facade/release_information_facade.dart`

## `lib/features/settings/ui_service/settings_controller.dart`

Reachable local files: 128.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/permissions/facade/permission_status_facade.dart`
- import: `lib/features/account/ui_service/account_controller_provider.dart`
- import: `lib/features/account/ui_service/account_controller.dart`
- import: `dart:typed_data`
- import: `lib/core/platform/platform_capabilities.dart`
- import: `lib/features/settings/facade/settings_gateways.dart`
- import: `lib/features/settings/facade/settings_platform_facade.dart`
- import: `lib/features/settings/facade/local_history_facade.dart`
- import: `lib/features/settings/facade/local_storage_facade.dart`
- import: `lib/features/settings/service/foreground_relay_service.dart`
- import: `lib/features/settings/service/legacy_settings_service.dart`
- export (show SettingsNativeOperations): `lib/features/settings/facade/settings_platform_facade.dart`
- export: `lib/features/settings/facade/settings_gateways.dart`
- export (show PlatformCapabilities, PlatformActionResult): `lib/core/platform/platform_capabilities.dart`

## `lib/features/sms/base/sms_message_dao.dart`

Reachable local files: 7.

- import: `package:flutter/foundation.dart`
- import: `lib/core/data/database.dart`
- import: `lib/features/sms/domain/sms_message.dart`
- import: `lib/core/security/key_store.dart`
- import: `lib/core/security/local_storage_crypto.dart`
- import: `package:sqflite/sqflite.dart`

## `lib/features/sms/domain/relay_sms_action_policy.dart`

Reachable local files: 1.

- import: `lib/features/sms/domain/relay_sms_payload.dart`

## `lib/features/sms/domain/relay_sms_payload.dart`

Reachable local files: 0.

- import: `dart:convert`

## `lib/features/sms/domain/sms_message.dart`

Reachable local files: 0.

—

## `lib/features/sms/facade/sms_facade.dart`

Reachable local files: 61.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `package:logger/logger.dart`
- import: `lib/features/sms/base/sms_message_dao.dart`
- import: `lib/features/sms/domain/sms_message.dart`
- import: `lib/shared/presentation/message_presentation_extensions.dart`
- import: `lib/features/sync/base/legacy_lan/message_protocol.dart`
- import: `lib/app/localization/locale_service.dart`
- import: `lib/core/services/notification_service.dart`
- import: `lib/core/telephony/telephony_channel.dart`
- import: `lib/features/sync/facade/sync_facade.dart`
- import: `lib/features/sync/base/transport_ports.dart`
- import: `package:uuid/uuid.dart`

## `lib/features/sms/service/legacy_sms_action_service.dart`

Reachable local files: 62.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/sync/facade/sync_facade.dart`

## `lib/features/sms/service/sms_history_service.dart`

Reachable local files: 63.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/settings/facade/history_change_signal.dart`
- import: `lib/features/sms/domain/sms_message.dart`
- import: `lib/features/sms/facade/sms_facade.dart`

## `lib/features/sms/ui/sms_screen.dart`

Reachable local files: 79.

- import: `package:flutter/material.dart`
- import: `lib/l10n/app_localizations.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/sms/ui_service/sms_thread_provider.dart`
- import: `lib/features/sms/ui/sms_thread_screen.dart`
- import: `lib/features/sms/ui/widgets/sms_thread_tile.dart`
- import: `lib/shared/widgets/empty_state.dart`
- import: `lib/shared/widgets/selectable_list_scaffold.dart`

## `lib/features/sms/ui/sms_thread_screen.dart`

Reachable local files: 75.

- import: `package:flutter/material.dart`
- import: `lib/l10n/app_localizations.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/ui/core/theme.dart`
- import (show SmsPresentationMessage, smsThreadDetailPaginatedProvider): `lib/features/sms/ui_service/sms_thread_provider.dart`
- import: `lib/features/sms/ui_service/sms_connection_status_provider.dart`
- import: `lib/features/sms/ui_service/sms_actions_controller.dart`
- import: `lib/features/sms/ui/widgets/sms_bubble.dart`
- import: `lib/shared/widgets/date_grouped_list.dart`

## `lib/features/sms/ui/widgets/sms_bubble.dart`

Reachable local files: 68.

- import: `package:flutter/material.dart`
- import (show SmsPresentationMessage): `lib/features/sms/ui_service/sms_thread_provider.dart`
- import: `lib/ui/core/theme.dart`
- import: `lib/l10n/app_localizations.dart`

## `lib/features/sms/ui/widgets/sms_thread_tile.dart`

Reachable local files: 68.

- import: `package:flutter/material.dart`
- import: `lib/ui/core/theme.dart`
- import: `lib/features/sms/ui_service/sms_thread_provider.dart`

## `lib/features/sms/ui_service/sms_actions_controller.dart`

Reachable local files: 63.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/sms/service/legacy_sms_action_service.dart`

## `lib/features/sms/ui_service/sms_connection_status_provider.dart`

Reachable local files: 63.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/sync/service/legacy_sync_service.dart`

## `lib/features/sms/ui_service/sms_thread_provider.dart`

Reachable local files: 66.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/sms/service/sms_history_service.dart`
- import: `lib/app/localization/locale_service.dart`
- import: `lib/shared/pagination/grouped_paginated_notifier.dart`
- import: `lib/shared/pagination/paginated_list_state.dart`

## `lib/features/sync/base/call_scope_token.dart`

Reachable local files: 0.

- import: `dart:convert`
- import: `dart:typed_data`
- import: `package:crypto/crypto.dart`
- import: `package:cryptography/cryptography.dart`

## `lib/features/sync/base/connection_endpoint_guard.dart`

Reachable local files: 1.

- import: `dart:io`
- import: `lib/features/pairing/domain/peer.dart`

## `lib/features/sync/base/connectivity_service.dart`

Reachable local files: 0.

- import: `dart:async`
- import: `package:connectivity_plus/connectivity_plus.dart`
- import: `package:logger/logger.dart`

## `lib/features/sync/base/force_connect_strategy.dart`

Reachable local files: 0.

- import: `dart:async`

## `lib/features/sync/base/known_network_dao.dart`

Reachable local files: 6.

- import: `lib/core/data/database.dart`
- import: `package:sqflite/sqflite.dart`

## `lib/features/sync/base/legacy_lan/lan_beacon.dart`

Reachable local files: 0.

- import: `dart:async`
- import: `dart:convert`
- import: `dart:io`
- import: `dart:typed_data`
- import: `package:logger/logger.dart`

## `lib/features/sync/base/legacy_lan/legacy_lan_transport_adapter.dart`

Reachable local files: 6.

- import: `lib/features/sync/base/legacy_lan/socket_manager.dart`

## `lib/features/sync/base/legacy_lan/message_protocol.dart`

Reachable local files: 1.

- import: `dart:convert`
- import: `lib/core/security/security_constants.dart`

## `lib/features/sync/base/legacy_lan/pairing_socket.dart`

Reachable local files: 0.

—

## `lib/features/sync/base/legacy_lan/peer_discovery.dart`

Reachable local files: 2.

- import: `dart:io`
- import: `package:logger/logger.dart`
- import: `lib/core/telephony/telephony_channel.dart`

## `lib/features/sync/base/legacy_lan/socket_manager.dart`

Reachable local files: 5.

- import: `lib/features/sync/base/legacy_lan/pairing_socket.dart`
- import: `dart:async`
- import: `dart:convert`
- import: `dart:io`
- import: `package:cryptography/cryptography.dart`
- import: `package:logger/logger.dart`
- import: `lib/features/sync/base/legacy_lan/message_protocol.dart`
- import: `lib/features/sync/base/transport_adapter.dart`
- import: `lib/core/security/crypto_manager.dart`
- import: `lib/core/security/security_constants.dart`
- import: `package:uuid/uuid.dart`

## `lib/features/sync/base/legacy_lan/subnet_scanner.dart`

Reachable local files: 0.

- import: `dart:async`
- import: `dart:io`
- import: `package:logger/logger.dart`

## `lib/features/sync/base/outbox/queue_service.dart`

Reachable local files: 9.

- import: `dart:convert`
- import: `lib/features/sync/base/queue_dao.dart`
- import: `lib/features/sync/domain/queue_item.dart`
- import: `lib/core/security/crypto_manager.dart`
- import: `lib/core/security/key_store.dart`
- import: `lib/core/security/security_constants.dart`

## `lib/features/sync/base/peer_discovery_coordinator.dart`

Reachable local files: 2.

- import: `dart:async`
- import: `package:logger/logger.dart`
- import: `lib/features/sync/base/legacy_lan/lan_beacon.dart`
- import: `lib/features/sync/base/legacy_lan/subnet_scanner.dart`

## `lib/features/sync/base/protocol_v1/canonical_json.dart`

Reachable local files: 1.

- import: `dart:convert`
- import: `lib/features/sync/base/protocol_v1/protocol_error.dart`

## `lib/features/sync/base/protocol_v1/protocol_crypto.dart`

Reachable local files: 3.

- import: `dart:convert`
- import: `dart:typed_data`
- import: `package:crypto/crypto.dart`
- import: `package:cryptography/cryptography.dart`
- import: `lib/features/sync/base/protocol_v1/canonical_json.dart`
- import: `lib/features/sync/base/protocol_v1/protocol_error.dart`
- import: `lib/features/sync/base/protocol_v1/signed_envelope.dart`

## `lib/features/sync/base/protocol_v1/protocol_error.dart`

Reachable local files: 0.

—

## `lib/features/sync/base/protocol_v1/signed_envelope.dart`

Reachable local files: 2.

- import: `dart:convert`
- import: `dart:typed_data`
- import: `lib/features/sync/base/protocol_v1/canonical_json.dart`
- import: `lib/features/sync/base/protocol_v1/protocol_error.dart`

## `lib/features/sync/base/queue_dao.dart`

Reachable local files: 7.

- import: `package:flutter/foundation.dart`
- import: `lib/core/data/database.dart`
- import: `lib/features/sync/domain/queue_item.dart`
- import: `lib/core/security/key_store.dart`
- import: `lib/core/security/local_storage_crypto.dart`
- import: `package:sqflite/sqflite.dart`

## `lib/features/sync/base/reconnect_scheduler.dart`

Reachable local files: 0.

- import: `dart:async`
- import: `package:logger/logger.dart`

## `lib/features/sync/base/relay_mailbox_gateway.dart`

Reachable local files: 1.

- import: `lib/features/account/base/account_http_transport.dart`

## `lib/features/sync/base/source_call_transport_store.dart`

Reachable local files: 0.

- import: `dart:convert`
- import: `package:crypto/crypto.dart`
- import: `package:shared_preferences/shared_preferences.dart`

## `lib/features/sync/base/source_sms_capture_dao.dart`

Reachable local files: 8.

- import: `dart:convert`
- import: `package:cryptography/cryptography.dart`
- import: `lib/core/data/database.dart`
- import: `lib/core/security/key_store.dart`
- import: `lib/core/security/local_storage_crypto.dart`
- import: `lib/features/sms/domain/relay_sms_payload.dart`
- import: `lib/features/sync/domain/source_sms_capture_policy.dart`
- import: `package:sqflite/sqflite.dart`

## `lib/features/sync/base/source_sms_transport_store.dart`

Reachable local files: 0.

- import: `dart:convert`
- import: `package:crypto/crypto.dart`
- import: `package:shared_preferences/shared_preferences.dart`

## `lib/features/sync/base/sync_persistence_dao.dart`

Reachable local files: 14.

- import: `dart:async`
- import: `dart:convert`
- import: `package:crypto/crypto.dart`
- import: `package:cryptography/cryptography.dart`
- import: `package:flutter/foundation.dart`
- import: `lib/core/data/database.dart`
- import: `lib/features/calls/domain/relay_call_observation.dart`
- import: `lib/features/sync/base/call_scope_token.dart`
- import: `lib/core/security/key_store.dart`
- import: `lib/core/security/local_storage_crypto.dart`
- import: `lib/features/sync/domain/sync_persistence_models.dart`
- import: `lib/features/sync/domain/stored_relay_observation.dart`
- import: `lib/features/sync/domain/stored_main_call_update.dart`
- import: `lib/features/sync/domain/stored_main_call_checkpoint.dart`
- import: `package:sqflite/sqflite.dart`

## `lib/features/sync/base/transport_adapter.dart`

Reachable local files: 0.

- import: `package:cryptography/cryptography.dart`

## `lib/features/sync/base/transport_ports.dart`

Reachable local files: 1.

- import: `lib/core/services/notification_service.dart`

## `lib/features/sync/domain/queue_item.dart`

Reachable local files: 0.

—

## `lib/features/sync/domain/source_call_transport.dart`

Reachable local files: 0.

—

## `lib/features/sync/domain/source_sms_capture_policy.dart`

Reachable local files: 0.

—

## `lib/features/sync/domain/source_sms_transport.dart`

Reachable local files: 0.

—

## `lib/features/sync/domain/stored_main_call_checkpoint.dart`

Reachable local files: 0.

- import: `dart:convert`
- import: `dart:typed_data`

## `lib/features/sync/domain/stored_main_call_update.dart`

Reachable local files: 2.

- import: `dart:convert`
- import: `dart:typed_data`
- import: `lib/features/calls/domain/relay_call_updates.dart`

## `lib/features/sync/domain/stored_relay_observation.dart`

Reachable local files: 2.

- import: `dart:convert`
- import: `lib/features/calls/domain/relay_call_observation.dart`
- import: `lib/features/sms/domain/relay_sms_payload.dart`

## `lib/features/sync/domain/sync_persistence_models.dart`

Reachable local files: 0.

- import: `dart:typed_data`

## `lib/features/sync/facade/connection_status_facade.dart`

Reachable local files: 0.

- import: `package:flutter_riverpod/flutter_riverpod.dart`

## `lib/features/sync/facade/encrypted_relay_composition_provider.dart`

Reachable local files: 46.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/key_lifecycle/facade/key_lifecycle_composition_provider.dart`
- import: `lib/features/sync/base/sync_persistence_dao.dart`
- import: `lib/features/sync/facade/encrypted_relay_facade.dart`
- import: `lib/features/sync/facade/main_call_compaction_facade.dart`
- import: `lib/features/sync/facade/relay_mailbox_composition_provider.dart`

## `lib/features/sync/facade/encrypted_relay_facade.dart`

Reachable local files: 32.

- import: `dart:async`
- import: `dart:convert`
- import: `dart:typed_data`
- import: `package:crypto/crypto.dart`
- import (show listEquals): `package:flutter/foundation.dart`
- import (show SecretBoxAuthenticationError, SecretKey): `package:cryptography/cryptography.dart`
- import: `lib/core/security/key_store.dart`
- import: `lib/core/security/local_storage_crypto.dart`
- import: `lib/features/sync/domain/stored_relay_observation.dart`
- import: `lib/features/calls/domain/relay_call_updates.dart`
- import: `lib/features/sync/base/call_scope_token.dart`
- import: `lib/features/calls/domain/relay_call_observation.dart`
- import: `lib/features/sms/domain/relay_sms_payload.dart`
- import: `lib/features/key_lifecycle/base/key_rotation_crypto.dart`
- import: `lib/features/notifications/base/notification_event_dao.dart`
- import: `lib/features/notifications/domain/notification_event.dart`
- import: `lib/features/notifications/domain/relay_notification_payload.dart`
- import: `lib/features/key_lifecycle/domain/key_lifecycle_models.dart`
- import: `lib/features/key_lifecycle/facade/key_lifecycle_facade.dart`
- import: `lib/features/sync/base/protocol_v1/protocol_crypto.dart`
- import: `lib/features/sync/base/protocol_v1/signed_envelope.dart`
- import: `lib/features/sync/base/sync_persistence_dao.dart`
- import: `lib/features/sync/domain/sync_persistence_models.dart`
- import: `lib/features/sync/facade/relay_mailbox_facade.dart`

## `lib/features/sync/facade/legacy_outbound_facade.dart`

Reachable local files: 12.

- import: `dart:convert`
- import: `lib/features/sync/base/outbox/queue_service.dart`
- import: `lib/features/sync/base/transport_ports.dart`

## `lib/features/sync/facade/legacy_queue_failure_event.dart`

Reachable local files: 0.

- import: `package:flutter_riverpod/flutter_riverpod.dart`

## `lib/features/sync/facade/main_call_checkpoint_reader_facade.dart`

Reachable local files: 16.

- import: `dart:convert`
- import: `dart:typed_data`
- import: `package:cryptography/cryptography.dart`
- import (show listEquals): `package:flutter/foundation.dart`
- import: `lib/core/security/key_store.dart`
- import: `lib/core/security/local_storage_crypto.dart`
- import: `lib/features/calls/domain/main_call_update_fold.dart`
- import: `lib/features/calls/domain/relay_call_observation.dart`
- import: `lib/features/sync/base/call_scope_token.dart`
- import: `lib/features/sync/base/sync_persistence_dao.dart`
- import: `lib/features/sync/domain/stored_main_call_checkpoint.dart`
- import: `lib/features/sync/domain/stored_relay_observation.dart`

## `lib/features/sync/facade/main_call_compaction_facade.dart`

Reachable local files: 18.

- import: `dart:convert`
- import: `package:cryptography/cryptography.dart`
- import (show listEquals, Uint8List): `package:flutter/foundation.dart`
- import: `lib/core/security/key_store.dart`
- import: `lib/core/security/local_storage_crypto.dart`
- import: `lib/features/calls/domain/main_call_update_fold.dart`
- import: `lib/features/calls/domain/relay_call_observation.dart`
- import: `lib/features/sync/base/call_scope_token.dart`
- import: `lib/features/sync/base/sync_persistence_dao.dart`
- import: `lib/features/sync/domain/stored_main_call_checkpoint.dart`
- import: `lib/features/sync/domain/stored_relay_observation.dart`
- import: `lib/features/sync/facade/main_call_checkpoint_reader_facade.dart`
- import: `lib/features/sync/facade/main_pending_call_reader_facade.dart`

## `lib/features/sync/facade/main_call_observation_history_facade.dart`

Reachable local files: 23.

- import: `dart:convert`
- import: `package:cryptography/cryptography.dart`
- import: `lib/core/security/key_store.dart`
- import: `lib/features/account/facade/account_session_facade.dart`
- import: `lib/features/calls/domain/relay_call_observation.dart`
- import: `lib/features/sync/base/sync_persistence_dao.dart`
- import: `lib/features/sync/domain/sync_persistence_models.dart`
- import: `lib/src/sync/facade/scoped_observation_reader.dart`

## `lib/features/sync/facade/main_foreground_relay_composition.dart`

Reachable local files: 46.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/account/base/io_account_http_transport.dart`
- import: `lib/features/account/base/account_http_transport.dart`
- import: `lib/features/account/facade/account_composition_provider.dart`
- import: `lib/features/key_lifecycle/base/device_key_vault.dart`
- import: `lib/features/key_lifecycle/base/key_lifecycle_gateway.dart`
- import: `lib/features/key_lifecycle/facade/key_lifecycle_facade.dart`
- import: `lib/features/sync/base/sync_persistence_dao.dart`
- import: `lib/features/sync/base/relay_mailbox_gateway.dart`
- import: `lib/features/sync/facade/encrypted_relay_facade.dart`
- import: `lib/features/sync/facade/relay_mailbox_facade.dart`

## `lib/features/sync/facade/main_indexed_call_projection_facade.dart`

Reachable local files: 18.

- import: `dart:convert`
- import: `package:cryptography/cryptography.dart`
- import (show listEquals): `package:flutter/foundation.dart`
- import: `lib/core/security/key_store.dart`
- import: `lib/core/security/local_storage_crypto.dart`
- import: `lib/features/calls/domain/main_call_update_fold.dart`
- import: `lib/features/calls/domain/relay_call_observation.dart`
- import: `lib/features/sync/base/call_scope_token.dart`
- import: `lib/features/sync/base/sync_persistence_dao.dart`
- import: `lib/features/sync/domain/stored_relay_observation.dart`
- import: `lib/features/sync/facade/main_pending_call_reader_facade.dart`
- import: `lib/features/sync/facade/main_call_checkpoint_reader_facade.dart`

## `lib/features/sync/facade/main_observation_history_composition_provider.dart`

Reachable local files: 56.

- import: `package:cryptography/cryptography.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/core/security/key_store.dart`
- import: `lib/features/account/facade/account_composition_provider.dart`
- import: `lib/features/sync/facade/encrypted_relay_composition_provider.dart`
- import: `lib/features/sync/facade/main_call_observation_history_facade.dart`
- import: `lib/features/sync/facade/main_sms_observation_history_facade.dart`

## `lib/features/sync/facade/main_pending_call_reader_facade.dart`

Reachable local files: 15.

- import: `dart:convert`
- import: `package:cryptography/cryptography.dart`
- import: `package:flutter/foundation.dart`
- import: `lib/core/security/key_store.dart`
- import: `lib/core/security/local_storage_crypto.dart`
- import: `lib/features/calls/domain/relay_call_updates.dart`
- import: `lib/features/sync/base/call_scope_token.dart`
- import: `lib/features/sync/base/sync_persistence_dao.dart`
- import: `lib/features/sync/domain/stored_main_call_update.dart`

## `lib/features/sync/facade/main_sms_observation_history_facade.dart`

Reachable local files: 23.

- import: `dart:convert`
- import: `package:cryptography/cryptography.dart`
- import: `lib/core/security/key_store.dart`
- import: `lib/features/account/facade/account_session_facade.dart`
- import: `lib/features/sms/domain/relay_sms_payload.dart`
- import: `lib/features/sync/base/sync_persistence_dao.dart`
- import: `lib/features/sync/domain/sync_persistence_models.dart`
- import: `lib/src/sync/facade/scoped_observation_reader.dart`

## `lib/features/sync/facade/message_router.dart`

Reachable local files: 2.

- import: `lib/features/sync/base/legacy_lan/message_protocol.dart`

## `lib/features/sync/facade/native_event_ingress_facade.dart`

Reachable local files: 2.

- import: `dart:async`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/core/telephony/telephony_channel.dart`

## `lib/features/sync/facade/native_product_event_dispatcher.dart`

Reachable local files: 0.

- import: `package:flutter_riverpod/flutter_riverpod.dart`

## `lib/features/sync/facade/notification_consent_lease.dart`

Reachable local files: 0.

—

## `lib/features/sync/facade/notification_relay_coordinator.dart`

Reachable local files: 40.

- import: `dart:async`
- import: `dart:convert`
- import: `package:crypto/crypto.dart`
- import: `package:shared_preferences/shared_preferences.dart`
- import: `lib/features/account/domain/account_models.dart`
- import: `lib/features/account/domain/account_failure.dart`
- import: `lib/features/account/facade/account_session_facade.dart`
- import: `lib/features/key_lifecycle/facade/key_lifecycle_facade.dart`
- import: `lib/features/key_lifecycle/domain/key_lifecycle_models.dart`
- import: `lib/features/notifications/base/notification_event_dao.dart`
- import: `lib/features/notifications/domain/relay_notification_payload.dart`
- import: `lib/features/sync/facade/notification_consent_lease.dart`
- import: `lib/features/sync/base/sync_persistence_dao.dart`
- import: `lib/features/sync/facade/encrypted_relay_facade.dart`
- import (show RelayMailboxException): `lib/features/sync/facade/relay_mailbox_facade.dart`

## `lib/features/sync/facade/relay_mailbox_composition_provider.dart`

Reachable local files: 15.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/account/base/secure_account_token_store.dart`
- import: `lib/features/account/base/account_http_transport.dart`
- import: `lib/features/account/base/io_account_http_transport.dart`
- import: `lib/features/account/facade/account_token_store.dart`
- import: `lib/features/sync/base/relay_mailbox_gateway.dart`
- import: `lib/features/sync/facade/relay_mailbox_facade.dart`

## `lib/features/sync/facade/relay_mailbox_facade.dart`

Reachable local files: 5.

- import: `dart:convert`
- import: `lib/features/sync/base/protocol_v1/signed_envelope.dart`
- import: `lib/features/sync/base/relay_mailbox_gateway.dart`
- export (show RelayMailboxException): `lib/features/sync/base/relay_mailbox_gateway.dart`

## `lib/features/sync/facade/relay_test_facade.dart`

Reachable local files: 39.

- import: `lib/features/account/domain/account_failure.dart`
- import: `lib/features/account/domain/account_models.dart`
- import: `lib/features/account/facade/account_session_facade.dart`
- import: `lib/features/key_lifecycle/facade/key_lifecycle_facade.dart`
- import: `lib/features/key_lifecycle/domain/key_lifecycle_models.dart`
- import: `lib/features/sync/facade/encrypted_relay_facade.dart`
- import: `lib/features/sync/facade/relay_mailbox_facade.dart`

## `lib/features/sync/facade/replay_retention_composition_provider.dart`

Reachable local files: 101.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/settings/facade/local_history_facade.dart`
- import: `lib/features/sync/base/sync_persistence_dao.dart`
- import: `lib/features/sync/facade/replay_retention_facade.dart`

## `lib/features/sync/facade/replay_retention_facade.dart`

Reachable local files: 15.

- import: `dart:async`
- import: `package:logger/logger.dart`
- import: `lib/features/sync/base/sync_persistence_dao.dart`

## `lib/features/sync/facade/source_call_transport_facade.dart`

Reachable local files: 25.

- import: `dart:async`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/account/domain/account_failure.dart`
- import: `lib/features/account/domain/account_models.dart`
- import: `lib/features/account/facade/account_composition_provider.dart`
- import: `lib/features/account/facade/account_session_facade.dart`
- import: `lib/features/sync/base/source_call_transport_store.dart`
- import: `lib/features/sync/domain/source_call_transport.dart`

## `lib/features/sync/facade/source_sms_capture_facade.dart`

Reachable local files: 9.

- import: `dart:convert`
- import: `lib/features/sms/domain/relay_sms_payload.dart`
- import: `lib/features/sync/base/source_sms_capture_dao.dart`
- import: `lib/features/sync/domain/source_sms_capture_policy.dart`

## `lib/features/sync/facade/source_sms_transport_facade.dart`

Reachable local files: 25.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/account/domain/account_failure.dart`
- import: `lib/features/account/domain/account_models.dart`
- import: `lib/features/account/facade/account_composition_provider.dart`
- import: `lib/features/account/facade/account_session_facade.dart`
- import: `lib/features/sync/base/source_sms_transport_store.dart`
- import: `lib/features/sync/domain/source_sms_transport.dart`

## `lib/features/sync/facade/sync_facade.dart`

Reachable local files: 61.

- import: `lib/features/sync/facade/native_event_ingress_facade.dart`
- import: `dart:async`
- import: `dart:convert`
- import: `package:cryptography/cryptography.dart`
- import: `package:flutter/widgets.dart`
- import: `package:flutter/services.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `package:logger/logger.dart`
- import: `lib/features/sync/base/known_network_dao.dart`
- import: `lib/features/pairing/base/peer_dao.dart`
- import: `lib/features/pairing/domain/peer.dart`
- import: `lib/features/sync/domain/queue_item.dart`
- import: `lib/features/sync/base/legacy_lan/lan_beacon.dart`
- import: `lib/features/sync/base/legacy_lan/legacy_lan_transport_adapter.dart`
- import: `lib/features/sync/base/legacy_lan/message_protocol.dart`
- import: `lib/features/sync/base/legacy_lan/peer_discovery.dart`
- import: `lib/features/sync/base/legacy_lan/socket_manager.dart`
- import: `lib/features/sync/base/legacy_lan/pairing_socket.dart`
- import: `lib/features/sync/base/legacy_lan/subnet_scanner.dart`
- import: `lib/core/security/crypto_manager.dart`
- import: `lib/core/security/key_store.dart`
- import: `lib/core/security/security_constants.dart`
- import: `lib/features/sync/base/connectivity_service.dart`
- import: `lib/core/services/notification_service.dart`
- import: `lib/features/sync/base/outbox/queue_service.dart`
- import: `lib/core/telephony/telephony_channel.dart`
- import: `lib/features/calls/facade/call_facade.dart`
- import: `lib/features/sync/facade/connection_status_facade.dart`
- import: `lib/features/sync/facade/verified_product_event.dart`
- import: `lib/features/sync/facade/legacy_queue_failure_event.dart`
- import: `lib/features/sync/base/connection_endpoint_guard.dart`
- import: `lib/features/sync/base/force_connect_strategy.dart`
- import: `lib/features/sync/base/peer_discovery_coordinator.dart`
- import: `lib/features/sync/base/reconnect_scheduler.dart`
- import: `lib/features/pairing/facade/legacy_pairing_dispatch.dart`
- import: `lib/features/pairing/facade/peer_facade.dart`
- import: `lib/features/sms/facade/sms_facade.dart`
- import: `lib/features/sync/facade/message_router.dart`
- import: `lib/features/sync/facade/legacy_outbound_facade.dart`
- import: `lib/features/settings/facade/notification_preference_facade.dart`
- import: `package:uuid/uuid.dart`
- import: `dart:io`

## `lib/features/sync/facade/verified_product_event.dart`

Reachable local files: 0.

- import: `package:flutter_riverpod/flutter_riverpod.dart`

## `lib/features/sync/service/foreground_notification_consent_service.dart`

Reachable local files: 1.

- import: `package:flutter/foundation.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/sync/facade/notification_consent_lease.dart`

## `lib/features/sync/service/foreground_sms_ingress_service.dart`

Reachable local files: 36.

- import: `dart:async`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `package:uuid/uuid.dart`
- import: `lib/features/permissions/service/source_purpose_consent_service.dart`
- import: `lib/features/sync/domain/source_sms_transport.dart`
- import: `lib/features/sync/facade/native_event_ingress_facade.dart`
- import: `lib/features/sync/service/source_sms_transport_service.dart`

## `lib/features/sync/service/legacy_queue_failure_service.dart`

Reachable local files: 62.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/calls/facade/call_facade.dart`
- import: `lib/features/sms/facade/sms_facade.dart`
- import: `lib/features/sync/facade/legacy_queue_failure_event.dart`

## `lib/features/sync/service/legacy_sync_service.dart`

Reachable local files: 62.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/sync/facade/connection_status_facade.dart`
- import: `lib/features/sync/facade/sync_facade.dart`

## `lib/features/sync/service/main_call_observation_history_service.dart`

Reachable local files: 24.

- import: `lib/features/sync/facade/main_call_observation_history_facade.dart`

## `lib/features/sync/service/main_call_scoped_compaction_service.dart`

Reachable local files: 37.

- import: `lib/features/sync/facade/encrypted_relay_facade.dart`
- import: `lib/features/sync/facade/main_call_compaction_facade.dart`

## `lib/features/sync/service/main_consumed_call_update_ack_service.dart`

Reachable local files: 33.

- import: `lib/features/sync/facade/encrypted_relay_facade.dart`

## `lib/features/sync/service/main_mixed_observation_evidence_service.dart`

Reachable local files: 33.

- import: `lib/features/sync/facade/encrypted_relay_facade.dart`

## `lib/features/sync/service/main_mixed_observation_page_service.dart`

Reachable local files: 34.

- import: `lib/features/sync/domain/sync_persistence_models.dart`
- import: `lib/features/sync/facade/encrypted_relay_facade.dart`
- import: `lib/features/sync/facade/relay_mailbox_facade.dart`
- import: `lib/features/sync/service/main_observation_lookahead_service.dart`

## `lib/features/sync/service/main_observation_foreground_service.dart`

Reachable local files: 58.

- import: `dart:async`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/account/facade/account_composition_provider.dart`
- import: `lib/features/sync/facade/main_foreground_relay_composition.dart`
- import: `lib/features/sync/facade/encrypted_relay_composition_provider.dart`
- import: `lib/features/sync/service/main_observation_policy_service.dart`
- import: `lib/features/sync/service/main_observation_receive_service.dart`

## `lib/features/sync/service/main_observation_history_dependencies.dart`

Reachable local files: 59.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/sync/facade/main_observation_history_composition_provider.dart`
- import: `lib/features/sync/service/main_call_observation_history_service.dart`
- import: `lib/features/sync/service/main_sms_observation_history_service.dart`

## `lib/features/sync/service/main_observation_history_lifecycle_service.dart`

Reachable local files: 38.

- import: `dart:async`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/account/facade/account_composition_provider.dart`
- import: `lib/features/pairing/facade/peer_facade.dart`

## `lib/features/sync/service/main_observation_lookahead_service.dart`

Reachable local files: 33.

- import: `dart:convert`
- import: `lib/features/sync/facade/encrypted_relay_facade.dart`

## `lib/features/sync/service/main_observation_policy_service.dart`

Reachable local files: 47.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/account/domain/account_failure.dart`
- import: `lib/features/account/domain/account_models.dart`
- import: `lib/features/account/facade/account_composition_provider.dart`
- import: `lib/features/account/facade/account_session_facade.dart`
- import: `lib/features/calls/domain/relay_call_observation.dart`
- import: `lib/features/calls/domain/relay_call_updates.dart`
- import: `lib/features/key_lifecycle/facade/key_lifecycle_composition_provider.dart`
- import: `lib/features/key_lifecycle/facade/key_lifecycle_facade.dart`
- import: `lib/features/sms/domain/relay_sms_payload.dart`
- import: `lib/features/sync/facade/encrypted_relay_facade.dart`

## `lib/features/sync/service/main_observation_receive_service.dart`

Reachable local files: 56.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/sync/facade/encrypted_relay_composition_provider.dart`
- import: `lib/features/sync/facade/encrypted_relay_facade.dart`
- import: `lib/features/sync/domain/sync_persistence_models.dart`
- import: `lib/features/sync/service/main_observation_policy_service.dart`
- import: `lib/features/sync/facade/main_call_compaction_facade.dart`
- import: `lib/features/sync/service/main_call_scoped_compaction_service.dart`
- import: `lib/features/sync/service/main_selected_call_update_service.dart`

## `lib/features/sync/service/main_selected_call_update_service.dart`

Reachable local files: 38.

- import: `lib/features/sync/domain/sync_persistence_models.dart`
- import: `lib/features/sync/facade/encrypted_relay_facade.dart`
- import: `lib/features/sync/facade/main_call_compaction_facade.dart`
- import: `lib/features/sync/service/main_call_scoped_compaction_service.dart`

## `lib/features/sync/service/main_sms_observation_history_service.dart`

Reachable local files: 24.

- import: `lib/features/sync/facade/main_sms_observation_history_facade.dart`

## `lib/features/sync/service/main_stored_observation_ack_service.dart`

Reachable local files: 33.

- import: `lib/features/sync/facade/encrypted_relay_facade.dart`

## `lib/features/sync/service/native_event_ingress_service.dart`

Reachable local files: 4.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/sync/facade/native_event_ingress_facade.dart`
- import: `lib/features/sync/facade/native_product_event_dispatcher.dart`

## `lib/features/sync/service/native_product_event_service.dart`

Reachable local files: 127.

- import: `lib/features/sync/service/foreground_sms_ingress_service.dart`
- import: `dart:async`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `package:uuid/uuid.dart`
- import: `lib/features/calls/facade/call_facade.dart`
- import: `lib/features/sms/facade/sms_facade.dart`
- import: `lib/features/notifications/facade/notification_facade.dart`
- import: `lib/features/sync/facade/sync_facade.dart`
- import: `lib/features/sync/facade/notification_relay_coordinator.dart`
- import: `lib/features/sync/service/foreground_notification_consent_service.dart`
- import: `lib/features/sync/service/notification_relay_service.dart`
- import: `lib/features/sync/domain/source_sms_transport.dart`
- import: `lib/features/sync/service/source_sms_transport_service.dart`
- import: `lib/features/sync/service/source_sms_native_route_service.dart`

## `lib/features/sync/service/notification_relay_service.dart`

Reachable local files: 59.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/account/facade/account_composition_provider.dart`
- import: `lib/features/key_lifecycle/facade/key_lifecycle_composition_provider.dart`
- import: `lib/features/settings/facade/watched_apps_facade.dart`
- import: `lib/features/sync/facade/encrypted_relay_composition_provider.dart`
- import: `lib/features/sync/facade/notification_relay_coordinator.dart`
- import: `lib/features/sync/service/foreground_notification_consent_service.dart`

## `lib/features/sync/service/source_call_observation_service.dart`

Reachable local files: 107.

- import: `lib/features/calls/domain/relay_call_observation.dart`
- import: `lib/features/calls/facade/call_facade.dart`
- import: `lib/features/permissions/service/source_purpose_consent_service.dart`
- import: `lib/features/sync/service/source_observation_outbox_service.dart`

## `lib/features/sync/service/source_call_transport_service.dart`

Reachable local files: 26.

- import: `dart:async`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/sync/domain/source_call_transport.dart`
- import: `lib/features/sync/facade/source_call_transport_facade.dart`

## `lib/features/sync/service/source_observation_lease_guard.dart`

Reachable local files: 34.

- import: `lib/features/calls/domain/relay_call_observation.dart`
- import: `lib/features/calls/domain/relay_call_updates.dart`
- import: `lib/features/permissions/service/source_purpose_consent_service.dart`
- import: `lib/features/sms/domain/relay_sms_payload.dart`

## `lib/features/sync/service/source_observation_outbox_service.dart`

Reachable local files: 52.

- import: `lib/features/calls/domain/relay_call_observation.dart`
- import: `lib/features/calls/domain/relay_call_updates.dart`
- import: `lib/features/permissions/service/source_purpose_consent_service.dart`
- import: `lib/features/sms/domain/relay_sms_payload.dart`
- import: `lib/features/sync/facade/encrypted_relay_facade.dart`
- import: `lib/features/sync/service/source_observation_lease_guard.dart`

## `lib/features/sync/service/source_sms_capture_service.dart`

Reachable local files: 40.

- import: `lib/features/permissions/service/source_purpose_consent_service.dart`
- import: `lib/features/sms/domain/relay_sms_payload.dart`
- import: `lib/features/sync/domain/source_sms_capture_policy.dart`
- import: `lib/features/sync/facade/source_sms_capture_facade.dart`

## `lib/features/sync/service/source_sms_native_route_service.dart`

Reachable local files: 114.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/permissions/service/source_purpose_consent_service.dart`
- import: `lib/features/sms/facade/sms_facade.dart`
- import: `lib/features/sync/facade/encrypted_relay_composition_provider.dart`
- import: `lib/features/sync/service/source_observation_outbox_service.dart`
- import: `lib/features/sync/service/source_sms_observation_service.dart`

## `lib/features/sync/service/source_sms_observation_service.dart`

Reachable local files: 107.

- import: `lib/features/permissions/service/source_purpose_consent_service.dart`
- import: `lib/features/sms/domain/relay_sms_payload.dart`
- import: `lib/features/sms/facade/sms_facade.dart`
- import: `lib/features/sync/service/source_observation_outbox_service.dart`

## `lib/features/sync/service/source_sms_transport_service.dart`

Reachable local files: 26.

- import: `dart:async`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/sync/domain/source_sms_transport.dart`
- import: `lib/features/sync/facade/source_sms_transport_facade.dart`

## `lib/features/sync/service/verified_product_event_service.dart`

Reachable local files: 89.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/calls/facade/call_facade.dart`
- import: `lib/features/notifications/facade/notification_facade.dart`
- import: `lib/features/sms/facade/sms_facade.dart`
- import: `lib/features/sync/facade/verified_product_event.dart`

## `lib/features/sync/ui/main_sms_history_route.dart`

Reachable local files: 78.

- import: `package:flutter/material.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/sync/ui_service/main_sms_history_controller.dart`
- import: `lib/shared/widgets/approved_components.dart`

## `lib/features/sync/ui/relay_test_route.dart`

Reachable local files: 62.

- import: `package:flutter/material.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/sync/ui/relay_test_screen.dart`
- import: `lib/features/sync/ui_service/relay_test_controller.dart`
- import: `lib/shared/widgets/approved_components.dart`

## `lib/features/sync/ui/relay_test_screen.dart`

Reachable local files: 6.

- import: `package:flutter/material.dart`
- import: `lib/shared/widgets/approved_components.dart`

## `lib/features/sync/ui/widgets/connection_banner.dart`

Reachable local files: 4.

- import: `package:flutter/material.dart`
- import: `lib/l10n/app_localizations.dart`
- import: `lib/ui/core/theme.dart`

## `lib/features/sync/ui_service/connection_status_provider.dart`

Reachable local files: 63.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import (hide LegacyConnectionError, LegacyConnectionStatus, LegacyDiscovery): `lib/features/sync/service/legacy_sync_service.dart`

## `lib/features/sync/ui_service/foreground_sms_ingress_controller.dart`

Reachable local files: 37.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/sync/service/foreground_sms_ingress_service.dart`

## `lib/features/sync/ui_service/main_call_history_controller.dart`

Reachable local files: 71.

- import: `dart:async`
- import: `package:flutter/foundation.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/sync/service/main_observation_history_dependencies.dart`
- import: `lib/features/sync/service/main_observation_history_lifecycle_service.dart`
- import: `lib/features/sync/service/main_call_observation_history_service.dart`

## `lib/features/sync/ui_service/main_observation_foreground_controller.dart`

Reachable local files: 59.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/sync/service/main_observation_foreground_service.dart`

## `lib/features/sync/ui_service/main_observation_history_controller.dart`

Reachable local files: 71.

- import: `dart:async`
- import: `package:flutter/foundation.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/sync/service/main_call_observation_history_service.dart`
- import: `lib/features/sync/service/main_observation_history_dependencies.dart`
- import: `lib/features/sync/service/main_observation_history_lifecycle_service.dart`
- import: `lib/features/sync/service/main_sms_observation_history_service.dart`

## `lib/features/sync/ui_service/main_sms_history_controller.dart`

Reachable local files: 71.

- import: `dart:async`
- import: `package:flutter/foundation.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/sync/service/main_observation_history_dependencies.dart`
- import: `lib/features/sync/service/main_observation_history_lifecycle_service.dart`
- import: `lib/features/sync/service/main_sms_observation_history_service.dart`

## `lib/features/sync/ui_service/native_event_ingress_controller.dart`

Reachable local files: 5.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/sync/service/native_event_ingress_service.dart`

## `lib/features/sync/ui_service/relay_test_controller.dart`

Reachable local files: 54.

- import: `dart:async`
- import: `package:flutter/foundation.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/account/facade/account_composition_provider.dart`
- import: `lib/features/key_lifecycle/facade/key_lifecycle_composition_provider.dart`
- import: `lib/features/sync/facade/encrypted_relay_composition_provider.dart`
- import: `lib/features/sync/facade/relay_test_facade.dart`

## `lib/features/sync/ui_service/replay_retention_provider.dart`

Reachable local files: 102.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/features/sync/facade/replay_retention_composition_provider.dart`

## `lib/l10n/app_localizations.dart`

Reachable local files: 2.

- import: `dart:async`
- import: `package:flutter/foundation.dart`
- import: `package:flutter/widgets.dart`
- import: `package:flutter_localizations/flutter_localizations.dart`
- import: `package:intl/intl.dart`
- import: `lib/l10n/app_localizations_en.dart`
- import: `lib/l10n/app_localizations_tr.dart`

## `lib/l10n/app_localizations_en.dart`

Reachable local files: 2.

- import: `package:intl/intl.dart`
- import: `lib/l10n/app_localizations.dart`

## `lib/l10n/app_localizations_tr.dart`

Reachable local files: 2.

- import: `package:intl/intl.dart`
- import: `lib/l10n/app_localizations.dart`

## `lib/main.dart`

Reachable local files: 287.

- import: `package:flutter/material.dart`
- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `package:logger/logger.dart`
- import: `lib/app/app.dart`
- import: `lib/core/data/database.dart`
- import: `lib/core/services/notification_service.dart`
- import: `lib/features/sync/facade/legacy_queue_failure_event.dart`
- import: `lib/features/sync/facade/native_product_event_dispatcher.dart`
- import: `lib/features/sync/service/legacy_queue_failure_service.dart`
- import: `lib/features/sync/service/native_product_event_service.dart`
- import: `lib/features/sync/facade/verified_product_event.dart`
- import: `lib/features/sync/service/verified_product_event_service.dart`

## `lib/shared/pagination/grouped_paginated_notifier.dart`

Reachable local files: 1.

- import: `package:flutter_riverpod/flutter_riverpod.dart`
- import: `lib/shared/pagination/paginated_list_state.dart`

## `lib/shared/pagination/paginated_list_state.dart`

Reachable local files: 0.

—

## `lib/shared/presentation/message_presentation_extensions.dart`

Reachable local files: 6.

- import: `lib/features/calls/domain/call_event.dart`
- import: `lib/features/sms/domain/sms_message.dart`
- import: `lib/shared/presentation/message_presentation_mapper.dart`
- import: `lib/l10n/app_localizations.dart`

## `lib/shared/presentation/message_presentation_mapper.dart`

Reachable local files: 5.

- import: `lib/l10n/app_localizations.dart`
- import: `lib/features/calls/domain/call_event.dart`
- import: `lib/features/sms/domain/sms_message.dart`

## `lib/shared/widgets/approved_components.dart`

Reachable local files: 5.

- import: `package:flutter/material.dart`
- import: `lib/features/account/ui/widgets/auth_widgets.dart`

## `lib/shared/widgets/approved_feedback.dart`

Reachable local files: 6.

- import: `package:flutter/material.dart`
- import: `lib/features/account/ui/widgets/auth_widgets.dart`
- import: `lib/shared/widgets/approved_components.dart`

## `lib/shared/widgets/date_grouped_list.dart`

Reachable local files: 5.

- import: `package:flutter/material.dart`
- import: `lib/shared/widgets/date_header.dart`

## `lib/shared/widgets/date_header.dart`

Reachable local files: 4.

- import: `package:flutter/material.dart`
- import: `lib/ui/core/theme.dart`
- import: `lib/l10n/app_localizations.dart`

## `lib/shared/widgets/empty_state.dart`

Reachable local files: 1.

- import: `package:flutter/material.dart`
- import: `lib/ui/core/theme.dart`

## `lib/shared/widgets/selectable_list_scaffold.dart`

Reachable local files: 5.

- import: `package:flutter/material.dart`
- import: `lib/l10n/app_localizations.dart`
- import: `lib/shared/widgets/date_header.dart`

## `lib/src/sync/facade/scoped_observation_reader.dart`

Reachable local files: 22.

- import: `package:cryptography/cryptography.dart`
- import (show internal): `package:flutter/foundation.dart`
- import: `lib/core/security/local_storage_crypto.dart`
- import: `lib/features/account/domain/account_failure.dart`
- import: `lib/features/account/domain/account_models.dart`
- import: `lib/features/account/facade/account_session_facade.dart`
- import: `lib/features/calls/domain/relay_call_observation.dart`
- import: `lib/features/sms/domain/relay_sms_payload.dart`
- import: `lib/features/sync/base/sync_persistence_dao.dart`
- import: `lib/features/sync/domain/stored_relay_observation.dart`
- import: `lib/features/sync/domain/sync_persistence_models.dart`

## `lib/ui/core/theme.dart`

Reachable local files: 0.

- import: `package:flutter/material.dart`
