// ignore_for_file: prefer_initializing_formals

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/sync/base/source_call_transport_store.dart';
import 'package:mirrorline/features/sync/domain/source_call_transport.dart';

final sourceCallTransportFacadeProvider = Provider<SourceCallTransportFacade>(
  (ref) => SourceCallTransportFacade(
    account: ref.read(accountSessionFacadeProvider),
    store: SourceCallTransportStore(),
  ),
);

/// Unwired selection; it is neither a consent grant nor delivery authority.
class SourceCallTransportFacade {
  SourceCallTransportFacade({
    required AccountSessionFacade account,
    required SourceCallTransportStore store,
  }) : _account = account,
       _store = store;

  final AccountSessionFacade _account;
  final SourceCallTransportStore _store;

  // Serializes same-scope storage IO across Facade instances in this isolate.
  // This does not coordinate other isolates or external preferences writers.
  static final _scopeTails = <(String, String), Future<void>>{};
  static int _sharedRevision = 0;
  static int _pendingWrites = 0;
  static int _nextIntent = 0;
  // Retained until every overlapping writer has resolved its scope, including
  // writers still waiting for authentication. Different scopes do not queue.
  static final _latestScopeIntent = <(String, String), int>{};

  /// Conservative isolate-wide invalidation: never establishes authority.
  static int get sharedRevision => _sharedRevision;
  static bool get hasPendingWrite => _pendingWrites != 0;
  static void invalidateSharedRevision() => _sharedRevision++;

  Future<T> _serialized<T>(
    (String, String) scope,
    Future<T> Function() operation,
  ) async {
    final prior = _scopeTails[scope];
    final complete = Completer<void>();
    final tail = complete.future;
    _scopeTails[scope] = tail;
    try {
      if (prior != null) await prior;
      return await operation();
    } finally {
      complete.complete();
      if (identical(_scopeTails[scope], tail)) _scopeTails.remove(scope);
    }
  }

  /// Invalidation only; it does not establish current authorization.
  Stream<void> get sessionChanges => _account.sessionChanges;

  Future<T> _withScope<T>(
    Future<T> Function(String, String) operation, {
    required bool Function() current,
    int? intent,
  }) async {
    final tokens = await _account.tokenStore.read();
    if (tokens == null || tokens.userId.isEmpty || tokens.deviceId.isEmpty) {
      throw StateError('Source session unavailable');
    }
    final fence = await _account.captureAuthenticatedSession(
      userId: tokens.userId,
      deviceId: tokens.deviceId,
    );
    if (fence == null) throw StateError('Source session unavailable');
    final scope = (tokens.userId, tokens.deviceId);
    if (intent != null) {
      final latest = _latestScopeIntent[scope];
      if (latest != null && latest > intent) {
        throw StateError('Call selection superseded');
      }
      _latestScopeIntent[scope] = intent;
    }
    bool intentCurrent() =>
        intent == null || _latestScopeIntent[scope] == intent;
    Future<void> check() async {
      if (!current() ||
          !intentCurrent() ||
          !await _account.authenticatedSessionCurrent(fence)) {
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
          !await _account.authenticatedSessionCurrent(fence) ||
          !current() ||
          !intentCurrent()) {
        throw StateError('Source role unavailable');
      }
    }

    return _serialized(scope, () async {
      await check();
      final result = await operation(tokens.userId, tokens.deviceId);
      await check();
      return result;
    });
  }

  Future<SourceCallTransport?> read({required bool Function() current}) {
    final revision = _sharedRevision;
    bool captureCurrent() =>
        current() && _sharedRevision == revision && _pendingWrites == 0;
    if (!captureCurrent()) throw StateError('Call selection unavailable');
    return _withScope((user, device) async {
      final value = await _store.read(user, device);
      return switch (value) {
        null => null,
        'legacy' => SourceCallTransport.legacy,
        'server' => SourceCallTransport.server,
        _ => throw StateError('Invalid call transport'),
      };
    }, current: captureCurrent);
  }

  /// Local-only route lookup. A missing session may use legacy only when the
  /// entire strictly decoded installation policy contains no server choice.
  /// A session transition or unreadable/malformed policy always fails closed.
  Future<SourceCallTransport?> readLocal({
    required bool Function() current,
  }) async {
    final revision = _sharedRevision;
    bool captureCurrent() =>
        current() && _sharedRevision == revision && _pendingWrites == 0;
    if (!captureCurrent()) throw StateError('Call selection unavailable');
    final tokens = await _account.tokenStore.read();
    if (!captureCurrent()) throw StateError('Call selection unavailable');
    if (tokens == null) {
      final hasServer = await _store.hasServerChoice();
      if (!captureCurrent() ||
          await _account.tokenStore.read() != null ||
          !captureCurrent() ||
          hasServer) {
        throw StateError('Call selection unavailable');
      }
      return null;
    }
    if (tokens.userId.isEmpty || tokens.deviceId.isEmpty) {
      throw StateError('Call selection unavailable');
    }
    final fence = await _account.captureAuthenticatedSession(
      userId: tokens.userId,
      deviceId: tokens.deviceId,
    );
    if (fence == null || !captureCurrent()) {
      throw StateError('Call selection unavailable');
    }
    final value = await _store.read(tokens.userId, tokens.deviceId);
    if (!captureCurrent() ||
        !await _account.authenticatedSessionCurrent(fence) ||
        !captureCurrent()) {
      throw StateError('Call selection unavailable');
    }
    return switch (value) {
      null => null,
      'legacy' => SourceCallTransport.legacy,
      'server' => SourceCallTransport.server,
      _ => throw StateError('Invalid call transport'),
    };
  }

  /// A post-write session loss throws; storage and session are not atomic.
  Future<void> select(
    SourceCallTransport transport, {
    required bool Function() current,
  }) {
    _sharedRevision++;
    _pendingWrites++;
    final intent = ++_nextIntent;
    return _select(transport, current: current, intent: intent);
  }

  Future<void> _select(
    SourceCallTransport transport, {
    required bool Function() current,
    required int intent,
  }) async {
    try {
      await _withScope(
        (user, device) => _store.write(user, device, transport.name),
        current: current,
        intent: intent,
      );
    } finally {
      _pendingWrites--;
      if (_pendingWrites == 0) _latestScopeIntent.clear();
    }
  }
}
