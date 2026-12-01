import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/ui_service/account_controller.dart';
import 'package:mirrorline/features/account/ui_service/account_controller_provider.dart';
import 'package:mirrorline/features/home/ui_service/source_status_provider.dart';

class _Devices implements AccountController {
  _Devices(this.devices);

  final List<AccountDevice>? devices;
  int reads = 0;

  @override
  Future<List<AccountDevice>?> accountDevices() async {
    reads++;
    return devices;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

AccountDevice _device(String id, String role, String status, String name) =>
    AccountDevice(
      deviceId: id,
      role: role,
      status: status,
      displayName: name,
      createdAt: DateTime.utc(2026),
    );

void main() {
  test(
    'shows the sole active Main name without inferring connection',
    () async {
      final devices = _Devices([
        _device('source', 'SOURCE', 'ACTIVE', 'Source'),
        _device('retired', 'MAIN', 'REVOKED', 'Old Main'),
        _device('main', 'main', 'active', ' Current Main '),
      ]);
      final container = ProviderContainer(
        overrides: [accountControllerProvider.overrideWithValue(devices)],
      );
      addTearDown(container.dispose);

      expect(
        await container.read(sourceMainNameProvider.future),
        'Current Main',
      );
      expect(devices.reads, 1);
    },
  );

  for (final (label, entries) in <(String, List<AccountDevice>)>[
    ('no Main', [_device('source', 'SOURCE', 'ACTIVE', 'Source')]),
    (
      'multiple active Mains',
      [
        _device('first', 'MAIN', 'ACTIVE', 'First'),
        _device('second', 'MAIN', 'ACTIVE', 'Second'),
      ],
    ),
    ('blank Main name', [_device('main', 'MAIN', 'ACTIVE', '  ')]),
  ]) {
    test('$label does not identify a Main', () async {
      final container = ProviderContainer(
        overrides: [
          accountControllerProvider.overrideWithValue(_Devices(entries)),
        ],
      );
      addTearDown(container.dispose);

      expect(await container.read(sourceMainNameProvider.future), isNull);
    });
  }

  test('unavailable device read is an error, not an empty account', () async {
    final container = ProviderContainer(
      overrides: [accountControllerProvider.overrideWithValue(_Devices(null))],
    );
    addTearDown(container.dispose);

    await expectLater(
      container.read(sourceMainNameProvider.future),
      throwsA(isA<StateError>()),
    );
  });
}
