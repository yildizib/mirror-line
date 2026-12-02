import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/home/ui_service/source_status_provider.dart';

void main() {
  test('classifies individual permissions and actionable denial', () async {
    final container = ProviderContainer(
      overrides: [
        sourcePermissionStatusProvider.overrideWith(
          (ref) async => {
            SourcePermission.calls: PermissionState.granted,
            SourcePermission.sms: PermissionState.denied,
            SourcePermission.apps: PermissionState.permanentlyDenied,
            SourcePermission.service: PermissionState.unavailable,
            SourcePermission.contacts: PermissionState.unknown,
          },
        ),
      ],
    );
    addTearDown(container.dispose);
    final subscription = container.listen(sourceStatusFactsProvider, (_, _) {});
    addTearDown(subscription.close);
    expect(
      subscription.read().permission(SourcePermission.calls),
      SourcePermissionFact.checking,
    );
    await container.read(sourcePermissionStatusProvider.future);
    final facts = subscription.read();
    expect(
      facts.permission(SourcePermission.calls),
      SourcePermissionFact.granted,
    );
    expect(facts.permission(SourcePermission.sms), SourcePermissionFact.denied);
    expect(
      facts.permission(SourcePermission.apps),
      SourcePermissionFact.permanentlyDenied,
    );
    expect(
      facts.permission(SourcePermission.service),
      SourcePermissionFact.unavailable,
    );
    expect(
      facts.permission(SourcePermission.contacts),
      SourcePermissionFact.unknown,
    );
    expect(facts.hasActionableDenial, isTrue);
  });

  test('refresh hides stale facts and failure is not a denial', () async {
    final pending = Completer<Map<SourcePermission, PermissionState>>();
    var reads = 0;
    final container = ProviderContainer(
      overrides: [
        sourcePermissionStatusProvider.overrideWith((ref) {
          reads++;
          if (reads == 1) {
            return Future.value({
              SourcePermission.calls: PermissionState.denied,
            });
          }
          return pending.future;
        }),
      ],
    );
    addTearDown(container.dispose);
    final subscription = container.listen(sourceStatusFactsProvider, (_, _) {});
    addTearDown(subscription.close);
    await container.read(sourcePermissionStatusProvider.future);
    expect(subscription.read().hasActionableDenial, isTrue);
    container.invalidate(sourcePermissionStatusProvider);
    await Future<void>.delayed(Duration.zero);
    expect(
      subscription.read().permission(SourcePermission.calls),
      SourcePermissionFact.checking,
    );
    expect(subscription.read().hasActionableDenial, isFalse);
    pending.completeError(StateError('read failed'));
    await expectLater(
      container.read(sourcePermissionStatusProvider.future),
      throwsStateError,
    );
    expect(
      subscription.read().permission(SourcePermission.calls),
      SourcePermissionFact.readFailure,
    );
    expect(subscription.read().hasActionableDenial, isFalse);
  });
}
