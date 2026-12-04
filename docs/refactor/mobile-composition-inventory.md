# Mobile composition-site inventory (#253)

Generated source snapshot of every `apps/mobile/lib` Dart file, including files
with no sites. Run the generator from `apps/mobile` after regenerating the
Dart dependency inventory and running `flutter pub get`. It inventories
Riverpod-shaped provider declarations, ProviderScope constructions, override
calls, all syntactic read/watch/listen/listenManual calls and constructor or
tear-off candidates inside recognized provider/override composition. Rows
include source line, lexical owner, layer, kind and expression. Receiver and
constructor binding are not resolved; ambiguous candidates are retained.

`rg` separately searches broad Provider/Ref/override/read/watch/listen text.
Every matching source line is represented as AST-accounted or as a review row;
review rows include comments, strings, imports, type references and constructs
outside the recognized AST patterns. They must not be treated as verified
composition edges. The source graph excludes runtime overrides outside the
source tree, external package internals, generated platform callbacks and native
behavior. This inventory does not certify C7 purity or C8 enforcement.

Reproduce:

```sh
dart --packages=.dart_tool/package_config.json run ../../docs/refactor/generate_mobile_inventory.dart
dart --packages=.dart_tool/package_config.json run ../../docs/refactor/generate_composition_inventory.dart --self-test
dart --packages=.dart_tool/package_config.json run ../../docs/refactor/generate_composition_inventory.dart
```

## `lib/app/app.dart`

Layer: `app shell`; AST sites: 17; broad candidate lines for review: 0.

- L26 | `<top-level>` | provider declaration | `incomingUriSourceProvider = Provider<IncomingUriSource>((_) => PlatformIncomingUriSource())`
- L26 | `incomingUriSourceProvider` | composition constructor candidate | `Provider<IncomingUriSource>((_) => PlatformIncomingUriSource())`
- L27 | `incomingUriSourceProvider` | composition constructor candidate | `PlatformIncomingUriSource()`
- L79 | `_MirrorLineAppState.initState` | provider access or invalidation candidate | `ref.read(nativeEventIngressControllerProvider)`
- L81 | `_MirrorLineAppState.initState` | provider access or invalidation candidate | `ref.read(sourcePurposeConsentControllerProvider)`
- L82 | `_MirrorLineAppState.initState` | provider access or invalidation candidate | `ref.read(foregroundSmsIngressControllerProvider)`
- L83 | `_MirrorLineAppState.initState` | provider access or invalidation candidate | `ref.read(mainObservationForegroundControllerProvider)`
- L93 | `_MirrorLineAppState.initState` | provider access or invalidation candidate | `ref.read(accountControllerProvider).accountTransitions.listen((_) => _purposeConsent.sessionChanged())`
- L93 | `_MirrorLineAppState.initState` | provider access or invalidation candidate | `ref.read(accountControllerProvider)`
- L97 | `_MirrorLineAppState.initState.source` | provider access or invalidation candidate | `ref.read(incomingUriSourceProvider)`
- L98 | `_MirrorLineAppState.initState` | provider access or invalidation candidate | `source.uriStream.listen(_acceptUri, onError: (Object _) {})`
- L125 | `_MirrorLineAppState._acceptUri` | provider access or invalidation candidate | `ref.read(accountControllerProvider).stateChanges.listen((_) => _scheduleOpen())`
- L125 | `_MirrorLineAppState._acceptUri` | provider access or invalidation candidate | `ref.read(accountControllerProvider)`
- L151 | `_MirrorLineAppState._scheduleOpen` | provider access or invalidation candidate | `ref.read(accountControllerProvider)`
- L224 | `_MirrorLineAppState.build.savedLocale` | provider access or invalidation candidate | `ref.watch(localeProvider)`
- L225 | `_MirrorLineAppState.build.themeMode` | provider access or invalidation candidate | `ref.watch(appearanceModeProvider)`
- L235 | `_MirrorLineAppState.build` | provider access or invalidation candidate | `ref.watch(replayRetentionProvider)`

## `lib/app/authenticated_app_shell.dart`

Layer: `app shell`; AST sites: 20; broad candidate lines for review: 3.

- L42 | `_leaveExpiredSession` | provider access or invalidation candidate | `ref.read(authenticatedSessionControllerProvider)`
- L61 | `AuthenticatedAppShell.build` | provider access or invalidation candidate | `ref.watch(keyLifecycleControllerProvider)`
- L171 | `_SignOutRouteState._confirm` | provider access or invalidation candidate | `ref.read(authenticatedSessionControllerProvider)`
- L233 | `MainPairingRoute.build` | provider access or invalidation candidate | `ref.watch(mainPairingPresenterProvider)`
- L299 | `_AccountDevicesRouteState.initState` | provider access or invalidation candidate | `ref.read(accountControllerProvider)`
- L301 | `_AccountDevicesRouteState.initState` | provider access or invalidation candidate | `_controller.accountTransitions.listen((_) {if (!mounted) return; _invalidate(); if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {WidgetsBinding.instance.addPostFrameCallback((_) {if (mounted) setState(() {});});} else {setState(() {});}})`
- L326 | `_AccountDevicesRouteState._load` | provider access or invalidation candidate | `ref.read(accountControllerProvider)`
- L345 | `_AccountDevicesRouteState._load` | provider access or invalidation candidate | `ref.read(accountControllerProvider)`
- L364 | `_AccountDevicesRouteState.build.currentController` | provider access or invalidation candidate | `ref.watch(accountControllerProvider)`
- L399 | `_AccountDevicesRouteState.build` | provider access or invalidation candidate | `ref.read(accountControllerProvider)`
- L493 | `_SessionHistoryRouteState._load.result` | provider access or invalidation candidate | `ref.read(accountControllerProvider)`
- L498 | `_SessionHistoryRouteState._load.login` | provider access or invalidation candidate | `ref.read(accountControllerProvider)`
- L502 | `_SessionHistoryRouteState._load.devices` | provider access or invalidation candidate | `ref.read(accountControllerProvider)`
- L523 | `_SessionHistoryRouteState.build.state` | provider access or invalidation candidate | `ref.read(accountControllerProvider)`
- L612 | `_SessionDetailRouteState._load.result` | provider access or invalidation candidate | `ref.read(accountControllerProvider)`
- L633 | `_SessionDetailRouteState._revoke.result` | provider access or invalidation candidate | `ref.read(accountControllerProvider)`
- L640 | `_SessionDetailRouteState._revoke` | provider access or invalidation candidate | `ref.read(authenticatedSessionControllerProvider)`
- L718 | `_SecurityActivityRouteState._load.result` | provider access or invalidation candidate | `ref.read(accountControllerProvider)`
- L732 | `_SecurityActivityRouteState.build.state` | provider access or invalidation candidate | `ref.read(accountControllerProvider)`
- L789 | `KeyLifecycleRoute.build` | provider access or invalidation candidate | `ref.watch(keyLifecycleControllerProvider)`
- L34 | `_leaveExpiredSession` | review: `WidgetRef ref,`
- L58 | `AuthenticatedAppShell.build` | review: `Widget build(BuildContext context, WidgetRef ref) {`
- L217 | `MainPairingRoute.build` | review: `Widget build(BuildContext context, WidgetRef ref) {`

## `lib/app/localization/locale_preference_facade.dart`

Layer: `app shell`; AST sites: 1; broad candidate lines for review: 0.

- L10 | `LocalePreferenceFacade.read` | provider access or invalidation candidate | `_store.read()`

## `lib/app/localization/locale_preference_store.dart`

Layer: `app shell`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/app/localization/locale_service.dart`

Layer: `app shell`; AST sites: 4; broad candidate lines for review: 2.

- L13 | `<top-level>` | provider declaration | `localeProvider = StateNotifierProvider<LocaleNotifier, Locale?>((ref) {return LocaleNotifier();})`
- L13 | `localeProvider` | composition constructor candidate | `StateNotifierProvider<LocaleNotifier, Locale?>((ref) {return LocaleNotifier();})`
- L14 | `localeProvider` | composition constructor candidate | `LocaleNotifier()`
- L135 | `appL10n.explicit` | provider access or invalidation candidate | `ref.read(localeProvider)`
- L131 | `appL10n` | review: `/// and providers (call/SMS grouping) that have a [Ref] but no`
- L134 | `appL10n` | review: `AppLocalizations appL10n(Ref ref) {`

## `lib/app/main_source_devices_route.dart`

Layer: `app shell`; AST sites: 3; broad candidate lines for review: 0.

- L28 | `_MainSourceDevicesRouteState.initState` | provider access or invalidation candidate | `ref.read(sourceRemovalControllerProvider)`
- L33 | `_MainSourceDevicesRouteState._back.controller` | provider access or invalidation candidate | `ref.read(sourceRemovalControllerProvider)`
- L50 | `_MainSourceDevicesRouteState.build.controller` | provider access or invalidation candidate | `ref.watch(sourceRemovalControllerProvider)`

## `lib/app/primary_app_shell.dart`

Layer: `app shell`; AST sites: 10; broad candidate lines for review: 2.

- L149 | `PrimaryAppShellState._login.controller` | provider access or invalidation candidate | `ref.read(accountControllerProvider)`
- L163 | `PrimaryAppShellState._login.role` | provider access or invalidation candidate | `ref.read(accountControllerProvider)`
- L220 | `PrimaryAppShellState._showAuthenticatedHome` | provider access or invalidation candidate | `ref.read(homeFeedSessionActionsProvider)`
- L390 | `PrimaryAppShellState._enroll.result` | provider access or invalidation candidate | `ref.read(deviceEnrollmentControllerProvider)`
- L423 | `PrimaryAppShellState._activateSource` | provider access or invalidation candidate | `ref.read(sourceRoleActivationControllerProvider)`
- L755 | `_SourceEnrollmentPairingRoute.build.presenter` | provider access or invalidation candidate | `ref.watch(sourceEnrollmentPairingPresenterProvider)`
- L882 | `_CreateAccountRouteState._checkVerification.result` | provider access or invalidation candidate | `ref.read(accountControllerProvider)`
- L914 | `_CreateAccountRouteState._resendVerification.result` | provider access or invalidation candidate | `ref.read(accountControllerProvider)`
- L943 | `_CreateAccountRouteState._changeRegistrationEmail.result` | provider access or invalidation candidate | `ref.read(accountControllerProvider)`
- L1000 | `_CreateAccountRouteState._submit.result` | provider access or invalidation candidate | `ref.read(accountControllerProvider)`
- L754 | `_SourceEnrollmentPairingRoute.build` | review: `Widget build(BuildContext context, WidgetRef ref) {`
- L783 | `_SourceEnrollmentPairingRoute._unavailable` | review: `Widget _unavailable(BuildContext context, WidgetRef ref) => PopScope(`

## `lib/core/config/server_config.dart`

Layer: `core`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/core/data/database.dart`

Layer: `core`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/core/platform/platform_capabilities.dart`

Layer: `core`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/core/security/crypto_manager.dart`

Layer: `core`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/core/security/key_store.dart`

Layer: `core`; AST sites: 10; broad candidate lines for review: 0.

- L50 | `KeyStore.getPeerId` | provider access or invalidation candidate | `_storage.read(key: _peerIdKey)`
- L67 | `KeyStore.getSelfId` | provider access or invalidation candidate | `_storage.read(key: _selfIdKey)`
- L70 | `KeyStore.getSelfDeviceName` | provider access or invalidation candidate | `_storage.read(key: _selfDeviceNameKey)`
- L72 | `KeyStore.getSelfRole` | provider access or invalidation candidate | `_storage.read(key: _selfRoleKey)`
- L84 | `KeyStore.getPeerKey.encoded` | provider access or invalidation candidate | `_storage.read(key: _peerKeyKey)`
- L103 | `KeyStore.getLocalDatabaseKey.encoded` | provider access or invalidation candidate | `_storage.read(key: _localDatabaseKeyKey)`
- L132 | `KeyStore.getLocalStorageMigrationState` | provider access or invalidation candidate | `_storage.read(key: _localStorageMigrationStateKey)`
- L138 | `KeyStore.getLocalStorageMigrationCheckpoint` | provider access or invalidation candidate | `_storage.read(key: _localStorageMigrationCheckpointKey)`
- L179 | `KeyStore.getDevicePublicKey` | provider access or invalidation candidate | `_storage.read(key: _devicePublicKeyKey)`
- L183 | `KeyStore.getDeviceKeyPair.privB64` | provider access or invalidation candidate | `_storage.read(key: _devicePrivateKeyKey)`

## `lib/core/security/local_storage_crypto.dart`

Layer: `core`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/core/security/platform_secure_storage.dart`

Layer: `core`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/core/security/secure_key_value_store.dart`

Layer: `core`; AST sites: 1; broad candidate lines for review: 0.

- L18 | `FlutterSecureKeyValueStore.read` | provider access or invalidation candidate | `_storage.read(key: key)`

## `lib/core/security/security_constants.dart`

Layer: `core`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/core/services/incoming_uri_source.dart`

Layer: `core`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/core/services/local_storage_migration.dart`

Layer: `core`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/core/services/notification_service.dart`

Layer: `core`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/core/services/permission_service.dart`

Layer: `core`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/core/services/verification_code_service.dart`

Layer: `core`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/core/telephony/installed_apps_channel.dart`

Layer: `core`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/core/telephony/telephony_channel.dart`

Layer: `core`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/account/base/account_api_gateway.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/account/base/account_http_transport.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/account/base/io_account_http_transport.dart`

Layer: `base`; AST sites: 1; broad candidate lines for review: 0.

- L78 | `IoAccountHttpTransport.send.perform` | provider access or invalidation candidate | `response.listen((chunk) {if (received.isCompleted) return; if (bytes.length + chunk.length > 1024 * 1024) {received.completeError(const AccountApiException('MALFORMED_RESPONSE'));} else {bytes.add(chunk);}}, onError: (Object error, StackTrace stack) {if (!received.isCompleted) received.completeError(error, stack);}, onDone: () {if (!received.isCompleted) received.complete(bytes.takeBytes());}, cancelOnError: true)`

## `lib/features/account/base/secure_account_token_store.dart`

Layer: `base`; AST sites: 2; broad candidate lines for review: 0.

- L19 | `SecureAccountTokenStore.read.record` | provider access or invalidation candidate | `_storage.read(_sessionRecordKey)`
- L84 | `SecureAccountDeviceAssociationStore.read.record` | provider access or invalidation candidate | `_storage.read(_key)`

## `lib/features/account/domain/account_action_link.dart`

Layer: `domain`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/account/domain/account_failure.dart`

Layer: `domain`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/account/domain/account_models.dart`

Layer: `domain`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/account/domain/terms_document.dart`

Layer: `domain`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/account/facade/account_composition_provider.dart`

Layer: `facade`; AST sites: 18; broad candidate lines for review: 0.

- L9 | `<top-level>` | provider declaration | `_accountGatewayProvider = Provider<HttpAccountApiGateway>((ref) {final transport = IoAccountHttpTransport(); ref.onDispose(transport.close); return HttpAccountApiGateway(transport);})`
- L9 | `_accountGatewayProvider` | composition constructor candidate | `Provider<HttpAccountApiGateway>((ref) {final transport = IoAccountHttpTransport(); ref.onDispose(transport.close); return HttpAccountApiGateway(transport);})`
- L10 | `_accountGatewayProvider.transport` | composition constructor candidate | `IoAccountHttpTransport()`
- L12 | `_accountGatewayProvider` | composition constructor candidate | `HttpAccountApiGateway(transport)`
- L16 | `<top-level>` | provider declaration | `accountSessionFacadeProvider = Provider<AccountSessionFacade>((ref) {final facade = AccountSessionFacade(gateway: ref.read(_accountGatewayProvider), tokenStore: SecureAccountTokenStore(), associationStore: SecureAccountDeviceAssociationStore()); ref.onDispose(facade.dispose); return facade;})`
- L16 | `accountSessionFacadeProvider` | composition constructor candidate | `Provider<AccountSessionFacade>((ref) {final facade = AccountSessionFacade(gateway: ref.read(_accountGatewayProvider), tokenStore: SecureAccountTokenStore(), associationStore: SecureAccountDeviceAssociationStore()); ref.onDispose(facade.dispose); return facade;})`
- L17 | `accountSessionFacadeProvider.facade` | composition constructor candidate | `AccountSessionFacade(gateway: ref.read(_accountGatewayProvider), tokenStore: SecureAccountTokenStore(), associationStore: SecureAccountDeviceAssociationStore())`
- L18 | `accountSessionFacadeProvider.facade` | provider access or invalidation candidate | `ref.read(_accountGatewayProvider)`
- L19 | `accountSessionFacadeProvider.facade` | composition constructor candidate | `SecureAccountTokenStore()`
- L20 | `accountSessionFacadeProvider.facade` | composition constructor candidate | `SecureAccountDeviceAssociationStore()`
- L26 | `<top-level>` | provider declaration | `termsDocumentFacadeProvider = Provider<TermsDocumentFacade>((ref) => TermsDocumentFacade(ref.read(_accountGatewayProvider)))`
- L26 | `termsDocumentFacadeProvider` | composition constructor candidate | `Provider<TermsDocumentFacade>((ref) => TermsDocumentFacade(ref.read(_accountGatewayProvider)))`
- L27 | `termsDocumentFacadeProvider` | composition constructor candidate | `TermsDocumentFacade(ref.read(_accountGatewayProvider))`
- L27 | `termsDocumentFacadeProvider` | provider access or invalidation candidate | `ref.read(_accountGatewayProvider)`
- L30 | `<top-level>` | provider declaration | `deviceEnrollmentFacadeProvider = Provider<DeviceEnrollmentFacade>((ref) => DeviceEnrollmentFacade(ref.read(accountSessionFacadeProvider)))`
- L30 | `deviceEnrollmentFacadeProvider` | composition constructor candidate | `Provider<DeviceEnrollmentFacade>((ref) => DeviceEnrollmentFacade(ref.read(accountSessionFacadeProvider)))`
- L31 | `deviceEnrollmentFacadeProvider` | composition constructor candidate | `DeviceEnrollmentFacade(ref.read(accountSessionFacadeProvider))`
- L31 | `deviceEnrollmentFacadeProvider` | provider access or invalidation candidate | `ref.read(accountSessionFacadeProvider)`

## `lib/features/account/facade/account_device_association_store.dart`

Layer: `facade`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/account/facade/account_session_facade.dart`

Layer: `facade`; AST sites: 15; broad candidate lines for review: 0.

- L159 | `AccountSessionFacade.login.association` | provider access or invalidation candidate | `store.read()`
- L248 | `AccountSessionFacade.loginForRevokedDeviceEnrollment.current` | provider access or invalidation candidate | `associationStore?.read()`
- L357 | `AccountSessionFacade._refreshImpl.result.rotated` | provider access or invalidation candidate | `gateway.refresh(saved.refreshToken)`
- L475 | `AccountSessionFacade.captureAuthenticatedSession.tokens` | provider access or invalidation candidate | `tokenStore.read()`
- L510 | `AccountSessionFacade.authenticatedSessionCurrent.current` | provider access or invalidation candidate | `tokenStore.read()`
- L517 | `AccountSessionFacade.leaseFor.current` | provider access or invalidation candidate | `tokenStore.read()`
- L533 | `AccountSessionFacade.completeEnrollment` | provider access or invalidation candidate | `tokenStore.read()`
- L572 | `AccountSessionFacade.clearLocalSessionIfLeaseCurrent` | provider access or invalidation candidate | `tokenStore.read()`
- L583 | `AccountSessionFacade.clearLocalSessionIfCurrent` | provider access or invalidation candidate | `tokenStore.read()`
- L994 | `AccountSessionFacade.finishConfirmedSelfUnpairCleanup.outcome.current` | provider access or invalidation candidate | `tokenStore.read()`
- L1000 | `AccountSessionFacade.finishConfirmedSelfUnpairCleanup.outcome.association` | provider access or invalidation candidate | `associationStore?.read()`
- L1293 | `AccountSessionFacade._readSnapshot` | provider access or invalidation candidate | `tokenStore.read()`
- L1347 | `AccountSessionFacade._writeAssociation.previous` | provider access or invalidation candidate | `store.read()`
- L1365 | `AccountSessionFacade._clearRevokedDevice.current` | provider access or invalidation candidate | `tokenStore.read()`
- L1382 | `AccountSessionFacade._takeTokensForLogout.tokens` | provider access or invalidation candidate | `tokenStore.read()`

## `lib/features/account/facade/account_token_store.dart`

Layer: `facade`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/account/facade/device_enrollment_facade.dart`

Layer: `facade`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/account/facade/terms_document_facade.dart`

Layer: `facade`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/account/ui/account_action_screen.dart`

Layer: `ui`; AST sites: 6; broad candidate lines for review: 1.

- L60 | `_AccountActionScreenState.initState` | provider access or invalidation candidate | `ref.read(accountControllerProvider)`
- L61 | `_AccountActionScreenState.initState` | provider access or invalidation candidate | `ref.listenManual(accountControllerProvider, (old, next) {if (!identical(old, next)) {_invalidateAccountFields(); _bindAccount(next);}})`
- L74 | `_AccountActionScreenState._bindAccount` | provider access or invalidation candidate | `controller.accountTransitions.listen((_) {_invalidateAccountFields();})`
- L164 | `_AccountActionScreenState._submit.controller` | provider access or invalidation candidate | `ref.read(accountControllerProvider)`
- L176 | `_AccountActionScreenState._submit.accountChanged` | provider access or invalidation candidate | `ref.read(accountControllerProvider)`
- L198 | `_AccountActionScreenState._submit.accountChanged` | provider access or invalidation candidate | `ref.read(accountControllerProvider)`
- L54 | `_AccountActionScreenState` | review: `ProviderSubscription<AccountController>? _accountSubscription;`

## `lib/features/account/ui/account_device_screens.dart`

Layer: `ui`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/account/ui/account_screens.dart`

Layer: `ui`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/account/ui/forgot_password_route.dart`

Layer: `ui`; AST sites: 1; broad candidate lines for review: 0.

- L29 | `ForgotPasswordRouteState._submit.result` | provider access or invalidation candidate | `ref.read(accountControllerProvider)`

## `lib/features/account/ui/key_lifecycle_screen.dart`

Layer: `ui`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/account/ui/security_screens.dart`

Layer: `ui`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/account/ui/startup_screens.dart`

Layer: `ui`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/account/ui/terms_document_screen.dart`

Layer: `ui`; AST sites: 1; broad candidate lines for review: 0.

- L32 | `_TermsDocumentScreenState._load` | provider access or invalidation candidate | `ref.read(termsDocumentControllerProvider)`

## `lib/features/account/ui/widgets/auth_widgets.dart`

Layer: `ui`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/account/ui_service/account_controller.dart`

Layer: `ui_service`; AST sites: 1; broad candidate lines for review: 0.

- L204 | `AccountController.refresh.result` | provider access or invalidation candidate | `_facade.refresh()`

## `lib/features/account/ui_service/account_controller_provider.dart`

Layer: `ui_service`; AST sites: 4; broad candidate lines for review: 0.

- L6 | `<top-level>` | provider declaration | `accountControllerProvider = Provider<AccountController>((ref) {final controller = AccountController(ref.read(accountSessionFacadeProvider)); ref.onDispose(controller.dispose); return controller;})`
- L6 | `accountControllerProvider` | composition constructor candidate | `Provider<AccountController>((ref) {final controller = AccountController(ref.read(accountSessionFacadeProvider)); ref.onDispose(controller.dispose); return controller;})`
- L7 | `accountControllerProvider.controller` | composition constructor candidate | `AccountController(ref.read(accountSessionFacadeProvider))`
- L7 | `accountControllerProvider.controller` | provider access or invalidation candidate | `ref.read(accountSessionFacadeProvider)`

## `lib/features/account/ui_service/authenticated_session_controller.dart`

Layer: `ui_service`; AST sites: 11; broad candidate lines for review: 1.

- L21 | `AuthenticatedSessionController.logout.result` | provider access or invalidation candidate | `_ref.read(accountControllerProvider)`
- L30 | `AuthenticatedSessionController.confirmLogout.result` | provider access or invalidation candidate | `_ref.read(accountControllerProvider)`
- L44 | `AuthenticatedSessionController._clearNotificationView` | provider access or invalidation candidate | `_ref.read(homeFeedSessionActionsProvider)`
- L48 | `AuthenticatedSessionController._refreshNotificationView` | provider access or invalidation candidate | `_ref.read(homeFeedSessionActionsProvider)`
- L52 | `AuthenticatedSessionController._invalidateSessionUi` | provider access or invalidation candidate | `_ref.invalidate(relayTestControllerProvider)`
- L54 | `AuthenticatedSessionController._invalidateSessionUi` | provider access or invalidation candidate | `_ref.invalidate(sourceEnrollmentPairingFacadeProvider)`
- L55 | `AuthenticatedSessionController._invalidateSessionUi` | provider access or invalidation candidate | `_ref.invalidate(sourceEnrollmentPairingPresenterProvider)`
- L56 | `AuthenticatedSessionController._invalidateSessionUi` | provider access or invalidation candidate | `_ref.invalidate(mainPairingPresenterProvider)`
- L60 | `<top-level>` | provider declaration | `authenticatedSessionControllerProvider = Provider<AuthenticatedSessionController>((ref) => AuthenticatedSessionController(ref))`
- L61 | `authenticatedSessionControllerProvider` | composition constructor candidate | `Provider<AuthenticatedSessionController>((ref) => AuthenticatedSessionController(ref))`
- L62 | `authenticatedSessionControllerProvider` | composition constructor candidate | `AuthenticatedSessionController(ref)`
- L16 | `AuthenticatedSessionController` | review: `final Ref _ref;`

## `lib/features/account/ui_service/device_enrollment_controller.dart`

Layer: `ui_service`; AST sites: 4; broad candidate lines for review: 0.

- L31 | `<top-level>` | provider declaration | `deviceEnrollmentControllerProvider = Provider<DeviceEnrollmentController>((ref) => DeviceEnrollmentController(ref.read(deviceEnrollmentFacadeProvider)))`
- L31 | `deviceEnrollmentControllerProvider` | composition constructor candidate | `Provider<DeviceEnrollmentController>((ref) => DeviceEnrollmentController(ref.read(deviceEnrollmentFacadeProvider)))`
- L32 | `deviceEnrollmentControllerProvider` | composition constructor candidate | `DeviceEnrollmentController(ref.read(deviceEnrollmentFacadeProvider))`
- L32 | `deviceEnrollmentControllerProvider` | provider access or invalidation candidate | `ref.read(deviceEnrollmentFacadeProvider)`

## `lib/features/account/ui_service/source_removal_controller.dart`

Layer: `ui_service`; AST sites: 5; broad candidate lines for review: 0.

- L12 | `<top-level>` | provider declaration | `sourceRemovalControllerProvider = ChangeNotifierProvider.autoDispose<SourceRemovalController>((ref) {final account = ref.read(accountControllerProvider); final controller = SourceRemovalController(ref.read(accountSessionFacadeProvider), account.accountTransitions); return controller;})`
- L14 | `sourceRemovalControllerProvider.account` | provider access or invalidation candidate | `ref.read(accountControllerProvider)`
- L15 | `sourceRemovalControllerProvider.controller` | composition constructor candidate | `SourceRemovalController(ref.read(accountSessionFacadeProvider), account.accountTransitions)`
- L16 | `sourceRemovalControllerProvider.controller` | provider access or invalidation candidate | `ref.read(accountSessionFacadeProvider)`
- L47 | `SourceRemovalController.SourceRemovalController` | provider access or invalidation candidate | `transitions.listen((_) {_generation++; _key = null; state = const SourceRemovalState(invalidated: true); notifyListeners();})`

## `lib/features/account/ui_service/source_self_unpair_controller.dart`

Layer: `ui_service`; AST sites: 6; broad candidate lines for review: 0.

- L24 | `<top-level>` | provider declaration | `sourceSelfUnpairControllerProvider = ChangeNotifierProvider.autoDispose<SourceSelfUnpairController>((ref) {final account = ref.read(accountControllerProvider); return SourceSelfUnpairController(ref.read(accountSessionFacadeProvider), account.accountTransitions, onSuccess: () => ref.read(authenticatedSessionControllerProvider).afterConfirmedSelfUnpair());})`
- L26 | `sourceSelfUnpairControllerProvider.account` | provider access or invalidation candidate | `ref.read(accountControllerProvider)`
- L27 | `sourceSelfUnpairControllerProvider` | composition constructor candidate | `SourceSelfUnpairController(ref.read(accountSessionFacadeProvider), account.accountTransitions, onSuccess: () => ref.read(authenticatedSessionControllerProvider).afterConfirmedSelfUnpair())`
- L28 | `sourceSelfUnpairControllerProvider` | provider access or invalidation candidate | `ref.read(accountSessionFacadeProvider)`
- L30 | `sourceSelfUnpairControllerProvider` | provider access or invalidation candidate | `ref.read(authenticatedSessionControllerProvider)`
- L44 | `SourceSelfUnpairController.SourceSelfUnpairController` | provider access or invalidation candidate | `transitions.listen((_) {_generation++; _set(const SourceSelfUnpairState(invalidated: true));})`

## `lib/features/account/ui_service/terms_document_controller.dart`

Layer: `ui_service`; AST sites: 4; broad candidate lines for review: 0.

- L7 | `<top-level>` | provider declaration | `termsDocumentControllerProvider = Provider<TermsDocumentController>((ref) => TermsDocumentController(ref.read(termsDocumentFacadeProvider)))`
- L7 | `termsDocumentControllerProvider` | composition constructor candidate | `Provider<TermsDocumentController>((ref) => TermsDocumentController(ref.read(termsDocumentFacadeProvider)))`
- L8 | `termsDocumentControllerProvider` | composition constructor candidate | `TermsDocumentController(ref.read(termsDocumentFacadeProvider))`
- L8 | `termsDocumentControllerProvider` | provider access or invalidation candidate | `ref.read(termsDocumentFacadeProvider)`

## `lib/features/calls/base/call_event_dao.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/calls/domain/call_event.dart`

Layer: `domain`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/calls/domain/main_call_update_fold.dart`

Layer: `domain`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/calls/domain/relay_call_observation.dart`

Layer: `domain`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/calls/domain/relay_call_updates.dart`

Layer: `domain`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/calls/facade/call_facade.dart`

Layer: `facade`; AST sites: 8; broad candidate lines for review: 1.

- L16 | `<top-level>` | provider declaration | `callFacadeProvider = StateNotifierProvider<CallFacade, List<CallEvent>>((ref) {final connectionFacade = ref.read(syncFacadeProvider.notifier); return CallFacade(ref: ref, logger: Logger(), isSource: () => connectionFacade.isSource, sendOrQueue: connectionFacade.sendOrQueue, notify: connectionFacade.notify);})`
- L16 | `callFacadeProvider` | composition constructor candidate | `StateNotifierProvider<CallFacade, List<CallEvent>>((ref) {final connectionFacade = ref.read(syncFacadeProvider.notifier); return CallFacade(ref: ref, logger: Logger(), isSource: () => connectionFacade.isSource, sendOrQueue: connectionFacade.sendOrQueue, notify: connectionFacade.notify);})`
- L19 | `callFacadeProvider.connectionFacade` | provider access or invalidation candidate | `ref.read(syncFacadeProvider.notifier)`
- L20 | `callFacadeProvider` | composition constructor candidate | `CallFacade(ref: ref, logger: Logger(), isSource: () => connectionFacade.isSource, sendOrQueue: connectionFacade.sendOrQueue, notify: connectionFacade.notify)`
- L22 | `callFacadeProvider` | composition constructor candidate | `Logger()`
- L30 | `<top-level>` | provider declaration | `callEventMapProvider = Provider<Map<String, CallEvent>>((ref) {final calls = ref.watch(callFacadeProvider); return {for (final call in calls) call.id : call};})`
- L30 | `callEventMapProvider` | composition constructor candidate | `Provider<Map<String, CallEvent>>((ref) {final calls = ref.watch(callFacadeProvider); return {for (final call in calls) call.id : call};})`
- L31 | `callEventMapProvider.calls` | provider access or invalidation candidate | `ref.watch(callFacadeProvider)`
- L43 | `CallFacade` | review: `final Ref _ref;`

## `lib/features/calls/service/call_history_service.dart`

Layer: `service`; AST sites: 11; broad candidate lines for review: 1.

- L30 | `<top-level>` | provider declaration | `callHistoryServiceProvider = Provider<CallHistoryService>(CallHistoryService.new)`
- L30 | `callHistoryServiceProvider` | composition constructor candidate | `Provider<CallHistoryService>(CallHistoryService.new)`
- L31 | `callHistoryServiceProvider` | composition constructor tear-off candidate | `CallHistoryService.new`
- L33 | `<top-level>` | provider declaration | `callHistoryRecordsProvider = Provider<List<CallHistoryRecord>>((ref) => ref.watch(callFacadeProvider).map(_historyRecord).toList())`
- L33 | `callHistoryRecordsProvider` | composition constructor candidate | `Provider<List<CallHistoryRecord>>((ref) => ref.watch(callFacadeProvider).map(_historyRecord).toList())`
- L34 | `callHistoryRecordsProvider` | provider access or invalidation candidate | `ref.watch(callFacadeProvider)`
- L36 | `<top-level>` | provider declaration | `callHistoryResetProvider = Provider<int>((ref) => ref.watch(historyChangeSignalProvider))`
- L36 | `callHistoryResetProvider` | composition constructor candidate | `Provider<int>((ref) => ref.watch(historyChangeSignalProvider))`
- L37 | `callHistoryResetProvider` | provider access or invalidation candidate | `ref.watch(historyChangeSignalProvider)`
- L48 | `CallHistoryService.recent` | provider access or invalidation candidate | `_ref.read(callFacadeProvider.notifier)`
- L59 | `CallHistoryService.older` | provider access or invalidation candidate | `_ref.read(callFacadeProvider.notifier)`
- L42 | `CallHistoryService` | review: `final Ref _ref;`

