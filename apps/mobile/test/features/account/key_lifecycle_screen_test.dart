import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/account/ui/key_lifecycle_screen.dart';
import 'package:mirrorline/features/key_lifecycle/domain/key_lifecycle_models.dart';
import 'package:mirrorline/features/key_lifecycle/ui_service/key_lifecycle_controller.dart';

class _Actions implements KeyLifecycleActions {
  _Actions(this.value);
  DeviceKeyLifecycleState value;
  var manual = 0;
  var emergency = 0;
  var acknowledgements = 0;
  @override
  Future<void> acknowledgePeerRotation(
    String id, {
    bool recoveryComparisonConfirmed = false,
  }) async {
    acknowledgements++;
  }

  @override
  Future<DeviceKeyLifecycleState> rotate(KeyRotationReason reason) async {
    if (reason == KeyRotationReason.manual) manual++;
    if (reason == KeyRotationReason.emergency) emergency++;
    return value;
  }

  @override
  Future<DeviceKeyLifecycleState> rotateIfDue() async => value;
  @override
  Future<DeviceKeyLifecycleState> state() async => value;
  @override
  Future<DeviceKeyLifecycleState> synchronize() async => value;
}

DeviceKeyLifecycleState state({
  bool recovery = false,
  String? pending,
  DateTime? rotationDueAt,
}) => DeviceKeyLifecycleState(
  activeKeyVersion: 3,
  keys: const [],
  recoveryRequired: recovery,
  rotationDueAt: rotationDueAt,
  pendingRotationId: pending,
);

void main() {
  Future<void> show(WidgetTester tester, KeyLifecycleController controller) =>
      tester.pumpWidget(
        MaterialApp(home: KeyLifecycleScreen(controller: controller)),
      );

  testWidgets(
    'SS10 current state renders manual rotation and refresh actions',
    (tester) async {
      final actions = _Actions(state());
      final controller = KeyLifecycleController(actions);
      addTearDown(controller.dispose);
      await show(tester, controller);
      await tester.pump();
      expect(find.text('Active key version 3'), findsOneWidget);
      await tester.tap(find.text('Rotate key'));
      await tester.pump();
      expect(actions.manual, 1);
    },
  );

  testWidgets('SS10 pending and recovery expose only safe explicit actions', (
    tester,
  ) async {
    final actions = _Actions(state(pending: 'rotation-1'));
    final controller = KeyLifecycleController(actions);
    addTearDown(controller.dispose);
    await show(tester, controller);
    await tester.pump();
    await tester.tap(find.text('Acknowledge rotation'));
    await tester.pump();
    expect(actions.acknowledgements, 1);

    actions.value = state(recovery: true);
    await controller.refresh();
    await tester.pump();
    expect(find.text('Recovery comparison is required.'), findsOneWidget);
    await tester.tap(find.text('Rotate urgently'));
    await tester.pump();
    expect(actions.emergency, 1);
  });

  testWidgets(
    'SS10 distinctly presents a due rotation with the existing action',
    (tester) async {
      final actions = _Actions(
        state(rotationDueAt: DateTime.utc(2026, 11, 29, 12)),
      );
      final controller = KeyLifecycleController(actions);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: KeyLifecycleScreen(
            controller: controller,
            clock: () => DateTime.utc(2026, 11, 29, 12),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Key rotation is due.'), findsOneWidget);
      await tester.tap(find.text('Rotate key'));
      await tester.pump();
      expect(actions.manual, 1);
    },
  );
}
