import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/home/ui_service/home_connection_status_provider.dart';
import 'package:mirrorline/features/sms/ui_service/sms_connection_status_provider.dart';
import 'package:mirrorline/features/sync/service/legacy_sync_service.dart';

void main() {
  test('Home and SMS react to the Service connection status', () {
    final connected = StateProvider<bool>((ref) => false);
    final container = ProviderContainer(
      overrides: [
        legacyConnectedServiceProvider.overrideWith(
          (ref) => ref.watch(connected),
        ),
      ],
    );
    addTearDown(container.dispose);
    final home = container.listen(homeConnectionStatusProvider, (_, _) {});
    final sms = container.listen(smsConnectionStatusProvider, (_, _) {});
    expect(home.read(), isFalse);
    expect(sms.read(), isFalse);
    container.read(connected.notifier).state = true;
    expect(home.read(), isTrue);
    expect(sms.read(), isTrue);
    container.read(connected.notifier).state = false;
    expect(home.read(), isFalse);
    expect(sms.read(), isFalse);
    home.close();
    sms.close();
  });
}
