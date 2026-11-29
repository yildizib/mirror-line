import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/key_lifecycle/facade/key_lifecycle_facade.dart';
import 'package:mirrorline/features/key_lifecycle/domain/key_lifecycle_models.dart';
import 'package:mirrorline/features/sync/facade/encrypted_relay_facade.dart';
import 'package:mirrorline/features/sync/facade/relay_mailbox_facade.dart';

typedef RelayTestCounts = ({
  int queued,
  int accepted,
  int received,
  int uncertain,
});
typedef RelayTestPull = ({int dispatched, int uncertain, int rejected});

class RelayTestPeer {
  const RelayTestPeer(this.deviceId, this.name);
  final String deviceId;
  final String name;
}

/// Foreground-only composition. It exposes no arbitrary payload or listener.
class RelayTestFacade {
  RelayTestFacade(this.account, this.keys, this.relay, this._session);

  static Future<RelayTestFacade?> create(
    AccountSessionFacade account,
    KeyLifecycleFacade keys,
    EncryptedRelayFacade relay,
  ) async {
    final session = await account.tokenStore.read();
    if (session == null ||
        session.userId != keys.userId ||
        session.deviceId != keys.deviceId) {
      return null;
    }
    return RelayTestFacade(account, keys, relay, session);
  }

  final AccountSessionFacade account;
  final KeyLifecycleFacade keys;
  final EncryptedRelayFacade relay;
  final AccountTokenSet _session;

  /// Only bounded policy categories cross into the UI service.
  static bool isKeyOrPeerBlocked(Object error) {
    final code = switch (error) {
      KeyLifecycleException(:final code) => code,
      RelayMailboxException(:final code) => code,
      _ => '',
    };
    return code.startsWith('KEY_') && code != 'KEY_RESPONSE_INVALID' ||
        code == 'DEVICE_REVOKED' ||
        code == 'DEVICE_NOT_FOUND' ||
        code == 'RELAY_POLICY_REJECTED';
  }

  Future<bool> sessionCurrent() async {
    try {
      final tokens = await account.tokenStore.read();
      return tokens?.userId == _session.userId &&
          tokens?.deviceId == _session.deviceId &&
          tokens?.accessToken == _session.accessToken &&
          tokens?.refreshToken == _session.refreshToken;
    } catch (_) {
      return false;
    }
  }

  Future<List<RelayTestPeer>> peers() async {
    if (!await sessionCurrent()) throw StateError('Session unavailable');
    final result = await account.listDevices();
    if (result is! AccountSuccess<List<AccountDevice>>) {
      throw StateError('Devices unavailable');
    }
    final choices = <RelayTestPeer>[];
    for (final device in result.value) {
      if (device.deviceId == keys.deviceId || device.status != 'ACTIVE') {
        continue;
      }
      try {
        await keys.trustedPeerKey(device.deviceId);
        choices.add(
          RelayTestPeer(
            device.deviceId,
            _safeName(device.displayName, device.deviceId),
          ),
        );
      } on KeyLifecycleException catch (error) {
        if (error.code == 'NETWORK_UNAVAILABLE' ||
            error.code.startsWith('AUTH_') ||
            error.code == 'KEY_RESPONSE_INVALID') {
          rethrow;
        }
        // Directory membership is not comparison evidence.
      }
    }
    if (!await sessionCurrent()) throw StateError('Session unavailable');
    return List.unmodifiable(choices);
  }

  static String _safeName(String value, String deviceId) {
    final name = value.trim();
    if (name.isEmpty ||
        name == deviceId ||
        RegExp(
          r'[\x00-\x1f\x7f-\x9f\u061c\u200e\u200f\u202a-\u202e\u2066-\u2069]',
        ).hasMatch(name)) {
      return 'Device';
    }
    return String.fromCharCodes(name.runes.take(60));
  }

  Future<String> enqueue(String peer, Future<bool> Function() guard) =>
      relay.enqueueTest(peer, consentCurrent: guard);

  Future<int> flush(String peer, Future<bool> Function() guard) =>
      relay.flushTestOutbox(peer, consentCurrent: guard);

  Future<RelayTestPull> pull(String peer, Future<bool> Function() guard) =>
      relay.pullTestNext(peer, consentCurrent: guard);

  Future<RelayTestCounts> counts(String peer) => relay.testCounts(peer);
}
