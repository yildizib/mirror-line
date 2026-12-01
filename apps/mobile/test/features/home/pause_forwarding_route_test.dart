import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/home/ui/pause_forwarding_route.dart';
import 'package:mirrorline/features/home/ui_service/source_pause_provider.dart';
// The platform interface is a transitive dependency of shared_preferences.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

class _Pause extends SourcePauseFacade {
  DateTime? until;
  bool failRead = false;
  bool failWrite = false;
  Completer<bool>? pending;
  @override
  Future<DateTime?> read() async {
    if (failRead) throw StateError('read');
    return until;
  }

  @override
  Future<bool> pause(Duration duration) async {
    final result = await (pending?.future ?? Future.value(!failWrite));
    if (result) until = DateTime.now().add(duration);
    return result;
  }

  @override
  Future<bool> resume() async {
    if (failWrite) return false;
    until = null;
    return true;
  }
}

void main() {
  setUp(() {
    final previous = SharedPreferencesAsyncPlatform.instance;
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = previous);
  });
  for (final language in ['en', 'tr']) {
    testWidgets('pause route retries read and write in $language', (
      tester,
    ) async {
      final tr = language == 'tr';
      final facade = _Pause()..failRead = true;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [sourcePauseFacadeProvider.overrideWithValue(facade)],
          child: MaterialApp(
            locale: Locale(language),
            supportedLocales: const [Locale('en'), Locale('tr')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: buildMirrorLineTheme(Brightness.light),
            home: const PauseForwardingRoute(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          tr ? 'Duraklatma durumu yüklenemedi.' : 'Couldn’t load pause status.',
        ),
        findsOneWidget,
      );
      facade.failRead = false;
      await tester.tap(find.text(tr ? 'Yeniden dene' : 'Retry'));
      await tester.pumpAndSettle();
      facade.failWrite = true;
      await tester.tap(find.text(tr ? 'Duraklat' : 'Pause'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          tr ? 'Değişiklik kaydedilemedi.' : 'Couldn’t save the change.',
        ),
        findsOneWidget,
      );
      expect(
        find.text(tr ? 'Aktarım duraklatıldı.' : 'Forwarding is paused.'),
        findsNothing,
      );
      facade.failWrite = false;
      facade.pending = Completer<bool>();
      await tester.tap(find.text(tr ? 'Yeniden dene' : 'Retry'));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      facade.pending!.complete(true);
      await tester.pumpAndSettle();
      expect(
        find.text(tr ? 'Aktarım duraklatıldı.' : 'Forwarding is paused.'),
        findsOneWidget,
      );
      await tester.tap(find.text(tr ? 'Devam ettir' : 'Resume'));
      await tester.pumpAndSettle();
      expect(find.text(tr ? 'Duraklat' : 'Pause'), findsOneWidget);
    });
  }
}
