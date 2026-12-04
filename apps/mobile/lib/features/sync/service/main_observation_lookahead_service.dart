import 'dart:convert';

import 'package:mirrorline/features/sync/facade/encrypted_relay_facade.dart';

enum MainLookaheadStatus {
  complete,
  pageLimit,
  itemLimit,
  byteLimit,
  cursorCycle,
  invalidCursor,
  blockedUnowned,
  expired,
  sessionUnavailable,
  unavailable,
}

/// An immutable in-memory view only. It grants no stage, ACK or cursor-commit
/// permission; mailbox membership can change after the scan.
final class MainLookaheadPage {
  const MainLookaheadPage._(this.startCursor, this.nextCursor, this.items);
  final String? startCursor, nextCursor;
  final List<UnifiedObservationItem> items;
}

/// Captured pages are immutable. The processing capability is single-use and
/// tied to the exact Facade and guard callbacks used during capture.
final class MainLookaheadResult {
  MainLookaheadResult._(
    this.status,
    this.pages,
    this._owner,
    this._beforeRequest,
    this._sessionCurrent,
  );
  final MainLookaheadStatus status;
  final EncryptedRelayFacade _owner;
  final Future<void> Function() _beforeRequest;
  final bool Function() _sessionCurrent;
  bool _claimed = false;

  /// Empty on every incomplete or failed result; never a durable cursor.
  final List<MainLookaheadPage> pages;

  /// One attempt only. A failed attempt requires a fresh durable-cursor scan.
  bool claimFor({
    required EncryptedRelayFacade owner,
    required Future<void> Function() beforeRequest,
    required bool Function() sessionCurrent,
  }) {
    if (_claimed ||
        status != MainLookaheadStatus.complete ||
        !identical(owner, _owner) ||
        !identical(beforeRequest, _beforeRequest) ||
        !identical(sessionCurrent, _sessionCurrent) ||
        !_sessionCurrent()) {
      return false;
    }
    _claimed = true;
    return true;
  }
}

final class _SessionLost implements Exception {}

/// Unwired read-only bounded lookahead. Limits account retained cursor bytes
/// and a conservative fixed amount per opaque item, not HTTP pre-parse memory.
final class MainObservationLookaheadService {
  MainObservationLookaheadService({required EncryptedRelayFacade relay})
    : // Keep the Facade dependency private.
      // ignore: prefer_initializing_formals
      _relay = relay;
  final EncryptedRelayFacade _relay;
  static const int maxPagesLimit = 20;
  static const int maxItemsLimit = 1000;
  static const int maxBytesLimit = 8 * 1024 * 1024;
  static const int _maxCursorBytes = 512;
  bool _busy = false;

  Future<MainLookaheadResult> scan({
    String? cursor,
    int maxPages = maxPagesLimit,
    int maxItems = maxItemsLimit,
    int maxBytes = maxBytesLimit,
    required Future<void> Function() beforeRequest,
    required bool Function() sessionCurrent,
  }) async {
    if (maxPages < 1 ||
        maxPages > maxPagesLimit ||
        maxItems < 1 ||
        maxItems > maxItemsLimit ||
        maxBytes < 1 ||
        maxBytes > maxBytesLimit) {
      throw ArgumentError('Invalid lookahead budget.');
    }
    if (_busy) throw StateError('Lookahead already running.');
    _busy = true;
    MainLookaheadResult fail(MainLookaheadStatus status) =>
        MainLookaheadResult._(
          status,
          const [],
          _relay,
          beforeRequest,
          sessionCurrent,
        );
    try {
      Future<void> check() async {
        if (!sessionCurrent()) throw _SessionLost();
        await beforeRequest();
        if (!sessionCurrent()) throw _SessionLost();
      }

      int cursorBytes(String? value) =>
          value == null ? 0 : utf8.encode(value).length;
      if (cursor != null &&
          (cursor.isEmpty || cursorBytes(cursor) > _maxCursorBytes)) {
        return fail(MainLookaheadStatus.invalidCursor);
      }
      final seen = <String>{?cursor};
      final pages = <MainLookaheadPage>[];
      var count = 0;
      var bytes = cursorBytes(cursor);
      var next = cursor;
      for (var index = 0; index < maxPages; index++) {
        await check();
        final page = await _relay.scanUnifiedObservationPage(
          cursor: next,
          beforeRequest: check,
        );
        await check();
        final following = page.nextCursor;
        if (following != null &&
            (following.isEmpty || cursorBytes(following) > _maxCursorBytes)) {
          return fail(MainLookaheadStatus.invalidCursor);
        }
        if (following != null && !seen.add(following)) {
          return fail(MainLookaheadStatus.cursorCycle);
        }
        if (count + page.items.length > maxItems) {
          return fail(MainLookaheadStatus.itemLimit);
        }
        bytes +=
            cursorBytes(following) +
            page.items.length * EncryptedRelayFacade.unifiedItemRetentionBytes;
        if (bytes > maxBytes) return fail(MainLookaheadStatus.byteLimit);
        for (final item in page.items) {
          if (!sessionCurrent()) throw _SessionLost();
          if (item.kind == UnifiedObservationKind.unknown ||
              item.kind == UnifiedObservationKind.unrelated) {
            return fail(MainLookaheadStatus.blockedUnowned);
          }
          if (!_relay.unifiedObservationReceiptCurrent(item)) {
            return fail(MainLookaheadStatus.expired);
          }
        }
        count += page.items.length;
        pages.add(MainLookaheadPage._(next, following, page.items));
        next = following;
        if (next == null) {
          await check();
          for (final captured in pages) {
            for (final item in captured.items) {
              if (!sessionCurrent()) throw _SessionLost();
              if (!_relay.unifiedObservationReceiptCurrent(item)) {
                return fail(MainLookaheadStatus.expired);
              }
            }
          }
          if (!sessionCurrent()) throw _SessionLost();
          return MainLookaheadResult._(
            MainLookaheadStatus.complete,
            List.unmodifiable(pages),
            _relay,
            beforeRequest,
            sessionCurrent,
          );
        }
      }
      return fail(MainLookaheadStatus.pageLimit);
    } on _SessionLost {
      return fail(MainLookaheadStatus.sessionUnavailable);
    } catch (_) {
      return fail(MainLookaheadStatus.unavailable);
    } finally {
      _busy = false;
    }
  }
}
