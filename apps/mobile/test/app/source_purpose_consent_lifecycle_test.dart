import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/app/app.dart';
import 'package:mirrorline/features/permissions/service/source_purpose_consent_service.dart';
import 'package:mirrorline/features/sync/ui_service/replay_retention_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('app foreground departure withdraws and resume never regrants', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final service = SourcePurposeConsentService(
      (_) async => const PurposeScope('u', 's', 'm', 'fingerprint'),
    );
    final container = ProviderContainer(
      overrides: [
        sourcePurposeConsentServiceProvider.overrideWithValue(service),
        replayRetentionProvider.overrideWith((ref) {}),
      ],
    );
    addTearDown(() {
      container.dispose();
      service.dispose();
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MirrorLineApp(),
      ),
    );
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(await service.grant(SourcePurpose.smsObservation), true);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    expect(service.granted(SourcePurpose.smsObservation), false);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(service.granted(SourcePurpose.smsObservation), false);
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
