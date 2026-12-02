import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/app/authenticated_app_shell.dart';
import 'package:mirrorline/app/localization/locale_service.dart';
import 'package:mirrorline/app/primary_app_shell.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/core/services/notification_service.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/ui/account_screens.dart';
import 'package:mirrorline/features/account/ui_service/authenticated_session_controller.dart';
import 'package:mirrorline/features/key_lifecycle/ui_service/key_lifecycle_controller_provider.dart';
import 'package:mirrorline/features/permissions/ui_service/permission_status_controller.dart';
import 'package:mirrorline/features/settings/facade/local_history_facade.dart';
import 'package:mirrorline/features/settings/facade/appearance_preference_facade.dart';
import 'package:mirrorline/features/settings/facade/notification_preference_facade.dart';
import 'package:mirrorline/features/settings/facade/release_information_facade.dart';
import 'package:mirrorline/features/settings/ui/approved_settings_screens.dart';
import 'package:mirrorline/features/settings/ui/appearance_settings_route.dart';
import 'package:mirrorline/features/settings/ui/history_settings_route.dart';
import 'package:mirrorline/features/settings/ui/main_notification_preferences_route.dart';
import 'package:mirrorline/features/settings/ui/passive_diagnostics_route.dart';
import 'package:mirrorline/features/settings/ui/release_information_route.dart';
import 'package:mirrorline/features/settings/ui_service/release_information_controller.dart';
import 'package:mirrorline/features/settings/ui_service/appearance_preference_controller.dart';
import 'package:mirrorline/features/sms/ui/sms_thread_screen.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Session implements AuthenticatedSessionController {
  int calls = 0;
  SignOutOutcome outcome = SignOutOutcome.localClearFailed;

  @override
  Future<SignOutOutcome> confirmLogout() async {
    calls++;
    return outcome;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _History implements LocalHistoryFacade {
  @override
  Future<int> recordCount() async => 7;
  @override
  Future<int> days() async => 30;
  @override
  Future<void> clear() async => throw StateError('Unexpected clear');
  @override
  Future<void> selectDays(int value) async =>
      throw StateError('Unexpected write');
  @override
  Future<void> sweep() async {}
  @override
  Future<void> resetForDevice() async {}
}

class _Appearance extends AppearancePreferenceFacade {
  ThemeMode value = ThemeMode.dark;
  final writes = <ThemeMode>[];

  @override
  Future<ThemeMode> read() async => value;

  @override
  Future<bool> write(ThemeMode mode) async {
    writes.add(mode);
    value = mode;
    return true;
  }
}

class _Notifications extends NotificationPreferenceFacade {
  @override
  Future<NotificationPreferences> read() async =>
      const NotificationPreferences();
}

class _ReleaseInformation implements ReleaseInformationFacade {
  int reads = 0;
  final checks = <String>[];

  @override
  Future<String?> readInstalledVersion() async {
    reads++;
    return '1.2.3+45';
  }

  @override
  Future<ReleaseCheckResult> check(String installedVersion) async {
    checks.add(installedVersion);
    return const ReleaseCheckResult(
      ReleaseRelation.current,
      latestVersion: '1.2.3',
    );
  }

  @override
  Future<bool> openRelease(String stableVersion) async =>
      throw StateError('Unexpected release opening');
}

void main() {
  testWidgets('Main language changes persist and Back returns to settings', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'app_locale': 'en'});
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          keyLifecycleControllerProvider.overrideWith((ref) async => null),
          localHistoryFacadeProvider.overrideWithValue(_History()),
        ],
        child: Consumer(
          builder: (context, ref, _) => MaterialApp(
            theme: buildMirrorLineTheme(Brightness.light),
            locale: ref.watch(localeProvider) ?? const Locale('en'),
            supportedLocales: const [Locale('en'), Locale('tr')],
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            home: const AuthenticatedAppShell(),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pump();
    await tester.tap(find.text('Account and app settings'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Language'));
    await tester.tap(find.text('Language'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(LanguageSettingsScreen),
        matching: find.text('Language'),
      ),
      findsOneWidget,
    );
    expect(
      tester
          .widget<ListTile>(find.widgetWithText(ListTile, 'English'))
          .selected,
      isTrue,
    );
    await tester.tap(find.text('Türkçe'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(LanguageSettingsScreen),
        matching: find.text('Dil'),
      ),
      findsOneWidget,
    );
    final selected = find.widgetWithText(ListTile, 'Türkçe');
    expect(tester.widget<ListTile>(selected).selected, isTrue);
    expect(
      find.descendant(of: selected, matching: find.byIcon(Icons.check)),
      findsOneWidget,
    );
    expect(
      (await SharedPreferences.getInstance()).getString('app_locale'),
      'tr',
    );
    await tester.tap(find.text('Geri'));
    await tester.pumpAndSettle();
    expect(find.byType(RoleSettingsScreen), findsOneWidget);
    expect(find.text('Dil'), findsOneWidget);
    final privacy = tester.widget<SettingsNavigationRow>(
      find.byWidgetPredicate(
        (widget) =>
            widget is SettingsNavigationRow &&
            widget.icon == SettingsDestination.privacy.icon,
      ),
    );
    expect(privacy.onTap, isNotNull);
  });

  for (final locale in ['en', 'tr']) {
    testWidgets('Main settings entry, destinations and back ($locale)', (
      tester,
    ) async {
      final session = _Session();
      final release = _ReleaseInformation();
      final appearance = _Appearance();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authenticatedSessionControllerProvider.overrideWithValue(session),
            localHistoryFacadeProvider.overrideWithValue(_History()),
            releaseInformationFacadeProvider.overrideWithValue(release),
            appearancePreferenceFacadeProvider.overrideWithValue(appearance),
            notificationPreferenceFacadeProvider.overrideWithValue(
              _Notifications(),
            ),
            keyLifecycleControllerProvider.overrideWith((ref) async => null),
            permissionStatusProvider(true).overrideWith(
              (ref) async => {
                PermissionKind.notifications: PermissionState.denied,
              },
            ),
          ],
          child: Consumer(
            builder: (context, ref, _) => MaterialApp(
              theme: buildMirrorLineTheme(Brightness.light),
              darkTheme: buildMirrorLineTheme(Brightness.dark),
              themeMode: ref.watch(appearanceModeProvider),
              locale: Locale(locale),
              supportedLocales: const [Locale('en'), Locale('tr')],
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              home: const AuthenticatedAppShell(),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.byIcon(Icons.settings_outlined));
      await tester.pump();
      await tester.tap(
        find.text(
          locale == 'en'
              ? 'Account and app settings'
              : 'Hesap ve uygulama ayarları',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(RoleSettingsScreen), findsOneWidget);

      final updates = find.text(
        locale == 'en' ? 'Check for updates' : 'Güncellemeleri kontrol et',
      );
      await tester.ensureVisible(updates);
      await tester.tap(updates);
      await tester.pumpAndSettle();
      final releaseRoute = find.byType(ReleaseInformationRoute);
      expect(releaseRoute, findsOneWidget);
      expect(find.textContaining('1.2.3+45'), findsOneWidget);
      expect(release.reads, 1);
      expect(release.checks, isEmpty);
      final back = find.descendant(
        of: releaseRoute,
        matching: find.text(locale == 'en' ? 'Back' : 'Geri'),
      );
      expect(back, findsOneWidget);
      final check = find.descendant(of: releaseRoute, matching: updates).last;
      await tester.ensureVisible(check);
      await tester.tap(check);
      await tester.pumpAndSettle();
      expect(release.checks, ['1.2.3+45']);
      expect(
        find.text(
          locale == 'en'
              ? 'The installed version matches the latest checked stable release.'
              : 'Yüklü sürüm, kontrol edilen en son kararlı sürümle aynı.',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          locale == 'en'
              ? 'Latest checked stable version: 1.2.3'
              : 'Kontrol edilen son kararlı sürüm: 1.2.3',
        ),
        findsOneWidget,
      );
      await tester.ensureVisible(back);
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(find.byType(RoleSettingsScreen), findsOneWidget);
      expect(
        find.text(
          locale == 'en'
              ? 'Manage notifications on this phone'
              : 'Bu telefondaki bildirimleri yönet',
        ),
        findsOneWidget,
      );
      final screen = tester.widget<RoleSettingsScreen>(
        find.byType(RoleSettingsScreen),
      );
      expect(
        screen.availableDestinations,
        contains(SettingsDestination.history),
      );
      expect(
        screen.availableDestinations,
        contains(SettingsDestination.security),
      );
      expect(
        screen.availableDestinations,
        contains(SettingsDestination.privacy),
      );
      expect(
        find.text(
          locale == 'en'
              ? 'Appearance only; preview controls unavailable'
              : 'Yalnızca görünüm; önizleme kontrolleri kullanılamıyor',
        ),
        findsOneWidget,
      );
      final privacy = find.ancestor(
        of: find.text(
          locale == 'en' ? 'Privacy and appearance' : 'Gizlilik ve görünüm',
        ),
        matching: find.byType(ListTile),
      );
      expect(tester.widget<ListTile>(privacy).onTap, isNotNull);
      await tester.ensureVisible(privacy);
      await tester.tap(privacy);
      await tester.pumpAndSettle();
      expect(find.byType(AppearanceSettingsRoute), findsOneWidget);
      final appearanceRoute = find.byType(AppearanceSettingsRoute);
      final dark = find.widgetWithText(
        ListTile,
        locale == 'en' ? 'Dark' : 'Koyu',
      );
      expect(tester.widget<ListTile>(dark).selected, isTrue);
      expect(
        find.text(
          locale == 'en' ? 'Currently: Dark theme' : 'Şu an: Koyu tema',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          locale == 'en' ? 'Unavailable here.' : 'Burada kullanılamıyor.',
        ),
        findsOneWidget,
      );
      final preview = find.widgetWithText(
        ListTile,
        locale == 'en' ? 'Hide previews' : 'Önizlemeleri gizle',
      );
      expect(tester.widget<ListTile>(preview).onTap, isNull);
      final light = find.widgetWithText(
        ListTile,
        locale == 'en' ? 'Light' : 'Açık',
      );
      await tester.ensureVisible(light);
      await tester.tap(light);
      await tester.pumpAndSettle();
      expect(appearance.writes, [ThemeMode.light]);
      expect(
        ProviderScope.containerOf(
          tester.element(appearanceRoute),
        ).read(appearanceModeProvider),
        ThemeMode.light,
      );
      expect(tester.widget<ListTile>(light).selected, isTrue);
      expect(
        find.text(
          locale == 'en' ? 'Currently: Light theme' : 'Şu an: Açık tema',
        ),
        findsOneWidget,
      );
      await tester.tap(
        find.descendant(
          of: find.byType(AppearanceSettingsRoute),
          matching: find.text(locale == 'en' ? 'Back' : 'Geri'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(RoleSettingsScreen), findsOneWidget);

      final diagnostics = find.text(
        locale == 'en' ? 'Advanced diagnostics' : 'Gelişmiş tanılama',
      );
      await tester.ensureVisible(diagnostics);
      await tester.tap(diagnostics);
      await tester.pumpAndSettle();
      final route = find.byType(PassiveDiagnosticsRoute);
      expect(
        tester.widget<PassiveDiagnosticsRoute>(route).role,
        SettingsRole.main,
      );
      expect(find.descendant(of: route, matching: diagnostics), findsOneWidget);
      final report = tester.widget<Text>(
        find.byKey(const ValueKey('passive-diagnostics-report')),
      );
      expect(
        report.data,
        locale == 'en'
            ? 'Role: Main Phone\nLanguage: English\nForwarding and delivery: Not verified'
            : 'Rol: Ana Telefon\nDil: Türkçe\nAktarım ve teslim: Doğrulanmadı',
      );
      final diagnosticsBack = find.descendant(
        of: route,
        matching: find.text(locale == 'en' ? 'Back' : 'Geri'),
      );
      await tester.ensureVisible(diagnosticsBack);
      await tester.tap(diagnosticsBack);
      await tester.pumpAndSettle();
      expect(find.byType(RoleSettingsScreen), findsOneWidget);

      await tester.ensureVisible(
        find.text(
          locale == 'en' ? 'Account and security' : 'Hesap ve güvenlik',
        ),
      );
      await tester.tap(
        find.text(
          locale == 'en' ? 'Account and security' : 'Hesap ve güvenlik',
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(SecurityHubScreen), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(SecurityHubScreen),
          matching: find.text(locale == 'en' ? 'Back' : 'Geri'),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(
        find.text(
          locale == 'en' ? 'Notification preferences' : 'Bildirim tercihleri',
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.byType(MainNotificationPreferencesRoute), findsOneWidget);
      expect(find.text(locale == 'en' ? 'Calls' : 'Aramalar'), findsOneWidget);
      expect(
        find.text(locale == 'en' ? 'Denied' : 'İzin verilmedi'),
        findsOneWidget,
      );
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));

      final history = find.text(
        locale == 'en' ? 'Storage and history' : 'Depolama ve geçmiş',
      );
      await tester.ensureVisible(history);
      await tester.tap(history);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.byType(HistorySettingsRoute), findsOneWidget);
      expect(find.byType(ChoiceChip), findsWidgets);
      expect(
        find.text(
          locale == 'en'
              ? 'Received notifications for this account and device: 7'
              : 'Bu hesap ve cihazda alınan bildirim: 7',
        ),
        findsOneWidget,
      );
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));

      final keys = find.text(
        locale == 'en'
            ? 'Keys and sync security'
            : 'Anahtarlar ve eşitleme güvenliği',
      );
      await tester.ensureVisible(keys);
      await tester.tap(keys);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.byType(KeyLifecycleRoute), findsOneWidget);
      expect(
        find.text(
          locale == 'en'
              ? 'Security status is unavailable.'
              : 'Güvenlik durumu kullanılamıyor.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text(locale == 'en' ? 'Back' : 'Geri').last);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      final roleBack = find.descendant(
        of: find.byType(RoleSettingsScreen),
        matching: find.text(locale == 'en' ? 'Back' : 'Geri'),
      );
      await tester.ensureVisible(roleBack);
      await tester.tap(roleBack);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(RoleSettingsScreen), findsNothing);
      await tester.tap(
        find.text(
          locale == 'en'
              ? 'Account and app settings'
              : 'Hesap ve uygulama ayarları',
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final signOut = find.text(locale == 'en' ? 'Sign out' : 'Çıkış yap');
      await tester.ensureVisible(signOut);
      await tester.tap(signOut);
      await tester.pump(const Duration(milliseconds: 400));
      NotificationRouter.instance.dispatch(
        const NotificationPayload(type: 'sms', address: 'private'),
      );
      await tester.pump();
      expect(find.byType(SmsThreadScreen), findsNothing);
      await tester.tap(find.text(locale == 'en' ? 'Cancel' : 'Vazgeç'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(session.calls, 0);
      await tester.ensureVisible(signOut);
      await tester.tap(signOut);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      await tester.tap(
        find.descendant(
          of: find.byType(SignOutRoute),
          matching: find.text(locale == 'en' ? 'Sign out' : 'Çıkış yap'),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(session.calls, 1);
      NotificationRouter.instance.dispatch(
        const NotificationPayload(type: 'sms', address: 'private'),
      );
      await tester.pump();
      expect(find.byType(SmsThreadScreen), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(SignOutRoute), findsOneWidget);
    });
  }

  testWidgets('Main settings sign-out replaces private navigation', (
    tester,
  ) async {
    final session = _Session()..outcome = SignOutOutcome.signedOut;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authenticatedSessionControllerProvider.overrideWithValue(session),
          keyLifecycleControllerProvider.overrideWith((ref) async => null),
          localHistoryFacadeProvider.overrideWithValue(_History()),
        ],
        child: MaterialApp(
          theme: buildMirrorLineTheme(Brightness.light),
          locale: const Locale('en'),
          supportedLocales: const [Locale('en'), Locale('tr')],
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: const AuthenticatedAppShell(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pump();
    await tester.tap(find.text('Account and app settings'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final signOut = find.text('Sign out');
    await tester.ensureVisible(signOut);
    await tester.tap(signOut);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(
      find.descendant(of: find.byType(SignOutRoute), matching: signOut),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(session.calls, 1);
    expect(find.byType(PrimaryAppShell), findsOneWidget);
    expect(find.byType(AuthenticatedAppShell), findsNothing);
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
    expect(
      find.widgetWithText(OutlinedButton, 'Create account'),
      findsOneWidget,
    );
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(PrimaryAppShell), findsOneWidget);
    expect(find.byType(RoleSettingsScreen), findsNothing);
  });

  testWidgets('Main settings route fits narrow screens at 200% text', (
    tester,
  ) async {
    final scale = ValueNotifier<double>(1);
    addTearDown(scale.dispose);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          keyLifecycleControllerProvider.overrideWith((ref) async => null),
          localHistoryFacadeProvider.overrideWithValue(_History()),
        ],
        child: MaterialApp(
          theme: buildMirrorLineTheme(Brightness.light),
          locale: const Locale('tr'),
          supportedLocales: const [Locale('en'), Locale('tr')],
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          builder: (context, child) => ValueListenableBuilder<double>(
            valueListenable: scale,
            builder: (context, value, _) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(value)),
              child: child!,
            ),
          ),
          home: const AuthenticatedAppShell(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pump();
    await tester.tap(find.text('Hesap ve uygulama ayarları'));
    await tester.pumpAndSettle();

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 720);
    scale.value = 2;
    await tester.pumpAndSettle();
    expect(find.byType(RoleSettingsScreen), findsOneWidget);
    final signOut = find.text('Çıkış yap');
    await tester.ensureVisible(signOut);
    await tester.pumpAndSettle();
    final row = find.widgetWithText(ListTile, 'Çıkış yap');
    expect(tester.widget<ListTile>(row).enabled, isTrue);
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Geri'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('key lifecycle loading and error both offer back', (
    tester,
  ) async {
    final pending = Completer<Never>();
    for (final fail in [false, true]) {
      await tester.pumpWidget(
        ProviderScope(
          key: ValueKey(fail),
          overrides: [
            keyLifecycleControllerProvider.overrideWith(
              (ref) => fail
                  ? Future.error(StateError('unavailable'))
                  : pending.future,
            ),
          ],
          child: MaterialApp(
            theme: buildMirrorLineTheme(Brightness.light),
            locale: const Locale('en'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const KeyLifecycleRoute(),
                    ),
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      if (fail) {
        expect(
          find.text('Security status could not be loaded.'),
          findsOneWidget,
        );
      }
      await tester.tap(find.text('Back'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Open'), findsOneWidget);
    }
  });
}
