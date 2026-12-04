// ignore_for_file: prefer_initializing_formals

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:mirrorline/features/calls/facade/call_facade.dart';
import 'package:mirrorline/features/permissions/service/source_purpose_consent_service.dart';
import 'package:mirrorline/features/sync/domain/source_call_transport.dart';
import 'package:mirrorline/features/sync/facade/sync_facade.dart';
import 'package:mirrorline/features/sync/service/source_call_server_route_service.dart';
import 'package:mirrorline/features/sync/service/source_call_transport_service.dart';

final sourceCallNativeIngressServiceProvider =
    Provider<SourceCallNativeIngressService>((ref) {
      final service = SourceCallNativeIngressService(
        selection: ref.read(sourceCallTransportServiceProvider),
        consent: ref.read(sourcePurposeConsentServiceProvider),
        legacySource: () => ref.read(syncFacadeProvider.notifier).isSource,
        legacyEvent: (data, id, now, current) => ref
            .read(callFacadeProvider.notifier)
            .handleNativeEventGuarded(data, id: id, now: now, current: current),
        serverRoute: () =>
            ref.read(sourceCallServerRouteServiceProvider.future),
      );
      ref.onDispose(service.dispose);
      return service;
    });

typedef LegacyNativeCall =
    Future<void> Function(
      Map<dynamic, dynamic> data,
      String id,
      DateTime now,
      bool Function() current,
    );

enum _CallRoute { pending, legacy, server, blocked }

final class _CallEpisode {
  _CallEpisode(this.ticket, this.lease);
  final int ticket;
  final CapturedSourcePurposeLease? lease;
  _CallRoute route = _CallRoute.pending;
}

/// One selected route per observed ring, held only in this foreground process.
/// Captures are bounded; unknown or evicted episodes cannot be reattributed.
class SourceCallNativeIngressService {
  SourceCallNativeIngressService({
    required SourceCallTransportService selection,
    required SourcePurposeConsentService consent,
    required bool Function() legacySource,
    required LegacyNativeCall legacyEvent,
    required Future<SourceCallServerRouteService?> Function() serverRoute,
  }) : _selection = selection,
       _consent = consent,
       _legacySource = legacySource,
       _legacyEvent = legacyEvent,
       _serverRoute = serverRoute;

  final SourceCallTransportService _selection;
  final SourcePurposeConsentService _consent;
  final bool Function() _legacySource;
  final LegacyNativeCall _legacyEvent;
  final Future<SourceCallServerRouteService?> Function() _serverRoute;
  final _episodes = <String, _CallEpisode>{};
  static const _tokenless = 'legacy-tokenless';
  static final _tokenPattern = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
  );
  Future<void> _tail = Future.value();
  bool _disposed = false;

  Future<void> dispatch(Map<dynamic, dynamic> data) {
    if (_disposed) return Future.value();
    final event = Map<dynamic, dynamic>.unmodifiable(data);
    final state = event['state'] as String? ?? 'RINGING';
    final hasToken = event.containsKey('callGeneration');
    final value = event['callGeneration'];
    if (hasToken && (value is! String || !_tokenPattern.hasMatch(value))) {
      return Future.value();
    }
    final token = hasToken ? value as String : null;
    final key = token ?? _tokenless;
    _CallEpisode? episode;
    if (state == 'RINGING') {
      if (token != null && _episodes.containsKey(key)) return Future.value();
      // A tokenless terminal after a newer tokened ring is ambiguous and must
      // not be attached to an older tokenless legacy episode.
      if (token != null) _episodes.remove(_tokenless);
      episode = _CallEpisode(
        _selection.generation,
        _consent.capture(SourcePurpose.callObservation),
      );
      _episodes.remove(key);
      _episodes[key] = episode;
      while (_episodes.length > 2) {
        _episodes.remove(_episodes.keys.first);
      }
    } else {
      episode = _episodes[key];
      if (episode == null) return Future.value();
    }
    final captured = episode;
    final id = const Uuid().v4();
    final now = DateTime.now();
    bool policyCurrent() =>
        !_disposed &&
        identical(_episodes[key], captured) &&
        _selection.current(captured.ticket);
    bool routeCurrent() =>
        policyCurrent() &&
        switch (captured.route) {
          _CallRoute.legacy => _legacySource(),
          _CallRoute.server =>
            captured.lease != null &&
                _consent.capturedInMemoryCurrent(captured.lease!),
          _ => false,
        };

    Future<void> run() async {
      if (!policyCurrent()) return;
      if (state == 'RINGING') {
        SourceCallTransport? selected;
        try {
          selected = await _selection.readLocal();
        } catch (_) {
          captured.route = _CallRoute.blocked;
          return;
        }
        if (!policyCurrent()) return;
        captured.route = selected == SourceCallTransport.server
            ? _CallRoute.server
            : _CallRoute.legacy;
        if (!routeCurrent()) return;
        if (captured.route == _CallRoute.server) {
          if (token == null) {
            captured.route = _CallRoute.blocked;
            return;
          }
          final route = await _serverRoute();
          if (route == null || !routeCurrent()) return;
          await route.send(
            event,
            id: id,
            now: now,
            lease: captured.lease!,
            current: routeCurrent,
          );
          return;
        }
      }
      if (!routeCurrent()) return;
      // Server status/info parity is not implemented. Never pass a
      // server-owned follow-up into the legacy handler.
      if (captured.route == _CallRoute.server) {
        if ((state == 'MISSED' || state == 'ENDED') &&
            identical(_episodes[key], captured)) {
          _episodes.remove(key);
        }
        return;
      }
      await _legacyEvent(event, id, now, routeCurrent);
      if ((state == 'MISSED' || state == 'ENDED') &&
          identical(_episodes[key], captured)) {
        _episodes.remove(key);
      }
    }

    final result = _tail.catchError((Object _) {}).then((_) => run());
    _tail = result;
    return result;
  }

  void dispose() {
    _disposed = true;
    _episodes.clear();
  }
}
