// ignore_for_file: prefer_initializing_formals

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/sync/base/source_sms_transport_store.dart';
import 'package:mirrorline/features/sync/domain/source_sms_transport.dart';

final sourceSmsTransportFacadeProvider = Provider<SourceSmsTransportFacade>(
  (ref) => SourceSmsTransportFacade(
    account: ref.read(accountSessionFacadeProvider),
    store: SourceSmsTransportStore(),
  ),
);

/// Unwired selection; it is neither a consent grant nor delivery authority.
class SourceSmsTransportFacade {
  SourceSmsTransportFacade({
    required AccountSessionFacade account,
    required SourceSmsTransportStore store,
  }) : _account = account,
       _store = store;

  final AccountSessionFacade _account;
  final SourceSmsTransportStore _store;

  /// Invalidation only; it does not establish current authorization.
  Stream<void> get sessionChanges => _account.sessionChanges;

  Future<T> _withScope<T>(Future<T> Function(String, String) operation) async {
    final tokens = await _account.tokenStore.read();
    if (tokens == null || tokens.userId.isEmpty || tokens.deviceId.isEmpty) {
      throw StateError('Source session unavailable');
    }
    final fence = await _account.captureAuthenticatedSession(
      userId: tokens.userId,
      deviceId: tokens.deviceId,
    );
    if (fence == null) throw StateError('Source session unavailable');
    Future<void> check() async {
      if (!await _account.authenticatedSessionCurrent(fence)) {
        throw StateError('Source session unavailable');
      }
      final devices = await _account.listDevices();
      if (devices is! AccountSuccess<List<AccountDevice>> ||
          devices.value
                  .where(
                    (d) =>
                        d.deviceId == tokens.deviceId &&
                        d.role == 'SOURCE' &&
                        d.status == 'ACTIVE',
                  )
                  .length !=
              1 ||
          !await _account.authenticatedSessionCurrent(fence)) {
        throw StateError('Source role unavailable');
      }
    }

    await check();
    final result = await operation(tokens.userId, tokens.deviceId);
    await check();
    return result;
  }

  Future<SourceSmsTransport?> read() => _withScope((user, device) async {
    final value = await _store.read(user, device);
    return switch (value) {
      null => null,
      'legacy' => SourceSmsTransport.legacy,
      'server' => SourceSmsTransport.server,
      _ => throw StateError('Invalid SMS transport'),
    };
  });

  /// A post-write session loss throws; storage and session are not atomic.
  Future<void> select(SourceSmsTransport transport) =>
      _withScope((user, device) => _store.write(user, device, transport.name));
}
