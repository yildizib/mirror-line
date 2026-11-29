import 'dart:ui' show PlatformDispatcher;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/app/app.dart';
import 'package:mirrorline/app/localization/locale_service.dart';
import 'package:mirrorline/features/account/ui/account_screens.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';
import 'package:mirrorline/features/sync/facade/replay_retention_composition_provider.dart';
import 'package:mirrorline/features/sync/facade/replay_retention_facade.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('App launches smoke test', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.binding.platformDispatcher.localesTestValue = [const Locale('en')];
    addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          replayRetentionFacadeProvider.overrideWithValue(
            ReplayRetentionFacade(dao: _ReplayDao()),
          ),
        ],
        child: const MirrorLineApp(),
      ),
    );
    // Account authentication is now the launch root; do not initialize the
    // signed-in HomeScreen (and its runtime connections) in this smoke test.
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(find.byType(SignInScreen), findsNothing);
    expect(find.text('Sign in'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('App resolves system fallback and persisted language changes', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'app_locale': 'unsupported'});
    tester.binding.platformDispatcher.localesTestValue = [const Locale('fr')];
    addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);
    final container = ProviderContainer(
      overrides: [
        replayRetentionFacadeProvider.overrideWithValue(
          ReplayRetentionFacade(dao: _ReplayDao()),
        ),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MirrorLineApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Giriş yap'), findsWidgets);
    expect(
      container.read(Provider((ref) => appL10n(ref))).localeName,
      LocaleNotifier.resolveSystem(
        PlatformDispatcher.instance.locales,
      ).languageCode,
    );
    final notifier = container.read(localeProvider.notifier);
    expect(await notifier.set(const Locale('en', 'GB')), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('Sign in'), findsWidgets);
    expect(container.read(Provider((ref) => appL10n(ref))).localeName, 'en');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    container.dispose();
  });
}

class _ReplayDao extends SyncPersistenceDao {
  @override
  Future<int> cleanupReplay() async => 0;
}
