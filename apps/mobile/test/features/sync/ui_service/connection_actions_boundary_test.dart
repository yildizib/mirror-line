import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/sync/service/legacy_sync_service.dart'
    as service;
import 'package:mirrorline/features/sync/ui_service/connection_status_provider.dart'
    as ui;

class _Sync implements service.LegacySyncService {
  final pending = Completer<void>();
  int calls = 0;

  @override
  Future<void> forceReconnect() {
    calls++;
    return pending.future;
  }
}

void main() {
  test('reconnect delegates to service and awaits its result', () async {
    final sync = _Sync();
    final container = ProviderContainer(
      overrides: [service.legacySyncServiceProvider.overrideWithValue(sync)],
    );
    addTearDown(container.dispose);
    var finished = false;
    final result = container.read(ui.connectionActionsProvider).forceReconnect()
      ..then((_) => finished = true);
    await Future<void>.delayed(Duration.zero);
    expect(sync.calls, 1);
    expect(finished, isFalse);
    sync.pending.complete();
    await result;
    expect(finished, isTrue);
  });

  test('discovery and error statuses cross the service boundary intact', () {
    for (final discovery in service.LegacyDiscovery.values) {
      final container = ProviderContainer(
        overrides: [
          service.legacyConnectionStatusServiceProvider.overrideWithValue(
            service.LegacyConnectionStatus(
              serverRunning: true,
              connectAttempts: 3,
              lastBeaconAt: DateTime.utc(2026),
              lastError: service.LegacyConnectionError.connectFailed,
              forceConnectActive: true,
              discovery: discovery,
            ),
          ),
        ],
      );
      final status = container.read(ui.connectionStatusProvider);
      expect(status.discovery.name, discovery.name);
      expect(status.lastError, ui.LegacyConnectionError.connectFailed);
      expect(status.connectAttempts, 3);
      expect(status.serverRunning, isTrue);
      expect(status.forceConnectActive, isTrue);
      expect(status.lastBeaconAt, DateTime.utc(2026));
      container.dispose();
    }
  });
}