## `lib/features/calls/service/legacy_call_action_service.dart`

Layer: `service`; AST sites: 6; broad candidate lines for review: 1.

- L7 | `<top-level>` | provider declaration | `legacyCallActionServiceProvider = Provider<LegacyCallActionService>(LegacyCallActionService.new)`
- L7 | `legacyCallActionServiceProvider` | composition constructor candidate | `Provider<LegacyCallActionService>(LegacyCallActionService.new)`
- L8 | `legacyCallActionServiceProvider` | composition constructor tear-off candidate | `LegacyCallActionService.new`
- L18 | `LegacyCallActionService.reject` | provider access or invalidation candidate | `_ref.read(callFacadeProvider.notifier)`
- L20 | `LegacyCallActionService.reject` | provider access or invalidation candidate | `_ref.read(syncFacadeProvider.notifier)`
- L24 | `LegacyCallActionService.removeMany` | provider access or invalidation candidate | `_ref.read(callFacadeProvider.notifier)`
- L14 | `LegacyCallActionService` | review: `final Ref _ref;`

## `lib/features/calls/ui/call_group_detail_screen.dart`

Layer: `ui`; AST sites: 2; broad candidate lines for review: 4.

- L28 | `CallGroupDetailScreen.build.groups` | provider access or invalidation candidate | `ref.watch(callGroupsProvider)`
- L84 | `CallGroupDetailScreen.build` | provider access or invalidation candidate | `ref.read(callActionsProvider)`
- L6 | `<top-level>` | review: `show CallGroup, CallPresentation, callGroupsProvider;`
- L15 | `CallGroupDetailScreen` | review: `/// live group from [callGroupsProvider] on every build, so deletes on`
- L24 | `CallGroupDetailScreen.build` | review: `Widget build(BuildContext context, WidgetRef ref) {`
- L60 | `CallGroupDetailScreen.build` | review: `// callGroupsProvider, so \`group\` would already be null above.`

## `lib/features/calls/ui/calls_screen.dart`

Layer: `ui`; AST sites: 4; broad candidate lines for review: 3.

- L17 | `CallsScreen.build.groupsState` | provider access or invalidation candidate | `ref.watch(callGroupsPaginatedProvider)`
- L25 | `CallsScreen.build` | provider access or invalidation candidate | `ref.read(callGroupsPaginatedProvider.notifier)`
- L64 | `CallsScreen.build` | provider access or invalidation candidate | `ref.read(callActionsProvider)`
- L76 | `CallsScreen._handleReject` | provider access or invalidation candidate | `ref.read(callActionsProvider)`
- L7 | `<top-level>` | review: `show CallGroup, CallPresentation, callGroupsPaginatedProvider;`
- L16 | `CallsScreen.build` | review: `Widget build(BuildContext context, WidgetRef ref) {`
- L73 | `CallsScreen._handleReject` | review: `WidgetRef ref,`

## `lib/features/calls/ui/widgets/call_card.dart`

Layer: `ui`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/calls/ui_service/call_actions_controller.dart`

Layer: `ui_service`; AST sites: 5; broad candidate lines for review: 1.

- L4 | `<top-level>` | provider declaration | `callActionsProvider = Provider<CallActions>(CallActions.new)`
- L4 | `callActionsProvider` | composition constructor candidate | `Provider<CallActions>(CallActions.new)`
- L4 | `callActionsProvider` | composition constructor tear-off candidate | `CallActions.new`
- L10 | `CallActions.reject` | provider access or invalidation candidate | `_ref.read(legacyCallActionServiceProvider)`
- L12 | `CallActions.removeMany` | provider access or invalidation candidate | `_ref.read(legacyCallActionServiceProvider)`
- L8 | `CallActions` | review: `final Ref _ref;`

## `lib/features/calls/ui_service/call_group_provider.dart`

Layer: `ui_service`; AST sites: 12; broad candidate lines for review: 1.

- L90 | `<top-level>` | provider declaration | `callGroupsProvider = Provider<List<CallGroup>>((ref) {final calls = ref.watch(callHistoryRecordsProvider).map(CallPresentation.fromRecord); final l = appL10n(ref); final byKey = <String, List<CallPresentation>>{}; for (final call in calls) {(byKey[call.groupKey] ??= []).add(call);} final groups = byKey.entries.map((entry) {final sorted = entry.value.toList()..sort((a, b) => b.timestamp.compareTo(a.timestamp)); return CallGroup(key: entry.key, displayName: sorted.first.displayName(l), calls: sorted);}).toList(); groups.sort((a, b) => b.lastCall.timestamp.compareTo(a.lastCall.timestamp)); return groups;})`
- L90 | `callGroupsProvider` | composition constructor candidate | `Provider<List<CallGroup>>((ref) {final calls = ref.watch(callHistoryRecordsProvider).map(CallPresentation.fromRecord); final l = appL10n(ref); final byKey = <String, List<CallPresentation>>{}; for (final call in calls) {(byKey[call.groupKey] ??= []).add(call);} final groups = byKey.entries.map((entry) {final sorted = entry.value.toList()..sort((a, b) => b.timestamp.compareTo(a.timestamp)); return CallGroup(key: entry.key, displayName: sorted.first.displayName(l), calls: sorted);}).toList(); groups.sort((a, b) => b.lastCall.timestamp.compareTo(a.lastCall.timestamp)); return groups;})`
- L91 | `callGroupsProvider.calls` | provider access or invalidation candidate | `ref.watch(callHistoryRecordsProvider)`
- L104 | `callGroupsProvider.groups` | composition constructor candidate | `CallGroup(key: entry.key, displayName: sorted.first.displayName(l), calls: sorted)`
- L118 | `<top-level>` | provider declaration | `callGroupsPaginatedProvider = StateNotifierProvider<CallGroupPaginated, PaginatedListState<CallGroup>>((ref) {ref.watch(callHistoryResetProvider); final notifier = CallGroupPaginated(ref); Future.microtask(() => notifier.loadInitial()); ref.listen(callHistoryRecordsProvider, (_, _) {Future.microtask(() => notifier.refresh());}); return notifier;})`
- L119 | `callGroupsPaginatedProvider` | composition constructor candidate | `StateNotifierProvider<CallGroupPaginated, PaginatedListState<CallGroup>>((ref) {ref.watch(callHistoryResetProvider); final notifier = CallGroupPaginated(ref); Future.microtask(() => notifier.loadInitial()); ref.listen(callHistoryRecordsProvider, (_, _) {Future.microtask(() => notifier.refresh());}); return notifier;})`
- L122 | `callGroupsPaginatedProvider` | provider access or invalidation candidate | `ref.watch(callHistoryResetProvider)`
- L123 | `callGroupsPaginatedProvider.notifier` | composition constructor candidate | `CallGroupPaginated(ref)`
- L125 | `callGroupsPaginatedProvider` | provider access or invalidation candidate | `ref.listen(callHistoryRecordsProvider, (_, _) {Future.microtask(() => notifier.refresh());})`
- L126 | `callGroupsPaginatedProvider` | provider access or invalidation candidate | `notifier.refresh()`
- L137 | `CallGroupPaginated.fetchRecent.service` | provider access or invalidation candidate | `ref.read(callHistoryServiceProvider)`
- L149 | `CallGroupPaginated.fetchOlder.service` | provider access or invalidation candidate | `ref.read(callHistoryServiceProvider)`
- L115 | `<top-level>` | review: `/// Paginated version of [callGroupsProvider].`

## `lib/features/home/facade/source_permissions_facade.dart`

Layer: `facade`; AST sites: 4; broad candidate lines for review: 1.

- L13 | `<top-level>` | provider declaration | `sourcePermissionsFacadeProvider = Provider<SourcePermissionsFacade>((ref) => SourcePermissionsFacade(permissionStatus: ref.read(permissionStatusFacadeProvider)))`
- L13 | `sourcePermissionsFacadeProvider` | composition constructor candidate | `Provider<SourcePermissionsFacade>((ref) => SourcePermissionsFacade(permissionStatus: ref.read(permissionStatusFacadeProvider)))`
- L14 | `sourcePermissionsFacadeProvider` | composition constructor candidate | `SourcePermissionsFacade(permissionStatus: ref.read(permissionStatusFacadeProvider))`
- L15 | `sourcePermissionsFacadeProvider` | provider access or invalidation candidate | `ref.read(permissionStatusFacadeProvider)`
- L9 | `<top-level>` | review: `permissionStatusFacadeProvider;`

## `lib/features/home/service/home_feed_service.dart`

Layer: `service`; AST sites: 20; broad candidate lines for review: 1.

- L31 | `<top-level>` | provider declaration | `homeFeedServiceProvider = Provider<HomeFeedService>(HomeFeedService.new)`
- L31 | `homeFeedServiceProvider` | composition constructor candidate | `Provider<HomeFeedService>(HomeFeedService.new)`
- L31 | `homeFeedServiceProvider` | composition constructor tear-off candidate | `HomeFeedService.new`
- L32 | `<top-level>` | provider declaration | `homeFeedCallsProvider = Provider<List<CallHistoryRecord>>((ref) => ref.watch(callHistoryRecordsProvider))`
- L32 | `homeFeedCallsProvider` | composition constructor candidate | `Provider<List<CallHistoryRecord>>((ref) => ref.watch(callHistoryRecordsProvider))`
- L33 | `homeFeedCallsProvider` | provider access or invalidation candidate | `ref.watch(callHistoryRecordsProvider)`
- L35 | `<top-level>` | provider declaration | `homeFeedSmsProvider = Provider<List<SmsHistoryRecord>>((ref) => ref.watch(smsHistoryRecordsProvider))`
- L35 | `homeFeedSmsProvider` | composition constructor candidate | `Provider<List<SmsHistoryRecord>>((ref) => ref.watch(smsHistoryRecordsProvider))`
- L36 | `homeFeedSmsProvider` | provider access or invalidation candidate | `ref.watch(smsHistoryRecordsProvider)`
- L38 | `<top-level>` | provider declaration | `homeFeedNotificationsProvider = Provider<List<HomeNotificationRecord>>((ref) => ref.watch(notificationFacadeProvider).map(_notificationRecord).toList())`
- L38 | `homeFeedNotificationsProvider` | composition constructor candidate | `Provider<List<HomeNotificationRecord>>((ref) => ref.watch(notificationFacadeProvider).map(_notificationRecord).toList())`
- L40 | `homeFeedNotificationsProvider` | provider access or invalidation candidate | `ref.watch(notificationFacadeProvider)`
- L42 | `<top-level>` | provider declaration | `homeFeedHistoryResetProvider = Provider<int>((ref) => ref.watch(callHistoryResetProvider))`
- L42 | `homeFeedHistoryResetProvider` | composition constructor candidate | `Provider<int>((ref) => ref.watch(callHistoryResetProvider))`
- L43 | `homeFeedHistoryResetProvider` | provider access or invalidation candidate | `ref.watch(callHistoryResetProvider)`
- L54 | `HomeFeedService.calls` | provider access or invalidation candidate | `_ref.read(callHistoryServiceProvider)`
- L59 | `HomeFeedService.sms` | provider access or invalidation candidate | `_ref.read(smsHistoryServiceProvider)`
- L64 | `HomeFeedService.notifications` | provider access or invalidation candidate | `_ref.read(notificationFacadeProvider.notifier)`
- L72 | `HomeFeedService.clearNotifications` | provider access or invalidation candidate | `_ref.read(notificationFacadeProvider.notifier)`
- L75 | `HomeFeedService.resetNotifications` | provider access or invalidation candidate | `_ref.invalidate(notificationFacadeProvider)`
- L48 | `HomeFeedService` | review: `final Ref _ref;`

## `lib/features/home/ui/home_feed_screen.dart`

Layer: `ui`; AST sites: 8; broad candidate lines for review: 4.

- L47 | `HomeFeedScreen.build.filter` | provider access or invalidation candidate | `ref.watch(homeFeedFilterProvider)`
- L84 | `HomeFeedScreen.build` | provider access or invalidation candidate | `ref.read(homeFeedFilterProvider.notifier)`
- L91 | `HomeFeedScreen.build` | provider access or invalidation candidate | `ref.read(homeFeedFilterProvider.notifier)`
- L113 | `HomeFeedScreen._content.feedState` | provider access or invalidation candidate | `ref.watch(homeFeedPaginatedProvider)`
- L133 | `HomeFeedScreen._content` | provider access or invalidation candidate | `ref.read(homeFeedPaginatedProvider.notifier)`
- L139 | `HomeFeedScreen._content.filter` | provider access or invalidation candidate | `ref.watch(homeFeedFilterProvider)`
- L186 | `HomeFeedScreen._content` | provider access or invalidation candidate | `ref.read(homeFeedPaginatedProvider.notifier)`
- L233 | `HomeFeedScreen._content` | provider access or invalidation candidate | `ref.read(homeFeedPaginatedProvider.notifier)`
- L14 | `HomeFeedScreen` | review: `/// one read-only chronological stream (see homeFeedProvider). Tapping a`
- L46 | `HomeFeedScreen.build` | review: `Widget build(BuildContext context, WidgetRef ref) {`
- L112 | `HomeFeedScreen._content` | review: `Widget _content(BuildContext context, WidgetRef ref) {`
- L164 | `HomeFeedScreen._content` | review: `// items are already sorted newest first by homeFeedProvider. Walk the`

## `lib/features/home/ui/home_screen.dart`

Layer: `ui`; AST sites: 2; broad candidate lines for review: 0.

- L108 | `_HomeScreenState._handleNavRequest.events` | provider access or invalidation candidate | `ref.read(notificationFacadeProvider)`
- L168 | `_HomeScreenState.build.isConnected` | provider access or invalidation candidate | `ref.watch(homeConnectionStatusProvider)`

## `lib/features/home/ui/main_screens.dart`

Layer: `ui`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/home/ui/source_privacy_overview_screen.dart`

Layer: `ui`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/home/ui/source_screens.dart`

