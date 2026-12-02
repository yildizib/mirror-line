import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';
import 'package:logger/logger.dart';
import 'package:mirrorline/features/notifications/base/notification_event_dao.dart';
import 'package:mirrorline/features/notifications/domain/notification_event.dart';
import 'package:mirrorline/features/sync/base/legacy_lan/message_protocol.dart';
import 'package:mirrorline/core/services/notification_service.dart';
import 'package:mirrorline/features/settings/facade/watched_apps_facade.dart';
import 'package:mirrorline/features/sync/facade/sync_facade.dart';
import 'package:mirrorline/features/sync/base/transport_ports.dart';
import 'package:uuid/uuid.dart';

final notificationFacadeProvider =
    StateNotifierProvider<NotificationFacade, List<NotificationEvent>>((ref) {
      final connectionFacade = ref.read(syncFacadeProvider.notifier);
      return NotificationFacade(
        ref: ref,
        logger: Logger(),
        sendOrQueue: connectionFacade.sendOrQueue,
        notify: connectionFacade.notify,
      );
    });

/// Built directly as a Facade (state + native/peer handling merged), per
/// issue #40 -- issue #39 already established this merged shape for
/// CallFacade/SmsFacade, so there's no reason to build an intermediate
/// pre-merge handler class here. Own top-level provider (not a private
/// field of SyncFacade) so NotificationsScreen/HomeFeedScreen can
/// watch it independently.
class NotificationFacade extends StateNotifier<List<NotificationEvent>> {
  final NotificationEventDao _dao = NotificationEventDao();
  final Ref _ref;
  final Logger _logger;
  final SendOrQueue _sendOrQueue;
  final ShowNotification _notify;

  NotificationFacade({
    required this._ref,
    required this._logger,
    required this._sendOrQueue,
    required this._notify,
  }) : super([]) {
    load();
  }

  // -----------------------------------------------------------------------
  // State
  // -----------------------------------------------------------------------

  int _loadGeneration = 0;
  bool _sessionSuspended = false;

  Future<AccountTokenSet?> _tokens() async {
    try {
      return await _ref.read(accountSessionFacadeProvider).tokenStore.read();
    } catch (_) {
      return null;
    }
  }

  NotificationHistoryScope? _scope(AccountTokenSet? tokens) => tokens == null
      ? null
      : NotificationHistoryScope(
          userId: tokens.userId,
          deviceId: tokens.deviceId,
        );

  bool _sameSession(AccountTokenSet? a, AccountTokenSet? b) =>
      a?.userId == b?.userId &&
      a?.deviceId == b?.deviceId &&
      a?.accessToken == b?.accessToken &&
      a?.refreshToken == b?.refreshToken;

  /// Clear visible account data synchronously before a session transition.
  void clearSessionView() {
    _sessionSuspended = true;
    _loadGeneration++;
    state = [];
  }

  Future<void> load() async {
    if (_sessionSuspended) return;
    final generation = ++_loadGeneration;
    final tokens = await _tokens();
    final events = await _dao.getAll(scope: _scope(tokens));
    final current = await _tokens();
    if (mounted &&
        !_sessionSuspended &&
        generation == _loadGeneration &&
        _sameSession(tokens, current)) {
      state = events;
    }
  }

  /// Reads exactly one visible notification and fences the active session.
  /// Missing rows return null; storage and session failures remain errors.
  Future<NotificationEvent?> loadById(String id) async {
    if (!mounted || _sessionSuspended) {
      throw StateError('Notification detail unavailable');
    }
    final store = _ref.read(accountSessionFacadeProvider).tokenStore;
    final tokens = await store.read();
    if (!mounted || _sessionSuspended) {
      throw StateError('Notification detail unavailable');
    }
    final event = await _dao.getById(id, scope: _scope(tokens));
    final current = await store.read();
    if (!mounted || _sessionSuspended || !_sameSession(tokens, current)) {
      throw StateError('Notification detail unavailable');
    }
    return event;
  }

