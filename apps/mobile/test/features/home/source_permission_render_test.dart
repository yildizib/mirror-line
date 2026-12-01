import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/home/ui/source_status_route.dart';
import 'package:mirrorline/features/home/ui_service/source_status_provider.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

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
      final labels = tester
          .widgetList<FeatureStatusLabel>(find.byType(FeatureStatusLabel))
          .map((label) => label.status)
          .toList();
      expect(
        labels.where((status) => status == ApprovedStatus.disabled).length,
        platform == TargetPlatform.android ? 2 : 0,
      );
      expect(labels, contains(ApprovedStatus.unavailable));
      expect(labels, isNot(contains(ApprovedStatus.active)));
      expect(find.text('Source protection is active'), findsNothing);
      expect(find.text('Unavailable'), findsWidgets);
      if (platform == TargetPlatform.android) {
        expect(find.text('Disabled'), findsWidgets);
      } else {
        expect(find.text('Disabled'), findsNothing);
      }
      debugDefaultTargetPlatformOverride = null;
    });
  }
}