Layer: `ui`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/home/ui/source_status_route.dart`

Layer: `ui`; AST sites: 10; broad candidate lines for review: 1.

- L55 | `_SourceStatusRouteState.didChangeAppLifecycleState` | provider access or invalidation candidate | `ref.invalidate(sourcePermissionStatusProvider)`
- L56 | `_SourceStatusRouteState.didChangeAppLifecycleState` | provider access or invalidation candidate | `ref.invalidate(sourceMainNameProvider)`
- L62 | `_SourceStatusRouteState.build.facts` | provider access or invalidation candidate | `ref.watch(sourceStatusFactsProvider)`
- L63 | `_SourceStatusRouteState.build.mainResult` | provider access or invalidation candidate | `ref.watch(sourceMainNameProvider)`
- L101 | `_SourceStatusRouteState.build` | provider access or invalidation candidate | `ref.read(sourceNotificationAccessActionProvider)`
- L102 | `_SourceStatusRouteState.build` | provider access or invalidation candidate | `ref.read(settingsControllerProvider)`
- L156 | `_SourceStatusRouteState.build` | provider access or invalidation candidate | `ref.invalidate(sourceMainNameProvider)`
- L170 | `_SourceStatusRouteState.build` | provider access or invalidation candidate | `ref.invalidate(sourcePermissionStatusProvider)`
- L195 | `SourceMainInformationRoute.build.result` | provider access or invalidation candidate | `ref.watch(sourceMainNameProvider)`
- L220 | `SourceMainInformationRoute.build` | provider access or invalidation candidate | `ref.invalidate(sourceMainNameProvider)`
- L194 | `SourceMainInformationRoute.build` | review: `Widget build(BuildContext context, WidgetRef ref) {`

## `lib/features/home/ui/splash_screen.dart`

Layer: `ui`; AST sites: 0; broad candidate lines for review: 1.

- L19 | `_SplashScreenState` | review: `with SingleTickerProviderStateMixin {`

## `lib/features/home/ui_service/home_connection_status_provider.dart`

Layer: `ui_service`; AST sites: 3; broad candidate lines for review: 0.

- L4 | `<top-level>` | provider declaration | `homeConnectionStatusProvider = Provider<bool>((ref) => ref.watch(legacyConnectedServiceProvider))`
- L4 | `homeConnectionStatusProvider` | composition constructor candidate | `Provider<bool>((ref) => ref.watch(legacyConnectedServiceProvider))`
- L5 | `homeConnectionStatusProvider` | provider access or invalidation candidate | `ref.watch(legacyConnectedServiceProvider)`

## `lib/features/home/ui_service/home_feed_provider.dart`

Layer: `ui_service`; AST sites: 32; broad candidate lines for review: 2.

- L94 | `<top-level>` | provider declaration | `homeFeedSessionActionsProvider = Provider<HomeFeedSessionActions>(HomeFeedSessionActions.new)`
- L94 | `homeFeedSessionActionsProvider` | composition constructor candidate | `Provider<HomeFeedSessionActions>(HomeFeedSessionActions.new)`
- L95 | `homeFeedSessionActionsProvider` | composition constructor tear-off candidate | `HomeFeedSessionActions.new`
- L102 | `HomeFeedSessionActions.clear` | provider access or invalidation candidate | `_ref.read(homeFeedServiceProvider)`
- L103 | `HomeFeedSessionActions.clear` | provider access or invalidation candidate | `_ref.invalidate(homeFeedPaginatedProvider)`
- L107 | `HomeFeedSessionActions.reset` | provider access or invalidation candidate | `_ref.read(homeFeedServiceProvider)`
- L108 | `HomeFeedSessionActions.reset` | provider access or invalidation candidate | `_ref.invalidate(homeFeedPaginatedProvider)`
- L161 | `<top-level>` | provider declaration | `homeFeedProvider = Provider<List<HomeFeedItem>>((ref) {final calls = ref.watch(homeFeedCallsProvider).map(HomeCallView.fromRecord); final sms = ref.watch(homeFeedSmsProvider).map(HomeSmsView.fromRecord); final notifications = ref.watch(homeFeedNotificationsProvider).map(HomeNotificationView.fromRecord); final items = <HomeFeedItem>[...calls.map(CallFeedItem.new), ...sms.map(SmsFeedItem.new), ...notifications.map(NotificationFeedItem.new)]; items.sort((a, b) => b.timestamp.compareTo(a.timestamp)); return items;})`
- L161 | `homeFeedProvider` | composition constructor candidate | `Provider<List<HomeFeedItem>>((ref) {final calls = ref.watch(homeFeedCallsProvider).map(HomeCallView.fromRecord); final sms = ref.watch(homeFeedSmsProvider).map(HomeSmsView.fromRecord); final notifications = ref.watch(homeFeedNotificationsProvider).map(HomeNotificationView.fromRecord); final items = <HomeFeedItem>[...calls.map(CallFeedItem.new), ...sms.map(SmsFeedItem.new), ...notifications.map(NotificationFeedItem.new)]; items.sort((a, b) => b.timestamp.compareTo(a.timestamp)); return items;})`
- L162 | `homeFeedProvider.calls` | provider access or invalidation candidate | `ref.watch(homeFeedCallsProvider)`
- L163 | `homeFeedProvider.sms` | provider access or invalidation candidate | `ref.watch(homeFeedSmsProvider)`
- L164 | `homeFeedProvider.notifications` | provider access or invalidation candidate | `ref.watch(homeFeedNotificationsProvider)`
- L169 | `homeFeedProvider.items` | composition constructor tear-off candidate | `CallFeedItem.new`
- L170 | `homeFeedProvider.items` | composition constructor tear-off candidate | `SmsFeedItem.new`
- L171 | `homeFeedProvider.items` | composition constructor tear-off candidate | `NotificationFeedItem.new`
- L182 | `<top-level>` | provider declaration | `homeFeedFilterProvider = StateProvider<HomeFeedFilter>((ref) => HomeFeedFilter.all)`
- L182 | `homeFeedFilterProvider` | composition constructor candidate | `StateProvider<HomeFeedFilter>((ref) => HomeFeedFilter.all)`
- L186 | `<top-level>` | provider declaration | `homeFeedPaginatedProvider = StateNotifierProvider<HomeFeedPaginated, PaginatedListState<HomeFeedItem>>((ref) {ref.watch(homeFeedHistoryResetProvider); final notifier = HomeFeedPaginated(ref, ref.watch(homeFeedFilterProvider)); Future.microtask(() => notifier.loadInitial()); ref.listen(homeFeedCallsProvider, (_, _) {Future.microtask(() => notifier.refresh());}); ref.listen(homeFeedSmsProvider, (_, _) {Future.microtask(() => notifier.refresh());}); ref.listen(homeFeedNotificationsProvider, (_, _) {Future.microtask(() => notifier.refresh());}); return notifier;})`
- L187 | `homeFeedPaginatedProvider` | composition constructor candidate | `StateNotifierProvider<HomeFeedPaginated, PaginatedListState<HomeFeedItem>>((ref) {ref.watch(homeFeedHistoryResetProvider); final notifier = HomeFeedPaginated(ref, ref.watch(homeFeedFilterProvider)); Future.microtask(() => notifier.loadInitial()); ref.listen(homeFeedCallsProvider, (_, _) {Future.microtask(() => notifier.refresh());}); ref.listen(homeFeedSmsProvider, (_, _) {Future.microtask(() => notifier.refresh());}); ref.listen(homeFeedNotificationsProvider, (_, _) {Future.microtask(() => notifier.refresh());}); return notifier;})`
- L190 | `homeFeedPaginatedProvider` | provider access or invalidation candidate | `ref.watch(homeFeedHistoryResetProvider)`
- L191 | `homeFeedPaginatedProvider.notifier` | composition constructor candidate | `HomeFeedPaginated(ref, ref.watch(homeFeedFilterProvider))`
- L193 | `homeFeedPaginatedProvider.notifier` | provider access or invalidation candidate | `ref.watch(homeFeedFilterProvider)`
- L196 | `homeFeedPaginatedProvider` | provider access or invalidation candidate | `ref.listen(homeFeedCallsProvider, (_, _) {Future.microtask(() => notifier.refresh());})`
- L197 | `homeFeedPaginatedProvider` | provider access or invalidation candidate | `notifier.refresh()`
- L199 | `homeFeedPaginatedProvider` | provider access or invalidation candidate | `ref.listen(homeFeedSmsProvider, (_, _) {Future.microtask(() => notifier.refresh());})`
- L200 | `homeFeedPaginatedProvider` | provider access or invalidation candidate | `notifier.refresh()`
- L202 | `homeFeedPaginatedProvider` | provider access or invalidation candidate | `ref.listen(homeFeedNotificationsProvider, (_, _) {Future.microtask(() => notifier.refresh());})`
- L203 | `homeFeedPaginatedProvider` | provider access or invalidation candidate | `notifier.refresh()`
- L261 | `HomeFeedPaginated._run` | provider access or invalidation candidate | `refresh()`
- L281 | `HomeFeedPaginated._take` | provider access or invalidation candidate | `ref.read(homeFeedServiceProvider)`
- L289 | `HomeFeedPaginated._take` | provider access or invalidation candidate | `ref.read(homeFeedServiceProvider)`
- L297 | `HomeFeedPaginated._take` | provider access or invalidation candidate | `ref.read(homeFeedServiceProvider)`
- L100 | `HomeFeedSessionActions` | review: `final Ref _ref;`
- L214 | `HomeFeedPaginated` | review: `final Ref ref;`

## `lib/features/home/ui_service/source_status_provider.dart`

Layer: `ui_service`; AST sites: 12; broad candidate lines for review: 1.

- L16 | `<top-level>` | provider declaration | `sourcePermissionStatusProvider = FutureProvider.autoDispose<Map<SourcePermission, PermissionState>>((ref) => ref.read(sourcePermissionsFacadeProvider).check())`
- L18 | `sourcePermissionStatusProvider` | provider access or invalidation candidate | `ref.read(sourcePermissionsFacadeProvider)`
- L46 | `<top-level>` | provider declaration | `sourceStatusFactsProvider = Provider.autoDispose<SourceStatusFacts>((ref) {final result = ref.watch(sourcePermissionStatusProvider); if (result.isLoading || result.hasError) {final fact = result.isLoading ? SourcePermissionFact.checking : SourcePermissionFact.readFailure; return SourceStatusFacts({for (final p in SourcePermission.values) p : fact});} final permissions = result.value ?? const <SourcePermission, PermissionState>{}; return SourceStatusFacts({for (final p in SourcePermission.values) p : switch (permissions[p]) {PermissionState.granted => SourcePermissionFact.granted, PermissionState.denied => SourcePermissionFact.denied, PermissionState.permanentlyDenied => SourcePermissionFact.permanentlyDenied, PermissionState.unavailable => SourcePermissionFact.unavailable, PermissionState.unknown || null => SourcePermissionFact.unknown}});})`
- L49 | `sourceStatusFactsProvider.result` | provider access or invalidation candidate | `ref.watch(sourcePermissionStatusProvider)`
- L55 | `sourceStatusFactsProvider` | composition constructor candidate | `SourceStatusFacts({for (final p in SourcePermission.values) p : fact})`
- L61 | `sourceStatusFactsProvider` | composition constructor candidate | `SourceStatusFacts({for (final p in SourcePermission.values) p : switch (permissions[p]) {PermissionState.granted => SourcePermissionFact.granted, PermissionState.denied => SourcePermissionFact.denied, PermissionState.permanentlyDenied => SourcePermissionFact.permanentlyDenied, PermissionState.unavailable => SourcePermissionFact.unavailable, PermissionState.unknown || null => SourcePermissionFact.unknown}})`
- L74 | `<top-level>` | provider declaration | `sourceNotificationAccessActionProvider = Provider<Future<SettingsActionResult> Function()>((ref) {return () async {try {return await ref.read(settingsControllerProvider).openNotificationListenerSettings();} catch (_) {return SettingsActionResult.failed;}};})`
- L75 | `sourceNotificationAccessActionProvider` | composition constructor candidate | `Provider<Future<SettingsActionResult> Function()>((ref) {return () async {try {return await ref.read(settingsControllerProvider).openNotificationListenerSettings();} catch (_) {return SettingsActionResult.failed;}};})`
- L78 | `sourceNotificationAccessActionProvider` | provider access or invalidation candidate | `ref.read(settingsControllerProvider)`
- L87 | `<top-level>` | provider declaration | `sourceMainNameProvider = FutureProvider.autoDispose<String?>((ref) async {final devices = await ref.read(accountControllerProvider).accountDevices(); if (devices == null) throw StateError('Main information unavailable'); final mains = devices.where((device) => device.role.toUpperCase() == 'MAIN' && device.status.toUpperCase() == 'ACTIVE'); if (mains.length != 1 || mains.single.displayName.trim().isEmpty) return null; return mains.single.displayName.trim();})`
- L88 | `sourceMainNameProvider.devices` | provider access or invalidation candidate | `ref.read(accountControllerProvider)`
- L89 | `sourceMainNameProvider` | composition constructor candidate | `StateError('Main information unavailable')`
- L7 | `<top-level>` | review: `show SourcePermission, sourcePermissionsFacadeProvider;`

## `lib/features/key_lifecycle/base/device_key_vault.dart`

Layer: `base`; AST sites: 3; broad candidate lines for review: 0.

- L44 | `DeviceKeyVault.read.raw` | provider access or invalidation candidate | `_storage.read(_key)`
- L63 | `DeviceKeyVault.installRegisteredKeys` | provider access or invalidation candidate | `read()`
- L127 | `_PlatformKeyStorage.read` | provider access or invalidation candidate | `_storage.read(key: key)`

## `lib/features/key_lifecycle/base/key_lifecycle_gateway.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/key_lifecycle/base/key_lifecycle_schedule.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/key_lifecycle/base/key_rotation_crypto.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/key_lifecycle/domain/key_lifecycle_models.dart`

Layer: `domain`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/key_lifecycle/facade/key_lifecycle_composition_provider.dart`

Layer: `facade`; AST sites: 15; broad candidate lines for review: 0.

- L11 | `<top-level>` | provider declaration | `keyLifecycleTokenStoreProvider = Provider<AccountTokenStore>((ref) => SecureAccountTokenStore())`
- L11 | `keyLifecycleTokenStoreProvider` | composition constructor candidate | `Provider<AccountTokenStore>((ref) => SecureAccountTokenStore())`
- L12 | `keyLifecycleTokenStoreProvider` | composition constructor candidate | `SecureAccountTokenStore()`
- L15 | `<top-level>` | provider declaration | `keyLifecycleTransportProvider = Provider.autoDispose<AccountHttpTransport>((ref) {final transport = IoAccountHttpTransport(); ref.onDispose(transport.close); return transport;})`
- L17 | `keyLifecycleTransportProvider.transport` | composition constructor candidate | `IoAccountHttpTransport()`
- L22 | `<top-level>` | provider declaration | `keyLifecycleFacadeProvider = FutureProvider.autoDispose<KeyLifecycleFacade?>((ref) async {var disposed = false; ref.onDispose(() => disposed = true); final store = ref.watch(keyLifecycleTokenStoreProvider); final tokens = await store.read(); if (disposed || tokens == null) return null; final transport = ref.watch(keyLifecycleTransportProvider); final facade = KeyLifecycleFacade(userId: tokens.userId, deviceId: tokens.deviceId, vault: DeviceKeyVault(userId: tokens.userId, deviceId: tokens.deviceId), gateway: HttpKeyLifecycleGateway(transport), accessToken: () async {if (disposed) {throw const KeyLifecycleException('AUTH_SESSION_EXPIRED');} final current = await store.read(); if (disposed || current == null || current.userId != tokens.userId || current.deviceId != tokens.deviceId) {throw const KeyLifecycleException('AUTH_SESSION_EXPIRED');} return current.accessToken;}); ref.onDispose(facade.stopScheduling); return facade;})`
- L26 | `keyLifecycleFacadeProvider.store` | provider access or invalidation candidate | `ref.watch(keyLifecycleTokenStoreProvider)`
- L27 | `keyLifecycleFacadeProvider.tokens` | provider access or invalidation candidate | `store.read()`
- L29 | `keyLifecycleFacadeProvider.transport` | provider access or invalidation candidate | `ref.watch(keyLifecycleTransportProvider)`
- L30 | `keyLifecycleFacadeProvider.facade` | composition constructor candidate | `KeyLifecycleFacade(userId: tokens.userId, deviceId: tokens.deviceId, vault: DeviceKeyVault(userId: tokens.userId, deviceId: tokens.deviceId), gateway: HttpKeyLifecycleGateway(transport), accessToken: () async {if (disposed) {throw const KeyLifecycleException('AUTH_SESSION_EXPIRED');} final current = await store.read(); if (disposed || current == null || current.userId != tokens.userId || current.deviceId != tokens.deviceId) {throw const KeyLifecycleException('AUTH_SESSION_EXPIRED');} return current.accessToken;})`
- L33 | `keyLifecycleFacadeProvider.facade` | composition constructor candidate | `DeviceKeyVault(userId: tokens.userId, deviceId: tokens.deviceId)`
- L34 | `keyLifecycleFacadeProvider.facade` | composition constructor candidate | `HttpKeyLifecycleGateway(transport)`
- L37 | `keyLifecycleFacadeProvider.facade` | composition constructor candidate | `const KeyLifecycleException('AUTH_SESSION_EXPIRED')`
- L39 | `keyLifecycleFacadeProvider.facade.current` | provider access or invalidation candidate | `store.read()`
- L44 | `keyLifecycleFacadeProvider.facade` | composition constructor candidate | `const KeyLifecycleException('AUTH_SESSION_EXPIRED')`

## `lib/features/key_lifecycle/facade/key_lifecycle_facade.dart`

Layer: `facade`; AST sites: 1; broad candidate lines for review: 0.

- L745 | `KeyLifecycleFacade._record` | provider access or invalidation candidate | `_vault.read()`

## `lib/features/key_lifecycle/ui_service/key_lifecycle_controller.dart`

Layer: `ui_service`; AST sites: 1; broad candidate lines for review: 0.

- L101 | `KeyLifecycleController.pollRefresh` | provider access or invalidation candidate | `refresh()`

## `lib/features/key_lifecycle/ui_service/key_lifecycle_controller_provider.dart`

Layer: `ui_service`; AST sites: 6; broad candidate lines for review: 1.

- L6 | `invalidateKeyLifecycleSession` | provider access or invalidation candidate | `ref.invalidate(keyLifecycleControllerProvider)`
- L7 | `invalidateKeyLifecycleSession` | provider access or invalidation candidate | `ref.invalidate(keyLifecycleFacadeProvider)`
- L11 | `<top-level>` | provider declaration | `keyLifecycleControllerProvider = FutureProvider.autoDispose<KeyLifecycleController?>((ref) async {var disposed = false; ref.onDispose(() => disposed = true); final facade = await ref.watch(keyLifecycleFacadeProvider.future); if (disposed || facade == null) return null; final controller = KeyLifecycleController(KeyLifecycleFacadeActions(facade)); ref.onDispose(() {controller.dispose(); facade.stopScheduling();}); facade.startScheduling(onFailure: controller.reportBackgroundFailure); return controller;})`
- L15 | `keyLifecycleControllerProvider.facade` | provider access or invalidation candidate | `ref.watch(keyLifecycleFacadeProvider.future)`
- L17 | `keyLifecycleControllerProvider.controller` | composition constructor candidate | `KeyLifecycleController(KeyLifecycleFacadeActions(facade))`
- L18 | `keyLifecycleControllerProvider.controller` | composition constructor candidate | `KeyLifecycleFacadeActions(facade)`
- L5 | `invalidateKeyLifecycleSession` | review: `void invalidateKeyLifecycleSession(Ref ref) {`

## `lib/features/notifications/base/notification_event_dao.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/notifications/domain/notification_event.dart`

Layer: `domain`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/notifications/domain/relay_notification_payload.dart`

Layer: `domain`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/notifications/facade/notification_facade.dart`

Layer: `facade`; AST sites: 11; broad candidate lines for review: 1.

- L14 | `<top-level>` | provider declaration | `notificationFacadeProvider = StateNotifierProvider<NotificationFacade, List<NotificationEvent>>((ref) {final connectionFacade = ref.read(syncFacadeProvider.notifier); return NotificationFacade(ref: ref, logger: Logger(), sendOrQueue: connectionFacade.sendOrQueue, notify: connectionFacade.notify);})`
- L15 | `notificationFacadeProvider` | composition constructor candidate | `StateNotifierProvider<NotificationFacade, List<NotificationEvent>>((ref) {final connectionFacade = ref.read(syncFacadeProvider.notifier); return NotificationFacade(ref: ref, logger: Logger(), sendOrQueue: connectionFacade.sendOrQueue, notify: connectionFacade.notify);})`
- L16 | `notificationFacadeProvider.connectionFacade` | provider access or invalidation candidate | `ref.read(syncFacadeProvider.notifier)`
- L17 | `notificationFacadeProvider` | composition constructor candidate | `NotificationFacade(ref: ref, logger: Logger(), sendOrQueue: connectionFacade.sendOrQueue, notify: connectionFacade.notify)`
- L19 | `notificationFacadeProvider` | composition constructor candidate | `Logger()`
- L56 | `NotificationFacade._tokens` | provider access or invalidation candidate | `_ref.read(accountSessionFacadeProvider).tokenStore.read()`
- L56 | `NotificationFacade._tokens` | provider access or invalidation candidate | `_ref.read(accountSessionFacadeProvider)`
- L102 | `NotificationFacade.loadById.store` | provider access or invalidation candidate | `_ref.read(accountSessionFacadeProvider)`
- L103 | `NotificationFacade.loadById.tokens` | provider access or invalidation candidate | `store.read()`
- L108 | `NotificationFacade.loadById.current` | provider access or invalidation candidate | `store.read()`
- L248 | `NotificationFacade.handleNativeEvent` | provider access or invalidation candidate | `_ref.read(watchedAppsProvider.notifier)`
- L33 | `NotificationFacade` | review: `final Ref _ref;`

## `lib/features/notifications/service/foreground_notification_check_service.dart`

Layer: `service`; AST sites: 5; broad candidate lines for review: 1.

- L5 | `<top-level>` | provider declaration | `foregroundNotificationCheckServiceProvider = Provider<ForegroundNotificationCheckService>(ForegroundNotificationCheckService.new)`
- L6 | `foregroundNotificationCheckServiceProvider` | composition constructor candidate | `Provider<ForegroundNotificationCheckService>(ForegroundNotificationCheckService.new)`
- L7 | `foregroundNotificationCheckServiceProvider` | composition constructor tear-off candidate | `ForegroundNotificationCheckService.new`
- L19 | `ForegroundNotificationCheckService.receive.coordinator` | provider access or invalidation candidate | `_ref.read(notificationRelayCoordinatorProvider.future)`
- L32 | `ForegroundNotificationCheckService.reload` | provider access or invalidation candidate | `_ref.read(notificationFacadeProvider.notifier)`
- L14 | `ForegroundNotificationCheckService` | review: `final Ref _ref;`

## `lib/features/notifications/ui/notification_event_detail_route.dart`

Layer: `ui`; AST sites: 2; broad candidate lines for review: 1.

- L15 | `NotificationEventDetailRoute.build.result` | provider access or invalidation candidate | `ref.watch(notificationDetailProvider(eventId))`
- L47 | `NotificationEventDetailRoute.build` | provider access or invalidation candidate | `ref.invalidate(notificationDetailProvider(eventId))`
- L14 | `NotificationEventDetailRoute.build` | review: `Widget build(BuildContext context, WidgetRef ref) {`

## `lib/features/notifications/ui/notification_group_detail_screen.dart`

Layer: `ui`; AST sites: 2; broad candidate lines for review: 2.

- L22 | `NotificationGroupDetailScreen.build.groups` | provider access or invalidation candidate | `ref.watch(notificationGroupsProvider)`
- L79 | `NotificationGroupDetailScreen.build` | provider access or invalidation candidate | `ref.read(notificationFacadeProvider.notifier)`
- L18 | `NotificationGroupDetailScreen.build` | review: `Widget build(BuildContext context, WidgetRef ref) {`
- L55 | `NotificationGroupDetailScreen.build` | review: `// notificationGroupsProvider, so \`group\` would already be null above.`

## `lib/features/notifications/ui/notifications_screen.dart`

Layer: `ui`; AST sites: 5; broad candidate lines for review: 0.

- L25 | `_NotificationsScreenState.initState` | provider access or invalidation candidate | `ref.read(foregroundNotificationCheckControllerProvider)`
- L46 | `_NotificationsScreenState.build.checker` | provider access or invalidation candidate | `ref.watch(foregroundNotificationCheckControllerProvider)`
- L47 | `_NotificationsScreenState.build.groupsState` | provider access or invalidation candidate | `ref.watch(notificationGroupsPaginatedProvider)`
- L96 | `_NotificationsScreenState.build` | provider access or invalidation candidate | `ref.read(notificationGroupsPaginatedProvider.notifier)`
- L131 | `_NotificationsScreenState.build` | provider access or invalidation candidate | `ref.read(notificationFacadeProvider.notifier)`

## `lib/features/notifications/ui_service/foreground_notification_check_controller.dart`

Layer: `ui_service`; AST sites: 5; broad candidate lines for review: 1.

- L5 | `<top-level>` | provider declaration | `foregroundNotificationCheckControllerProvider = ChangeNotifierProvider.autoDispose<ForegroundNotificationCheckController>((ref) => ForegroundNotificationCheckController(ref))`
- L7 | `foregroundNotificationCheckControllerProvider` | composition constructor candidate | `ForegroundNotificationCheckController(ref)`
- L39 | `ForegroundNotificationCheckController.check.result` | provider access or invalidation candidate | `_ref.read(foregroundNotificationCheckServiceProvider)`
- L46 | `ForegroundNotificationCheckController.check` | provider access or invalidation candidate | `_ref.read(foregroundNotificationCheckServiceProvider)`
- L55 | `ForegroundNotificationCheckController.check` | provider access or invalidation candidate | `_ref.read(foregroundNotificationCheckServiceProvider)`
- L12 | `ForegroundNotificationCheckController` | review: `final Ref _ref;`

## `lib/features/notifications/ui_service/notification_detail_provider.dart`

Layer: `ui_service`; AST sites: 3; broad candidate lines for review: 0.

- L6 | `<top-level>` | provider declaration | `notificationDetailProvider = FutureProvider.autoDispose.family<NotificationEvent?, String>((ref, id) {ref.watch(notificationFacadeProvider); return ref.read(notificationFacadeProvider.notifier).loadById(id);})`
- L8 | `notificationDetailProvider` | provider access or invalidation candidate | `ref.watch(notificationFacadeProvider)`
- L9 | `notificationDetailProvider` | provider access or invalidation candidate | `ref.read(notificationFacadeProvider.notifier)`

## `lib/features/notifications/ui_service/notification_group_provider.dart`

Layer: `ui_service`; AST sites: 12; broad candidate lines for review: 3.

- L40 | `<top-level>` | provider declaration | `notificationGroupsProvider = Provider<List<NotificationGroup>>((ref) {final events = ref.watch(notificationFacadeProvider); final byKey = <String, List<NotificationEvent>>{}; for (final event in events) {(byKey[event.groupKey] ??= []).add(event);} final groups = byKey.entries.map((entry) {final sorted = entry.value.toList()..sort((a, b) => b.timestamp.compareTo(a.timestamp)); return NotificationGroup(key: entry.key, appName: sorted.first.displayName, events: sorted);}).toList(); groups.sort((a, b) => b.lastEvent.timestamp.compareTo(a.lastEvent.timestamp)); return groups;})`
- L40 | `notificationGroupsProvider` | composition constructor candidate | `Provider<List<NotificationGroup>>((ref) {final events = ref.watch(notificationFacadeProvider); final byKey = <String, List<NotificationEvent>>{}; for (final event in events) {(byKey[event.groupKey] ??= []).add(event);} final groups = byKey.entries.map((entry) {final sorted = entry.value.toList()..sort((a, b) => b.timestamp.compareTo(a.timestamp)); return NotificationGroup(key: entry.key, appName: sorted.first.displayName, events: sorted);}).toList(); groups.sort((a, b) => b.lastEvent.timestamp.compareTo(a.lastEvent.timestamp)); return groups;})`
- L41 | `notificationGroupsProvider.events` | provider access or invalidation candidate | `ref.watch(notificationFacadeProvider)`
- L51 | `notificationGroupsProvider.groups` | composition constructor candidate | `NotificationGroup(key: entry.key, appName: sorted.first.displayName, events: sorted)`
- L65 | `<top-level>` | provider declaration | `notificationGroupsPaginatedProvider = StateNotifierProvider<NotificationGroupPaginated, PaginatedListState<NotificationGroup>>((ref) {ref.watch(historyChangeSignalProvider); final notifier = NotificationGroupPaginated(ref); Future.microtask(() => notifier.loadInitial()); ref.listen(notificationFacadeProvider, (_, _) {Future.microtask(() => notifier.refresh());}); return notifier;})`
- L66 | `notificationGroupsPaginatedProvider` | composition constructor candidate | `StateNotifierProvider<NotificationGroupPaginated, PaginatedListState<NotificationGroup>>((ref) {ref.watch(historyChangeSignalProvider); final notifier = NotificationGroupPaginated(ref); Future.microtask(() => notifier.loadInitial()); ref.listen(notificationFacadeProvider, (_, _) {Future.microtask(() => notifier.refresh());}); return notifier;})`
- L70 | `notificationGroupsPaginatedProvider` | provider access or invalidation candidate | `ref.watch(historyChangeSignalProvider)`
- L71 | `notificationGroupsPaginatedProvider.notifier` | composition constructor candidate | `NotificationGroupPaginated(ref)`
- L73 | `notificationGroupsPaginatedProvider` | provider access or invalidation candidate | `ref.listen(notificationFacadeProvider, (_, _) {Future.microtask(() => notifier.refresh());})`
- L74 | `notificationGroupsPaginatedProvider` | provider access or invalidation candidate | `notifier.refresh()`
- L85 | `NotificationGroupPaginated.fetchRecent.facade` | provider access or invalidation candidate | `ref.read(notificationFacadeProvider.notifier)`
- L94 | `NotificationGroupPaginated.fetchOlder.facade` | provider access or invalidation candidate | `ref.read(notificationFacadeProvider.notifier)`
- L9 | `<top-level>` | review: `show NotificationFacade, notificationFacadeProvider;`
- L37 | `<top-level>` | review: `/// Derives notification groups from notificationFacadeProvider's flat`
- L62 | `<top-level>` | review: `/// Paginated version of [notificationGroupsProvider].`

## `lib/features/notifications/ui_service/notification_navigation_service.dart`

Layer: `ui_service`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/pairing/base/compared_peer_store.dart`

Layer: `base`; AST sites: 1; broad candidate lines for review: 0.

- L93 | `ComparedPeerStore._record` | provider access or invalidation candidate | `_vault.read()`

## `lib/features/pairing/base/legacy_pairing_handshake_adapter.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/pairing/base/pairing_endpoint_selector.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/pairing/base/peer_dao.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/pairing/base/server_pairing_gateway.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/pairing/base/server_pairing_idempotency_key_provider.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 4.

- L7 | `ServerPairingIdempotencyKeyProvider` | review: `abstract interface class ServerPairingIdempotencyKeyProvider {`
- L11 | `SecureServerPairingIdempotencyKeyProvider` | review: `class SecureServerPairingIdempotencyKeyProvider`
- L12 | `SecureServerPairingIdempotencyKeyProvider` | review: `implements ServerPairingIdempotencyKeyProvider {`
- L13 | `SecureServerPairingIdempotencyKeyProvider.<constructor>` | review: `SecureServerPairingIdempotencyKeyProvider({Random? random})`

## `lib/features/pairing/base/server_pairing_proof_signer.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/pairing/base/server_pairing_transport.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/pairing/domain/local_pairing_identity.dart`

Layer: `domain`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/pairing/domain/pairing_identity_guard.dart`

Layer: `domain`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/pairing/domain/pairing_runtime_state.dart`

Layer: `domain`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/pairing/domain/peer.dart`

Layer: `domain`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/pairing/domain/server_pairing_models.dart`

Layer: `domain`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/pairing/facade/camera_permission_facade.dart`

Layer: `facade`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/pairing/facade/legacy_pairing_dispatch.dart`

Layer: `facade`; AST sites: 6; broad candidate lines for review: 0.

- L8 | `<top-level>` | provider declaration | `legacyPairingDispatchProvider = Provider<LegacyPairingDispatch>((ref) {return LegacyPairingDispatch(onRequest: (payload, {liveRemoteAddress}) => ref.read(pairingFacadeProvider.notifier).handleIncomingRequest(payload, liveRemoteAddress: liveRemoteAddress), onAck: (payload) => ref.read(pairingFacadeProvider.notifier).handlePairingAck(payload), onDisconnected: (socket) => ref.read(pairingFacadeProvider.notifier).handleSocketDisconnected(socket));})`
- L8 | `legacyPairingDispatchProvider` | composition constructor candidate | `Provider<LegacyPairingDispatch>((ref) {return LegacyPairingDispatch(onRequest: (payload, {liveRemoteAddress}) => ref.read(pairingFacadeProvider.notifier).handleIncomingRequest(payload, liveRemoteAddress: liveRemoteAddress), onAck: (payload) => ref.read(pairingFacadeProvider.notifier).handlePairingAck(payload), onDisconnected: (socket) => ref.read(pairingFacadeProvider.notifier).handleSocketDisconnected(socket));})`
- L9 | `legacyPairingDispatchProvider` | composition constructor candidate | `LegacyPairingDispatch(onRequest: (payload, {liveRemoteAddress}) => ref.read(pairingFacadeProvider.notifier).handleIncomingRequest(payload, liveRemoteAddress: liveRemoteAddress), onAck: (payload) => ref.read(pairingFacadeProvider.notifier).handlePairingAck(payload), onDisconnected: (socket) => ref.read(pairingFacadeProvider.notifier).handleSocketDisconnected(socket))`
- L10 | `legacyPairingDispatchProvider` | provider access or invalidation candidate | `ref.read(pairingFacadeProvider.notifier)`
- L14 | `legacyPairingDispatchProvider` | provider access or invalidation candidate | `ref.read(pairingFacadeProvider.notifier)`
- L15 | `legacyPairingDispatchProvider` | provider access or invalidation candidate | `ref.read(pairingFacadeProvider.notifier)`

## `lib/features/pairing/facade/pairing_facade.dart`

Layer: `facade`; AST sites: 12; broad candidate lines for review: 2.

- L120 | `<top-level>` | provider declaration | `pairingFacadeProvider = StateNotifierProvider<PairingFacade, PairingState>((ref) {return PairingFacade(ref);})`
- L121 | `pairingFacadeProvider` | composition constructor candidate | `StateNotifierProvider<PairingFacade, PairingState>((ref) {return PairingFacade(ref);})`
- L122 | `pairingFacadeProvider` | composition constructor candidate | `PairingFacade(ref)`
- L207 | `PairingFacade.PairingFacade` | provider access or invalidation candidate | `ref.read(syncFacadeProvider.notifier)`
- L216 | `PairingFacade.PairingFacade` | provider access or invalidation candidate | `ref.read(syncFacadeProvider.notifier)`
- L259 | `PairingFacade.sendRequest.localIdentity` | provider access or invalidation candidate | `_ref.read(peerFacadeProvider.notifier)`
- L440 | `PairingFacade.sendRequest` | provider access or invalidation candidate | `_ref.read(peerFacadeProvider.notifier)`
- L682 | `PairingFacade.handleIncomingRequest.peer` | provider access or invalidation candidate | `_ref.read(peerFacadeProvider)`
- L689 | `PairingFacade.handleIncomingRequest.verificationCode` | provider access or invalidation candidate | `_ref.read(peerFacadeProvider.notifier)`
- L738 | `PairingFacade.acceptRequest.localIdentity` | provider access or invalidation candidate | `_ref.read(peerFacadeProvider.notifier)`
- L859 | `PairingFacade.acceptRequest` | provider access or invalidation candidate | `_ref.read(peerFacadeProvider.notifier)`
- L956 | `PairingFacade.reset` | provider access or invalidation candidate | `_ref.read(syncFacadeProvider.notifier)`
- L150 | `PairingFacade` | review: `final Ref _ref;`
- L190 | `PairingFacade.<constructor>` | review: `Ref ref, {`

## `lib/features/pairing/facade/peer_facade.dart`

Layer: `facade`; AST sites: 7; broad candidate lines for review: 2.

- L16 | `<top-level>` | provider declaration | `peerFacadeProvider = StateNotifierProvider<PeerFacade, Peer?>((ref) {return PeerFacade();})`
- L16 | `peerFacadeProvider` | composition constructor candidate | `StateNotifierProvider<PeerFacade, Peer?>((ref) {return PeerFacade();})`
- L17 | `peerFacadeProvider` | composition constructor candidate | `PeerFacade()`
- L80 | `<top-level>` | provider declaration | `pairedPeersProvider = FutureProvider<List<Peer>>((ref) async {ref.watch(peerFacadeProvider); final peers = await PeerDao().getAllPeers(); return peers.where((peer) => peer.publicKey.isNotEmpty).toList();})`
- L80 | `pairedPeersProvider` | composition constructor candidate | `FutureProvider<List<Peer>>((ref) async {ref.watch(peerFacadeProvider); final peers = await PeerDao().getAllPeers(); return peers.where((peer) => peer.publicKey.isNotEmpty).toList();})`
- L83 | `pairedPeersProvider` | provider access or invalidation candidate | `ref.watch(peerFacadeProvider)`
- L84 | `pairedPeersProvider.peers` | composition constructor candidate | `PeerDao()`
- L75 | `<top-level>` | review: `// List of all paired peers (for settings display). Watches peerFacadeProvider so`
- L78 | `<top-level>` | review: `// would show stale data after pairing since FutureProvider doesn't`

## `lib/features/pairing/facade/server_pairing_facade.dart`

Layer: `facade`; AST sites: 4; broad candidate lines for review: 4.

- L345 | `ServerPairingFacade._checkAccount.current` | provider access or invalidation candidate | `tokenStore.read()`
- L363 | `ServerPairingFacade.unpair.saved` | provider access or invalidation candidate | `tokenStore.read()`
- L385 | `ServerPairingFacade._auth.tokens` | provider access or invalidation candidate | `tokenStore.read()`
- L420 | `ServerPairingFacade._clearMatchingTokens.current` | provider access or invalidation candidate | `tokenStore.read()`
- L27 | `GatewayServerPairingDeviceManager` | review: `final ServerPairingIdempotencyKeyProvider _idempotencyKeys;`
- L39 | `ServerPairingFacade.<constructor>` | review: `ServerPairingIdempotencyKeyProvider? idempotencyKeys,`
- L46 | `ServerPairingFacade.<constructor>` | review: `idempotencyKeys ?? SecureServerPairingIdempotencyKeyProvider(),`
- L58 | `ServerPairingFacade` | review: `final ServerPairingIdempotencyKeyProvider _idempotencyKeys;`

## `lib/features/pairing/facade/source_enrollment_pairing_composition_provider.dart`

Layer: `facade`; AST sites: 21; broad candidate lines for review: 0.

- L17 | `<top-level>` | provider declaration | `sourcePairingTokenStoreProvider = Provider<AccountTokenStore>((ref) => ref.read(accountSessionFacadeProvider).tokenStore)`
- L17 | `sourcePairingTokenStoreProvider` | composition constructor candidate | `Provider<AccountTokenStore>((ref) => ref.read(accountSessionFacadeProvider).tokenStore)`
- L18 | `sourcePairingTokenStoreProvider` | provider access or invalidation candidate | `ref.read(accountSessionFacadeProvider)`
- L21 | `<top-level>` | provider declaration | `sourcePairingSessionClearerProvider = Provider<Future<void> Function(AccountTokenSet)>((ref) => (tokens) => ref.read(accountSessionFacadeProvider).clearLocalSessionIfCurrent(tokens))`
- L22 | `sourcePairingSessionClearerProvider` | composition constructor candidate | `Provider<Future<void> Function(AccountTokenSet)>((ref) => (tokens) => ref.read(accountSessionFacadeProvider).clearLocalSessionIfCurrent(tokens))`
- L24 | `sourcePairingSessionClearerProvider` | provider access or invalidation candidate | `ref.read(accountSessionFacadeProvider)`
- L29 | `<top-level>` | provider declaration | `sourcePairingTransportProvider = Provider.autoDispose<AccountHttpTransport>((ref) {final transport = IoAccountHttpTransport(); ref.onDispose(transport.close); return transport;})`
- L31 | `sourcePairingTransportProvider.transport` | composition constructor candidate | `IoAccountHttpTransport()`
- L36 | `<top-level>` | provider declaration | `sourcePairingVaultProvider = Provider.family<DeviceKeyVault, AccountTokenSet>((_, tokens) => DeviceKeyVault(userId: tokens.userId, deviceId: tokens.deviceId))`
- L39 | `sourcePairingVaultProvider` | composition constructor candidate | `DeviceKeyVault(userId: tokens.userId, deviceId: tokens.deviceId)`
- L46 | `<top-level>` | provider declaration | `sourceEnrollmentPairingFacadeProvider = FutureProvider.autoDispose<ServerPairingFacade?>((ref) async {var disposed = false; ref.onDispose(() => disposed = true); final store = ref.watch(sourcePairingTokenStoreProvider); final tokens = await store.read(); if (disposed || tokens == null) return null; final vault = ref.watch(sourcePairingVaultProvider(tokens)); final record = await vault.read(); if (disposed || record == null) return null; final signing = await _activeSigningKey(record); if (disposed) return null; final transport = ref.watch(sourcePairingTransportProvider); final facade = ServerPairingFacade(gateway: HttpServerPairingGateway(_AccountServerPairingTransport(transport)), tokenStore: store, clearSessionIfCurrent: ref.read(sourcePairingSessionClearerProvider), signer: _ActiveEnrollmentProofSigner(signing), comparedPeers: ComparedPeerStore(vault: vault, userId: tokens.userId, deviceId: tokens.deviceId)); final recovery = await facade.recoverComparedPeers(); if (recovery is ServerPairingFailureResult<void>) {throw StateError('Pairing recovery failed: ${recovery.failure.code.name}');} return disposed ? null : facade;})`
- L50 | `sourceEnrollmentPairingFacadeProvider.store` | provider access or invalidation candidate | `ref.watch(sourcePairingTokenStoreProvider)`
- L51 | `sourceEnrollmentPairingFacadeProvider.tokens` | provider access or invalidation candidate | `store.read()`
- L54 | `sourceEnrollmentPairingFacadeProvider.vault` | provider access or invalidation candidate | `ref.watch(sourcePairingVaultProvider(tokens))`
- L55 | `sourceEnrollmentPairingFacadeProvider.record` | provider access or invalidation candidate | `vault.read()`
- L60 | `sourceEnrollmentPairingFacadeProvider.transport` | provider access or invalidation candidate | `ref.watch(sourcePairingTransportProvider)`
- L61 | `sourceEnrollmentPairingFacadeProvider.facade` | composition constructor candidate | `ServerPairingFacade(gateway: HttpServerPairingGateway(_AccountServerPairingTransport(transport)), tokenStore: store, clearSessionIfCurrent: ref.read(sourcePairingSessionClearerProvider), signer: _ActiveEnrollmentProofSigner(signing), comparedPeers: ComparedPeerStore(vault: vault, userId: tokens.userId, deviceId: tokens.deviceId))`
- L62 | `sourceEnrollmentPairingFacadeProvider.facade` | composition constructor candidate | `HttpServerPairingGateway(_AccountServerPairingTransport(transport))`
- L66 | `sourceEnrollmentPairingFacadeProvider.facade` | provider access or invalidation candidate | `ref.read(sourcePairingSessionClearerProvider)`
- L68 | `sourceEnrollmentPairingFacadeProvider.facade` | composition constructor candidate | `ComparedPeerStore(vault: vault, userId: tokens.userId, deviceId: tokens.deviceId)`
- L76 | `sourceEnrollmentPairingFacadeProvider` | composition constructor candidate | `StateError('Pairing recovery failed: ${recovery.failure.code.name}')`

## `lib/features/pairing/service/legacy_pairing_service.dart`

Layer: `service`; AST sites: 14; broad candidate lines for review: 1.

- L8 | `<top-level>` | provider declaration | `legacyPairingServiceProvider = Provider<LegacyPairingService>(LegacyPairingService.new)`
- L8 | `legacyPairingServiceProvider` | composition constructor candidate | `Provider<LegacyPairingService>(LegacyPairingService.new)`
- L9 | `legacyPairingServiceProvider` | composition constructor tear-off candidate | `LegacyPairingService.new`
- L21 | `<top-level>` | provider declaration | `legacyPairingIdentityProvider = FutureProvider.family.autoDispose<LegacyPairingIdentity?, String>((ref, ip) async {ref.watch(peerFacadeProvider); final identity = await ref.read(peerFacadeProvider.notifier).getLocalPairingIdentity(ip: ip); if (identity == null || !identity.isReadyForQr) return null; return LegacyPairingIdentity(qrData: identity.qrData, verificationCode: identity.verificationCode);})`
- L23 | `legacyPairingIdentityProvider` | provider access or invalidation candidate | `ref.watch(peerFacadeProvider)`
- L24 | `legacyPairingIdentityProvider.identity` | provider access or invalidation candidate | `ref.read(peerFacadeProvider.notifier)`
- L28 | `legacyPairingIdentityProvider` | composition constructor candidate | `LegacyPairingIdentity(qrData: identity.qrData, verificationCode: identity.verificationCode)`
- L40 | `LegacyPairingService.selectRole` | provider access or invalidation candidate | `_ref.read(peerFacadeProvider.notifier)`
- L41 | `LegacyPairingService.selectRole` | provider access or invalidation candidate | `_ref.read(syncFacadeProvider.notifier).refresh()`
- L41 | `LegacyPairingService.selectRole` | provider access or invalidation candidate | `_ref.read(syncFacadeProvider.notifier)`
- L45 | `LegacyPairingService.accept.ip` | provider access or invalidation candidate | `_ref.read(connection.connectionStatusProvider)`
- L46 | `LegacyPairingService.accept.accepted` | provider access or invalidation candidate | `_ref.read(pairingFacadeProvider.notifier)`
- L50 | `LegacyPairingService.accept` | provider access or invalidation candidate | `_ref.read(syncFacadeProvider.notifier).refresh()`
- L50 | `LegacyPairingService.accept` | provider access or invalidation candidate | `_ref.read(syncFacadeProvider.notifier)`
- L37 | `LegacyPairingService` | review: `final Ref _ref;`

## `lib/features/pairing/ui/approved_pairing_flow.dart`

Layer: `ui`; AST sites: 5; broad candidate lines for review: 0.

- L158 | `_ApprovedPairingFlowState._refreshCamera.controller` | provider access or invalidation candidate | `ref.read(cameraPermissionControllerProvider)`
- L159 | `_ApprovedPairingFlowState._refreshCamera` | provider access or invalidation candidate | `controller.refresh()`
- L183 | `_ApprovedPairingFlowState._cameraFailed` | provider access or invalidation candidate | `ref.read(cameraPermissionControllerProvider).refresh()`
- L183 | `_ApprovedPairingFlowState._cameraFailed` | provider access or invalidation candidate | `ref.read(cameraPermissionControllerProvider)`
- L191 | `_ApprovedPairingFlowState.build.camera` | provider access or invalidation candidate | `ref.watch(cameraPermissionControllerProvider)`

## `lib/features/pairing/ui/pairing_flow_screens.dart`

Layer: `ui`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/pairing/ui/source_self_unpair_route.dart`

Layer: `ui`; AST sites: 4; broad candidate lines for review: 0.

- L23 | `_SourceSelfUnpairRouteState._clearPasswordAfterFrame` | provider access or invalidation candidate | `ref.read(sourceSelfUnpairControllerProvider)`
- L36 | `_SourceSelfUnpairRouteState._back.controller` | provider access or invalidation candidate | `ref.read(sourceSelfUnpairControllerProvider)`
- L53 | `_SourceSelfUnpairRouteState.build` | provider access or invalidation candidate | `ref.listen(sourceSelfUnpairControllerProvider, (previous, controller) {final state = controller.state; if ((previous != null && !identical(previous, controller)) || state.success || state.invalidated || state.error == SourceSelfUnpairError.cleanup) {_clearPasswordAfterFrame(controller);}})`
- L62 | `_SourceSelfUnpairRouteState.build.controller` | provider access or invalidation candidate | `ref.watch(sourceSelfUnpairControllerProvider)`

## `lib/features/pairing/ui_service/camera_permission_controller.dart`

Layer: `ui_service`; AST sites: 8; broad candidate lines for review: 0.

- L8 | `<top-level>` | provider declaration | `cameraPermissionFacadeProvider = Provider<CameraPermissionFacade>((ref) => const CameraPermissionFacade(SystemCameraPermissionGateway()))`
- L8 | `cameraPermissionFacadeProvider` | composition constructor candidate | `Provider<CameraPermissionFacade>((ref) => const CameraPermissionFacade(SystemCameraPermissionGateway()))`
- L9 | `cameraPermissionFacadeProvider` | composition constructor candidate | `const CameraPermissionFacade(SystemCameraPermissionGateway())`
- L9 | `cameraPermissionFacadeProvider` | composition constructor candidate | `SystemCameraPermissionGateway()`
- L12 | `<top-level>` | provider declaration | `cameraPermissionControllerProvider = ChangeNotifierProvider.autoDispose<CameraPermissionController>((ref) => CameraPermissionController(ref.read(cameraPermissionFacadeProvider)))`
- L15 | `cameraPermissionControllerProvider` | composition constructor candidate | `CameraPermissionController(ref.read(cameraPermissionFacadeProvider))`
- L15 | `cameraPermissionControllerProvider` | provider access or invalidation candidate | `ref.read(cameraPermissionFacadeProvider)`
- L64 | `CameraPermissionController._finishRead` | provider access or invalidation candidate | `refresh()`

## `lib/features/pairing/ui_service/pairing_controller.dart`

Layer: `ui_service`; AST sites: 7; broad candidate lines for review: 1.

- L5 | `<top-level>` | provider declaration | `pairingControllerProvider = Provider<PairingController>((ref) {return PairingController(ref);})`
- L5 | `pairingControllerProvider` | composition constructor candidate | `Provider<PairingController>((ref) {return PairingController(ref);})`
- L6 | `pairingControllerProvider` | composition constructor candidate | `PairingController(ref)`
- L18 | `<top-level>` | provider declaration | `localPairingIdentityProvider = FutureProvider.family.autoDispose<LocalPairingIdentityView?, String>((ref, localIp) async {final identity = await ref.watch(legacyPairingIdentityProvider(localIp).future); if (identity == null) return null; return LocalPairingIdentityView(qrData: identity.qrData, verificationCode: identity.verificationCode);})`
- L20 | `localPairingIdentityProvider.identity` | provider access or invalidation candidate | `ref.watch(legacyPairingIdentityProvider(localIp).future)`
- L24 | `localPairingIdentityProvider` | composition constructor candidate | `LocalPairingIdentityView(qrData: identity.qrData, verificationCode: identity.verificationCode)`
- L42 | `PairingController.acceptPairingRequest` | provider access or invalidation candidate | `_ref.read(legacyPairingServiceProvider)`
- L33 | `PairingController` | review: `final Ref _ref;`

## `lib/features/pairing/ui_service/pairing_flow_presenter.dart`

Layer: `ui_service`; AST sites: 3; broad candidate lines for review: 0.

- L82 | `PairingFlowPresenter.start` | provider access or invalidation candidate | `refresh()`
- L317 | `PairingFlowPresenter.refresh` | provider access or invalidation candidate | `_controller.refresh()`
- L357 | `PairingFlowPresenter.retry` | provider access or invalidation candidate | `_controller.refresh()`

## `lib/features/pairing/ui_service/role_selection_controller.dart`

Layer: `ui_service`; AST sites: 4; broad candidate lines for review: 1.

- L4 | `<top-level>` | provider declaration | `roleSelectionControllerProvider = Provider<RoleSelectionController>((ref) {return RoleSelectionController(ref);})`
- L4 | `roleSelectionControllerProvider` | composition constructor candidate | `Provider<RoleSelectionController>((ref) {return RoleSelectionController(ref);})`
- L7 | `roleSelectionControllerProvider` | composition constructor candidate | `RoleSelectionController(ref)`
- L18 | `RoleSelectionController.selectRole` | provider access or invalidation candidate | `_ref.read(legacyPairingServiceProvider)`
- L13 | `RoleSelectionController` | review: `final Ref _ref;`

## `lib/features/pairing/ui_service/server_pairing_controller.dart`

Layer: `ui_service`; AST sites: 1; broad candidate lines for review: 0.

- L105 | `ServerPairingController.refresh` | provider access or invalidation candidate | `_facade.refresh(transaction)`

## `lib/features/pairing/ui_service/source_enrollment_pairing_provider.dart`

Layer: `ui_service`; AST sites: 11; broad candidate lines for review: 1.

- L9 | `<top-level>` | provider declaration | `sourceEnrollmentPairingPresenterProvider = FutureProvider.autoDispose<PairingFlowPresenter?>((ref) async {final facade = await ref.watch(sourceEnrollmentPairingFacadeProvider.future); if (facade == null) return null; final presenter = PairingFlowPresenter(isMain: false, controller: ServerPairingController(facade, resumeRole: ServerPairingRole.source)); ref.onDispose(presenter.dispose); return presenter;})`
- L11 | `sourceEnrollmentPairingPresenterProvider.facade` | provider access or invalidation candidate | `ref.watch(sourceEnrollmentPairingFacadeProvider.future)`
- L15 | `sourceEnrollmentPairingPresenterProvider.presenter` | composition constructor candidate | `PairingFlowPresenter(isMain: false, controller: ServerPairingController(facade, resumeRole: ServerPairingRole.source))`
- L17 | `sourceEnrollmentPairingPresenterProvider.presenter` | composition constructor candidate | `ServerPairingController(facade, resumeRole: ServerPairingRole.source)`
- L27 | `<top-level>` | provider declaration | `mainPairingPresenterProvider = FutureProvider.autoDispose<PairingFlowPresenter?>((ref) async {final facade = await ref.watch(sourceEnrollmentPairingFacadeProvider.future); if (facade == null) return null; final presenter = PairingFlowPresenter(isMain: true, controller: ServerPairingController(facade, resumeRole: ServerPairingRole.main)); ref.onDispose(presenter.dispose); return presenter;})`
- L29 | `mainPairingPresenterProvider.facade` | provider access or invalidation candidate | `ref.watch(sourceEnrollmentPairingFacadeProvider.future)`
- L33 | `mainPairingPresenterProvider.presenter` | composition constructor candidate | `PairingFlowPresenter(isMain: true, controller: ServerPairingController(facade, resumeRole: ServerPairingRole.main))`
- L35 | `mainPairingPresenterProvider.presenter` | composition constructor candidate | `ServerPairingController(facade, resumeRole: ServerPairingRole.main)`
- L47 | `retryPairingPresenter` | provider access or invalidation candidate | `ref.invalidate(sourceEnrollmentPairingFacadeProvider)`
- L49 | `retryPairingPresenter` | provider access or invalidation candidate | `ref.invalidate(mainPairingPresenterProvider)`
- L51 | `retryPairingPresenter` | provider access or invalidation candidate | `ref.invalidate(sourceEnrollmentPairingPresenterProvider)`
- L46 | `retryPairingPresenter` | review: `void retryPairingPresenter(WidgetRef ref, {required bool isMain}) {`

## `lib/features/pairing/ui_service/source_role_activation_controller.dart`

Layer: `ui_service`; AST sites: 4; broad candidate lines for review: 0.

- L26 | `<top-level>` | provider declaration | `sourceRoleActivationControllerProvider = Provider<SourceRoleActivator>((ref) => SourceRoleActivationController(ref.read(legacyPairingServiceProvider)))`
- L26 | `sourceRoleActivationControllerProvider` | composition constructor candidate | `Provider<SourceRoleActivator>((ref) => SourceRoleActivationController(ref.read(legacyPairingServiceProvider)))`
- L28 | `sourceRoleActivationControllerProvider` | composition constructor candidate | `SourceRoleActivationController(ref.read(legacyPairingServiceProvider))`
- L28 | `sourceRoleActivationControllerProvider` | provider access or invalidation candidate | `ref.read(legacyPairingServiceProvider)`

## `lib/features/permissions/facade/permission_status_facade.dart`

Layer: `facade`; AST sites: 4; broad candidate lines for review: 0.

- L127 | `<top-level>` | provider declaration | `permissionStatusFacadeProvider = Provider<PermissionStatusFacade>((ref) => const PermissionStatusFacade(SystemPermissionStatusGateway()))`
- L127 | `permissionStatusFacadeProvider` | composition constructor candidate | `Provider<PermissionStatusFacade>((ref) => const PermissionStatusFacade(SystemPermissionStatusGateway()))`
- L128 | `permissionStatusFacadeProvider` | composition constructor candidate | `const PermissionStatusFacade(SystemPermissionStatusGateway())`
- L128 | `permissionStatusFacadeProvider` | composition constructor candidate | `SystemPermissionStatusGateway()`

## `lib/features/permissions/service/source_purpose_consent_service.dart`

Layer: `service`; AST sites: 10; broad candidate lines for review: 0.

- L58 | `<top-level>` | provider declaration | `sourcePurposeConsentServiceProvider = Provider<SourcePurposeConsentService>((ref) {final account = ref.watch(accountSessionFacadeProvider); final service = SourcePurposeConsentService((purpose) async {final tokens = await account.tokenStore.read(); if (tokens == null) return null; final fence = await account.captureAuthenticatedSession(userId: tokens.userId, deviceId: tokens.deviceId); if (fence == null) return null; final permissions = await ref.read(permissionStatusFacadeProvider).check(false); final kind = switch (purpose) {SourcePurpose.callObservation || SourcePurpose.callReject => PermissionKind.calls, SourcePurpose.smsObservation || SourcePurpose.smsReply => PermissionKind.sms}; if (permissions[kind] != PermissionState.granted) return null; final devices = await account.listDevices(); if (devices is! AccountSuccess<List<AccountDevice>>) return null; final sources = devices.value.where((d) => d.deviceId == tokens.deviceId && d.role == 'SOURCE' && d.status == 'ACTIVE').toList(); final mains = devices.value.where((d) => d.role == 'MAIN' && d.status == 'ACTIVE').toList(); if (sources.length != 1 || mains.length != 1) return null; final keys = await ref.read(keyLifecycleFacadeProvider.future); if (keys == null || keys.userId != tokens.userId || keys.deviceId != tokens.deviceId) {return null;} await keys.trustedPeerKey(mains.single.deviceId); final current = await account.tokenStore.read(); if (current == null || current.userId != tokens.userId || current.deviceId != tokens.deviceId || current.accessToken != tokens.accessToken || current.refreshToken != tokens.refreshToken || !await account.authenticatedSessionCurrent(fence)) {return null;} return PurposeScope(tokens.userId, tokens.deviceId, mains.single.deviceId, sha256.convert(utf8.encode(jsonEncode([tokens.accessToken, tokens.refreshToken]))).toString(), sessionCurrent: () => account.authenticatedSessionInMemoryCurrent(fence));}); final subscription = account.sessionChanges.listen((_) => service.withdrawAll()); ref.onDispose(() {subscription.cancel(); service.dispose();}); return service;})`
- L59 | `sourcePurposeConsentServiceProvider` | composition constructor candidate | `Provider<SourcePurposeConsentService>((ref) {final account = ref.watch(accountSessionFacadeProvider); final service = SourcePurposeConsentService((purpose) async {final tokens = await account.tokenStore.read(); if (tokens == null) return null; final fence = await account.captureAuthenticatedSession(userId: tokens.userId, deviceId: tokens.deviceId); if (fence == null) return null; final permissions = await ref.read(permissionStatusFacadeProvider).check(false); final kind = switch (purpose) {SourcePurpose.callObservation || SourcePurpose.callReject => PermissionKind.calls, SourcePurpose.smsObservation || SourcePurpose.smsReply => PermissionKind.sms}; if (permissions[kind] != PermissionState.granted) return null; final devices = await account.listDevices(); if (devices is! AccountSuccess<List<AccountDevice>>) return null; final sources = devices.value.where((d) => d.deviceId == tokens.deviceId && d.role == 'SOURCE' && d.status == 'ACTIVE').toList(); final mains = devices.value.where((d) => d.role == 'MAIN' && d.status == 'ACTIVE').toList(); if (sources.length != 1 || mains.length != 1) return null; final keys = await ref.read(keyLifecycleFacadeProvider.future); if (keys == null || keys.userId != tokens.userId || keys.deviceId != tokens.deviceId) {return null;} await keys.trustedPeerKey(mains.single.deviceId); final current = await account.tokenStore.read(); if (current == null || current.userId != tokens.userId || current.deviceId != tokens.deviceId || current.accessToken != tokens.accessToken || current.refreshToken != tokens.refreshToken || !await account.authenticatedSessionCurrent(fence)) {return null;} return PurposeScope(tokens.userId, tokens.deviceId, mains.single.deviceId, sha256.convert(utf8.encode(jsonEncode([tokens.accessToken, tokens.refreshToken]))).toString(), sessionCurrent: () => account.authenticatedSessionInMemoryCurrent(fence));}); final subscription = account.sessionChanges.listen((_) => service.withdrawAll()); ref.onDispose(() {subscription.cancel(); service.dispose();}); return service;})`
- L60 | `sourcePurposeConsentServiceProvider.account` | provider access or invalidation candidate | `ref.watch(accountSessionFacadeProvider)`
- L61 | `sourcePurposeConsentServiceProvider.service` | composition constructor candidate | `SourcePurposeConsentService((purpose) async {final tokens = await account.tokenStore.read(); if (tokens == null) return null; final fence = await account.captureAuthenticatedSession(userId: tokens.userId, deviceId: tokens.deviceId); if (fence == null) return null; final permissions = await ref.read(permissionStatusFacadeProvider).check(false); final kind = switch (purpose) {SourcePurpose.callObservation || SourcePurpose.callReject => PermissionKind.calls, SourcePurpose.smsObservation || SourcePurpose.smsReply => PermissionKind.sms}; if (permissions[kind] != PermissionState.granted) return null; final devices = await account.listDevices(); if (devices is! AccountSuccess<List<AccountDevice>>) return null; final sources = devices.value.where((d) => d.deviceId == tokens.deviceId && d.role == 'SOURCE' && d.status == 'ACTIVE').toList(); final mains = devices.value.where((d) => d.role == 'MAIN' && d.status == 'ACTIVE').toList(); if (sources.length != 1 || mains.length != 1) return null; final keys = await ref.read(keyLifecycleFacadeProvider.future); if (keys == null || keys.userId != tokens.userId || keys.deviceId != tokens.deviceId) {return null;} await keys.trustedPeerKey(mains.single.deviceId); final current = await account.tokenStore.read(); if (current == null || current.userId != tokens.userId || current.deviceId != tokens.deviceId || current.accessToken != tokens.accessToken || current.refreshToken != tokens.refreshToken || !await account.authenticatedSessionCurrent(fence)) {return null;} return PurposeScope(tokens.userId, tokens.deviceId, mains.single.deviceId, sha256.convert(utf8.encode(jsonEncode([tokens.accessToken, tokens.refreshToken]))).toString(), sessionCurrent: () => account.authenticatedSessionInMemoryCurrent(fence));})`
- L62 | `sourcePurposeConsentServiceProvider.service.tokens` | provider access or invalidation candidate | `account.tokenStore.read()`
- L69 | `sourcePurposeConsentServiceProvider.service.permissions` | provider access or invalidation candidate | `ref.read(permissionStatusFacadeProvider)`
- L93 | `sourcePurposeConsentServiceProvider.service.keys` | provider access or invalidation candidate | `ref.read(keyLifecycleFacadeProvider.future)`
- L100 | `sourcePurposeConsentServiceProvider.service.current` | provider access or invalidation candidate | `account.tokenStore.read()`
- L109 | `sourcePurposeConsentServiceProvider.service` | composition constructor candidate | `PurposeScope(tokens.userId, tokens.deviceId, mains.single.deviceId, sha256.convert(utf8.encode(jsonEncode([tokens.accessToken, tokens.refreshToken]))).toString(), sessionCurrent: () => account.authenticatedSessionInMemoryCurrent(fence))`
- L124 | `sourcePurposeConsentServiceProvider.subscription` | provider access or invalidation candidate | `account.sessionChanges.listen((_) => service.withdrawAll())`

## `lib/features/permissions/ui/main_notification_onboarding_route.dart`

Layer: `ui`; AST sites: 3; broad candidate lines for review: 0.

- L29 | `_MainNotificationOnboardingRouteState.initState` | provider access or invalidation candidate | `ref.read(mainNotificationOnboardingControllerProvider)`
- L44 | `_MainNotificationOnboardingRouteState.didChangeAppLifecycleState` | provider access or invalidation candidate | `ref.read(mainNotificationOnboardingControllerProvider)`
- L50 | `_MainNotificationOnboardingRouteState.build.controller` | provider access or invalidation candidate | `ref.watch(mainNotificationOnboardingControllerProvider)`

## `lib/features/permissions/ui/permission_screens.dart`

Layer: `ui`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/permissions/ui/role_permissions_route.dart`

Layer: `ui`; AST sites: 16; broad candidate lines for review: 0.

- L31 | `_RolePermissionsRouteState.initState` | provider access or invalidation candidate | `ref.read(sourcePurposeConsentControllerProvider).refresh()`
- L31 | `_RolePermissionsRouteState.initState` | provider access or invalidation candidate | `ref.read(sourcePurposeConsentControllerProvider)`
- L55 | `_RolePermissionsRouteState._refresh` | provider access or invalidation candidate | `ref.invalidate(permissionStatusProvider(widget.isMain))`
- L57 | `_RolePermissionsRouteState._refresh` | provider access or invalidation candidate | `ref.read(sourcePurposeConsentControllerProvider).refresh()`
- L57 | `_RolePermissionsRouteState._refresh` | provider access or invalidation candidate | `ref.read(sourcePurposeConsentControllerProvider)`
- L58 | `_RolePermissionsRouteState._refresh` | provider access or invalidation candidate | `ref.invalidate(sourceSmsTransportControllerProvider)`
- L65 | `_RolePermissionsRouteState._request` | provider access or invalidation candidate | `ref.read(permissionActionsProvider)`
- L77 | `_RolePermissionsRouteState._requestSource.result` | provider access or invalidation candidate | `ref.read(permissionActionsProvider)`
- L98 | `_RolePermissionsRouteState._settings.actions` | provider access or invalidation candidate | `ref.read(permissionActionsProvider)`
- L209 | `_RolePermissionsRouteState.build.status` | provider access or invalidation candidate | `ref.watch(permissionStatusProvider(widget.isMain))`
- L301 | `_RolePermissionsRouteState.build` | provider access or invalidation candidate | `ref.watch(sourceSmsPreRecordWarningProvider)`
- L312 | `_RolePermissionsRouteState.build` | provider access or invalidation candidate | `ref.watch(sourceSmsOutcomeUnconfirmedProvider)`
- L325 | `_RolePermissionsRouteState.build` | provider access or invalidation candidate | `ref.watch(sourceSmsTransportControllerProvider)`
- L383 | `_RolePermissionsRouteState.build` | provider access or invalidation candidate | `ref.read(sourceSmsTransportSelectionProvider)`
- L422 | `_RolePermissionsRouteState.build` | provider access or invalidation candidate | `ref.watch(sourcePurposeConsentControllerProvider)`
- L438 | `_RolePermissionsRouteState.build.consent` | provider access or invalidation candidate | `ref.watch(sourcePurposeConsentControllerProvider)`

## `lib/features/permissions/ui/source_permission_onboarding_route.dart`

Layer: `ui`; AST sites: 12; broad candidate lines for review: 0.

- L57 | `_SourcePermissionOnboardingRouteState.didChangeAppLifecycleState` | provider access or invalidation candidate | `ref.invalidate(permissionStatusProvider(false))`
- L58 | `_SourcePermissionOnboardingRouteState.didChangeAppLifecycleState` | provider access or invalidation candidate | `ref.invalidate(reliabilityStatusProvider)`
- L86 | `_SourcePermissionOnboardingRouteState._act.actions` | provider access or invalidation candidate | `ref.read(permissionActionsProvider)`
- L89 | `_SourcePermissionOnboardingRouteState._act.current` | provider access or invalidation candidate | `ref.read(reliabilityStatusProvider)`
- L93 | `_SourcePermissionOnboardingRouteState._act.controller` | provider access or invalidation candidate | `ref.read(settingsControllerProvider)`
- L101 | `_SourcePermissionOnboardingRouteState._act.result` | provider access or invalidation candidate | `ref.read(settingsControllerProvider)`
- L123 | `_SourcePermissionOnboardingRouteState._act._` | provider access or invalidation candidate | `ref.refresh(permissionStatusProvider(false).future)`
- L125 | `_SourcePermissionOnboardingRouteState._act` | provider access or invalidation candidate | `ref.invalidate(reliabilityStatusProvider)`
- L137 | `_SourcePermissionOnboardingRouteState._act` | provider access or invalidation candidate | `ref.invalidate(permissionStatusProvider(false))`
- L138 | `_SourcePermissionOnboardingRouteState._act` | provider access or invalidation candidate | `ref.invalidate(reliabilityStatusProvider)`
- L176 | `_SourcePermissionOnboardingRouteState.build.result` | provider access or invalidation candidate | `ref.watch(permissionStatusProvider(false))`
- L179 | `_SourcePermissionOnboardingRouteState.build.reliability` | provider access or invalidation candidate | `ref.watch(reliabilityStatusProvider)`

## `lib/features/permissions/ui_service/main_notification_onboarding_controller.dart`

Layer: `ui_service`; AST sites: 3; broad candidate lines for review: 0.

- L5 | `<top-level>` | provider declaration | `mainNotificationOnboardingControllerProvider = ChangeNotifierProvider.autoDispose<MainNotificationOnboardingController>((ref) => MainNotificationOnboardingController(ref.read(permissionStatusFacadeProvider)))`
- L7 | `mainNotificationOnboardingControllerProvider` | composition constructor candidate | `MainNotificationOnboardingController(ref.read(permissionStatusFacadeProvider))`
- L8 | `mainNotificationOnboardingControllerProvider` | provider access or invalidation candidate | `ref.read(permissionStatusFacadeProvider)`

## `lib/features/permissions/ui_service/permission_status_controller.dart`

Layer: `ui_service`; AST sites: 6; broad candidate lines for review: 1.

- L11 | `<top-level>` | provider declaration | `permissionStatusProvider = FutureProvider.autoDispose.family<Map<PermissionKind, PermissionState>, bool>((ref, isMain) => ref.read(permissionStatusFacadeProvider).check(isMain))`
- L13 | `permissionStatusProvider` | provider access or invalidation candidate | `ref.read(permissionStatusFacadeProvider)`
- L16 | `<top-level>` | provider declaration | `permissionActionsProvider = Provider<PermissionActions>((ref) => PermissionActions(ref.read(permissionStatusFacadeProvider)))`
- L16 | `permissionActionsProvider` | composition constructor candidate | `Provider<PermissionActions>((ref) => PermissionActions(ref.read(permissionStatusFacadeProvider)))`
- L17 | `permissionActionsProvider` | composition constructor candidate | `PermissionActions(ref.read(permissionStatusFacadeProvider))`
- L17 | `permissionActionsProvider` | provider access or invalidation candidate | `ref.read(permissionStatusFacadeProvider)`
- L9 | `<top-level>` | review: `permissionStatusFacadeProvider;`

## `lib/features/permissions/ui_service/source_purpose_consent_controller.dart`

Layer: `ui_service`; AST sites: 5; broad candidate lines for review: 0.

- L15 | `<top-level>` | provider declaration | `sourcePurposeConsentControllerProvider = ChangeNotifierProvider<SourcePurposeConsentController>((ref) => SourcePurposeConsentController(ref.read(service.sourcePurposeConsentServiceProvider)))`
- L16 | `sourcePurposeConsentControllerProvider` | composition constructor candidate | `ChangeNotifierProvider<SourcePurposeConsentController>((ref) => SourcePurposeConsentController(ref.read(service.sourcePurposeConsentServiceProvider)))`
- L17 | `sourcePurposeConsentControllerProvider` | composition constructor candidate | `SourcePurposeConsentController(ref.read(service.sourcePurposeConsentServiceProvider))`
- L18 | `sourcePurposeConsentControllerProvider` | provider access or invalidation candidate | `ref.read(service.sourcePurposeConsentServiceProvider)`
- L24 | `SourcePurposeConsentController.SourcePurposeConsentController` | provider access or invalidation candidate | `_service.changes.listen((_) => notifyListeners())`

## `lib/features/permissions/ui_service/source_sms_transport_controller.dart`

Layer: `ui_service`; AST sites: 17; broad candidate lines for review: 0.

- L10 | `<top-level>` | provider declaration | `sourceSmsTransportControllerProvider = FutureProvider<SourceSmsTransport?>((ref) async {final service = ref.read(sourceSmsTransportServiceProvider); final subscription = service.sessionChanges.listen((_) {ref.invalidateSelf();}); ref.onDispose(subscription.cancel); return service.read();})`
- L11 | `sourceSmsTransportControllerProvider` | composition constructor candidate | `FutureProvider<SourceSmsTransport?>((ref) async {final service = ref.read(sourceSmsTransportServiceProvider); final subscription = service.sessionChanges.listen((_) {ref.invalidateSelf();}); ref.onDispose(subscription.cancel); return service.read();})`
- L12 | `sourceSmsTransportControllerProvider.service` | provider access or invalidation candidate | `ref.read(sourceSmsTransportServiceProvider)`
- L13 | `sourceSmsTransportControllerProvider.subscription` | provider access or invalidation candidate | `service.sessionChanges.listen((_) {ref.invalidateSelf();})`
- L17 | `sourceSmsTransportControllerProvider` | provider access or invalidation candidate | `service.read()`
- L20 | `<top-level>` | provider declaration | `sourceSmsTransportSelectionProvider = Provider<Future<void> Function(SourceSmsTransport)>((ref) {return (value) async {try {await ref.read(sourceSmsTransportServiceProvider).select(value);} finally {ref.invalidate(sourceSmsTransportControllerProvider);}};})`
- L21 | `sourceSmsTransportSelectionProvider` | composition constructor candidate | `Provider<Future<void> Function(SourceSmsTransport)>((ref) {return (value) async {try {await ref.read(sourceSmsTransportServiceProvider).select(value);} finally {ref.invalidate(sourceSmsTransportControllerProvider);}};})`
- L24 | `sourceSmsTransportSelectionProvider` | provider access or invalidation candidate | `ref.read(sourceSmsTransportServiceProvider)`
- L26 | `sourceSmsTransportSelectionProvider` | provider access or invalidation candidate | `ref.invalidate(sourceSmsTransportControllerProvider)`
- L31 | `<top-level>` | provider declaration | `sourceSmsPreRecordWarningProvider = StreamProvider<bool>((ref) {final ingress = ref.read(foregroundSmsIngressServiceProvider); return Stream.multi((controller) {final subscription = ingress.statusChanges.listen(controller.add); controller.add(ingress.preRecordUnavailable); controller.onCancel = subscription.cancel;});})`
- L31 | `sourceSmsPreRecordWarningProvider` | composition constructor candidate | `StreamProvider<bool>((ref) {final ingress = ref.read(foregroundSmsIngressServiceProvider); return Stream.multi((controller) {final subscription = ingress.statusChanges.listen(controller.add); controller.add(ingress.preRecordUnavailable); controller.onCancel = subscription.cancel;});})`
- L32 | `sourceSmsPreRecordWarningProvider.ingress` | provider access or invalidation candidate | `ref.read(foregroundSmsIngressServiceProvider)`
- L34 | `sourceSmsPreRecordWarningProvider.subscription` | provider access or invalidation candidate | `ingress.statusChanges.listen(controller.add)`
- L40 | `<top-level>` | provider declaration | `sourceSmsOutcomeUnconfirmedProvider = StreamProvider<bool>((ref) {final ingress = ref.read(foregroundSmsIngressServiceProvider); return Stream.multi((controller) {final subscription = ingress.outcomeChanges.listen(controller.add); controller.add(ingress.outcomeUnconfirmed); controller.onCancel = subscription.cancel;});})`
- L40 | `sourceSmsOutcomeUnconfirmedProvider` | composition constructor candidate | `StreamProvider<bool>((ref) {final ingress = ref.read(foregroundSmsIngressServiceProvider); return Stream.multi((controller) {final subscription = ingress.outcomeChanges.listen(controller.add); controller.add(ingress.outcomeUnconfirmed); controller.onCancel = subscription.cancel;});})`
- L41 | `sourceSmsOutcomeUnconfirmedProvider.ingress` | provider access or invalidation candidate | `ref.read(foregroundSmsIngressServiceProvider)`
- L43 | `sourceSmsOutcomeUnconfirmedProvider.subscription` | provider access or invalidation candidate | `ingress.outcomeChanges.listen(controller.add)`

## `lib/features/settings/base/appearance_preference_store.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/settings/base/notification_preference_store.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/settings/base/release_information_adapter.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/settings/facade/appearance_preference_facade.dart`

Layer: `facade`; AST sites: 1; broad candidate lines for review: 0.

- L12 | `AppearancePreferenceFacade.read` | provider access or invalidation candidate | `_store.read()`

## `lib/features/settings/facade/diagnostics_facade.dart`

Layer: `facade`; AST sites: 6; broad candidate lines for review: 1.

- L31 | `<top-level>` | provider declaration | `diagnosticsFacadeProvider = StateNotifierProvider<DiagnosticsFacade, List<TestRunRecord>>((ref) {return DiagnosticsFacade(ref);})`
- L32 | `diagnosticsFacadeProvider` | composition constructor candidate | `StateNotifierProvider<DiagnosticsFacade, List<TestRunRecord>>((ref) {return DiagnosticsFacade(ref);})`
- L33 | `diagnosticsFacadeProvider` | composition constructor candidate | `DiagnosticsFacade(ref)`
- L53 | `DiagnosticsFacade.runTests.callSent` | provider access or invalidation candidate | `_ref.read(callFacadeProvider.notifier)`
- L61 | `DiagnosticsFacade.runTests.smsSent` | provider access or invalidation candidate | `_ref.read(smsFacadeProvider.notifier)`
- L66 | `DiagnosticsFacade.runTests.notificationSent` | provider access or invalidation candidate | `_ref.read(notificationFacadeProvider.notifier)`
- L42 | `DiagnosticsFacade` | review: `final Ref _ref;`

## `lib/features/settings/facade/history_change_signal.dart`

Layer: `facade`; AST sites: 2; broad candidate lines for review: 0.

- L4 | `<top-level>` | provider declaration | `historyChangeSignalProvider = StateProvider<int>((ref) => 0)`
- L4 | `historyChangeSignalProvider` | composition constructor candidate | `StateProvider<int>((ref) => 0)`

## `lib/features/settings/facade/local_history_facade.dart`

Layer: `facade`; AST sites: 12; broad candidate lines for review: 0.

- L12 | `<top-level>` | provider declaration | `localHistoryFacadeProvider = Provider<LocalHistoryFacade>((ref) {return LocalHistoryFacade(dao: SyncPersistenceDao(), tokenStore: ref.read(accountSessionFacadeProvider).tokenStore, onChanged: () async {ref.read(historyChangeSignalProvider.notifier).state++; final reloads = <Future<void>>[]; if (ref.exists(callFacadeProvider)) {reloads.add(ref.read(callFacadeProvider.notifier).load());} if (ref.exists(smsFacadeProvider)) {reloads.add(ref.read(smsFacadeProvider.notifier).load());} if (ref.exists(notificationFacadeProvider)) {reloads.add(ref.read(notificationFacadeProvider.notifier).load());} await Future.wait(reloads);});})`
- L12 | `localHistoryFacadeProvider` | composition constructor candidate | `Provider<LocalHistoryFacade>((ref) {return LocalHistoryFacade(dao: SyncPersistenceDao(), tokenStore: ref.read(accountSessionFacadeProvider).tokenStore, onChanged: () async {ref.read(historyChangeSignalProvider.notifier).state++; final reloads = <Future<void>>[]; if (ref.exists(callFacadeProvider)) {reloads.add(ref.read(callFacadeProvider.notifier).load());} if (ref.exists(smsFacadeProvider)) {reloads.add(ref.read(smsFacadeProvider.notifier).load());} if (ref.exists(notificationFacadeProvider)) {reloads.add(ref.read(notificationFacadeProvider.notifier).load());} await Future.wait(reloads);});})`
- L13 | `localHistoryFacadeProvider` | composition constructor candidate | `LocalHistoryFacade(dao: SyncPersistenceDao(), tokenStore: ref.read(accountSessionFacadeProvider).tokenStore, onChanged: () async {ref.read(historyChangeSignalProvider.notifier).state++; final reloads = <Future<void>>[]; if (ref.exists(callFacadeProvider)) {reloads.add(ref.read(callFacadeProvider.notifier).load());} if (ref.exists(smsFacadeProvider)) {reloads.add(ref.read(smsFacadeProvider.notifier).load());} if (ref.exists(notificationFacadeProvider)) {reloads.add(ref.read(notificationFacadeProvider.notifier).load());} await Future.wait(reloads);})`
- L14 | `localHistoryFacadeProvider` | composition constructor candidate | `SyncPersistenceDao()`
- L15 | `localHistoryFacadeProvider` | provider access or invalidation candidate | `ref.read(accountSessionFacadeProvider)`
- L17 | `localHistoryFacadeProvider` | provider access or invalidation candidate | `ref.read(historyChangeSignalProvider.notifier)`
- L20 | `localHistoryFacadeProvider` | provider access or invalidation candidate | `ref.read(callFacadeProvider.notifier)`
- L23 | `localHistoryFacadeProvider` | provider access or invalidation candidate | `ref.read(smsFacadeProvider.notifier)`
- L26 | `localHistoryFacadeProvider` | provider access or invalidation candidate | `ref.read(notificationFacadeProvider.notifier)`
- L45 | `LocalHistoryFacade._session` | provider access or invalidation candidate | `_tokenStore.read()`
- L48 | `LocalHistoryFacade._check.current` | provider access or invalidation candidate | `_tokenStore.read()`
- L110 | `LocalHistoryFacade.sweep.session` | provider access or invalidation candidate | `_tokenStore.read()`

## `lib/features/settings/facade/local_storage_facade.dart`

Layer: `facade`; AST sites: 3; broad candidate lines for review: 0.

- L6 | `<top-level>` | provider declaration | `localStorageFacadeProvider = Provider<LocalStorageFacade>((ref) => LocalStorageFacade())`
- L6 | `localStorageFacadeProvider` | composition constructor candidate | `Provider<LocalStorageFacade>((ref) => LocalStorageFacade())`
- L7 | `localStorageFacadeProvider` | composition constructor candidate | `LocalStorageFacade()`

## `lib/features/settings/facade/notification_preference_facade.dart`

Layer: `facade`; AST sites: 9; broad candidate lines for review: 0.

- L7 | `<top-level>` | provider declaration | `notificationPreferenceFacadeProvider = Provider<NotificationPreferenceFacade>((ref) => NotificationPreferenceFacade())`
- L8 | `notificationPreferenceFacadeProvider` | composition constructor candidate | `Provider<NotificationPreferenceFacade>((ref) => NotificationPreferenceFacade())`
- L9 | `notificationPreferenceFacadeProvider` | composition constructor candidate | `NotificationPreferenceFacade()`
- L12 | `<top-level>` | provider declaration | `notificationPresentationFacadeProvider = Provider<NotificationPresentationFacade>((ref) => NotificationPresentationFacade(preferences: ref.read(notificationPreferenceFacadeProvider)))`
- L13 | `notificationPresentationFacadeProvider` | composition constructor candidate | `Provider<NotificationPresentationFacade>((ref) => NotificationPresentationFacade(preferences: ref.read(notificationPreferenceFacadeProvider)))`
- L14 | `notificationPresentationFacadeProvider` | composition constructor candidate | `NotificationPresentationFacade(preferences: ref.read(notificationPreferenceFacadeProvider))`
- L15 | `notificationPresentationFacadeProvider` | provider access or invalidation candidate | `ref.read(notificationPreferenceFacadeProvider)`
- L72 | `NotificationPreferenceFacade._read.raw` | provider access or invalidation candidate | `_store.read()`
- L128 | `NotificationPresentationFacade.show` | provider access or invalidation candidate | `preferences.read()`

## `lib/features/settings/facade/release_information_facade.dart`

Layer: `facade`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/settings/facade/settings_gateways.dart`

Layer: `facade`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/settings/facade/settings_platform_facade.dart`

Layer: `facade`; AST sites: 3; broad candidate lines for review: 0.

- L5 | `<top-level>` | provider declaration | `settingsPlatformFacadeProvider = Provider<SettingsNativeOperations>((ref) {return const SettingsPlatformFacade();})`
- L5 | `settingsPlatformFacadeProvider` | composition constructor candidate | `Provider<SettingsNativeOperations>((ref) {return const SettingsPlatformFacade();})`
- L8 | `settingsPlatformFacadeProvider` | composition constructor candidate | `const SettingsPlatformFacade()`

## `lib/features/settings/facade/watched_apps_facade.dart`

Layer: `facade`; AST sites: 3; broad candidate lines for review: 0.

- L10 | `<top-level>` | provider declaration | `watchedAppsProvider = StateNotifierProvider<WatchedAppsNotifier, Set<String>>((ref) {return WatchedAppsNotifier();})`
- L11 | `watchedAppsProvider` | composition constructor candidate | `StateNotifierProvider<WatchedAppsNotifier, Set<String>>((ref) {return WatchedAppsNotifier();})`
- L12 | `watchedAppsProvider` | composition constructor candidate | `WatchedAppsNotifier()`

## `lib/features/settings/service/foreground_relay_controller_service.dart`

Layer: `service`; AST sites: 6; broad candidate lines for review: 1.

- L6 | `<top-level>` | provider declaration | `foregroundRelayControllerServiceProvider = ChangeNotifierProvider.autoDispose<ForegroundRelayControllerService>((ref) => ForegroundRelayControllerService(ref, ref.watch(foregroundRelayServiceProvider)))`
- L8 | `foregroundRelayControllerServiceProvider` | composition constructor candidate | `ForegroundRelayControllerService(ref, ref.watch(foregroundRelayServiceProvider))`
- L10 | `foregroundRelayControllerServiceProvider` | provider access or invalidation candidate | `ref.watch(foregroundRelayServiceProvider)`
- L17 | `ForegroundRelayControllerService.ForegroundRelayControllerService` | provider access or invalidation candidate | `_ref.read(foregroundNotificationConsentProvider)`
- L45 | `ForegroundRelayControllerService.start` | provider access or invalidation candidate | `_ref.read(selectedPackagesServiceProvider)`
- L63 | `ForegroundRelayControllerService.start` | provider access or invalidation candidate | `_ref.read(selectedPackagesServiceProvider)`
- L20 | `ForegroundRelayControllerService` | review: `final Ref _ref;`

## `lib/features/settings/service/foreground_relay_service.dart`

Layer: `service`; AST sites: 11; broad candidate lines for review: 2.

- L6 | `<top-level>` | provider declaration | `selectedPackagesServiceProvider = Provider<Set<String>>((ref) => ref.watch(watchedAppsProvider))`
- L6 | `selectedPackagesServiceProvider` | composition constructor candidate | `Provider<Set<String>>((ref) => ref.watch(watchedAppsProvider))`
- L7 | `selectedPackagesServiceProvider` | provider access or invalidation candidate | `ref.watch(watchedAppsProvider)`
- L10 | `<top-level>` | provider declaration | `selectedPackagesActionsServiceProvider = Provider<SelectedPackagesActionsService>(SelectedPackagesActionsService.new)`
- L11 | `selectedPackagesActionsServiceProvider` | composition constructor candidate | `Provider<SelectedPackagesActionsService>(SelectedPackagesActionsService.new)`
- L12 | `selectedPackagesActionsServiceProvider` | composition constructor tear-off candidate | `SelectedPackagesActionsService.new`
- L19 | `SelectedPackagesActionsService.load` | provider access or invalidation candidate | `_ref.read(watchedAppsProvider.notifier)`
- L21 | `SelectedPackagesActionsService.setSelected` | provider access or invalidation candidate | `_ref.read(watchedAppsProvider.notifier)`
- L24 | `<top-level>` | provider declaration | `foregroundRelayServiceProvider = Provider.autoDispose<ForegroundRelayService>(ForegroundRelayService.new)`
- L25 | `foregroundRelayServiceProvider` | composition constructor tear-off candidate | `ForegroundRelayService.new`
- L49 | `ForegroundRelayService.scopeFor.coordinator` | provider access or invalidation candidate | `_ref.read(notificationRelayCoordinatorProvider.future)`
- L17 | `SelectedPackagesActionsService` | review: `final Ref _ref;`
- L40 | `ForegroundRelayService` | review: `final Ref _ref;`

## `lib/features/settings/service/legacy_settings_service.dart`

Layer: `service`; AST sites: 36; broad candidate lines for review: 1.

- L34 | `<top-level>` | provider declaration | `legacyPeerServiceProvider = Provider<LegacyPeer?>((ref) {final peer = ref.watch(peerFacadeProvider); return peer == null ? null : LegacyPeer(peer);})`
- L34 | `legacyPeerServiceProvider` | composition constructor candidate | `Provider<LegacyPeer?>((ref) {final peer = ref.watch(peerFacadeProvider); return peer == null ? null : LegacyPeer(peer);})`
- L35 | `legacyPeerServiceProvider.peer` | provider access or invalidation candidate | `ref.watch(peerFacadeProvider)`
- L36 | `legacyPeerServiceProvider` | composition constructor candidate | `LegacyPeer(peer)`
- L38 | `<top-level>` | provider declaration | `legacyPeersServiceProvider = Provider<AsyncValue<List<LegacyPeer>>>((ref) => ref.watch(pairedPeersProvider).whenData((peers) => peers.map(LegacyPeer.new).toList()))`
- L38 | `legacyPeersServiceProvider` | composition constructor candidate | `Provider<AsyncValue<List<LegacyPeer>>>((ref) => ref.watch(pairedPeersProvider).whenData((peers) => peers.map(LegacyPeer.new).toList()))`
- L39 | `legacyPeersServiceProvider` | provider access or invalidation candidate | `ref.watch(pairedPeersProvider)`
- L41 | `legacyPeersServiceProvider` | composition constructor tear-off candidate | `LegacyPeer.new`
- L43 | `<top-level>` | provider declaration | `legacyDiagnosticsServiceProvider = Provider<List<LegacyDiagnostic>>((ref) => ref.watch(diagnosticsFacadeProvider).map(LegacyDiagnostic.new).toList())`
- L43 | `legacyDiagnosticsServiceProvider` | composition constructor candidate | `Provider<List<LegacyDiagnostic>>((ref) => ref.watch(diagnosticsFacadeProvider).map(LegacyDiagnostic.new).toList())`
- L45 | `legacyDiagnosticsServiceProvider` | provider access or invalidation candidate | `ref.watch(diagnosticsFacadeProvider)`
- L45 | `legacyDiagnosticsServiceProvider` | composition constructor tear-off candidate | `LegacyDiagnostic.new`
- L47 | `<top-level>` | provider declaration | `legacyRecoveryServiceProvider = Provider<String>((ref) => ref.watch(syncRecoveryStateProvider).name)`
- L47 | `legacyRecoveryServiceProvider` | composition constructor candidate | `Provider<String>((ref) => ref.watch(syncRecoveryStateProvider).name)`
- L48 | `legacyRecoveryServiceProvider` | provider access or invalidation candidate | `ref.watch(syncRecoveryStateProvider)`
- L50 | `<top-level>` | provider declaration | `settingsResetIdentityProvider = Provider<SettingsIdentityGateway>((ref) => const KeyStoreSettingsIdentityGateway())`
- L50 | `settingsResetIdentityProvider` | composition constructor candidate | `Provider<SettingsIdentityGateway>((ref) => const KeyStoreSettingsIdentityGateway())`
- L51 | `settingsResetIdentityProvider` | composition constructor candidate | `const KeyStoreSettingsIdentityGateway()`
- L54 | `<top-level>` | provider declaration | `legacySettingsServiceProvider = Provider<LegacySettingsService>(LegacySettingsService.new)`
- L54 | `legacySettingsServiceProvider` | composition constructor candidate | `Provider<LegacySettingsService>(LegacySettingsService.new)`
- L55 | `legacySettingsServiceProvider` | composition constructor tear-off candidate | `LegacySettingsService.new`
- L62 | `LegacySettingsService.runDiagnostics` | provider access or invalidation candidate | `_ref.read(diagnosticsFacadeProvider.notifier)`
- L64 | `LegacySettingsService.retrySecureStorageAccess` | provider access or invalidation candidate | `_ref.read(syncFacadeProvider.notifier)`
- L68 | `LegacySettingsService.deletePeer` | provider access or invalidation candidate | `_ref.read(peerFacadeProvider.notifier)`
- L69 | `LegacySettingsService.deletePeer` | provider access or invalidation candidate | `_ref.invalidate(pairedPeersProvider)`
- L70 | `LegacySettingsService.deletePeer` | provider access or invalidation candidate | `_ref.read(syncFacadeProvider.notifier).refresh()`
- L70 | `LegacySettingsService.deletePeer` | provider access or invalidation candidate | `_ref.read(syncFacadeProvider.notifier)`
- L76 | `LegacySettingsService.resetDevice` | provider access or invalidation candidate | `_ref.read(localHistoryFacadeProvider)`
- L77 | `LegacySettingsService.resetDevice` | provider access or invalidation candidate | `_ref.read(callFacadeProvider.notifier)`
- L78 | `LegacySettingsService.resetDevice` | provider access or invalidation candidate | `_ref.read(smsFacadeProvider.notifier)`
- L79 | `LegacySettingsService.resetDevice` | provider access or invalidation candidate | `_ref.read(notificationFacadeProvider.notifier)`
- L81 | `LegacySettingsService.resetDevice` | provider access or invalidation candidate | `_ref.read(settingsResetIdentityProvider)`
- L86 | `LegacySettingsService.stopAndClearQueue` | provider access or invalidation candidate | `_ref.read(syncFacadeProvider.notifier)`
- L87 | `LegacySettingsService.stopAndClearQueue` | provider access or invalidation candidate | `_ref.read(syncFacadeProvider.notifier)`
- L91 | `LegacySettingsService.resetPeer` | provider access or invalidation candidate | `_ref.read(peerFacadeProvider.notifier)`
- L94 | `LegacySettingsService.invalidatePeers` | provider access or invalidation candidate | `_ref.invalidate(pairedPeersProvider)`
- L60 | `LegacySettingsService` | review: `final Ref _ref;`

## `lib/features/settings/ui/appearance_settings_route.dart`

Layer: `ui`; AST sites: 2; broad candidate lines for review: 0.

- L31 | `_AppearanceSettingsRouteState._select` | provider access or invalidation candidate | `ref.read(appearanceModeProvider.notifier)`
- L45 | `_AppearanceSettingsRouteState.build.selected` | provider access or invalidation candidate | `ref.watch(appearanceModeProvider)`

## `lib/features/settings/ui/approved_settings_screens.dart`

Layer: `ui`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/settings/ui/diagnostics_screen.dart`

Layer: `ui`; AST sites: 3; broad candidate lines for review: 1.

- L15 | `DiagnosticsScreen.build.isConnected` | provider access or invalidation candidate | `ref.watch(legacyConnectedProvider)`
- L16 | `DiagnosticsScreen.build.records` | provider access or invalidation candidate | `ref.watch(settingsDiagnosticsProvider)`
- L30 | `DiagnosticsScreen.build` | provider access or invalidation candidate | `ref.read(legacySettingsControllerProvider)`
- L13 | `DiagnosticsScreen.build` | review: `Widget build(BuildContext context, WidgetRef ref) {`

## `lib/features/settings/ui/foreground_notification_relay_route.dart`

Layer: `ui`; AST sites: 7; broad candidate lines for review: 0.

- L34 | `_ForegroundNotificationRelayRouteState.initState` | provider access or invalidation candidate | `ref.read(foregroundNotificationRelayControllerProvider)`
- L83 | `_ForegroundNotificationRelayRouteState._load` | provider access or invalidation candidate | `ref.read(selectedPackagesReadyProvider.future)`
- L84 | `_ForegroundNotificationRelayRouteState._load.result` | provider access or invalidation candidate | `ref.read(settingsControllerProvider)`
- L91 | `_ForegroundNotificationRelayRouteState._load.watched` | provider access or invalidation candidate | `ref.read(selectedPackagesProvider)`
- L113 | `_ForegroundNotificationRelayRouteState._start` | provider access or invalidation candidate | `ref.read(selectedPackagesProvider)`
- L139 | `_ForegroundNotificationRelayRouteState.build.consent` | provider access or invalidation candidate | `ref.watch(foregroundNotificationRelayControllerProvider)`
- L140 | `_ForegroundNotificationRelayRouteState.build.watched` | provider access or invalidation candidate | `ref.watch(selectedPackagesProvider)`

## `lib/features/settings/ui/history_settings_route.dart`

Layer: `ui`; AST sites: 2; broad candidate lines for review: 0.

- L48 | `_HistorySettingsRouteState.initState` | provider access or invalidation candidate | `ref.read(settingsControllerProvider)`
- L50 | `_HistorySettingsRouteState.initState` | provider access or invalidation candidate | `_session.transitions.listen((_) {_stale = true; _readGeneration++; _sizeGeneration++; if (mounted) setState(() {});})`

## `lib/features/settings/ui/language_settings_route.dart`

Layer: `ui`; AST sites: 1; broad candidate lines for review: 0.

- L31 | `_LanguageSettingsRouteState._select` | provider access or invalidation candidate | `ref.read(localeProvider.notifier)`

## `lib/features/settings/ui/legacy_connection_copy.dart`

Layer: `ui`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/settings/ui/main_notification_preferences_route.dart`

Layer: `ui`; AST sites: 5; broad candidate lines for review: 0.

- L43 | `_MainNotificationPreferencesRouteState._refreshPermission` | provider access or invalidation candidate | `ref.invalidate(permissionStatusProvider(true))`
- L49 | `_MainNotificationPreferencesRouteState._load` | provider access or invalidation candidate | `ref.read(notificationPreferenceControllerProvider).read()`
- L49 | `_MainNotificationPreferencesRouteState._load` | provider access or invalidation candidate | `ref.read(notificationPreferenceControllerProvider)`
- L74 | `_MainNotificationPreferencesRouteState._set` | provider access or invalidation candidate | `ref.read(notificationPreferenceControllerProvider)`
- L108 | `_MainNotificationPreferencesRouteState.build.permission` | provider access or invalidation candidate | `ref.watch(permissionStatusProvider(true))`

## `lib/features/settings/ui/passive_diagnostics_route.dart`

Layer: `ui`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/settings/ui/release_information_route.dart`

Layer: `ui`; AST sites: 1; broad candidate lines for review: 0.

- L23 | `_ReleaseInformationRouteState.initState` | provider access or invalidation candidate | `ref.read(releaseInformationFacadeProvider)`

## `lib/features/settings/ui/reliability_settings_route.dart`

Layer: `ui`; AST sites: 6; broad candidate lines for review: 0.

- L42 | `_ReliabilitySettingsRouteState.didChangeAppLifecycleState` | provider access or invalidation candidate | `ref.invalidate(reliabilityStatusProvider)`
- L65 | `_ReliabilitySettingsRouteState._act.controller` | provider access or invalidation candidate | `ref.read(settingsControllerProvider)`
- L87 | `_ReliabilitySettingsRouteState._act` | provider access or invalidation candidate | `ref.invalidate(reliabilityStatusProvider)`
- L92 | `_ReliabilitySettingsRouteState.build.status` | provider access or invalidation candidate | `ref.watch(reliabilityStatusProvider)`
- L116 | `_ReliabilitySettingsRouteState.build` | provider access or invalidation candidate | `ref.invalidate(reliabilityStatusProvider)`
- L206 | `_ReliabilitySettingsRouteState.build` | provider access or invalidation candidate | `ref.invalidate(reliabilityStatusProvider)`

## `lib/features/settings/ui/secure_storage_recovery.dart`

Layer: `ui`; AST sites: 2; broad candidate lines for review: 2.

- L13 | `SecureStorageRecovery.build.state` | provider access or invalidation candidate | `ref.watch(settingsRecoveryProvider)`
- L30 | `SecureStorageRecovery.build` | provider access or invalidation candidate | `ref.read(settingsControllerProvider)`
- L5 | `<top-level>` | review: `show settingsControllerProvider;`
- L12 | `SecureStorageRecovery.build` | review: `Widget build(BuildContext context, WidgetRef ref) {`

## `lib/features/settings/ui/settings_action_feedback.dart`

Layer: `ui`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/settings/ui/settings_screen.dart`

Layer: `ui`; AST sites: 24; broad candidate lines for review: 7.

- L43 | `_SettingsScreenState._loadSelfIdentity.name` | provider access or invalidation candidate | `ref.read(settingsControllerProvider)`
- L51 | `_SettingsScreenState._loadAutoStartAvailability.known` | provider access or invalidation candidate | `ref.read(settingsControllerProvider)`
- L59 | `_SettingsScreenState._loadBatterySaverAvailability.known` | provider access or invalidation candidate | `ref.read(settingsControllerProvider)`
- L68 | `_SettingsScreenState.build.peer` | provider access or invalidation candidate | `ref.watch(settingsPeerProvider)`
- L69 | `_SettingsScreenState.build.pairedPeers` | provider access or invalidation candidate | `ref.watch(settingsPeersProvider)`
- L70 | `_SettingsScreenState.build.isConnected` | provider access or invalidation candidate | `ref.watch(legacyConnectedProvider)`
- L71 | `_SettingsScreenState.build.isConnecting` | provider access or invalidation candidate | `ref.watch(legacyConnectingProvider)`
- L104 | `_SettingsScreenState.build` | provider access or invalidation candidate | `ref.watch(connectionStatusProvider.select((s) => s.serverRunning))`
- L107 | `_SettingsScreenState.build` | provider access or invalidation candidate | `ref.watch(connectionStatusProvider.select((s) => s.connectAttempts))`
- L110 | `_SettingsScreenState.build` | provider access or invalidation candidate | `ref.watch(connectionStatusProvider.select((s) => s.lastBeaconAt))`
- L113 | `_SettingsScreenState.build` | provider access or invalidation candidate | `ref.watch(connectionStatusProvider.select((s) => s.lastError))`
- L151 | `_SettingsScreenState._showForceConnectDialog` | provider access or invalidation candidate | `ref.read(connectionActionsProvider)`
- L175 | `_SettingsScreenState._confirmReset` | provider access or invalidation candidate | `ref.read(settingsControllerProvider)`
- L655 | `_PairedDevicesSection._buildPeerCard` | provider access or invalidation candidate | `ref.read(legacySettingsControllerProvider)`
- L705 | `_SystemSection.build.controller` | provider access or invalidation candidate | `ref.watch(settingsControllerProvider)`
- L719 | `_SystemSection.build` | provider access or invalidation candidate | `ref.watch(localeProvider)`
- L733 | `_SystemSection.build.saved` | provider access or invalidation candidate | `ref.read(localeProvider.notifier)`
- L765 | `_SystemSection.build.result` | provider access or invalidation candidate | `ref.read(settingsControllerProvider)`
- L786 | `_SystemSection.build.result` | provider access or invalidation candidate | `ref.read(settingsControllerProvider)`
- L843 | `_SystemSection.build.result` | provider access or invalidation candidate | `ref.read(settingsControllerProvider)`
- L866 | `_SystemSection.build.result` | provider access or invalidation candidate | `ref.read(settingsControllerProvider)`
- L889 | `_SystemSection.build.result` | provider access or invalidation candidate | `ref.read(settingsControllerProvider)`
- L965 | `_ForceConnectDialog.build.status` | provider access or invalidation candidate | `ref.watch(connectionStatusProvider)`
- L966 | `_ForceConnectDialog.build.connected` | provider access or invalidation candidate | `ref.watch(legacyConnectedProvider)`
- L12 | `<top-level>` | review: `show settingsControllerProvider;`
- L147 | `_SettingsScreenState._showForceConnectDialog` | review: `WidgetRef ref,`
- L161 | `_SettingsScreenState._confirmReset` | review: `void _confirmReset(BuildContext context, WidgetRef ref) {`
- L586 | `_PairedDevicesSection.build` | review: `Widget build(BuildContext context, WidgetRef ref) {`
- L616 | `_PairedDevicesSection._buildPeerCard` | review: `WidgetRef ref,`
- L703 | `_SystemSection.build` | review: `Widget build(BuildContext context, WidgetRef ref) {`
- L964 | `_ForceConnectDialog.build` | review: `Widget build(BuildContext context, WidgetRef ref) {`

## `lib/features/settings/ui/watched_apps_screen.dart`

Layer: `ui`; AST sites: 6; broad candidate lines for review: 0.

- L40 | `_WatchedAppsScreenState._loadApps.result` | provider access or invalidation candidate | `ref.read(settingsControllerProvider)`
- L70 | `_WatchedAppsScreenState._setSelected` | provider access or invalidation candidate | `ref.read(settingsControllerProvider)`
- L88 | `_WatchedAppsScreenState.build.watched` | provider access or invalidation candidate | `ref.watch(selectedPackagesProvider)`
- L89 | `_WatchedAppsScreenState.build.readiness` | provider access or invalidation candidate | `ref.watch(selectedPackagesReadyProvider)`
- L143 | `_WatchedAppsScreenState.build` | provider access or invalidation candidate | `ref.invalidate(selectedPackagesReadyProvider)`
- L232 | `_WatchedAppsScreenState.build` | provider access or invalidation candidate | `ref.read(settingsControllerProvider)`

## `lib/features/settings/ui_service/appearance_preference_controller.dart`

Layer: `ui_service`; AST sites: 8; broad candidate lines for review: 0.

- L5 | `<top-level>` | provider declaration | `appearancePreferenceFacadeProvider = Provider<AppearancePreferenceFacade>((ref) => AppearancePreferenceFacade())`
- L5 | `appearancePreferenceFacadeProvider` | composition constructor candidate | `Provider<AppearancePreferenceFacade>((ref) => AppearancePreferenceFacade())`
- L6 | `appearancePreferenceFacadeProvider` | composition constructor candidate | `AppearancePreferenceFacade()`
- L9 | `<top-level>` | provider declaration | `appearanceModeProvider = StateNotifierProvider<AppearanceModeNotifier, ThemeMode>((ref) => AppearanceModeNotifier(ref.watch(appearancePreferenceFacadeProvider)))`
- L10 | `appearanceModeProvider` | composition constructor candidate | `StateNotifierProvider<AppearanceModeNotifier, ThemeMode>((ref) => AppearanceModeNotifier(ref.watch(appearancePreferenceFacadeProvider)))`
- L12 | `appearanceModeProvider` | composition constructor candidate | `AppearanceModeNotifier(ref.watch(appearancePreferenceFacadeProvider))`
- L12 | `appearanceModeProvider` | provider access or invalidation candidate | `ref.watch(appearancePreferenceFacadeProvider)`
- L29 | `AppearanceModeNotifier._load` | provider access or invalidation candidate | `_facade.read()`

## `lib/features/settings/ui_service/foreground_notification_consent_controller.dart`

Layer: `ui_service`; AST sites: 3; broad candidate lines for review: 0.

- L6 | `<top-level>` | provider declaration | `foregroundNotificationConsentProvider = ChangeNotifierProvider<ForegroundNotificationConsentController>((ref) {return ForegroundNotificationConsentController._(ref.read(service.foregroundNotificationConsentProvider));})`
- L7 | `foregroundNotificationConsentProvider` | composition constructor candidate | `ChangeNotifierProvider<ForegroundNotificationConsentController>((ref) {return ForegroundNotificationConsentController._(ref.read(service.foregroundNotificationConsentProvider));})`
- L9 | `foregroundNotificationConsentProvider` | provider access or invalidation candidate | `ref.read(service.foregroundNotificationConsentProvider)`

## `lib/features/settings/ui_service/foreground_notification_relay_controller.dart`

Layer: `ui_service`; AST sites: 2; broad candidate lines for review: 0.

- L6 | `<top-level>` | provider declaration | `foregroundNotificationRelayControllerProvider = ChangeNotifierProvider.autoDispose<ForegroundNotificationRelayController>((ref) => ForegroundNotificationRelayController._(ref.watch(service.foregroundRelayControllerServiceProvider.notifier)))`
- L9 | `foregroundNotificationRelayControllerProvider` | provider access or invalidation candidate | `ref.watch(service.foregroundRelayControllerServiceProvider.notifier)`

## `lib/features/settings/ui_service/legacy_settings_controller.dart`

Layer: `ui_service`; AST sites: 18; broad candidate lines for review: 1.

- L37 | `<top-level>` | provider declaration | `settingsPeerProvider = Provider<LegacySettingsPeer?>((ref) {final peer = ref.watch(service.legacyPeerServiceProvider); return peer == null ? null : LegacySettingsPeer._(peer);})`
- L37 | `settingsPeerProvider` | composition constructor candidate | `Provider<LegacySettingsPeer?>((ref) {final peer = ref.watch(service.legacyPeerServiceProvider); return peer == null ? null : LegacySettingsPeer._(peer);})`
- L38 | `settingsPeerProvider.peer` | provider access or invalidation candidate | `ref.watch(service.legacyPeerServiceProvider)`
- L41 | `<top-level>` | provider declaration | `settingsPeersProvider = Provider<AsyncValue<List<LegacySettingsPeer>>>((ref) => ref.watch(service.legacyPeersServiceProvider).whenData((peers) => peers.map(LegacySettingsPeer._).toList()))`
- L41 | `settingsPeersProvider` | composition constructor candidate | `Provider<AsyncValue<List<LegacySettingsPeer>>>((ref) => ref.watch(service.legacyPeersServiceProvider).whenData((peers) => peers.map(LegacySettingsPeer._).toList()))`
- L42 | `settingsPeersProvider` | provider access or invalidation candidate | `ref.watch(service.legacyPeersServiceProvider)`
- L46 | `<top-level>` | provider declaration | `settingsDiagnosticsProvider = Provider<List<SettingsDiagnostic>>((ref) => ref.watch(service.legacyDiagnosticsServiceProvider).map(SettingsDiagnostic._).toList())`
- L46 | `settingsDiagnosticsProvider` | composition constructor candidate | `Provider<List<SettingsDiagnostic>>((ref) => ref.watch(service.legacyDiagnosticsServiceProvider).map(SettingsDiagnostic._).toList())`
- L47 | `settingsDiagnosticsProvider` | provider access or invalidation candidate | `ref.watch(service.legacyDiagnosticsServiceProvider)`
- L52 | `<top-level>` | provider declaration | `settingsRecoveryProvider = Provider<SettingsRecovery>((ref) => SettingsRecovery.values.byName(ref.watch(service.legacyRecoveryServiceProvider)))`
- L52 | `settingsRecoveryProvider` | composition constructor candidate | `Provider<SettingsRecovery>((ref) => SettingsRecovery.values.byName(ref.watch(service.legacyRecoveryServiceProvider)))`
- L54 | `settingsRecoveryProvider` | provider access or invalidation candidate | `ref.watch(service.legacyRecoveryServiceProvider)`
- L57 | `<top-level>` | provider declaration | `legacySettingsControllerProvider = Provider<LegacySettingsController>(LegacySettingsController.new)`
- L57 | `legacySettingsControllerProvider` | composition constructor candidate | `Provider<LegacySettingsController>(LegacySettingsController.new)`
- L58 | `legacySettingsControllerProvider` | composition constructor tear-off candidate | `LegacySettingsController.new`
- L65 | `LegacySettingsController.runDiagnostics` | provider access or invalidation candidate | `_ref.read(service.legacySettingsServiceProvider)`
- L66 | `LegacySettingsController.retrySecureStorageAccess` | provider access or invalidation candidate | `_ref.read(service.legacySettingsServiceProvider)`
- L70 | `LegacySettingsController.deletePeer` | provider access or invalidation candidate | `_ref.read(service.legacySettingsServiceProvider)`
- L63 | `LegacySettingsController` | review: `final Ref _ref;`

## `lib/features/settings/ui_service/notification_preference_controller.dart`

Layer: `ui_service`; AST sites: 5; broad candidate lines for review: 0.

- L7 | `<top-level>` | provider declaration | `notificationPreferenceControllerProvider = Provider<NotificationPreferenceController>((ref) => NotificationPreferenceController(ref.read(notificationPreferenceFacadeProvider)))`
- L8 | `notificationPreferenceControllerProvider` | composition constructor candidate | `Provider<NotificationPreferenceController>((ref) => NotificationPreferenceController(ref.read(notificationPreferenceFacadeProvider)))`
- L9 | `notificationPreferenceControllerProvider` | composition constructor candidate | `NotificationPreferenceController(ref.read(notificationPreferenceFacadeProvider))`
- L10 | `notificationPreferenceControllerProvider` | provider access or invalidation candidate | `ref.read(notificationPreferenceFacadeProvider)`
- L17 | `NotificationPreferenceController.read` | provider access or invalidation candidate | `_facade.read()`

## `lib/features/settings/ui_service/release_information_controller.dart`

Layer: `ui_service`; AST sites: 3; broad candidate lines for review: 0.

- L5 | `<top-level>` | provider declaration | `releaseInformationFacadeProvider = Provider<ReleaseInformationFacade>((ref) => ReleaseInformationFacade())`
- L5 | `releaseInformationFacadeProvider` | composition constructor candidate | `Provider<ReleaseInformationFacade>((ref) => ReleaseInformationFacade())`
- L6 | `releaseInformationFacadeProvider` | composition constructor candidate | `ReleaseInformationFacade()`

## `lib/features/settings/ui_service/settings_controller.dart`

Layer: `ui_service`; AST sites: 25; broad candidate lines for review: 2.

- L22 | `<top-level>` | provider declaration | `selectedPackagesProvider = Provider<Set<String>>((ref) {return ref.watch(selectedPackagesServiceProvider);})`
- L22 | `selectedPackagesProvider` | composition constructor candidate | `Provider<Set<String>>((ref) {return ref.watch(selectedPackagesServiceProvider);})`
- L23 | `selectedPackagesProvider` | provider access or invalidation candidate | `ref.watch(selectedPackagesServiceProvider)`
- L26 | `<top-level>` | provider declaration | `selectedPackagesReadyProvider = FutureProvider<void>((ref) async {await ref.read(selectedPackagesActionsServiceProvider).load();})`
- L26 | `selectedPackagesReadyProvider` | composition constructor candidate | `FutureProvider<void>((ref) async {await ref.read(selectedPackagesActionsServiceProvider).load();})`
- L27 | `selectedPackagesReadyProvider` | provider access or invalidation candidate | `ref.read(selectedPackagesActionsServiceProvider)`
- L30 | `<top-level>` | provider declaration | `settingsControllerProvider = Provider<SettingsController>((ref) {return SettingsController(ref, native: ref.read(settingsPlatformFacadeProvider));})`
- L30 | `settingsControllerProvider` | composition constructor candidate | `Provider<SettingsController>((ref) {return SettingsController(ref, native: ref.read(settingsPlatformFacadeProvider));})`
- L31 | `settingsControllerProvider` | composition constructor candidate | `SettingsController(ref, native: ref.read(settingsPlatformFacadeProvider))`
- L33 | `settingsControllerProvider` | provider access or invalidation candidate | `ref.read(settingsPlatformFacadeProvider)`
- L48 | `<top-level>` | provider declaration | `reliabilityStatusProvider = FutureProvider.autoDispose<ReliabilityStatus>((ref) async {final controller = ref.read(settingsControllerProvider); if (!controller.batteryOptimization) {return const ReliabilityStatus(battery: PermissionState.unavailable, autoStartAvailable: false, androidSupported: false);} final battery = await ref.read(permissionStatusFacadeProvider).batteryStatus(); final available = await controller.hasKnownAutoStartSettings(); return ReliabilityStatus(battery: battery, autoStartAvailable: available, androidSupported: true);})`
- L50 | `reliabilityStatusProvider.controller` | provider access or invalidation candidate | `ref.read(settingsControllerProvider)`
- L52 | `reliabilityStatusProvider` | composition constructor candidate | `const ReliabilityStatus(battery: PermissionState.unavailable, autoStartAvailable: false, androidSupported: false)`
- L58 | `reliabilityStatusProvider.battery` | provider access or invalidation candidate | `ref.read(permissionStatusFacadeProvider)`
- L62 | `reliabilityStatusProvider` | composition constructor candidate | `ReliabilityStatus(battery: battery, autoStartAvailable: available, androidSupported: true)`
- L88 | `HistorySessionGuard.current` | provider access or invalidation candidate | `_ref.read(accountControllerProvider)`
- L127 | `SettingsController.setPackageSelected` | provider access or invalidation candidate | `_ref.read(selectedPackagesActionsServiceProvider)`
- L157 | `SettingsController.retrySecureStorageAccess` | provider access or invalidation candidate | `_ref.read(legacySettingsServiceProvider)`
- L199 | `SettingsController.getLocalDatabaseStorageBytes` | provider access or invalidation candidate | `_ref.read(localStorageFacadeProvider)`
- L202 | `SettingsController.captureHistorySession` | provider access or invalidation candidate | `_ref.read(accountControllerProvider)`
- L204 | `SettingsController.historyDays` | provider access or invalidation candidate | `_ref.read(localHistoryFacadeProvider)`
- L207 | `SettingsController.historyRecordCount` | provider access or invalidation candidate | `_ref.read(localHistoryFacadeProvider)`
- L210 | `SettingsController.setHistoryDays` | provider access or invalidation candidate | `_ref.read(localHistoryFacadeProvider)`
- L212 | `SettingsController.clearHistory` | provider access or invalidation candidate | `_ref.read(localHistoryFacadeProvider)`
- L225 | `SettingsController.resetDevice` | provider access or invalidation candidate | `_ref.read(legacySettingsServiceProvider)`
- L84 | `HistorySessionGuard` | review: `final Ref _ref;`
- L95 | `SettingsController` | review: `final Ref _ref;`

## `lib/features/sms/base/sms_message_dao.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sms/domain/relay_sms_action_policy.dart`

Layer: `domain`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sms/domain/relay_sms_payload.dart`

Layer: `domain`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sms/domain/sms_message.dart`

Layer: `domain`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sms/facade/sms_facade.dart`

Layer: `facade`; AST sites: 5; broad candidate lines for review: 1.

- L14 | `<top-level>` | provider declaration | `smsFacadeProvider = StateNotifierProvider<SmsFacade, List<SmsMessage>>((ref) {final connectionFacade = ref.read(syncFacadeProvider.notifier); return SmsFacade(ref: ref, logger: Logger(), isSource: () => connectionFacade.isSource, sendOrQueue: connectionFacade.sendOrQueue, guardedSendOrQueue: (type, payload, current) => connectionFacade.sendOrQueue(type, payload, current: current), notify: connectionFacade.notify);})`
- L14 | `smsFacadeProvider` | composition constructor candidate | `StateNotifierProvider<SmsFacade, List<SmsMessage>>((ref) {final connectionFacade = ref.read(syncFacadeProvider.notifier); return SmsFacade(ref: ref, logger: Logger(), isSource: () => connectionFacade.isSource, sendOrQueue: connectionFacade.sendOrQueue, guardedSendOrQueue: (type, payload, current) => connectionFacade.sendOrQueue(type, payload, current: current), notify: connectionFacade.notify);})`
- L17 | `smsFacadeProvider.connectionFacade` | provider access or invalidation candidate | `ref.read(syncFacadeProvider.notifier)`
- L18 | `smsFacadeProvider` | composition constructor candidate | `SmsFacade(ref: ref, logger: Logger(), isSource: () => connectionFacade.isSource, sendOrQueue: connectionFacade.sendOrQueue, guardedSendOrQueue: (type, payload, current) => connectionFacade.sendOrQueue(type, payload, current: current), notify: connectionFacade.notify)`
- L20 | `smsFacadeProvider` | composition constructor candidate | `Logger()`
- L34 | `SmsFacade` | review: `final Ref _ref;`

## `lib/features/sms/service/legacy_sms_action_service.dart`

Layer: `service`; AST sites: 5; broad candidate lines for review: 1.

- L4 | `<top-level>` | provider declaration | `legacySmsActionServiceProvider = Provider<LegacySmsActionService>(LegacySmsActionService.new)`
- L4 | `legacySmsActionServiceProvider` | composition constructor candidate | `Provider<LegacySmsActionService>(LegacySmsActionService.new)`
- L5 | `legacySmsActionServiceProvider` | composition constructor tear-off candidate | `LegacySmsActionService.new`
- L12 | `LegacySmsActionService.connected` | provider access or invalidation candidate | `_ref.read(syncFacadeProvider)`
- L19 | `LegacySmsActionService.reply` | provider access or invalidation candidate | `_ref.read(syncFacadeProvider.notifier)`
- L11 | `LegacySmsActionService` | review: `final Ref _ref;`

## `lib/features/sms/service/sms_history_service.dart`

Layer: `service`; AST sites: 15; broad candidate lines for review: 1.

- L28 | `<top-level>` | provider declaration | `smsHistoryServiceProvider = Provider<SmsHistoryService>(SmsHistoryService.new)`
- L28 | `smsHistoryServiceProvider` | composition constructor candidate | `Provider<SmsHistoryService>(SmsHistoryService.new)`
- L29 | `smsHistoryServiceProvider` | composition constructor tear-off candidate | `SmsHistoryService.new`
- L33 | `<top-level>` | provider declaration | `smsHistoryRecordsProvider = Provider<List<SmsHistoryRecord>>((ref) => ref.watch(smsFacadeProvider).map(SmsHistoryRecord.new).toList())`
- L33 | `smsHistoryRecordsProvider` | composition constructor candidate | `Provider<List<SmsHistoryRecord>>((ref) => ref.watch(smsFacadeProvider).map(SmsHistoryRecord.new).toList())`
- L34 | `smsHistoryRecordsProvider` | provider access or invalidation candidate | `ref.watch(smsFacadeProvider)`
- L34 | `smsHistoryRecordsProvider` | composition constructor tear-off candidate | `SmsHistoryRecord.new`
- L38 | `<top-level>` | provider declaration | `smsHistoryResetProvider = Provider<int>((ref) => ref.watch(historyChangeSignalProvider))`
- L38 | `smsHistoryResetProvider` | composition constructor candidate | `Provider<int>((ref) => ref.watch(historyChangeSignalProvider))`
- L39 | `smsHistoryResetProvider` | provider access or invalidation candidate | `ref.watch(historyChangeSignalProvider)`
- L54 | `SmsHistoryService.recent` | provider access or invalidation candidate | `_ref.read(smsFacadeProvider.notifier)`
- L64 | `SmsHistoryService.older` | provider access or invalidation candidate | `_ref.read(smsFacadeProvider.notifier)`
- L73 | `SmsHistoryService.recentByAddress` | provider access or invalidation candidate | `_ref.read(smsFacadeProvider.notifier)`
- L83 | `SmsHistoryService.olderByAddress` | provider access or invalidation candidate | `_ref.read(smsFacadeProvider.notifier)`
- L89 | `SmsHistoryService.removeThread` | provider access or invalidation candidate | `_ref.read(smsFacadeProvider.notifier)`
- L44 | `SmsHistoryService` | review: `final Ref _ref;`

## `lib/features/sms/ui/sms_screen.dart`

Layer: `ui`; AST sites: 3; broad candidate lines for review: 1.

- L15 | `SmsScreen.build.threadsState` | provider access or invalidation candidate | `ref.watch(smsThreadsPaginatedProvider)`
- L23 | `SmsScreen.build` | provider access or invalidation candidate | `ref.read(smsThreadsPaginatedProvider.notifier)`
- L49 | `SmsScreen.build` | provider access or invalidation candidate | `ref.read(smsHistoryActionsProvider)`
- L14 | `SmsScreen.build` | review: `Widget build(BuildContext context, WidgetRef ref) {`

## `lib/features/sms/ui/sms_thread_screen.dart`

Layer: `ui`; AST sites: 5; broad candidate lines for review: 1.

- L59 | `_SmsThreadScreenState._send.actions` | provider access or invalidation candidate | `ref.read(smsActionsProvider)`
- L78 | `_SmsThreadScreenState.build.connected` | provider access or invalidation candidate | `ref.watch(smsConnectionStatusProvider)`
- L79 | `_SmsThreadScreenState.build.threadState` | provider access or invalidation candidate | `ref.watch(smsThreadDetailPaginatedProvider(widget.address))`
- L89 | `_SmsThreadScreenState.build.latest` | provider access or invalidation candidate | `ref.read(smsThreadDetailPaginatedProvider(widget.address))`
- L124 | `_SmsThreadScreenState.build` | provider access or invalidation candidate | `ref.read(smsThreadDetailPaginatedProvider(widget.address).notifier)`
- L6 | `<top-level>` | review: `show SmsPresentationMessage, smsThreadDetailPaginatedProvider;`

## `lib/features/sms/ui/widgets/sms_bubble.dart`

Layer: `ui`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sms/ui/widgets/sms_thread_tile.dart`

Layer: `ui`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sms/ui_service/sms_actions_controller.dart`

Layer: `ui_service`; AST sites: 5; broad candidate lines for review: 1.

- L4 | `<top-level>` | provider declaration | `smsActionsProvider = Provider<SmsActions>(SmsActions.new)`
- L4 | `smsActionsProvider` | composition constructor candidate | `Provider<SmsActions>(SmsActions.new)`
- L4 | `smsActionsProvider` | composition constructor tear-off candidate | `SmsActions.new`
- L9 | `SmsActions.connected` | provider access or invalidation candidate | `_ref.read(legacySmsActionServiceProvider)`
- L15 | `SmsActions.reply` | provider access or invalidation candidate | `_ref.read(legacySmsActionServiceProvider)`
- L8 | `SmsActions` | review: `final Ref _ref;`

## `lib/features/sms/ui_service/sms_connection_status_provider.dart`

Layer: `ui_service`; AST sites: 3; broad candidate lines for review: 0.

- L4 | `<top-level>` | provider declaration | `smsConnectionStatusProvider = Provider<bool>((ref) => ref.watch(legacyConnectedServiceProvider))`
- L4 | `smsConnectionStatusProvider` | composition constructor candidate | `Provider<bool>((ref) => ref.watch(legacyConnectedServiceProvider))`
- L5 | `smsConnectionStatusProvider` | provider access or invalidation candidate | `ref.watch(legacyConnectedServiceProvider)`

## `lib/features/sms/ui_service/sms_thread_provider.dart`

Layer: `ui_service`; AST sites: 24; broad candidate lines for review: 2.

- L33 | `<top-level>` | provider declaration | `smsHistoryActionsProvider = Provider<SmsHistoryActions>(SmsHistoryActions.new)`
- L33 | `smsHistoryActionsProvider` | composition constructor candidate | `Provider<SmsHistoryActions>(SmsHistoryActions.new)`
- L34 | `smsHistoryActionsProvider` | composition constructor tear-off candidate | `SmsHistoryActions.new`
- L41 | `SmsHistoryActions.removeThreads.service` | provider access or invalidation candidate | `ref.read(smsHistoryServiceProvider)`
- L75 | `<top-level>` | provider declaration | `smsThreadsProvider = Provider<List<SmsThread>>((ref) {final messages = ref.watch(smsHistoryRecordsProvider).map(SmsPresentationMessage.fromRecord); final l = appL10n(ref); final byAddress = <String, List<SmsPresentationMessage>>{}; for (final m in messages) {(byAddress[m.address] ??= []).add(m);} final threads = byAddress.entries.map((entry) {final sorted = entry.value.toList()..sort((a, b) => a.timestamp.compareTo(b.timestamp)); final contactName = sorted.reversed.map((m) => m.contactName).firstWhere((name) => name.isNotEmpty, orElse: () => ''); return SmsThread(address: entry.key, contactName: contactName, messages: sorted, displayName: contactName.isNotEmpty ? contactName : (entry.key.isNotEmpty ? entry.key : l.smsUnknownSender));}).toList(); threads.sort((a, b) => b.lastMessage.timestamp.compareTo(a.lastMessage.timestamp)); return threads;})`
- L75 | `smsThreadsProvider` | composition constructor candidate | `Provider<List<SmsThread>>((ref) {final messages = ref.watch(smsHistoryRecordsProvider).map(SmsPresentationMessage.fromRecord); final l = appL10n(ref); final byAddress = <String, List<SmsPresentationMessage>>{}; for (final m in messages) {(byAddress[m.address] ??= []).add(m);} final threads = byAddress.entries.map((entry) {final sorted = entry.value.toList()..sort((a, b) => a.timestamp.compareTo(b.timestamp)); final contactName = sorted.reversed.map((m) => m.contactName).firstWhere((name) => name.isNotEmpty, orElse: () => ''); return SmsThread(address: entry.key, contactName: contactName, messages: sorted, displayName: contactName.isNotEmpty ? contactName : (entry.key.isNotEmpty ? entry.key : l.smsUnknownSender));}).toList(); threads.sort((a, b) => b.lastMessage.timestamp.compareTo(a.lastMessage.timestamp)); return threads;})`
- L76 | `smsThreadsProvider.messages` | provider access or invalidation candidate | `ref.watch(smsHistoryRecordsProvider)`
- L91 | `smsThreadsProvider.threads` | composition constructor candidate | `SmsThread(address: entry.key, contactName: contactName, messages: sorted, displayName: contactName.isNotEmpty ? contactName : (entry.key.isNotEmpty ? entry.key : l.smsUnknownSender))`
- L108 | `<top-level>` | provider declaration | `smsThreadsPaginatedProvider = StateNotifierProvider<SmsThreadPaginated, PaginatedListState<SmsThread>>((ref) {ref.watch(smsHistoryResetProvider); final notifier = SmsThreadPaginated(ref); Future.microtask(() => notifier.loadInitial()); ref.listen(smsHistoryRecordsProvider, (_, _) {Future.microtask(() => notifier.refresh());}); return notifier;})`
- L109 | `smsThreadsPaginatedProvider` | composition constructor candidate | `StateNotifierProvider<SmsThreadPaginated, PaginatedListState<SmsThread>>((ref) {ref.watch(smsHistoryResetProvider); final notifier = SmsThreadPaginated(ref); Future.microtask(() => notifier.loadInitial()); ref.listen(smsHistoryRecordsProvider, (_, _) {Future.microtask(() => notifier.refresh());}); return notifier;})`
- L112 | `smsThreadsPaginatedProvider` | provider access or invalidation candidate | `ref.watch(smsHistoryResetProvider)`
- L113 | `smsThreadsPaginatedProvider.notifier` | composition constructor candidate | `SmsThreadPaginated(ref)`
- L115 | `smsThreadsPaginatedProvider` | provider access or invalidation candidate | `ref.listen(smsHistoryRecordsProvider, (_, _) {Future.microtask(() => notifier.refresh());})`
- L116 | `smsThreadsPaginatedProvider` | provider access or invalidation candidate | `notifier.refresh()`
- L127 | `SmsThreadPaginated.fetchRecent.service` | provider access or invalidation candidate | `ref.read(smsHistoryServiceProvider)`
- L139 | `SmsThreadPaginated.fetchOlder.service` | provider access or invalidation candidate | `ref.read(smsHistoryServiceProvider)`
- L232 | `<top-level>` | provider declaration | `smsThreadDetailPaginatedProvider = StateNotifierProvider.family<SmsThreadDetailPaginated, PaginatedListState<SmsPresentationMessage>, String>((ref, address) {ref.watch(smsHistoryResetProvider); final notifier = SmsThreadDetailPaginated(ref, address); Future.microtask(() => notifier.loadInitial()); ref.listen(smsHistoryRecordsProvider, (_, _) {Future.microtask(() => notifier.refresh());}); return notifier;})`
- L238 | `smsThreadDetailPaginatedProvider` | provider access or invalidation candidate | `ref.watch(smsHistoryResetProvider)`
- L239 | `smsThreadDetailPaginatedProvider.notifier` | composition constructor candidate | `SmsThreadDetailPaginated(ref, address)`
- L241 | `smsThreadDetailPaginatedProvider` | provider access or invalidation candidate | `ref.listen(smsHistoryRecordsProvider, (_, _) {Future.microtask(() => notifier.refresh());})`
- L242 | `smsThreadDetailPaginatedProvider` | provider access or invalidation candidate | `notifier.refresh()`
- L259 | `SmsThreadDetailPaginated.loadInitial.service` | provider access or invalidation candidate | `ref.read(smsHistoryServiceProvider)`
- L283 | `SmsThreadDetailPaginated.loadOlder.service` | provider access or invalidation candidate | `ref.read(smsHistoryServiceProvider)`
- L312 | `SmsThreadDetailPaginated.refresh.service` | provider access or invalidation candidate | `ref.read(smsHistoryServiceProvider)`
- L39 | `SmsHistoryActions` | review: `final Ref ref;`
- L252 | `SmsThreadDetailPaginated` | review: `final Ref ref;`

## `lib/features/sync/base/call_scope_token.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/base/connection_endpoint_guard.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/base/connectivity_service.dart`

Layer: `base`; AST sites: 1; broad candidate lines for review: 0.

- L15 | `ConnectivityService.startListening` | provider access or invalidation candidate | `_connectivity.onConnectivityChanged.listen((results) {final isOnline = results.any((r) => r == ConnectivityResult.wifi || r == ConnectivityResult.ethernet || r == ConnectivityResult.mobile); onChanged?.call(isOnline);})`

## `lib/features/sync/base/force_connect_strategy.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/base/known_network_dao.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/base/legacy_lan/lan_beacon.dart`

Layer: `base`; AST sites: 1; broad candidate lines for review: 0.

- L294 | `BeaconListener.start` | provider access or invalidation candidate | `socket.listen((event) {if (event != RawSocketEvent.read) return; Datagram? datagram; while ((datagram = socket.receive()) != null) {final raw = utf8.decode(datagram!.data, allowMalformed: true); _logger.d('Received beacon from ${datagram.address.address}: $raw'); final info = BeaconCodec.decode(raw, datagram.address.address); if (info != null) {_logger.i('Beacon received from ${info.deviceName} at ${info.ip}:${info.tcpPort}'); _onBeacon?.call(info);} else {_logger.w('Invalid beacon format from ${datagram.address.address}');}}})`

## `lib/features/sync/base/legacy_lan/legacy_lan_transport_adapter.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/base/legacy_lan/message_protocol.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/base/legacy_lan/pairing_socket.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/base/legacy_lan/peer_discovery.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/base/legacy_lan/socket_manager.dart`

Layer: `base`; AST sites: 2; broad candidate lines for review: 0.

- L92 | `SocketManager.SocketManager` | provider access or invalidation candidate | `socket.listen(onData, onError: onError, onDone: onDone, cancelOnError: true)`
- L161 | `SocketManager.startServer` | provider access or invalidation candidate | `_server!.listen((socket) {_logger.i('Incoming socket: remote=${socket.remoteAddress.address}:' '${socket.remotePort}, transport=$_transportMode'); if (_client != null) {_logger.w('Replacing previous connection with new incoming connection.'); _handleClosed();} _accept(socket);})`

## `lib/features/sync/base/legacy_lan/subnet_scanner.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/base/outbox/queue_service.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/base/peer_discovery_coordinator.dart`

Layer: `base`; AST sites: 1; broad candidate lines for review: 0.

- L240 | `PeerDiscoveryCoordinator.dispose` | provider access or invalidation candidate | `invalidate()`

## `lib/features/sync/base/protocol_v1/canonical_json.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/base/protocol_v1/protocol_crypto.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/base/protocol_v1/protocol_error.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/base/protocol_v1/signed_envelope.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/base/queue_dao.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/base/reconnect_scheduler.dart`

Layer: `base`; AST sites: 1; broad candidate lines for review: 0.

- L115 | `ReconnectScheduler.dispose` | provider access or invalidation candidate | `invalidate()`

## `lib/features/sync/base/relay_mailbox_gateway.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/base/source_call_transport_store.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/base/source_sms_capture_dao.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/base/source_sms_transport_store.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/base/sync_persistence_dao.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/base/transport_adapter.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/base/transport_ports.dart`

Layer: `base`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/domain/queue_item.dart`

Layer: `domain`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/domain/source_call_transport.dart`

Layer: `domain`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/domain/source_sms_capture_policy.dart`

Layer: `domain`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/domain/source_sms_transport.dart`

Layer: `domain`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/domain/stored_main_call_checkpoint.dart`

Layer: `domain`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/domain/stored_main_call_update.dart`

Layer: `domain`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/domain/stored_relay_observation.dart`

Layer: `domain`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/domain/sync_persistence_models.dart`

Layer: `domain`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/facade/connection_status_facade.dart`

Layer: `facade`; AST sites: 3; broad candidate lines for review: 0.

- L127 | `<top-level>` | provider declaration | `connectionStatusProvider = StateNotifierProvider<ConnectionStatusNotifier, ConnectionStatus>((ref) {return ConnectionStatusNotifier();})`
- L128 | `connectionStatusProvider` | composition constructor candidate | `StateNotifierProvider<ConnectionStatusNotifier, ConnectionStatus>((ref) {return ConnectionStatusNotifier();})`
- L129 | `connectionStatusProvider` | composition constructor candidate | `ConnectionStatusNotifier()`

## `lib/features/sync/facade/encrypted_relay_composition_provider.dart`

Layer: `facade`; AST sites: 14; broad candidate lines for review: 0.

- L8 | `<top-level>` | provider declaration | `encryptedRelayDaoProvider = Provider<SyncPersistenceDao>((ref) => SyncPersistenceDao())`
- L8 | `encryptedRelayDaoProvider` | composition constructor candidate | `Provider<SyncPersistenceDao>((ref) => SyncPersistenceDao())`
- L9 | `encryptedRelayDaoProvider` | composition constructor candidate | `SyncPersistenceDao()`
- L12 | `<top-level>` | provider declaration | `mainCallCompactionFacadeProvider = Provider<MainCallCompactionFacade>((ref) => MainCallCompactionFacade(dao: ref.watch(encryptedRelayDaoProvider)))`
- L12 | `mainCallCompactionFacadeProvider` | composition constructor candidate | `Provider<MainCallCompactionFacade>((ref) => MainCallCompactionFacade(dao: ref.watch(encryptedRelayDaoProvider)))`
- L13 | `mainCallCompactionFacadeProvider` | composition constructor candidate | `MainCallCompactionFacade(dao: ref.watch(encryptedRelayDaoProvider))`
- L13 | `mainCallCompactionFacadeProvider` | provider access or invalidation candidate | `ref.watch(encryptedRelayDaoProvider)`
- L16 | `<top-level>` | provider declaration | `encryptedRelayFacadeProvider = FutureProvider.autoDispose<EncryptedRelayFacade?>((ref) async {var disposed = false; ref.onDispose(() => disposed = true); final keysFuture = ref.watch(keyLifecycleFacadeProvider.future); final mailboxFuture = ref.watch(relayMailboxFacadeProvider.future); final dao = ref.watch(encryptedRelayDaoProvider); final tokens = ref.watch(relayMailboxTokenStoreProvider); final keys = await keysFuture; final mailbox = await mailboxFuture; if (disposed || keys == null || mailbox == null || keys.userId != mailbox.userId || keys.deviceId != mailbox.deviceId) {return null;} return EncryptedRelayFacade(keys: keys, mailbox: mailbox, dao: dao, sessionCurrent: () async {if (disposed) return false; final current = await tokens.read(); return !disposed && current?.userId == mailbox.userId && current?.deviceId == mailbox.deviceId;});})`
- L20 | `encryptedRelayFacadeProvider.keysFuture` | provider access or invalidation candidate | `ref.watch(keyLifecycleFacadeProvider.future)`
- L21 | `encryptedRelayFacadeProvider.mailboxFuture` | provider access or invalidation candidate | `ref.watch(relayMailboxFacadeProvider.future)`
- L22 | `encryptedRelayFacadeProvider.dao` | provider access or invalidation candidate | `ref.watch(encryptedRelayDaoProvider)`
- L23 | `encryptedRelayFacadeProvider.tokens` | provider access or invalidation candidate | `ref.watch(relayMailboxTokenStoreProvider)`
- L33 | `encryptedRelayFacadeProvider` | composition constructor candidate | `EncryptedRelayFacade(keys: keys, mailbox: mailbox, dao: dao, sessionCurrent: () async {if (disposed) return false; final current = await tokens.read(); return !disposed && current?.userId == mailbox.userId && current?.deviceId == mailbox.deviceId;})`
- L39 | `encryptedRelayFacadeProvider.current` | provider access or invalidation candidate | `tokens.read()`

## `lib/features/sync/facade/encrypted_relay_facade.dart`

Layer: `facade`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/facade/legacy_outbound_facade.dart`

Layer: `facade`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/facade/legacy_queue_failure_event.dart`

Layer: `facade`; AST sites: 3; broad candidate lines for review: 0.

- L16 | `<top-level>` | provider declaration | `legacyQueueFailureDispatcherProvider = Provider<LegacyQueueFailureDispatcher>((_) => (_) async => throw StateError('Legacy queue failure dispatcher unavailable'))`
- L17 | `legacyQueueFailureDispatcherProvider` | composition constructor candidate | `Provider<LegacyQueueFailureDispatcher>((_) => (_) async => throw StateError('Legacy queue failure dispatcher unavailable'))`
- L20 | `legacyQueueFailureDispatcherProvider` | composition constructor candidate | `StateError('Legacy queue failure dispatcher unavailable')`

## `lib/features/sync/facade/main_call_checkpoint_reader_facade.dart`

Layer: `facade`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/facade/main_call_compaction_facade.dart`

Layer: `facade`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/facade/main_call_observation_history_facade.dart`

Layer: `facade`; AST sites: 3; broad candidate lines for review: 0.

- L49 | `MainCallObservationHistoryFacade.captureCurrent.subscription` | provider access or invalidation candidate | `_account.sessionChanges.listen((_) => changed = true)`
- L51 | `MainCallObservationHistoryFacade.captureCurrent.tokens` | provider access or invalidation candidate | `_account.tokenStore.read()`
- L93 | `MainCallObservationReader.read.page` | provider access or invalidation candidate | `_reader.read(limit: limit, before: before == null ? null : RelayObservationCursor(observedAt: before.observedAt, senderDeviceId: before.senderDeviceId, messageId: before.messageId))`

## `lib/features/sync/facade/main_foreground_relay_composition.dart`

Layer: `facade`; AST sites: 17; broad candidate lines for review: 0.

- L13 | `<top-level>` | provider declaration | `mainForegroundTransportFactoryProvider = Provider<({AccountHttpTransport transport, void Function() close}) Function()>((ref) {return () {final transport = IoAccountHttpTransport(); return (transport: transport, close: transport.close);};})`
- L14 | `mainForegroundTransportFactoryProvider` | composition constructor candidate | `Provider<({AccountHttpTransport transport, void Function() close}) Function()>((ref) {return () {final transport = IoAccountHttpTransport(); return (transport: transport, close: transport.close);};})`
- L18 | `mainForegroundTransportFactoryProvider.transport` | composition constructor candidate | `IoAccountHttpTransport()`
- L24 | `<top-level>` | provider declaration | `mainForegroundRelayProvider = FutureProvider.autoDispose.family<({EncryptedRelayFacade relay, KeyLifecycleFacade keys})?, Object>((ref, run) async {var disposed = false; final owned = ref.read(mainForegroundTransportFactoryProvider)(); final transport = owned.transport; ref.onDispose(() {disposed = true; owned.close();}); final account = ref.read(accountSessionFacadeProvider); final tokens = await account.tokenStore.read(); if (disposed || tokens == null) return null; final fence = await account.captureAuthenticatedSession(userId: tokens.userId, deviceId: tokens.deviceId); if (disposed || fence == null) return null; Future<String> token() async {if (disposed || !await account.authenticatedSessionCurrent(fence)) {throw const RelayMailboxException('AUTH_SESSION_EXPIRED');} final current = await account.tokenStore.read(); if (disposed || current == null || !await account.authenticatedSessionCurrent(fence)) {throw const RelayMailboxException('AUTH_SESSION_EXPIRED');} return current.accessToken;} final keys = KeyLifecycleFacade(userId: tokens.userId, deviceId: tokens.deviceId, vault: DeviceKeyVault(userId: tokens.userId, deviceId: tokens.deviceId), gateway: HttpKeyLifecycleGateway(transport), accessToken: token); ref.onDispose(keys.stopScheduling); final mailbox = RelayMailboxFacade(userId: tokens.userId, deviceId: tokens.deviceId, gateway: RelayMailboxGateway(transport), accessToken: token); return (relay: EncryptedRelayFacade(keys: keys, mailbox: mailbox, dao: SyncPersistenceDao(), sessionCurrent: () async => !disposed && await account.authenticatedSessionCurrent(fence)), keys: keys);})`
- L30 | `mainForegroundRelayProvider.owned` | provider access or invalidation candidate | `ref.read(mainForegroundTransportFactoryProvider)`
- L36 | `mainForegroundRelayProvider.account` | provider access or invalidation candidate | `ref.read(accountSessionFacadeProvider)`
- L37 | `mainForegroundRelayProvider.tokens` | provider access or invalidation candidate | `account.tokenStore.read()`
- L46 | `mainForegroundRelayProvider.token` | composition constructor candidate | `const RelayMailboxException('AUTH_SESSION_EXPIRED')`
- L48 | `mainForegroundRelayProvider.token.current` | provider access or invalidation candidate | `account.tokenStore.read()`
- L52 | `mainForegroundRelayProvider.token` | composition constructor candidate | `const RelayMailboxException('AUTH_SESSION_EXPIRED')`
- L57 | `mainForegroundRelayProvider.keys` | composition constructor candidate | `KeyLifecycleFacade(userId: tokens.userId, deviceId: tokens.deviceId, vault: DeviceKeyVault(userId: tokens.userId, deviceId: tokens.deviceId), gateway: HttpKeyLifecycleGateway(transport), accessToken: token)`
- L60 | `mainForegroundRelayProvider.keys` | composition constructor candidate | `DeviceKeyVault(userId: tokens.userId, deviceId: tokens.deviceId)`
- L61 | `mainForegroundRelayProvider.keys` | composition constructor candidate | `HttpKeyLifecycleGateway(transport)`
- L65 | `mainForegroundRelayProvider.mailbox` | composition constructor candidate | `RelayMailboxFacade(userId: tokens.userId, deviceId: tokens.deviceId, gateway: RelayMailboxGateway(transport), accessToken: token)`
- L68 | `mainForegroundRelayProvider.mailbox` | composition constructor candidate | `RelayMailboxGateway(transport)`
- L72 | `mainForegroundRelayProvider` | composition constructor candidate | `EncryptedRelayFacade(keys: keys, mailbox: mailbox, dao: SyncPersistenceDao(), sessionCurrent: () async => !disposed && await account.authenticatedSessionCurrent(fence))`
- L75 | `mainForegroundRelayProvider` | composition constructor candidate | `SyncPersistenceDao()`

## `lib/features/sync/facade/main_indexed_call_projection_facade.dart`

Layer: `facade`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/facade/main_observation_history_composition_provider.dart`

Layer: `facade`; AST sites: 14; broad candidate lines for review: 0.

- L9 | `<top-level>` | provider declaration | `mainObservationHistoryKeyLoaderProvider = Provider<Future<SecretKey> Function()>((ref) => KeyStore.ensureLocalDatabaseKey)`
- L10 | `mainObservationHistoryKeyLoaderProvider` | composition constructor candidate | `Provider<Future<SecretKey> Function()>((ref) => KeyStore.ensureLocalDatabaseKey)`
- L14 | `<top-level>` | provider declaration | `mainCallObservationHistoryFacadeProvider = Provider<MainCallObservationHistoryFacade>((ref) => MainCallObservationHistoryFacade(account: ref.watch(accountSessionFacadeProvider), dao: ref.watch(encryptedRelayDaoProvider), keyLoader: ref.watch(mainObservationHistoryKeyLoaderProvider)))`
- L15 | `mainCallObservationHistoryFacadeProvider` | composition constructor candidate | `Provider<MainCallObservationHistoryFacade>((ref) => MainCallObservationHistoryFacade(account: ref.watch(accountSessionFacadeProvider), dao: ref.watch(encryptedRelayDaoProvider), keyLoader: ref.watch(mainObservationHistoryKeyLoaderProvider)))`
- L16 | `mainCallObservationHistoryFacadeProvider` | composition constructor candidate | `MainCallObservationHistoryFacade(account: ref.watch(accountSessionFacadeProvider), dao: ref.watch(encryptedRelayDaoProvider), keyLoader: ref.watch(mainObservationHistoryKeyLoaderProvider))`
- L17 | `mainCallObservationHistoryFacadeProvider` | provider access or invalidation candidate | `ref.watch(accountSessionFacadeProvider)`
- L18 | `mainCallObservationHistoryFacadeProvider` | provider access or invalidation candidate | `ref.watch(encryptedRelayDaoProvider)`
- L19 | `mainCallObservationHistoryFacadeProvider` | provider access or invalidation candidate | `ref.watch(mainObservationHistoryKeyLoaderProvider)`
- L23 | `<top-level>` | provider declaration | `mainSmsObservationHistoryFacadeProvider = Provider<MainSmsObservationHistoryFacade>((ref) => MainSmsObservationHistoryFacade(account: ref.watch(accountSessionFacadeProvider), dao: ref.watch(encryptedRelayDaoProvider), keyLoader: ref.watch(mainObservationHistoryKeyLoaderProvider)))`
- L24 | `mainSmsObservationHistoryFacadeProvider` | composition constructor candidate | `Provider<MainSmsObservationHistoryFacade>((ref) => MainSmsObservationHistoryFacade(account: ref.watch(accountSessionFacadeProvider), dao: ref.watch(encryptedRelayDaoProvider), keyLoader: ref.watch(mainObservationHistoryKeyLoaderProvider)))`
- L25 | `mainSmsObservationHistoryFacadeProvider` | composition constructor candidate | `MainSmsObservationHistoryFacade(account: ref.watch(accountSessionFacadeProvider), dao: ref.watch(encryptedRelayDaoProvider), keyLoader: ref.watch(mainObservationHistoryKeyLoaderProvider))`
- L26 | `mainSmsObservationHistoryFacadeProvider` | provider access or invalidation candidate | `ref.watch(accountSessionFacadeProvider)`
- L27 | `mainSmsObservationHistoryFacadeProvider` | provider access or invalidation candidate | `ref.watch(encryptedRelayDaoProvider)`
- L28 | `mainSmsObservationHistoryFacadeProvider` | provider access or invalidation candidate | `ref.watch(mainObservationHistoryKeyLoaderProvider)`

## `lib/features/sync/facade/main_pending_call_reader_facade.dart`

Layer: `facade`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/facade/main_sms_observation_history_facade.dart`

Layer: `facade`; AST sites: 3; broad candidate lines for review: 0.

- L54 | `MainSmsObservationHistoryFacade.captureCurrent.subscription` | provider access or invalidation candidate | `_account.sessionChanges.listen((_) => changed = true)`
- L56 | `MainSmsObservationHistoryFacade.captureCurrent.tokens` | provider access or invalidation candidate | `_account.tokenStore.read()`
- L107 | `MainSmsObservationReader.read.page` | provider access or invalidation candidate | `_reader.read(limit: limit, before: before == null ? null : RelayObservationCursor(observedAt: before.observedAt, senderDeviceId: before.senderDeviceId, messageId: before.messageId))`

## `lib/features/sync/facade/message_router.dart`

Layer: `facade`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/facade/native_event_ingress_facade.dart`

Layer: `facade`; AST sites: 3; broad candidate lines for review: 0.

- L6 | `<top-level>` | provider declaration | `nativeEventIngressFacadeProvider = Provider<NativeEventIngressFacade>((ref) => NativeEventIngressFacade())`
- L6 | `nativeEventIngressFacadeProvider` | composition constructor candidate | `Provider<NativeEventIngressFacade>((ref) => NativeEventIngressFacade())`
- L7 | `nativeEventIngressFacadeProvider` | composition constructor candidate | `NativeEventIngressFacade()`

## `lib/features/sync/facade/native_product_event_dispatcher.dart`

Layer: `facade`; AST sites: 3; broad candidate lines for review: 0.

- L8 | `<top-level>` | provider declaration | `nativeProductEventDispatcherProvider = Provider<NativeProductEventDispatcher>((_) => (_, _) async => throw StateError('Native event dispatcher unavailable'))`
- L9 | `nativeProductEventDispatcherProvider` | composition constructor candidate | `Provider<NativeProductEventDispatcher>((_) => (_, _) async => throw StateError('Native event dispatcher unavailable'))`
- L12 | `nativeProductEventDispatcherProvider` | composition constructor candidate | `StateError('Native event dispatcher unavailable')`

## `lib/features/sync/facade/notification_consent_lease.dart`

Layer: `facade`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/facade/notification_relay_coordinator.dart`

Layer: `facade`; AST sites: 1; broad candidate lines for review: 0.

- L67 | `NotificationRelayCoordinator._sessionCurrent.current` | provider access or invalidation candidate | `account.tokenStore.read()`

## `lib/features/sync/facade/relay_mailbox_composition_provider.dart`

Layer: `facade`; AST sites: 14; broad candidate lines for review: 0.

- L9 | `<top-level>` | provider declaration | `relayMailboxTokenStoreProvider = Provider<AccountTokenStore>((ref) => SecureAccountTokenStore())`
- L9 | `relayMailboxTokenStoreProvider` | composition constructor candidate | `Provider<AccountTokenStore>((ref) => SecureAccountTokenStore())`
- L10 | `relayMailboxTokenStoreProvider` | composition constructor candidate | `SecureAccountTokenStore()`
- L13 | `<top-level>` | provider declaration | `relayMailboxTransportProvider = Provider.autoDispose<AccountHttpTransport>((ref) {final transport = IoAccountHttpTransport(); ref.onDispose(transport.close); return transport;})`
- L15 | `relayMailboxTransportProvider.transport` | composition constructor candidate | `IoAccountHttpTransport()`
- L20 | `<top-level>` | provider declaration | `relayMailboxFacadeProvider = FutureProvider.autoDispose<RelayMailboxFacade?>((ref) async {var disposed = false; ref.onDispose(() => disposed = true); final store = ref.watch(relayMailboxTokenStoreProvider); final tokens = await store.read(); if (disposed || tokens == null) return null; return RelayMailboxFacade(userId: tokens.userId, deviceId: tokens.deviceId, gateway: RelayMailboxGateway(ref.watch(relayMailboxTransportProvider)), accessToken: () async {if (disposed) {throw const RelayMailboxException('AUTH_SESSION_EXPIRED');} final current = await store.read(); if (disposed || current == null || current.userId != tokens.userId || current.deviceId != tokens.deviceId) {throw const RelayMailboxException('AUTH_SESSION_EXPIRED');} return current.accessToken;});})`
- L24 | `relayMailboxFacadeProvider.store` | provider access or invalidation candidate | `ref.watch(relayMailboxTokenStoreProvider)`
- L25 | `relayMailboxFacadeProvider.tokens` | provider access or invalidation candidate | `store.read()`
- L27 | `relayMailboxFacadeProvider` | composition constructor candidate | `RelayMailboxFacade(userId: tokens.userId, deviceId: tokens.deviceId, gateway: RelayMailboxGateway(ref.watch(relayMailboxTransportProvider)), accessToken: () async {if (disposed) {throw const RelayMailboxException('AUTH_SESSION_EXPIRED');} final current = await store.read(); if (disposed || current == null || current.userId != tokens.userId || current.deviceId != tokens.deviceId) {throw const RelayMailboxException('AUTH_SESSION_EXPIRED');} return current.accessToken;})`
- L30 | `relayMailboxFacadeProvider` | composition constructor candidate | `RelayMailboxGateway(ref.watch(relayMailboxTransportProvider))`
- L30 | `relayMailboxFacadeProvider` | provider access or invalidation candidate | `ref.watch(relayMailboxTransportProvider)`
- L33 | `relayMailboxFacadeProvider` | composition constructor candidate | `const RelayMailboxException('AUTH_SESSION_EXPIRED')`
- L35 | `relayMailboxFacadeProvider.current` | provider access or invalidation candidate | `store.read()`
- L40 | `relayMailboxFacadeProvider` | composition constructor candidate | `const RelayMailboxException('AUTH_SESSION_EXPIRED')`

## `lib/features/sync/facade/relay_mailbox_facade.dart`

Layer: `facade`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/facade/relay_test_facade.dart`

Layer: `facade`; AST sites: 2; broad candidate lines for review: 0.

- L32 | `RelayTestFacade.create.session` | provider access or invalidation candidate | `account.tokenStore.read()`
- L61 | `RelayTestFacade.sessionCurrent.tokens` | provider access or invalidation candidate | `account.tokenStore.read()`

## `lib/features/sync/facade/replay_retention_composition_provider.dart`

Layer: `facade`; AST sites: 4; broad candidate lines for review: 0.

- L6 | `<top-level>` | provider declaration | `replayRetentionFacadeProvider = Provider.autoDispose<ReplayRetentionFacade>((ref) => ReplayRetentionFacade(dao: SyncPersistenceDao(), sweepHistory: ref.watch(localHistoryFacadeProvider).sweep))`
- L8 | `replayRetentionFacadeProvider` | composition constructor candidate | `ReplayRetentionFacade(dao: SyncPersistenceDao(), sweepHistory: ref.watch(localHistoryFacadeProvider).sweep)`
- L9 | `replayRetentionFacadeProvider` | composition constructor candidate | `SyncPersistenceDao()`
- L10 | `replayRetentionFacadeProvider` | provider access or invalidation candidate | `ref.watch(localHistoryFacadeProvider)`

## `lib/features/sync/facade/replay_retention_facade.dart`

Layer: `facade`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/facade/source_call_transport_facade.dart`

Layer: `facade`; AST sites: 7; broad candidate lines for review: 0.

- L13 | `<top-level>` | provider declaration | `sourceCallTransportFacadeProvider = Provider<SourceCallTransportFacade>((ref) => SourceCallTransportFacade(account: ref.read(accountSessionFacadeProvider), store: SourceCallTransportStore()))`
- L13 | `sourceCallTransportFacadeProvider` | composition constructor candidate | `Provider<SourceCallTransportFacade>((ref) => SourceCallTransportFacade(account: ref.read(accountSessionFacadeProvider), store: SourceCallTransportStore()))`
- L14 | `sourceCallTransportFacadeProvider` | composition constructor candidate | `SourceCallTransportFacade(account: ref.read(accountSessionFacadeProvider), store: SourceCallTransportStore())`
- L15 | `sourceCallTransportFacadeProvider` | provider access or invalidation candidate | `ref.read(accountSessionFacadeProvider)`
- L16 | `sourceCallTransportFacadeProvider` | composition constructor candidate | `SourceCallTransportStore()`
- L71 | `SourceCallTransportFacade._withScope.tokens` | provider access or invalidation candidate | `_account.tokenStore.read()`
- L128 | `SourceCallTransportFacade.read.value` | provider access or invalidation candidate | `_store.read(user, device)`

## `lib/features/sync/facade/source_sms_capture_facade.dart`

Layer: `facade`; AST sites: 1; broad candidate lines for review: 0.

- L36 | `SourceSmsCaptureFacade.read.records` | provider access or invalidation candidate | `_dao.read(user: user, source: source, limit: limit, current: current)`

## `lib/features/sync/facade/source_sms_transport_facade.dart`

Layer: `facade`; AST sites: 7; broad candidate lines for review: 0.

- L11 | `<top-level>` | provider declaration | `sourceSmsTransportFacadeProvider = Provider<SourceSmsTransportFacade>((ref) => SourceSmsTransportFacade(account: ref.read(accountSessionFacadeProvider), store: SourceSmsTransportStore()))`
- L11 | `sourceSmsTransportFacadeProvider` | composition constructor candidate | `Provider<SourceSmsTransportFacade>((ref) => SourceSmsTransportFacade(account: ref.read(accountSessionFacadeProvider), store: SourceSmsTransportStore()))`
- L12 | `sourceSmsTransportFacadeProvider` | composition constructor candidate | `SourceSmsTransportFacade(account: ref.read(accountSessionFacadeProvider), store: SourceSmsTransportStore())`
- L13 | `sourceSmsTransportFacadeProvider` | provider access or invalidation candidate | `ref.read(accountSessionFacadeProvider)`
- L14 | `sourceSmsTransportFacadeProvider` | composition constructor candidate | `SourceSmsTransportStore()`
- L33 | `SourceSmsTransportFacade._withScope.tokens` | provider access or invalidation candidate | `_account.tokenStore.read()`
- L69 | `SourceSmsTransportFacade.read.value` | provider access or invalidation candidate | `_store.read(user, device)`

## `lib/features/sync/facade/sync_facade.dart`

Layer: `facade`; AST sites: 63; broad candidate lines for review: 1.

- L46 | `<top-level>` | provider declaration | `syncFacadeProvider = StateNotifierProvider<SyncFacade, bool>((ref) {return SyncFacade(ref);})`
- L46 | `syncFacadeProvider` | composition constructor candidate | `StateNotifierProvider<SyncFacade, bool>((ref) {return SyncFacade(ref);})`
- L47 | `syncFacadeProvider` | composition constructor candidate | `SyncFacade(ref)`
- L50 | `<top-level>` | provider declaration | `syncConnectingProvider = Provider<bool>((ref) {return ref.watch(syncFacadeProvider.notifier).isConnecting;})`
- L50 | `syncConnectingProvider` | composition constructor candidate | `Provider<bool>((ref) {return ref.watch(syncFacadeProvider.notifier).isConnecting;})`
- L51 | `syncConnectingProvider` | provider access or invalidation candidate | `ref.watch(syncFacadeProvider.notifier)`
- L63 | `<top-level>` | provider declaration | `_syncRecoveryStateProvider = StateProvider<SyncRecoveryState>((ref) => SyncRecoveryState.normal)`
- L63 | `_syncRecoveryStateProvider` | composition constructor candidate | `StateProvider<SyncRecoveryState>((ref) => SyncRecoveryState.normal)`
- L67 | `<top-level>` | provider declaration | `syncRecoveryStateProvider = Provider<SyncRecoveryState>((ref) => ref.watch(_syncRecoveryStateProvider))`
- L67 | `syncRecoveryStateProvider` | composition constructor candidate | `Provider<SyncRecoveryState>((ref) => ref.watch(_syncRecoveryStateProvider))`
- L68 | `syncRecoveryStateProvider` | provider access or invalidation candidate | `ref.watch(_syncRecoveryStateProvider)`
- L164 | `SyncFacade.recoveryState` | provider access or invalidation candidate | `_ref.read(syncRecoveryStateProvider)`
- L180 | `SyncFacade._handleSecureStorageError` | provider access or invalidation candidate | `_ref.read(_syncRecoveryStateProvider.notifier)`
- L184 | `SyncFacade._handleSecureStorageError` | provider access or invalidation candidate | `_reconnectScheduler.invalidate()`
- L185 | `SyncFacade._handleSecureStorageError` | provider access or invalidation candidate | `_peerDiscoveryCoordinator.invalidate()`
- L199 | `SyncFacade._secureRead` | provider access or invalidation candidate | `read()`
- L223 | `SyncFacade._retrySecureStorageAccess` | provider access or invalidation candidate | `_ref.read(_syncRecoveryStateProvider.notifier)`
- L236 | `SyncFacade._retrySecureStorageAccess` | provider access or invalidation candidate | `_ref.read(_syncRecoveryStateProvider.notifier)`
- L346 | `SyncFacade.SyncFacade` | provider access or invalidation candidate | `_ref.read(legacyPairingDispatchProvider)`
- L350 | `SyncFacade.SyncFacade` | provider access or invalidation candidate | `_ref.read(legacyPairingDispatchProvider)`
- L364 | `SyncFacade._dispatchVerifiedProduct` | provider access or invalidation candidate | `_ref.read(verifiedProductEventDispatcherProvider)`
- L387 | `SyncFacade._init` | provider access or invalidation candidate | `_ref.read(nativeEventIngressFacadeProvider)`
- L394 | `SyncFacade._init` | provider access or invalidation candidate | `refresh()`
- L420 | `SyncFacade._init` | provider access or invalidation candidate | `refresh()`
- L435 | `SyncFacade._init` | provider access or invalidation candidate | `_ref.read(smsFacadeProvider.notifier)`
- L439 | `SyncFacade._init` | provider access or invalidation candidate | `refresh()`
- L449 | `SyncFacade.didChangeAppLifecycleState` | provider access or invalidation candidate | `refresh()`
- L491 | `SyncFacade._refresh.statusNotifier` | provider access or invalidation candidate | `_ref.read(connectionStatusProvider.notifier)`
- L542 | `SyncFacade.invalidateNormalConnectionWork` | provider access or invalidation candidate | `_reconnectScheduler.invalidate()`
- L543 | `SyncFacade.invalidateNormalConnectionWork` | provider access or invalidation candidate | `_peerDiscoveryCoordinator.invalidate()`
- L561 | `SyncFacade.updateLocalIp` | provider access or invalidation candidate | `_ref.read(connectionStatusProvider.notifier)`
- L580 | `SyncFacade._startAsSource` | provider access or invalidation candidate | `_ref.read(connectionStatusProvider.notifier)`
- L583 | `SyncFacade._startAsSource` | provider access or invalidation candidate | `_ref.read(connectionStatusProvider.notifier)`
- L639 | `SyncFacade._startAsMain` | provider access or invalidation candidate | `_ref.read(connectionStatusProvider.notifier)`
- L658 | `SyncFacade._startAsMain` | provider access or invalidation candidate | `_ref.read(connectionStatusProvider.notifier)`
- L688 | `SyncFacade._startAsMain` | provider access or invalidation candidate | `_ref.read(connectionStatusProvider.notifier)`
- L739 | `SyncFacade._createSocketManager` | provider access or invalidation candidate | `_ref.read(legacyPairingDispatchProvider)`
- L766 | `SyncFacade._handleSocketConnected` | provider access or invalidation candidate | `_ref.read(connectionStatusProvider.notifier)`
- L853 | `SyncFacade._connectTo` | provider access or invalidation candidate | `_ref.read(connectionStatusProvider.notifier)`
- L891 | `SyncFacade._connectTo` | provider access or invalidation candidate | `_ref.read(connectionStatusProvider.notifier)`
- L898 | `SyncFacade._connectTo` | provider access or invalidation candidate | `_ref.read(connectionStatusProvider.notifier)`
- L906 | `SyncFacade._connectTo` | provider access or invalidation candidate | `_ref.read(connectionStatusProvider.notifier)`
- L934 | `SyncFacade._rememberKnownNetwork.localIp` | provider access or invalidation candidate | `_ref.read(connectionStatusProvider)`
- L1006 | `SyncFacade._onDiscovered` | provider access or invalidation candidate | `_ref.read(connectionStatusProvider.notifier)`
- L1025 | `SyncFacade._recordDiscoveredAddress` | provider access or invalidation candidate | `_ref.read(peerFacadeProvider.notifier)`
- L1026 | `SyncFacade._recordDiscoveredAddress` | provider access or invalidation candidate | `_ref.read(connectionStatusProvider.notifier)`
- L1064 | `SyncFacade._handleNetworkChangedEvent` | provider access or invalidation candidate | `_ref.read(connectionStatusProvider.notifier)`
- L1069 | `SyncFacade._handleNetworkChangedEvent` | provider access or invalidation candidate | `_reconnectScheduler.invalidate()`
- L1070 | `SyncFacade._handleNetworkChangedEvent` | provider access or invalidation candidate | `_peerDiscoveryCoordinator.invalidate()`
- L1187 | `SyncFacade.forceReconnect.statusNotifier` | provider access or invalidation candidate | `_ref.read(connectionStatusProvider.notifier)`
- L1198 | `SyncFacade.forceReconnect.result` | provider access or invalidation candidate | `refresh()`
- L1217 | `SyncFacade.forceReconnect` | provider access or invalidation candidate | `_reconnectScheduler.invalidate()`
- L1218 | `SyncFacade.forceReconnect` | provider access or invalidation candidate | `_peerDiscoveryCoordinator.invalidate()`
- L1261 | `SyncFacade._parallelForceConnect.localIp` | provider access or invalidation candidate | `_ref.read(connectionStatusProvider)`
- L1443 | `SyncFacade._notify` | provider access or invalidation candidate | `_ref.read(notificationPresentationFacadeProvider)`
- L1473 | `SyncFacade.sendCallNotification` | provider access or invalidation candidate | `_ref.read(callFacadeProvider.notifier)`
- L1478 | `SyncFacade.sendCallRejected` | provider access or invalidation candidate | `_ref.read(callFacadeProvider.notifier)`
- L1481 | `SyncFacade.sendSmsNotification` | provider access or invalidation candidate | `_ref.read(smsFacadeProvider.notifier)`
- L1491 | `SyncFacade.sendReplySms` | provider access or invalidation candidate | `_ref.read(smsFacadeProvider.notifier)`
- L1601 | `SyncFacade._onQueueItemFailed` | provider access or invalidation candidate | `_ref.read(legacyQueueFailureDispatcherProvider)`
- L1633 | `SyncFacade._stopMachinery` | provider access or invalidation candidate | `_ref.read(connectionStatusProvider.notifier)`
- L1648 | `SyncFacade._performStopAll` | provider access or invalidation candidate | `_reconnectScheduler.invalidate()`
- L1649 | `SyncFacade._performStopAll` | provider access or invalidation candidate | `_peerDiscoveryCoordinator.invalidate()`
- L79 | `SyncFacade` | review: `final Ref _ref;`

## `lib/features/sync/facade/verified_product_event.dart`

Layer: `facade`; AST sites: 3; broad candidate lines for review: 0.

- L28 | `<top-level>` | provider declaration | `verifiedProductEventDispatcherProvider = Provider<VerifiedProductEventDispatcher>((_) => (_) async => throw StateError('Verified product dispatcher unavailable'))`
- L29 | `verifiedProductEventDispatcherProvider` | composition constructor candidate | `Provider<VerifiedProductEventDispatcher>((_) => (_) async => throw StateError('Verified product dispatcher unavailable'))`
- L32 | `verifiedProductEventDispatcherProvider` | composition constructor candidate | `StateError('Verified product dispatcher unavailable')`

## `lib/features/sync/service/foreground_notification_consent_service.dart`

Layer: `service`; AST sites: 3; broad candidate lines for review: 0.

- L6 | `<top-level>` | provider declaration | `foregroundNotificationConsentProvider = ChangeNotifierProvider<ForegroundNotificationConsentController>((ref) => ForegroundNotificationConsentController())`
- L7 | `foregroundNotificationConsentProvider` | composition constructor candidate | `ChangeNotifierProvider<ForegroundNotificationConsentController>((ref) => ForegroundNotificationConsentController())`
- L8 | `foregroundNotificationConsentProvider` | composition constructor candidate | `ForegroundNotificationConsentController()`

## `lib/features/sync/service/foreground_sms_ingress_service.dart`

Layer: `service`; AST sites: 12; broad candidate lines for review: 1.

- L15 | `<top-level>` | provider declaration | `foregroundSmsIngressServiceProvider = Provider<ForegroundSmsIngressService>((ref) {final native = ref.read(nativeEventIngressFacadeProvider); final service = ForegroundSmsIngressService(native, ref.read(sourcePurposeConsentServiceProvider), ref.read(sourceSmsTransportServiceProvider), coordinator: _engineCoordinator ??= ForegroundSmsNativeCoordinator(native)); ref.onDispose(service.dispose); return service;})`
- L16 | `foregroundSmsIngressServiceProvider` | composition constructor candidate | `Provider<ForegroundSmsIngressService>((ref) {final native = ref.read(nativeEventIngressFacadeProvider); final service = ForegroundSmsIngressService(native, ref.read(sourcePurposeConsentServiceProvider), ref.read(sourceSmsTransportServiceProvider), coordinator: _engineCoordinator ??= ForegroundSmsNativeCoordinator(native)); ref.onDispose(service.dispose); return service;})`
- L17 | `foregroundSmsIngressServiceProvider.native` | provider access or invalidation candidate | `ref.read(nativeEventIngressFacadeProvider)`
- L18 | `foregroundSmsIngressServiceProvider.service` | composition constructor candidate | `ForegroundSmsIngressService(native, ref.read(sourcePurposeConsentServiceProvider), ref.read(sourceSmsTransportServiceProvider), coordinator: _engineCoordinator ??= ForegroundSmsNativeCoordinator(native))`
- L20 | `foregroundSmsIngressServiceProvider.service` | provider access or invalidation candidate | `ref.read(sourcePurposeConsentServiceProvider)`
- L21 | `foregroundSmsIngressServiceProvider.service` | provider access or invalidation candidate | `ref.read(sourceSmsTransportServiceProvider)`
- L22 | `foregroundSmsIngressServiceProvider.service` | composition constructor candidate | `ForegroundSmsNativeCoordinator(native)`
- L115 | `ForegroundSmsIngressService.ForegroundSmsIngressService` | provider access or invalidation candidate | `_consent.changes.listen((_) => _invalidate())`
- L116 | `ForegroundSmsIngressService.ForegroundSmsIngressService` | provider access or invalidation candidate | `_selection.selectionChanges.listen((_) => _invalidate())`
- L117 | `ForegroundSmsIngressService.ForegroundSmsIngressService` | provider access or invalidation candidate | `_selection.sessionChanges.listen((_) => _invalidate())`
- L202 | `ForegroundSmsIngressService._invalidate` | provider access or invalidation candidate | `_selection.read()`
- L218 | `ForegroundSmsIngressService._invalidate` | provider access or invalidation candidate | `_selection.read()`
- L11 | `<top-level>` | review: `// first facade and pending token across ProviderContainers in this isolate.`

## `lib/features/sync/service/legacy_queue_failure_service.dart`

Layer: `service`; AST sites: 5; broad candidate lines for review: 1.

- L6 | `<top-level>` | provider declaration | `legacyQueueFailureServiceProvider = Provider<LegacyQueueFailureService>(LegacyQueueFailureService.new)`
- L6 | `legacyQueueFailureServiceProvider` | composition constructor candidate | `Provider<LegacyQueueFailureService>(LegacyQueueFailureService.new)`
- L7 | `legacyQueueFailureServiceProvider` | composition constructor tear-off candidate | `LegacyQueueFailureService.new`
- L17 | `LegacyQueueFailureService.dispatch` | provider access or invalidation candidate | `_ref.read(smsFacadeProvider.notifier)`
- L21 | `LegacyQueueFailureService.dispatch` | provider access or invalidation candidate | `_ref.read(callFacadeProvider.notifier)`
- L12 | `LegacyQueueFailureService` | review: `final Ref _ref;`

## `lib/features/sync/service/legacy_sync_service.dart`

Layer: `service`; AST sites: 14; broad candidate lines for review: 1.

- L35 | `<top-level>` | provider declaration | `legacyConnectionStatusServiceProvider = Provider<LegacyConnectionStatus>((ref) {final value = ref.watch(status.connectionStatusProvider); return LegacyConnectionStatus(serverRunning: value.serverRunning, connectAttempts: value.connectAttempts, lastBeaconAt: value.lastBeaconAt, lastError: value.lastErrorCode == null ? null : LegacyConnectionError.values.byName(value.lastErrorCode!.name), forceConnectActive: value.forceConnectActive, discovery: LegacyDiscovery.values.byName(value.discoveryState.name));})`
- L35 | `legacyConnectionStatusServiceProvider` | composition constructor candidate | `Provider<LegacyConnectionStatus>((ref) {final value = ref.watch(status.connectionStatusProvider); return LegacyConnectionStatus(serverRunning: value.serverRunning, connectAttempts: value.connectAttempts, lastBeaconAt: value.lastBeaconAt, lastError: value.lastErrorCode == null ? null : LegacyConnectionError.values.byName(value.lastErrorCode!.name), forceConnectActive: value.forceConnectActive, discovery: LegacyDiscovery.values.byName(value.discoveryState.name));})`
- L38 | `legacyConnectionStatusServiceProvider.value` | provider access or invalidation candidate | `ref.watch(status.connectionStatusProvider)`
- L39 | `legacyConnectionStatusServiceProvider` | composition constructor candidate | `LegacyConnectionStatus(serverRunning: value.serverRunning, connectAttempts: value.connectAttempts, lastBeaconAt: value.lastBeaconAt, lastError: value.lastErrorCode == null ? null : LegacyConnectionError.values.byName(value.lastErrorCode!.name), forceConnectActive: value.forceConnectActive, discovery: LegacyDiscovery.values.byName(value.discoveryState.name))`
- L50 | `<top-level>` | provider declaration | `legacyConnectedServiceProvider = Provider<bool>((ref) => ref.watch(sync.syncFacadeProvider))`
- L50 | `legacyConnectedServiceProvider` | composition constructor candidate | `Provider<bool>((ref) => ref.watch(sync.syncFacadeProvider))`
- L51 | `legacyConnectedServiceProvider` | provider access or invalidation candidate | `ref.watch(sync.syncFacadeProvider)`
- L53 | `<top-level>` | provider declaration | `legacyConnectingServiceProvider = Provider<bool>((ref) => ref.watch(sync.syncConnectingProvider))`
- L53 | `legacyConnectingServiceProvider` | composition constructor candidate | `Provider<bool>((ref) => ref.watch(sync.syncConnectingProvider))`
- L54 | `legacyConnectingServiceProvider` | provider access or invalidation candidate | `ref.watch(sync.syncConnectingProvider)`
- L56 | `<top-level>` | provider declaration | `legacySyncServiceProvider = Provider<LegacySyncService>(LegacySyncService.new)`
- L56 | `legacySyncServiceProvider` | composition constructor candidate | `Provider<LegacySyncService>(LegacySyncService.new)`
- L57 | `legacySyncServiceProvider` | composition constructor tear-off candidate | `LegacySyncService.new`
- L64 | `LegacySyncService.forceReconnect` | provider access or invalidation candidate | `_ref.read(sync.syncFacadeProvider.notifier)`
- L62 | `LegacySyncService` | review: `final Ref _ref;`

## `lib/features/sync/service/main_call_observation_history_service.dart`

Layer: `service`; AST sites: 1; broad candidate lines for review: 0.

- L52 | `MainCallObservationHistory.read.page` | provider access or invalidation candidate | `_reader.read(limit: limit, before: before?._value)`

## `lib/features/sync/service/main_call_scoped_compaction_service.dart`

Layer: `service`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/service/main_consumed_call_update_ack_service.dart`

Layer: `service`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/service/main_mixed_observation_evidence_service.dart`

Layer: `service`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/service/main_mixed_observation_page_service.dart`

Layer: `service`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/service/main_observation_foreground_service.dart`

Layer: `service`; AST sites: 16; broad candidate lines for review: 0.

- L12 | `<top-level>` | provider declaration | `mainObservationForegroundClockProvider = Provider<DateTime Function()>((ref) => DateTime.now)`
- L12 | `mainObservationForegroundClockProvider` | composition constructor candidate | `Provider<DateTime Function()>((ref) => DateTime.now)`
- L16 | `<top-level>` | provider declaration | `mainObservationForegroundServiceProvider = Provider<MainObservationForegroundService>((ref) {final account = ref.read(accountSessionFacadeProvider); final service = MainObservationForegroundService(changes: account.sessionChanges, committed: account.authenticatedSessionCommitted, run: (current) async {final run = Object(); final provider = mainForegroundRelayProvider(run); final keepAlive = ref.listen(provider, (_, _) {}); try {final composition = await ref.read(provider.future); if (!current() || composition == null) {throw StateError('Main unavailable');} final receiver = MainObservationReceiveService(relay: () async => composition.relay, compactor: ref.read(mainCallCompactionFacadeProvider), policy: MainObservationPolicyService(account: account, keys: () async => composition.keys, clock: ref.read(mainObservationForegroundClockProvider))); return await receiver.checkNow(current: current);} finally {keepAlive.close();}}); ref.onDispose(service.dispose); return service;})`
- L17 | `mainObservationForegroundServiceProvider` | composition constructor candidate | `Provider<MainObservationForegroundService>((ref) {final account = ref.read(accountSessionFacadeProvider); final service = MainObservationForegroundService(changes: account.sessionChanges, committed: account.authenticatedSessionCommitted, run: (current) async {final run = Object(); final provider = mainForegroundRelayProvider(run); final keepAlive = ref.listen(provider, (_, _) {}); try {final composition = await ref.read(provider.future); if (!current() || composition == null) {throw StateError('Main unavailable');} final receiver = MainObservationReceiveService(relay: () async => composition.relay, compactor: ref.read(mainCallCompactionFacadeProvider), policy: MainObservationPolicyService(account: account, keys: () async => composition.keys, clock: ref.read(mainObservationForegroundClockProvider))); return await receiver.checkNow(current: current);} finally {keepAlive.close();}}); ref.onDispose(service.dispose); return service;})`
- L18 | `mainObservationForegroundServiceProvider.account` | provider access or invalidation candidate | `ref.read(accountSessionFacadeProvider)`
- L19 | `mainObservationForegroundServiceProvider.service` | composition constructor candidate | `MainObservationForegroundService(changes: account.sessionChanges, committed: account.authenticatedSessionCommitted, run: (current) async {final run = Object(); final provider = mainForegroundRelayProvider(run); final keepAlive = ref.listen(provider, (_, _) {}); try {final composition = await ref.read(provider.future); if (!current() || composition == null) {throw StateError('Main unavailable');} final receiver = MainObservationReceiveService(relay: () async => composition.relay, compactor: ref.read(mainCallCompactionFacadeProvider), policy: MainObservationPolicyService(account: account, keys: () async => composition.keys, clock: ref.read(mainObservationForegroundClockProvider))); return await receiver.checkNow(current: current);} finally {keepAlive.close();}})`
- L23 | `mainObservationForegroundServiceProvider.service.run` | composition constructor candidate | `Object()`
- L25 | `mainObservationForegroundServiceProvider.service.keepAlive` | provider access or invalidation candidate | `ref.listen(provider, (_, _) {})`
- L27 | `mainObservationForegroundServiceProvider.service.composition` | provider access or invalidation candidate | `ref.read(provider.future)`
- L29 | `mainObservationForegroundServiceProvider.service` | composition constructor candidate | `StateError('Main unavailable')`
- L31 | `mainObservationForegroundServiceProvider.service.receiver` | composition constructor candidate | `MainObservationReceiveService(relay: () async => composition.relay, compactor: ref.read(mainCallCompactionFacadeProvider), policy: MainObservationPolicyService(account: account, keys: () async => composition.keys, clock: ref.read(mainObservationForegroundClockProvider)))`
- L33 | `mainObservationForegroundServiceProvider.service.receiver` | provider access or invalidation candidate | `ref.read(mainCallCompactionFacadeProvider)`
- L34 | `mainObservationForegroundServiceProvider.service.receiver` | composition constructor candidate | `MainObservationPolicyService(account: account, keys: () async => composition.keys, clock: ref.read(mainObservationForegroundClockProvider))`
- L37 | `mainObservationForegroundServiceProvider.service.receiver` | provider access or invalidation candidate | `ref.read(mainObservationForegroundClockProvider)`
- L57 | `MainObservationForegroundService.MainObservationForegroundService` | provider access or invalidation candidate | `changes.listen((_) {_generation++; _armed = false; _pending = false; lastResult = null; failed = false;})`
- L64 | `MainObservationForegroundService.MainObservationForegroundService` | provider access or invalidation candidate | `committed?.listen((_) {if (_disposed || _armed) return; _armed = true; if (!_foreground) return; if (_running) {if (_runningGeneration != _generation) _pending = true;} else {unawaited(_start());}})`

## `lib/features/sync/service/main_observation_history_dependencies.dart`

Layer: `service`; AST sites: 8; broad candidate lines for review: 0.

- L9 | `<top-level>` | provider declaration | `mainCallObservationHistoryServiceProvider = Provider<MainCallObservationHistoryService?>((ref) => MainCallObservationHistoryService(ref.watch(mainCallObservationHistoryFacadeProvider)))`
- L10 | `mainCallObservationHistoryServiceProvider` | composition constructor candidate | `Provider<MainCallObservationHistoryService?>((ref) => MainCallObservationHistoryService(ref.watch(mainCallObservationHistoryFacadeProvider)))`
- L11 | `mainCallObservationHistoryServiceProvider` | composition constructor candidate | `MainCallObservationHistoryService(ref.watch(mainCallObservationHistoryFacadeProvider))`
- L12 | `mainCallObservationHistoryServiceProvider` | provider access or invalidation candidate | `ref.watch(mainCallObservationHistoryFacadeProvider)`
- L15 | `<top-level>` | provider declaration | `mainSmsObservationHistoryServiceProvider = Provider<MainSmsObservationHistoryService?>((ref) => MainSmsObservationHistoryService(ref.watch(mainSmsObservationHistoryFacadeProvider)))`
- L16 | `mainSmsObservationHistoryServiceProvider` | composition constructor candidate | `Provider<MainSmsObservationHistoryService?>((ref) => MainSmsObservationHistoryService(ref.watch(mainSmsObservationHistoryFacadeProvider)))`
- L17 | `mainSmsObservationHistoryServiceProvider` | composition constructor candidate | `MainSmsObservationHistoryService(ref.watch(mainSmsObservationHistoryFacadeProvider))`
- L18 | `mainSmsObservationHistoryServiceProvider` | provider access or invalidation candidate | `ref.watch(mainSmsObservationHistoryFacadeProvider)`

## `lib/features/sync/service/main_observation_history_lifecycle_service.dart`

Layer: `service`; AST sites: 8; broad candidate lines for review: 0.

- L8 | `<top-level>` | provider declaration | `mainObservationHistoryInvalidationsProvider = Provider<Stream<void>>((ref) => ref.watch(accountSessionFacadeProvider).sessionChanges)`
- L8 | `mainObservationHistoryInvalidationsProvider` | composition constructor candidate | `Provider<Stream<void>>((ref) => ref.watch(accountSessionFacadeProvider).sessionChanges)`
- L9 | `mainObservationHistoryInvalidationsProvider` | provider access or invalidation candidate | `ref.watch(accountSessionFacadeProvider)`
- L13 | `<top-level>` | provider declaration | `mainSmsHistoryInvalidationsProvider = Provider.autoDispose<Stream<void>>((ref) {final changes = StreamController<void>.broadcast(sync: true); final account = ref.watch(mainObservationHistoryInvalidationsProvider).listen((_) => changes.add(null)); ref.listen(peerFacadeProvider, (previous, next) {if (previous?.role == 'main' && next?.role != 'main') {changes.add(null);}}); ref.onDispose(() {account.cancel(); changes.close();}); return changes.stream;})`
- L16 | `mainSmsHistoryInvalidationsProvider.changes` | composition constructor candidate | `StreamController<void>.broadcast(sync: true)`
- L17 | `mainSmsHistoryInvalidationsProvider.account` | provider access or invalidation candidate | `ref.watch(mainObservationHistoryInvalidationsProvider).listen((_) => changes.add(null))`
- L17 | `mainSmsHistoryInvalidationsProvider.account` | provider access or invalidation candidate | `ref.watch(mainObservationHistoryInvalidationsProvider)`
- L20 | `mainSmsHistoryInvalidationsProvider` | provider access or invalidation candidate | `ref.listen(peerFacadeProvider, (previous, next) {if (previous?.role == 'main' && next?.role != 'main') {changes.add(null);}})`

## `lib/features/sync/service/main_observation_lookahead_service.dart`

Layer: `service`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/service/main_observation_policy_service.dart`

Layer: `service`; AST sites: 5; broad candidate lines for review: 0.

- L14 | `<top-level>` | provider declaration | `mainObservationPolicyServiceProvider = Provider<MainObservationPolicyService>((ref) => MainObservationPolicyService(account: ref.read(accountSessionFacadeProvider), keys: () => ref.read(keyLifecycleFacadeProvider.future)))`
- L15 | `mainObservationPolicyServiceProvider` | composition constructor candidate | `Provider<MainObservationPolicyService>((ref) => MainObservationPolicyService(account: ref.read(accountSessionFacadeProvider), keys: () => ref.read(keyLifecycleFacadeProvider.future)))`
- L16 | `mainObservationPolicyServiceProvider` | composition constructor candidate | `MainObservationPolicyService(account: ref.read(accountSessionFacadeProvider), keys: () => ref.read(keyLifecycleFacadeProvider.future))`
- L17 | `mainObservationPolicyServiceProvider` | provider access or invalidation candidate | `ref.read(accountSessionFacadeProvider)`
- L18 | `mainObservationPolicyServiceProvider` | provider access or invalidation candidate | `ref.read(keyLifecycleFacadeProvider.future)`

## `lib/features/sync/service/main_observation_receive_service.dart`

Layer: `service`; AST sites: 5; broad candidate lines for review: 0.

- L31 | `<top-level>` | provider declaration | `mainObservationReceiveServiceProvider = Provider.autoDispose<MainObservationReceiveService>((ref) {final relay = ref.watch(encryptedRelayFacadeProvider.future); final policy = ref.read(mainObservationPolicyServiceProvider); var disposed = false; ref.onDispose(() => disposed = true); return MainObservationReceiveService(relay: () => relay, policy: policy, compactor: ref.read(mainCallCompactionFacadeProvider), alive: () => !disposed);})`
- L33 | `mainObservationReceiveServiceProvider.relay` | provider access or invalidation candidate | `ref.watch(encryptedRelayFacadeProvider.future)`
- L34 | `mainObservationReceiveServiceProvider.policy` | provider access or invalidation candidate | `ref.read(mainObservationPolicyServiceProvider)`
- L37 | `mainObservationReceiveServiceProvider` | composition constructor candidate | `MainObservationReceiveService(relay: () => relay, policy: policy, compactor: ref.read(mainCallCompactionFacadeProvider), alive: () => !disposed)`
- L40 | `mainObservationReceiveServiceProvider` | provider access or invalidation candidate | `ref.read(mainCallCompactionFacadeProvider)`

## `lib/features/sync/service/main_selected_call_update_service.dart`

Layer: `service`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/service/main_sms_observation_history_service.dart`

Layer: `service`; AST sites: 1; broad candidate lines for review: 0.

- L56 | `MainSmsObservationHistory.read.page` | provider access or invalidation candidate | `_reader.read(limit: limit, before: before?._value)`

## `lib/features/sync/service/main_stored_observation_ack_service.dart`

Layer: `service`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/service/native_event_ingress_service.dart`

Layer: `service`; AST sites: 5; broad candidate lines for review: 0.

- L5 | `<top-level>` | provider declaration | `nativeEventIngressServiceProvider = Provider<NativeEventIngressService>((ref) {final service = NativeEventIngressService(ref.read(nativeEventIngressFacadeProvider), (type, data) => ref.read(nativeProductEventDispatcherProvider)(type, data)); ref.onDispose(service.dispose); return service;})`
- L5 | `nativeEventIngressServiceProvider` | composition constructor candidate | `Provider<NativeEventIngressService>((ref) {final service = NativeEventIngressService(ref.read(nativeEventIngressFacadeProvider), (type, data) => ref.read(nativeProductEventDispatcherProvider)(type, data)); ref.onDispose(service.dispose); return service;})`
- L8 | `nativeEventIngressServiceProvider.service` | composition constructor candidate | `NativeEventIngressService(ref.read(nativeEventIngressFacadeProvider), (type, data) => ref.read(nativeProductEventDispatcherProvider)(type, data))`
- L9 | `nativeEventIngressServiceProvider.service` | provider access or invalidation candidate | `ref.read(nativeEventIngressFacadeProvider)`
- L10 | `nativeEventIngressServiceProvider.service` | provider access or invalidation candidate | `ref.read(nativeProductEventDispatcherProvider)`

## `lib/features/sync/service/native_product_event_service.dart`

Layer: `service`; AST sites: 15; broad candidate lines for review: 1.

- L16 | `<top-level>` | provider declaration | `nativeProductEventServiceProvider = Provider<NativeProductEventService>(NativeProductEventService.new)`
- L16 | `nativeProductEventServiceProvider` | composition constructor candidate | `Provider<NativeProductEventService>(NativeProductEventService.new)`
- L17 | `nativeProductEventServiceProvider` | composition constructor tear-off candidate | `NativeProductEventService.new`
- L28 | `NativeProductEventService.dispatch.consent` | provider access or invalidation candidate | `_ref.read(foregroundNotificationConsentProvider)`
- L34 | `NativeProductEventService.dispatch` | provider access or invalidation candidate | `_ref.read(syncFacadeProvider.notifier)`
- L41 | `NativeProductEventService.dispatch` | provider access or invalidation candidate | `_ref.read(callFacadeProvider.notifier)`
- L48 | `NativeProductEventService.dispatch` | provider access or invalidation candidate | `_ref.read(notificationFacadeProvider.notifier)`
- L59 | `NativeProductEventService.dispatch.coordinator` | provider access or invalidation candidate | `_ref.read(notificationRelayCoordinatorProvider.future)`
- L110 | `NativeProductEventService.dispatch` | provider access or invalidation candidate | `_ref.read(notificationFacadeProvider.notifier)`
- L117 | `NativeProductEventService._dispatchSms.selection` | provider access or invalidation candidate | `_ref.read(sourceSmsTransportServiceProvider)`
- L121 | `NativeProductEventService._dispatchSms` | provider access or invalidation candidate | `selection.read()`
- L129 | `NativeProductEventService._dispatchSms.sms` | provider access or invalidation candidate | `_ref.read(smsFacadeProvider.notifier)`
- L134 | `NativeProductEventService._dispatchSms` | provider access or invalidation candidate | `_ref.read(syncFacadeProvider.notifier)`
- L145 | `NativeProductEventService._dispatchSms.ingress` | provider access or invalidation candidate | `_ref.read(foregroundSmsIngressServiceProvider)`
- L152 | `NativeProductEventService._dispatchSms` | provider access or invalidation candidate | `_ref.read(sourceSmsNativeRouteServiceProvider.future)`
- L22 | `NativeProductEventService` | review: `final Ref _ref;`

## `lib/features/sync/service/notification_relay_service.dart`

Layer: `service`; AST sites: 10; broad candidate lines for review: 0.

- L9 | `<top-level>` | provider declaration | `notificationRelayCoordinatorProvider = FutureProvider<NotificationRelayCoordinator?>((ref) async {final account = ref.watch(accountSessionFacadeProvider); final keys = await ref.watch(keyLifecycleFacadeProvider.future); final relay = await ref.watch(encryptedRelayFacadeProvider.future); final tokens = await account.tokenStore.read(); if (keys == null || relay == null || tokens == null || keys.userId != tokens.userId || keys.deviceId != tokens.deviceId) {return null;} final coordinator = NotificationRelayCoordinator(account: account, keys: keys, relay: relay, dao: ref.read(encryptedRelayDaoProvider), consent: ref.read(foregroundNotificationConsentProvider), tokens: tokens, watched: (package) => ref.read(watchedAppsProvider.notifier).isWatched(package)); await coordinator.discardHeld(); ref.onDispose(coordinator.dispose); return coordinator;})`
- L10 | `notificationRelayCoordinatorProvider` | composition constructor candidate | `FutureProvider<NotificationRelayCoordinator?>((ref) async {final account = ref.watch(accountSessionFacadeProvider); final keys = await ref.watch(keyLifecycleFacadeProvider.future); final relay = await ref.watch(encryptedRelayFacadeProvider.future); final tokens = await account.tokenStore.read(); if (keys == null || relay == null || tokens == null || keys.userId != tokens.userId || keys.deviceId != tokens.deviceId) {return null;} final coordinator = NotificationRelayCoordinator(account: account, keys: keys, relay: relay, dao: ref.read(encryptedRelayDaoProvider), consent: ref.read(foregroundNotificationConsentProvider), tokens: tokens, watched: (package) => ref.read(watchedAppsProvider.notifier).isWatched(package)); await coordinator.discardHeld(); ref.onDispose(coordinator.dispose); return coordinator;})`
- L11 | `notificationRelayCoordinatorProvider.account` | provider access or invalidation candidate | `ref.watch(accountSessionFacadeProvider)`
- L12 | `notificationRelayCoordinatorProvider.keys` | provider access or invalidation candidate | `ref.watch(keyLifecycleFacadeProvider.future)`
- L13 | `notificationRelayCoordinatorProvider.relay` | provider access or invalidation candidate | `ref.watch(encryptedRelayFacadeProvider.future)`
- L14 | `notificationRelayCoordinatorProvider.tokens` | provider access or invalidation candidate | `account.tokenStore.read()`
- L22 | `notificationRelayCoordinatorProvider.coordinator` | composition constructor candidate | `NotificationRelayCoordinator(account: account, keys: keys, relay: relay, dao: ref.read(encryptedRelayDaoProvider), consent: ref.read(foregroundNotificationConsentProvider), tokens: tokens, watched: (package) => ref.read(watchedAppsProvider.notifier).isWatched(package))`
- L26 | `notificationRelayCoordinatorProvider.coordinator` | provider access or invalidation candidate | `ref.read(encryptedRelayDaoProvider)`
- L27 | `notificationRelayCoordinatorProvider.coordinator` | provider access or invalidation candidate | `ref.read(foregroundNotificationConsentProvider)`
- L30 | `notificationRelayCoordinatorProvider.coordinator` | provider access or invalidation candidate | `ref.read(watchedAppsProvider.notifier)`

## `lib/features/sync/service/source_call_observation_service.dart`

Layer: `service`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/service/source_call_transport_service.dart`

Layer: `service`; AST sites: 6; broad candidate lines for review: 0.

- L7 | `<top-level>` | provider declaration | `sourceCallTransportServiceProvider = Provider<SourceCallTransportService>((ref) {final service = SourceCallTransportService(ref.read(sourceCallTransportFacadeProvider)); ref.onDispose(service.dispose); return service;})`
- L7 | `sourceCallTransportServiceProvider` | composition constructor candidate | `Provider<SourceCallTransportService>((ref) {final service = SourceCallTransportService(ref.read(sourceCallTransportFacadeProvider)); ref.onDispose(service.dispose); return service;})`
- L9 | `sourceCallTransportServiceProvider.service` | composition constructor candidate | `SourceCallTransportService(ref.read(sourceCallTransportFacadeProvider))`
- L10 | `sourceCallTransportServiceProvider.service` | provider access or invalidation candidate | `ref.read(sourceCallTransportFacadeProvider)`
- L21 | `SourceCallTransportService.SourceCallTransportService` | provider access or invalidation candidate | `_facade.sessionChanges.listen((_) {_generation++; SourceCallTransportFacade.invalidateSharedRevision();})`
- L47 | `SourceCallTransportService.read.value` | provider access or invalidation candidate | `_facade.read(current: () => current(generation))`

## `lib/features/sync/service/source_observation_lease_guard.dart`

Layer: `service`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/service/source_observation_outbox_service.dart`

Layer: `service`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/service/source_sms_capture_service.dart`

Layer: `service`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/service/source_sms_native_route_service.dart`

Layer: `service`; AST sites: 8; broad candidate lines for review: 0.

- L10 | `<top-level>` | provider declaration | `sourceSmsNativeRouteServiceProvider = FutureProvider<SourceSmsNativeRouteService?>((ref) async {final relay = await ref.watch(encryptedRelayFacadeProvider.future); if (relay == null) return null; final consent = ref.read(sourcePurposeConsentServiceProvider); return SourceSmsNativeRouteService((current) => SourceSmsObservationService(sms: ref.read(smsFacadeProvider.notifier), outbox: SourceObservationOutboxService(relay: relay, consent: consent, additionalCurrent: current)));})`
- L11 | `sourceSmsNativeRouteServiceProvider` | composition constructor candidate | `FutureProvider<SourceSmsNativeRouteService?>((ref) async {final relay = await ref.watch(encryptedRelayFacadeProvider.future); if (relay == null) return null; final consent = ref.read(sourcePurposeConsentServiceProvider); return SourceSmsNativeRouteService((current) => SourceSmsObservationService(sms: ref.read(smsFacadeProvider.notifier), outbox: SourceObservationOutboxService(relay: relay, consent: consent, additionalCurrent: current)));})`
- L12 | `sourceSmsNativeRouteServiceProvider.relay` | provider access or invalidation candidate | `ref.watch(encryptedRelayFacadeProvider.future)`
- L14 | `sourceSmsNativeRouteServiceProvider.consent` | provider access or invalidation candidate | `ref.read(sourcePurposeConsentServiceProvider)`
- L15 | `sourceSmsNativeRouteServiceProvider` | composition constructor candidate | `SourceSmsNativeRouteService((current) => SourceSmsObservationService(sms: ref.read(smsFacadeProvider.notifier), outbox: SourceObservationOutboxService(relay: relay, consent: consent, additionalCurrent: current)))`
- L16 | `sourceSmsNativeRouteServiceProvider` | composition constructor candidate | `SourceSmsObservationService(sms: ref.read(smsFacadeProvider.notifier), outbox: SourceObservationOutboxService(relay: relay, consent: consent, additionalCurrent: current))`
- L17 | `sourceSmsNativeRouteServiceProvider` | provider access or invalidation candidate | `ref.read(smsFacadeProvider.notifier)`
- L18 | `sourceSmsNativeRouteServiceProvider` | composition constructor candidate | `SourceObservationOutboxService(relay: relay, consent: consent, additionalCurrent: current)`

## `lib/features/sync/service/source_sms_observation_service.dart`

Layer: `service`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/service/source_sms_transport_service.dart`

Layer: `service`; AST sites: 6; broad candidate lines for review: 0.

- L8 | `<top-level>` | provider declaration | `sourceSmsTransportServiceProvider = Provider<SourceSmsTransportService>((ref) {final service = SourceSmsTransportService(ref.read(sourceSmsTransportFacadeProvider)); ref.onDispose(service.dispose); return service;})`
- L8 | `sourceSmsTransportServiceProvider` | composition constructor candidate | `Provider<SourceSmsTransportService>((ref) {final service = SourceSmsTransportService(ref.read(sourceSmsTransportFacadeProvider)); ref.onDispose(service.dispose); return service;})`
- L11 | `sourceSmsTransportServiceProvider.service` | composition constructor candidate | `SourceSmsTransportService(ref.read(sourceSmsTransportFacadeProvider))`
- L12 | `sourceSmsTransportServiceProvider.service` | provider access or invalidation candidate | `ref.read(sourceSmsTransportFacadeProvider)`
- L20 | `SourceSmsTransportService.SourceSmsTransportService` | provider access or invalidation candidate | `_facade.sessionChanges.listen((_) => _generation++)`
- L40 | `SourceSmsTransportService.read` | provider access or invalidation candidate | `_facade.read()`

## `lib/features/sync/service/verified_product_event_service.dart`

Layer: `service`; AST sites: 6; broad candidate lines for review: 1.

- L7 | `<top-level>` | provider declaration | `verifiedProductEventServiceProvider = Provider<VerifiedProductEventService>(VerifiedProductEventService.new)`
- L8 | `verifiedProductEventServiceProvider` | composition constructor candidate | `Provider<VerifiedProductEventService>(VerifiedProductEventService.new)`
- L8 | `verifiedProductEventServiceProvider` | composition constructor tear-off candidate | `VerifiedProductEventService.new`
- L17 | `VerifiedProductEventService.dispatch` | provider access or invalidation candidate | `_ref.read(callFacadeProvider.notifier)`
- L27 | `VerifiedProductEventService.dispatch` | provider access or invalidation candidate | `_ref.read(smsFacadeProvider.notifier)`
- L37 | `VerifiedProductEventService.dispatch` | provider access or invalidation candidate | `_ref.read(notificationFacadeProvider.notifier)`
- L12 | `VerifiedProductEventService` | review: `final Ref _ref;`

## `lib/features/sync/ui/main_sms_history_route.dart`

Layer: `ui`; AST sites: 2; broad candidate lines for review: 0.

- L20 | `_MainSmsHistoryRouteState.initState` | provider access or invalidation candidate | `ref.read(mainSmsHistoryControllerProvider)`
- L26 | `_MainSmsHistoryRouteState.build.history` | provider access or invalidation candidate | `ref.watch(mainSmsHistoryControllerProvider)`

## `lib/features/sync/ui/relay_test_route.dart`

Layer: `ui`; AST sites: 2; broad candidate lines for review: 0.

- L59 | `_RelayTestRouteState.build.unavailable` | provider access or invalidation candidate | `ref.invalidate(relayTestControllerProvider)`
- L69 | `_RelayTestRouteState.build` | provider access or invalidation candidate | `ref.watch(relayTestControllerProvider)`

## `lib/features/sync/ui/relay_test_screen.dart`

Layer: `ui`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/ui/widgets/connection_banner.dart`

Layer: `ui`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/features/sync/ui_service/connection_status_provider.dart`

Layer: `ui_service`; AST sites: 14; broad candidate lines for review: 1.

- L34 | `<top-level>` | provider declaration | `connectionStatusProvider = Provider<LegacyConnectionStatus>((ref) {final status = ref.watch(legacyConnectionStatusServiceProvider); return LegacyConnectionStatus(serverRunning: status.serverRunning, connectAttempts: status.connectAttempts, lastBeaconAt: status.lastBeaconAt, lastError: status.lastError == null ? null : LegacyConnectionError.values.byName(status.lastError!.name), forceConnectActive: status.forceConnectActive, discovery: LegacyDiscovery.values.byName(status.discovery.name));})`
- L34 | `connectionStatusProvider` | composition constructor candidate | `Provider<LegacyConnectionStatus>((ref) {final status = ref.watch(legacyConnectionStatusServiceProvider); return LegacyConnectionStatus(serverRunning: status.serverRunning, connectAttempts: status.connectAttempts, lastBeaconAt: status.lastBeaconAt, lastError: status.lastError == null ? null : LegacyConnectionError.values.byName(status.lastError!.name), forceConnectActive: status.forceConnectActive, discovery: LegacyDiscovery.values.byName(status.discovery.name));})`
- L35 | `connectionStatusProvider.status` | provider access or invalidation candidate | `ref.watch(legacyConnectionStatusServiceProvider)`
- L36 | `connectionStatusProvider` | composition constructor candidate | `LegacyConnectionStatus(serverRunning: status.serverRunning, connectAttempts: status.connectAttempts, lastBeaconAt: status.lastBeaconAt, lastError: status.lastError == null ? null : LegacyConnectionError.values.byName(status.lastError!.name), forceConnectActive: status.forceConnectActive, discovery: LegacyDiscovery.values.byName(status.discovery.name))`
- L47 | `<top-level>` | provider declaration | `legacyConnectedProvider = Provider<bool>((ref) => ref.watch(legacyConnectedServiceProvider))`
- L47 | `legacyConnectedProvider` | composition constructor candidate | `Provider<bool>((ref) => ref.watch(legacyConnectedServiceProvider))`
- L48 | `legacyConnectedProvider` | provider access or invalidation candidate | `ref.watch(legacyConnectedServiceProvider)`
- L50 | `<top-level>` | provider declaration | `legacyConnectingProvider = Provider<bool>((ref) => ref.watch(legacyConnectingServiceProvider))`
- L50 | `legacyConnectingProvider` | composition constructor candidate | `Provider<bool>((ref) => ref.watch(legacyConnectingServiceProvider))`
- L51 | `legacyConnectingProvider` | provider access or invalidation candidate | `ref.watch(legacyConnectingServiceProvider)`
- L53 | `<top-level>` | provider declaration | `connectionActionsProvider = Provider<ConnectionActions>(ConnectionActions.new)`
- L53 | `connectionActionsProvider` | composition constructor candidate | `Provider<ConnectionActions>(ConnectionActions.new)`
- L54 | `connectionActionsProvider` | composition constructor tear-off candidate | `ConnectionActions.new`
- L61 | `ConnectionActions.forceReconnect` | provider access or invalidation candidate | `_ref.read(legacySyncServiceProvider)`
- L59 | `ConnectionActions` | review: `final Ref _ref;`

## `lib/features/sync/ui_service/foreground_sms_ingress_controller.dart`

Layer: `ui_service`; AST sites: 4; broad candidate lines for review: 0.

- L4 | `<top-level>` | provider declaration | `foregroundSmsIngressControllerProvider = Provider<ForegroundSmsIngressController>((ref) => ForegroundSmsIngressController(ref.read(foregroundSmsIngressServiceProvider)))`
- L5 | `foregroundSmsIngressControllerProvider` | composition constructor candidate | `Provider<ForegroundSmsIngressController>((ref) => ForegroundSmsIngressController(ref.read(foregroundSmsIngressServiceProvider)))`
- L6 | `foregroundSmsIngressControllerProvider` | composition constructor candidate | `ForegroundSmsIngressController(ref.read(foregroundSmsIngressServiceProvider))`
- L7 | `foregroundSmsIngressControllerProvider` | provider access or invalidation candidate | `ref.read(foregroundSmsIngressServiceProvider)`

## `lib/features/sync/ui_service/main_call_history_controller.dart`

Layer: `ui_service`; AST sites: 7; broad candidate lines for review: 0.

- L11 | `<top-level>` | provider declaration | `mainCallHistoryControllerProvider = ChangeNotifierProvider.autoDispose<MainCallHistoryController>((ref) {return MainCallHistoryController(service: ref.watch(mainCallObservationHistoryServiceProvider), invalidations: ref.watch(mainObservationHistoryInvalidationsProvider));})`
- L13 | `mainCallHistoryControllerProvider` | composition constructor candidate | `MainCallHistoryController(service: ref.watch(mainCallObservationHistoryServiceProvider), invalidations: ref.watch(mainObservationHistoryInvalidationsProvider))`
- L14 | `mainCallHistoryControllerProvider` | provider access or invalidation candidate | `ref.watch(mainCallObservationHistoryServiceProvider)`
- L15 | `mainCallHistoryControllerProvider` | provider access or invalidation candidate | `ref.watch(mainObservationHistoryInvalidationsProvider)`
- L35 | `MainCallHistoryController.MainCallHistoryController` | provider access or invalidation candidate | `invalidations?.listen((_) => clear())`
- L70 | `MainCallHistoryController.open.page` | provider access or invalidation candidate | `reader.read(limit: 50)`
- L89 | `MainCallHistoryController.loadMore.page` | provider access or invalidation candidate | `reader.read(limit: 50, before: next)`

## `lib/features/sync/ui_service/main_observation_foreground_controller.dart`

Layer: `ui_service`; AST sites: 4; broad candidate lines for review: 0.

- L4 | `<top-level>` | provider declaration | `mainObservationForegroundControllerProvider = Provider<MainObservationForegroundController>((ref) => MainObservationForegroundController(ref.read(mainObservationForegroundServiceProvider)))`
- L5 | `mainObservationForegroundControllerProvider` | composition constructor candidate | `Provider<MainObservationForegroundController>((ref) => MainObservationForegroundController(ref.read(mainObservationForegroundServiceProvider)))`
- L6 | `mainObservationForegroundControllerProvider` | composition constructor candidate | `MainObservationForegroundController(ref.read(mainObservationForegroundServiceProvider))`
- L7 | `mainObservationForegroundControllerProvider` | provider access or invalidation candidate | `ref.read(mainObservationForegroundServiceProvider)`

## `lib/features/sync/ui_service/main_observation_history_controller.dart`

Layer: `ui_service`; AST sites: 10; broad candidate lines for review: 0.

- L12 | `<top-level>` | provider declaration | `mainObservationHistoryControllerProvider = ChangeNotifierProvider.autoDispose<MainObservationHistoryController>((ref) {final controller = MainObservationHistoryController(calls: ref.watch(mainCallObservationHistoryServiceProvider), sms: ref.watch(mainSmsObservationHistoryServiceProvider), invalidations: ref.watch(mainObservationHistoryInvalidationsProvider)); return controller;})`
- L14 | `mainObservationHistoryControllerProvider.controller` | composition constructor candidate | `MainObservationHistoryController(calls: ref.watch(mainCallObservationHistoryServiceProvider), sms: ref.watch(mainSmsObservationHistoryServiceProvider), invalidations: ref.watch(mainObservationHistoryInvalidationsProvider))`
- L15 | `mainObservationHistoryControllerProvider.controller` | provider access or invalidation candidate | `ref.watch(mainCallObservationHistoryServiceProvider)`
- L16 | `mainObservationHistoryControllerProvider.controller` | provider access or invalidation candidate | `ref.watch(mainSmsObservationHistoryServiceProvider)`
- L17 | `mainObservationHistoryControllerProvider.controller` | provider access or invalidation candidate | `ref.watch(mainObservationHistoryInvalidationsProvider)`
- L51 | `MainObservationHistoryController.MainObservationHistoryController` | provider access or invalidation candidate | `invalidations?.listen((_) => clear())`
- L99 | `MainObservationHistoryController.open.callPage` | provider access or invalidation candidate | `callReader.read()`
- L100 | `MainObservationHistoryController.open.smsPage` | provider access or invalidation candidate | `smsReader.read()`
- L124 | `MainObservationHistoryController.loadMoreCalls.page` | provider access or invalidation candidate | `reader.read(before: next)`
- L142 | `MainObservationHistoryController.loadMoreMessages.page` | provider access or invalidation candidate | `reader.read(before: next)`

## `lib/features/sync/ui_service/main_sms_history_controller.dart`

Layer: `ui_service`; AST sites: 7; broad candidate lines for review: 0.

- L11 | `<top-level>` | provider declaration | `mainSmsHistoryControllerProvider = ChangeNotifierProvider.autoDispose<MainSmsHistoryController>((ref) {return MainSmsHistoryController(service: ref.watch(mainSmsObservationHistoryServiceProvider), invalidations: ref.watch(mainSmsHistoryInvalidationsProvider));})`
- L13 | `mainSmsHistoryControllerProvider` | composition constructor candidate | `MainSmsHistoryController(service: ref.watch(mainSmsObservationHistoryServiceProvider), invalidations: ref.watch(mainSmsHistoryInvalidationsProvider))`
- L14 | `mainSmsHistoryControllerProvider` | provider access or invalidation candidate | `ref.watch(mainSmsObservationHistoryServiceProvider)`
- L15 | `mainSmsHistoryControllerProvider` | provider access or invalidation candidate | `ref.watch(mainSmsHistoryInvalidationsProvider)`
- L78 | `MainSmsHistoryController.MainSmsHistoryController` | provider access or invalidation candidate | `invalidations?.listen((_) {invalidated = true; clear();})`
- L121 | `MainSmsHistoryController.open.page` | provider access or invalidation candidate | `reader.read(limit: 50)`
- L140 | `MainSmsHistoryController.loadMore.page` | provider access or invalidation candidate | `reader.read(limit: 50, before: next)`

## `lib/features/sync/ui_service/native_event_ingress_controller.dart`

Layer: `ui_service`; AST sites: 4; broad candidate lines for review: 0.

- L4 | `<top-level>` | provider declaration | `nativeEventIngressControllerProvider = Provider<NativeEventIngressController>((ref) => NativeEventIngressController(ref.read(nativeEventIngressServiceProvider)))`
- L5 | `nativeEventIngressControllerProvider` | composition constructor candidate | `Provider<NativeEventIngressController>((ref) => NativeEventIngressController(ref.read(nativeEventIngressServiceProvider)))`
- L6 | `nativeEventIngressControllerProvider` | composition constructor candidate | `NativeEventIngressController(ref.read(nativeEventIngressServiceProvider))`
- L7 | `nativeEventIngressControllerProvider` | provider access or invalidation candidate | `ref.read(nativeEventIngressServiceProvider)`

## `lib/features/sync/ui_service/relay_test_controller.dart`

Layer: `ui_service`; AST sites: 6; broad candidate lines for review: 0.

- L10 | `<top-level>` | provider declaration | `relayTestControllerProvider = FutureProvider.autoDispose<RelayTestController?>((ref) async {var disposed = false; ref.onDispose(() => disposed = true); final account = ref.watch(accountSessionFacadeProvider); final keysFuture = ref.watch(keyLifecycleFacadeProvider.future); final relayFuture = ref.watch(encryptedRelayFacadeProvider.future); final keys = await keysFuture; final relay = await relayFuture; if (disposed || keys == null || relay == null) return null; final facade = await RelayTestFacade.create(account, keys, relay); if (facade == null || !await facade.sessionCurrent() || disposed) {return null;} final controller = RelayTestController(facade); ref.onDispose(controller.dispose); await controller.refresh(); return disposed ? null : controller;})`
- L14 | `relayTestControllerProvider.account` | provider access or invalidation candidate | `ref.watch(accountSessionFacadeProvider)`
- L15 | `relayTestControllerProvider.keysFuture` | provider access or invalidation candidate | `ref.watch(keyLifecycleFacadeProvider.future)`
- L16 | `relayTestControllerProvider.relayFuture` | provider access or invalidation candidate | `ref.watch(encryptedRelayFacadeProvider.future)`
- L24 | `relayTestControllerProvider.controller` | composition constructor candidate | `RelayTestController(facade)`
- L26 | `relayTestControllerProvider` | provider access or invalidation candidate | `controller.refresh()`

## `lib/features/sync/ui_service/replay_retention_provider.dart`

Layer: `ui_service`; AST sites: 2; broad candidate lines for review: 0.

- L5 | `<top-level>` | provider declaration | `replayRetentionProvider = Provider.autoDispose<void>((ref) {final retention = ref.watch(replayRetentionFacadeProvider); retention.start(); ref.onDispose(retention.stop);})`
- L6 | `replayRetentionProvider.retention` | provider access or invalidation candidate | `ref.watch(replayRetentionFacadeProvider)`

## `lib/l10n/app_localizations.dart`

Layer: `l10n`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/l10n/app_localizations_en.dart`

Layer: `l10n`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/l10n/app_localizations_tr.dart`

Layer: `l10n`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/main.dart`

Layer: `process root`; AST sites: 7; broad candidate lines for review: 0.

- L17 | `main` | ProviderScope | `ProviderScope(overrides: [legacyQueueFailureDispatcherProvider.overrideWith((ref) => ref.read(legacyQueueFailureServiceProvider).dispatch), verifiedProductEventDispatcherProvider.overrideWith((ref) => ref.read(verifiedProductEventServiceProvider).dispatch), nativeProductEventDispatcherProvider.overrideWith((ref) => ref.read(nativeProductEventServiceProvider).dispatch)], child: MirrorLineApp(initialization: _initialize()))`
- L19 | `main` | provider override | `legacyQueueFailureDispatcherProvider.overrideWith((ref) => ref.read(legacyQueueFailureServiceProvider).dispatch)`
- L20 | `main` | provider access or invalidation candidate | `ref.read(legacyQueueFailureServiceProvider)`
- L22 | `main` | provider override | `verifiedProductEventDispatcherProvider.overrideWith((ref) => ref.read(verifiedProductEventServiceProvider).dispatch)`
- L23 | `main` | provider access or invalidation candidate | `ref.read(verifiedProductEventServiceProvider)`
- L25 | `main` | provider override | `nativeProductEventDispatcherProvider.overrideWith((ref) => ref.read(nativeProductEventServiceProvider).dispatch)`
- L26 | `main` | provider access or invalidation candidate | `ref.read(nativeProductEventServiceProvider)`

## `lib/shared/pagination/grouped_paginated_notifier.dart`

Layer: `shared`; AST sites: 0; broad candidate lines for review: 1.

- L19 | `GroupedPaginatedNotifier<E, G>` | review: `final Ref ref;`

## `lib/shared/pagination/paginated_list_state.dart`

Layer: `shared`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/shared/presentation/message_presentation_extensions.dart`

Layer: `shared`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/shared/presentation/message_presentation_mapper.dart`

Layer: `shared`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/shared/widgets/approved_components.dart`

Layer: `shared`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/shared/widgets/approved_feedback.dart`

Layer: `shared`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/shared/widgets/date_grouped_list.dart`

Layer: `shared`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/shared/widgets/date_header.dart`

Layer: `shared`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/shared/widgets/empty_state.dart`

Layer: `shared`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/shared/widgets/selectable_list_scaffold.dart`

Layer: `shared`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/src/sync/facade/scoped_observation_reader.dart`

Layer: `src`; AST sites: 0; broad candidate lines for review: 0.

—

## `lib/ui/core/theme.dart`

Layer: `ui`; AST sites: 0; broad candidate lines for review: 0.

—

Files: 313; AST sites: 1197; broad unmatched review lines: 93.