  Future<List<NotificationEvent>> loadRecent({
    required int limit,
    DateTime? since,
  }) async {
    if (_sessionSuspended) return [];
    final tokens = await _tokens();
    final events = await _dao.getRecent(
      limit: limit,
      since: since,
      scope: _scope(tokens),
    );
    return !_sessionSuspended && _sameSession(tokens, await _tokens())
        ? events
        : [];
  }

  Future<List<NotificationEvent>> loadOlder({
    required int limit,
    required int offset,
    DateTime? before,
  }) async {
    if (_sessionSuspended) return [];
    final tokens = await _tokens();
    final events = await _dao.getOlder(
      limit: limit,
      offset: offset,
      before: before,
      scope: _scope(tokens),
    );
    return !_sessionSuspended && _sameSession(tokens, await _tokens())
        ? events
        : [];
  }

  Future<void> add(NotificationEvent event) async {
    if (_sessionSuspended) return;
    final tokens = await _tokens();
    await _dao.insert(event);
    if (!mounted ||
        _sessionSuspended ||
        !_sameSession(tokens, await _tokens())) {
      return;
    }
    final exists = state.any((e) => e.id == event.id);
    state = exists
        ? state.map((e) => e.id == event.id ? event : e).toList()
        : [event, ...state];
  }

  Future<void> removeByNativeId(String packageName, String nativeId) async {
    bool matches(NotificationEvent e) =>
        e.packageName == packageName && e.nativeId == nativeId;
    NotificationEvent? target;
    for (final e in state) {
      if (matches(e)) {
        target = e;
        break;
      }
    }
    final tokens = await _tokens();
    await _dao.deleteByNativeId(packageName, nativeId, scope: _scope(tokens));
    if (_sessionSuspended || !_sameSession(tokens, await _tokens())) return;
    state = state.where((e) => !matches(e)).toList();
    if (target != null) {
      try {
        // Must match the id _notify() used when showing it (nativeId's
        // hash, not the local event id) or the wrong OS notification --
        // or none -- gets cancelled.
        await NotificationService.cancel(target.nativeId.hashCode & 0x7fffffff);
      } catch (e) {
        _logger.e('Failed to cancel mirrored notification: $e');
      }
    }
  }

  /// Permanently deletes every event in [ids] (used by multi-select clear).
  Future<void> removeMany(Iterable<String> ids) async {
    final idSet = ids.toSet();
    final tokens = await _tokens();
    for (final id in idSet) {
      await _dao.delete(id, scope: _scope(tokens));
    }
    if (_sessionSuspended || !_sameSession(tokens, await _tokens())) return;
    state = state.where((e) => !idSet.contains(e.id)).toList();
  }

  /// Permanently deletes all notifications (used by "clear all" / device reset).
  Future<void> removeAll() async {
    await _dao.deleteAll();
    state = [];
  }

  /// Sends a synthetic notification-mirrored message, bypassing
  /// handleNativeEvent's native-map/self-package/watched-apps gating --
  /// for the Settings diagnostics "Run Tests" button (issue #42), which
  /// needs to broadcast a fake event regardless of watched-apps state.
  /// Uses a fixed synthetic packageName so repeated test runs group
  /// together under one recognizable "app" on the receiving device,
  /// distinct from any real installed app. Not persisted locally on the
  /// sending device, matching CallFacade.sendCallNotification/
  /// SmsFacade.sendSmsNotification -- the sender doesn't get a mirrored
  /// copy of its own outgoing event.
  Future<bool> sendTestNotification({
    required String appName,
    required String title,
    required String text,
  }) {
    final nativeId = const Uuid().v4();
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    return _sendOrQueue(MessageTypes.notificationMirrored, {
      'nativeId': nativeId,
      'packageName': 'mirrorline.diagnostics.test',
      'appName': appName,
      'title': title,
      'text': text,
      'timestamp': timestamp,
    });
  }

  // -----------------------------------------------------------------------
  // Native events (Source device only)
  // -----------------------------------------------------------------------

