import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/app/app.dart';
import 'package:mirrorline/app/primary_app_shell.dart';
import 'package:mirrorline/features/settings/facade/appearance_preference_facade.dart';
import 'package:mirrorline/features/settings/ui_service/appearance_preference_controller.dart';
import 'package:mirrorline/features/sync/ui_service/replay_retention_provider.dart';
import 'package:mirrorline/features/sync/facade/native_product_event_dispatcher.dart';
import 'package:mirrorline/features/sync/facade/sync_facade.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Appearance extends AppearancePreferenceFacade {
  _Appearance([this.value = ThemeMode.system]);
  ThemeMode value;

  @override
  Future<ThemeMode> read() async => value;

  @override
  Future<bool> write(ThemeMode mode) async {
    value = mode;
    return true;
  }
}

void main() {
  testWidgets('app registers native product ingress without legacy facade', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final events = <String>[];
    final container = ProviderContainer(
      overrides: [
        replayRetentionProvider.overrideWith((ref) {}),
        nativeProductEventDispatcherProvider.overrideWith(
          (ref) => (type, data) async {
            events.add(type);
          },
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MirrorLineApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(container.exists(syncFacadeProvider), isFalse);
    const codec = StandardMethodCodec();
    final reply = Completer<ByteData?>();
    tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'io.github.yildizib.mirrorline/telephony',
      codec.encodeMethodCall(const MethodCall('onSms', {})),
      reply.complete,
    );
    await tester.pump();
    expect(codec.decodeEnvelope((await reply.future)!), isNull);
    expect(events, ['onSms']);
    expect(container.exists(syncFacadeProvider), isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('fresh app restores persisted dark appearance', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final container = ProviderContainer(
      overrides: [
        appearancePreferenceFacadeProvider.overrideWithValue(
          _Appearance(ThemeMode.dark),
        ),
        replayRetentionProvider.overrideWith((ref) {}),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MirrorLineApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(container.read(appearanceModeProvider), ThemeMode.dark);
    expect(
      Theme.of(tester.element(find.byType(PrimaryAppShell))).brightness,
      Brightness.dark,
    );
  });

  testWidgets('app applies light, dark and changing system brightness', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final preference = _Appearance();
    final container = ProviderContainer(
      overrides: [
        appearancePreferenceFacadeProvider.overrideWithValue(preference),
        replayRetentionProvider.overrideWith((ref) {}),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MirrorLineApp(),
      ),
    );
    await tester.pumpAndSettle();

    Brightness brightness() =>
        Theme.of(tester.element(find.byType(PrimaryAppShell))).brightness;

    expect(brightness(), Brightness.light);
    await container.read(appearanceModeProvider.notifier).set(ThemeMode.dark);
    await tester.pumpAndSettle();
    expect(brightness(), Brightness.dark);
    await container.read(appearanceModeProvider.notifier).set(ThemeMode.light);
    await tester.pumpAndSettle();
    expect(brightness(), Brightness.light);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    expect(brightness(), Brightness.light);
    await container.read(appearanceModeProvider.notifier).set(ThemeMode.system);
    await tester.pumpAndSettle();
    expect(brightness(), Brightness.dark);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pumpAndSettle();
    expect(brightness(), Brightness.light);
  });
}
