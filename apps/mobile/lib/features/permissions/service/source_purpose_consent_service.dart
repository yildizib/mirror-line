import 'dart:async';
import 'dart:convert';
import 'package:crypto/crypto.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';
import 'package:mirrorline/features/key_lifecycle/facade/key_lifecycle_composition_provider.dart';
import 'package:mirrorline/features/permissions/facade/permission_status_facade.dart';

enum SourcePurpose { callObservation, smsObservation, smsReply, callReject }

class PurposeScope {
  const PurposeScope(
    this.user,
    this.source,
    this.main,
    this.sessionFingerprint, {
    this.sessionCurrent,
  });
  final String user, source, main, sessionFingerprint;
  final bool Function()? sessionCurrent;
  bool get locallyCurrent => sessionCurrent?.call() ?? true;
  @override
  bool operator ==(Object other) =>
      other is PurposeScope &&
      user == other.user &&
      source == other.source &&
      main == other.main &&
      sessionFingerprint == other.sessionFingerprint;
  @override
  int get hashCode => Object.hash(user, source, main, sessionFingerprint);
}

typedef PurposeScopeResolver =
    Future<PurposeScope?> Function(SourcePurpose purpose);

/// Captured foreground grant. It exposes routing identity but never the
/// session fingerprint; only its originating service can validate it.
final class CapturedSourcePurposeLease {
  CapturedSourcePurposeLease._(
    this._owner,
    this.purpose,
    this.user,
    this.source,
    this.main,
    this.generation,
  );
  final SourcePurposeConsentService _owner;
  final SourcePurpose purpose;
  final String user;
  final String source;
  final String main;
  final int generation;
}

final sourcePurposeConsentServiceProvider =
    Provider<SourcePurposeConsentService>((ref) {
      final account = ref.watch(accountSessionFacadeProvider);
      final service = SourcePurposeConsentService((purpose) async {
        final tokens = await account.tokenStore.read();
        if (tokens == null) return null;
        final fence = await account.captureAuthenticatedSession(
          userId: tokens.userId,
          deviceId: tokens.deviceId,
        );
        if (fence == null) return null;
        final permissions = await ref
            .read(permissionStatusFacadeProvider)
            .check(false);
        final kind = switch (purpose) {
          SourcePurpose.callObservation ||
          SourcePurpose.callReject => PermissionKind.calls,
          SourcePurpose.smsObservation ||
          SourcePurpose.smsReply => PermissionKind.sms,
        };
        if (permissions[kind] != PermissionState.granted) return null;
        final devices = await account.listDevices();
        if (devices is! AccountSuccess<List<AccountDevice>>) return null;
        final sources = devices.value
            .where(
              (d) =>
                  d.deviceId == tokens.deviceId &&
                  d.role == 'SOURCE' &&
                  d.status == 'ACTIVE',
            )
            .toList();
        final mains = devices.value
            .where((d) => d.role == 'MAIN' && d.status == 'ACTIVE')
            .toList();
        if (sources.length != 1 || mains.length != 1) return null;
        final keys = await ref.read(keyLifecycleFacadeProvider.future);
        if (keys == null ||
            keys.userId != tokens.userId ||
            keys.deviceId != tokens.deviceId) {
          return null;
        }
        await keys.trustedPeerKey(mains.single.deviceId);
        final current = await account.tokenStore.read();
        if (current == null ||
            current.userId != tokens.userId ||
            current.deviceId != tokens.deviceId ||
            current.accessToken != tokens.accessToken ||
            current.refreshToken != tokens.refreshToken ||
            !await account.authenticatedSessionCurrent(fence)) {
          return null;
        }
        return PurposeScope(
          tokens.userId,
          tokens.deviceId,
          mains.single.deviceId,
          sha256
              .convert(
                utf8.encode(
                  jsonEncode([tokens.accessToken, tokens.refreshToken]),
                ),
              )
              .toString(),
          sessionCurrent: () =>
              account.authenticatedSessionInMemoryCurrent(fence),
        );
      });
      final subscription = account.sessionChanges.listen(
        (_) => service.withdrawAll(),
      );
      ref.onDispose(() {
        subscription.cancel();
        service.dispose();
      });
      return service;
    });

