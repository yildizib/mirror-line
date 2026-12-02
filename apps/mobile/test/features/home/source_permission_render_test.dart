import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/home/ui/source_status_route.dart';
import 'package:mirrorline/features/home/ui_service/source_status_provider.dart';
import 'package:mirrorline/l10n/app_localizations.dart';

void main() {
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('$platform renders unavailable distinctly from denied', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final permissions = platform == TargetPlatform.android
          ? {
              SourcePermission.calls: PermissionState.denied,
              SourcePermission.sms: PermissionState.permanentlyDenied,
              SourcePermission.contacts: PermissionState.granted,
              SourcePermission.service: PermissionState.unknown,
            }
          : {
              for (final permission in SourcePermission.values)
                permission: PermissionState.unavailable,
            };
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sourcePermissionStatusProvider.overrideWith(
              (ref) async => permissions,
            ),
            sourceMainNameProvider.overrideWith((ref) async => null),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: SourceStatusRoute(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Source protection is active'), findsNothing);
      expect(find.text('Forwarding status unknown.'), findsOneWidget);
      if (platform == TargetPlatform.android) {
        expect(find.text('Permission denied'), findsOneWidget);
        expect(find.text('Needs Settings'), findsOneWidget);
        expect(find.text('Permission granted'), findsOneWidget);
        expect(find.text('Permission status unknown'), findsNWidgets(2));
        expect(find.text('Some features need setup'), findsOneWidget);
      } else {
        expect(find.text('Unavailable'), findsNWidgets(5));
        expect(find.text('Some statuses are unknown'), findsOneWidget);
        expect(find.text('Some features need setup'), findsNothing);
      }
      debugDefaultTargetPlatformOverride = null;
    });
  }
}