  Future<void> handleNativeEvent(
    Map<dynamic, dynamic> data, {
    required String id,
    required DateTime now,
    Future<void> Function(Map<dynamic, dynamic>)? encryptedRelay,
  }) async {
    final packageName = (data['packageName'] as String?) ?? 'unknown';
    if (packageName == 'io.github.yildizib.mirrorline') return;
    // Read live, not captured at construction -- the watched set can
    // change any time via the Watched Apps screen.
    if (!_ref.read(watchedAppsProvider.notifier).isWatched(packageName)) {
      return;
    }
    // The foreground relay stores the event on Main. Do not create an
    // ownerless Source copy or attribute a delayed capture to a new session.
    if (encryptedRelay != null) {
      await encryptedRelay(data);
      return;
    }

    final appName = (data['appName'] as String?) ?? packageName;
    final title = (data['title'] as String?) ?? '';
    final text = (data['text'] as String?) ?? '';
    final timestamp = (data['timestamp'] as int?) ?? now.millisecondsSinceEpoch;
    // Native's own stable per-notification key (sbn.key), not the
    // generated message id -- lets a dismissal on the source device match
    // back to the right stored event.
    final nativeId = (data['id'] as String?) ?? id;

    final event = NotificationEvent(
      id: id,
      nativeId: nativeId,
      packageName: packageName,
      appName: appName,
      title: title,
      text: text,
      encrypted: '',
      timestamp: DateTime.fromMillisecondsSinceEpoch(timestamp),
      createdAt: now,
    );
    await add(event);
    await _sendOrQueue(MessageTypes.notificationMirrored, {
      'nativeId': nativeId,
      'packageName': packageName,
      'appName': appName,
      'title': title,
      'text': text,
      'timestamp': timestamp,
    });
  }

  Future<void> handleNativeRemoval(Map<dynamic, dynamic> data) async {
    // Intentionally a no-op. Android fires onNotificationRemoved for many
    // reasons (dismiss, auto-cancel on open, summary regrouping) that don't
    // mean the user wants the mirrored record gone. We keep events in the
    // DB, matching how Call/SMS are persisted regardless of the source
    // notification's lifecycle. The native listener no longer forwards
    // removals here either (issue #59); this is kept as a safety net.
    _logger.i('NotificationFacade: native removal ignored (event kept)');
  }

  // -----------------------------------------------------------------------
  // Incoming peer messages (Main-device side)
  // -----------------------------------------------------------------------

  Future<void> handleVerifiedEvent(
    String type,
    Map<String, dynamic> payload,
    String messageId,
    String encryptedPayload,
    DateTime receivedAt,
  ) => handleIncomingMessage(
    type,
    payload,
    MirrorMessage(
      type: type,
      id: messageId,
      payload: encryptedPayload,
      timestamp: receivedAt.millisecondsSinceEpoch,
    ),
    receivedAt,
  );

  Future<void> handleIncomingMessage(
    String type,
    Map<String, dynamic> payload,
    MirrorMessage message,
    DateTime now,
  ) async {
    switch (type) {
      case MessageTypes.notificationMirrored:
        final packageName = payload['packageName'] as String? ?? 'unknown';
        final appName = payload['appName'] as String? ?? packageName;
        final title = payload['title'] as String? ?? '';
        final text = payload['text'] as String? ?? '';
        final nativeId = payload['nativeId'] as String? ?? message.id;
        final event = NotificationEvent(
          id: const Uuid().v4(),
          nativeId: nativeId,
          packageName: packageName,
          appName: appName,
          title: title,
          text: text,
          encrypted: message.payload,
          timestamp: DateTime.fromMillisecondsSinceEpoch(
            payload['timestamp'] as int? ?? now.millisecondsSinceEpoch,
          ),
          createdAt: now,
        );
        await add(event);
        await _notify(
          id: nativeId.hashCode & 0x7fffffff,
          title: appName,
          body: (title.isNotEmpty && title != appName) ? '$title: $text' : text,
          payload: NotificationPayload(
            type: 'mirrored_notification',
            id: event.id,
          ),
        );
        break;

      case MessageTypes.notificationRemoved:
        // No-op: keep events in the DB. Older source devices may still
        // send this message; we intentionally ignore it so notifications
        // persist on the Main device too (issue #59).
        _logger.i('NotificationFacade: peer removal ignored (event kept)');
        break;

      default:
        _logger.i('NotificationFacade: unhandled message type $type');
    }
  }
}