class SourcePurposeConsentService {
  SourcePurposeConsentService(this._resolve);
  final PurposeScopeResolver _resolve;
  final _leases = <SourcePurpose, PurposeScope>{};
  final _leaseGenerations = <SourcePurpose, int>{};
  final _changes = StreamController<void>.broadcast(sync: true);
  int _generation = 0;
  bool _foreground = false;
  bool _disposed = false;
  Stream<void> get changes => _changes.stream;
  bool granted(SourcePurpose purpose) => _leases.containsKey(purpose);
  int? leaseGeneration(SourcePurpose purpose) => _leaseGenerations[purpose];

  CapturedSourcePurposeLease? capture(SourcePurpose purpose) {
    if (_disposed || !_foreground) return null;
    final scope = _leases[purpose];
    final generation = _leaseGenerations[purpose];
    if (scope == null || generation == null || !scope.locallyCurrent) {
      return null;
    }
    return CapturedSourcePurposeLease._(
      this,
      purpose,
      scope.user,
      scope.source,
      scope.main,
      generation,
    );
  }

  /// Synchronous, in-memory fencing only. It does not resolve current OS,
  /// account or trust state and must be paired with the asynchronous check.
  bool capturedInMemoryCurrent(CapturedSourcePurposeLease lease) {
    final scope = _leases[lease.purpose];
    return identical(lease._owner, this) &&
        !_disposed &&
        _foreground &&
        _leaseGenerations[lease.purpose] == lease.generation &&
        scope != null &&
        scope.locallyCurrent &&
        scope.user == lease.user &&
        scope.source == lease.source &&
        scope.main == lease.main &&
        lease.user.isNotEmpty &&
        lease.source.isNotEmpty &&
        lease.main.isNotEmpty &&
        lease.source != lease.main;
  }

  /// Check the exact captured grant and routing target, including after any
  /// asynchronous resolver work. A later regrant never revives an old lease.
  Future<bool> capturedCurrent(
    CapturedSourcePurposeLease lease, {
    required SourcePurpose purpose,
    required String user,
    required String source,
    required String main,
  }) async {
    if (!identical(lease._owner, this) ||
        lease.purpose != purpose ||
        lease.user != user ||
        lease.source != source ||
        lease.main != main ||
        user.isEmpty ||
        source.isEmpty ||
        main.isEmpty ||
        source == main) {
      return false;
    }
    return current(purpose, leaseGeneration: lease.generation);
  }

  void foreground(bool value) {
    _foreground = value;
    if (!value) withdrawAll();
  }

  void withdraw(SourcePurpose purpose) {
    if (_disposed) return;
    _generation++;
    _leases.remove(purpose);
    _leaseGenerations.remove(purpose);
    _changes.add(null);
  }

  void withdrawAll() {
    _generation++;
    final changed = _leases.isNotEmpty;
    _leases.clear();
    _leaseGenerations.clear();
    if (!_disposed && changed) _changes.add(null);
  }

  Future<bool> grant(SourcePurpose purpose) async {
    final generation = ++_generation;
    if (!_foreground || _disposed) return false;
    PurposeScope? scope;
    try {
      scope = await _resolve(purpose);
    } catch (_) {
      scope = null;
    }
    if (_disposed ||
        !_foreground ||
        generation != _generation ||
        scope == null ||
        !scope.locallyCurrent) {
      return false;
    }
    _leases[purpose] = scope;
    _leaseGenerations[purpose] = generation;
    _changes.add(null);
    return true;
  }

  Future<bool> current(
    SourcePurpose purpose, {
    required int leaseGeneration,
  }) async {
    final generation = _generation;
    if (_leaseGenerations[purpose] != leaseGeneration) return false;
    final scope = _leases[purpose];
    if (_disposed || !_foreground || scope == null || !scope.locallyCurrent) {
      return false;
    }
    PurposeScope? current;
    try {
      current = await _resolve(purpose);
    } catch (_) {
      current = null;
    }
    if (_disposed ||
        !_foreground ||
        generation != _generation ||
        _leaseGenerations[purpose] != leaseGeneration ||
        !scope.locallyCurrent) {
      return false;
    }
    if (current != scope) {
      withdrawAll();
      return false;
    }
    return true;
  }

  void dispose() {
    _disposed = true;
    _generation++;
    _leases.clear();
    _leaseGenerations.clear();
    _changes.close();
  }
}
