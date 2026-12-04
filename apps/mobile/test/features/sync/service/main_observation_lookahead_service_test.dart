import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/features/account/base/account_http_transport.dart';
import 'package:mirrorline/features/key_lifecycle/facade/key_lifecycle_facade.dart';
import 'package:mirrorline/features/sync/base/protocol_v1/signed_envelope.dart';
import 'package:mirrorline/features/sync/base/relay_mailbox_gateway.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';
import 'package:mirrorline/features/sync/facade/encrypted_relay_facade.dart';
import 'package:mirrorline/features/sync/facade/relay_mailbox_facade.dart';
import 'package:mirrorline/features/sync/service/main_observation_lookahead_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const user = '11111111-1111-4111-8111-111111111111';
const mainDevice = '22222222-2222-4222-8222-222222222222';
const source = '33333333-3333-4333-8333-333333333333';

class _Keys implements KeyLifecycleFacade {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Mailbox implements AccountHttpTransport {
  final pages = <String?, ({List<String> types, String? next})>{};
  int pulls = 0, acks = 0;
  bool firstReceiptExpired = false;
  void Function()? onPull;
  @override
  Future<AccountHttpResponse> send(AccountHttpRequest request) async {
    if (request.path.endsWith('/ack')) {
      acks++;
      return const AccountHttpResponse(statusCode: 200);
    }
    pulls++;
    onPull?.call();
    final cursor = Uri.parse(request.path).queryParameters['cursor'];
    final page = pages[cursor]!;
    Map<String, Object?> item(String type, int index) => {
      'envelopeId':
          '55555555-5555-4555-8555-${(pulls * 100 + index).toString().padLeft(12, '0')}',
      'acceptedAt': '2026-01-01T00:00:00Z',
      'expiresAt': firstReceiptExpired && index == 0
          ? '2026-01-02T00:00:00Z'
          : '2026-01-08T00:00:00Z',
      'envelope': jsonDecode(
        SignedEnvelope(
          protocolVersion: 1,
          senderUserId: user,
          senderDeviceId: source,
          recipientUserId: user,
          recipientDeviceId: mainDevice,
          senderKeyVersion: 1,
          recipientKeyVersion: 1,
          messageId:
              '44444444-4444-4444-8444-${(pulls * 100 + index).toString().padLeft(12, '0')}',
          messageType: type,
          createdAt: 1767225600000,
          nonce: base64Encode(Uint8List(12)),
          ciphertext: base64Encode(Uint8List(16)),
          signature: base64Encode(Uint8List(64)),
        ).encode(),
      ),
    };
    return AccountHttpResponse(
      statusCode: 200,
      body: {
        'envelopes': [
          for (var index = 0; index < page.types.length; index++)
            item(page.types[index], index),
        ],
        'nextCursor': page.next,
      },
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Database db;
  late _Mailbox mailbox;
  late MainObservationLookaheadService lookahead;
  late EncryptedRelayFacade relay;
  late DateTime clock;
  late bool current;
  setUp(() async {
    sqfliteFfiInit();
    db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        singleInstance: false,
        version: AppDatabase.schemaVersion,
        onCreate: AppDatabase.instance.createTables,
      ),
    );
    mailbox = _Mailbox();
    clock = DateTime.utc(2026, 1, 2);
    current = true;
    relay = EncryptedRelayFacade(
      keys: _Keys(),
      mailbox: RelayMailboxFacade(
        userId: user,
        deviceId: mainDevice,
        gateway: RelayMailboxGateway(mailbox),
        accessToken: () async => 'token',
      ),
      dao: SyncPersistenceDao.forDatabase(db),
      sessionCurrent: () async => current,
      clock: () => clock,
    );
    lookahead = MainObservationLookaheadService(relay: relay);
  });
  tearDown(() => db.close());
  Future<MainLookaheadResult> scan({
    int maxPages = 20,
    int maxItems = 1000,
    int maxBytes = MainObservationLookaheadService.maxBytesLimit,
  }) => lookahead.scan(
    maxPages: maxPages,
    maxItems: maxItems,
    maxBytes: maxBytes,
    beforeRequest: () async {},
    sessionCurrent: () => current,
  );
  test(
    'preserves ordered opaque items and volatile cursor chain with no writes',
    () async {
      mailbox.pages[null] = (
        types: ['mirrorline.call.status.v1', 'mirrorline.call.incoming.v1'],
        next: 'A',
      );
      mailbox.pages['A'] = (
        types: ['mirrorline.sms.incoming.v1', 'mirrorline.call.info.v1'],
        next: null,
      );
      final result = await scan();
      expect(result.status, MainLookaheadStatus.complete);
      expect(result.pages.map((page) => (page.startCursor, page.nextCursor)), [
        (null, 'A'),
        ('A', null),
      ]);
      expect(
        result.pages.expand((page) => page.items).map((item) => item.kind),
        [
          UnifiedObservationKind.callStatus,
          UnifiedObservationKind.incomingCall,
          UnifiedObservationKind.incomingSms,
          UnifiedObservationKind.callInfo,
        ],
      );
      expect(() => result.pages.clear(), throwsUnsupportedError);
      final rebound = await relay.bindUnifiedObservation(
        result.pages.first.items.first,
        beforeRequest: () async {},
      );
      expect(rebound.messageType, 'mirrorline.call.status.v1');
      expect(mailbox.pulls, 2);
      expect(mailbox.acks, 0);
      expect(await db.query('relay_envelope'), isEmpty);
      expect(await db.query('replay_tombstone'), isEmpty);
      expect(await db.query('observation_mailbox_cursor'), isEmpty);
    },
  );
  test('full page preserves later update-before-incoming ordering', () async {
    mailbox.pages[null] = (
      types: List.filled(50, 'mirrorline.sms.incoming.v1'),
      next: 'A',
    );
    mailbox.pages['A'] = (
      types: [
        'mirrorline.call.status.v1',
        'mirrorline.call.info.v1',
        'mirrorline.call.incoming.v1',
      ],
      next: null,
    );
    final result = await scan();
    expect(result.status, MainLookaheadStatus.complete);
    expect(result.pages, hasLength(2));
    expect(result.pages.first.items, hasLength(50));
    expect(result.pages.last.items.map((item) => item.kind), [
      UnifiedObservationKind.callStatus,
      UnifiedObservationKind.callInfo,
      UnifiedObservationKind.incomingCall,
    ]);
    expect(mailbox.pulls, 2);
    expect(mailbox.acks, 0);
    expect(await db.query('observation_mailbox_cursor'), isEmpty);
  });

  test('distinct opaque items retain their own receipt expiry', () async {
    mailbox.firstReceiptExpired = true;
    mailbox.pages[null] = (
      types: ['mirrorline.call.status.v1', 'mirrorline.call.info.v1'],
      next: null,
    );
    final page = await relay.scanUnifiedObservationPage(
      beforeRequest: () async {},
    );
    expect(relay.unifiedObservationReceiptCurrent(page.items.first), isFalse);
    expect(relay.unifiedObservationReceiptCurrent(page.items.last), isTrue);
    expect(
      (await relay.bindUnifiedObservation(
        page.items.first,
        beforeRequest: () async {},
      )).messageType,
      'mirrorline.call.status.v1',
    );
    expect(
      (await relay.bindUnifiedObservation(
        page.items.last,
        beforeRequest: () async {},
      )).messageType,
      'mirrorline.call.info.v1',
    );
    expect((await scan()).status, MainLookaheadStatus.expired);
    expect(mailbox.acks, 0);
  });

  test('limits and cycles discard all partial pages', () async {
    mailbox.pages[null] = (types: ['mirrorline.call.status.v1'], next: 'A');
    mailbox.pages['A'] = (types: ['mirrorline.call.info.v1'], next: 'B');
    mailbox.pages['B'] = (types: ['mirrorline.call.info.v1'], next: 'A');
    for (final (operation, expected)
        in <(Future<MainLookaheadResult> Function(), MainLookaheadStatus)>[
          (() => scan(maxPages: 1), MainLookaheadStatus.pageLimit),
          (() => scan(maxItems: 1), MainLookaheadStatus.itemLimit),
          (() => scan(maxBytes: 1), MainLookaheadStatus.byteLimit),
          (() => scan(), MainLookaheadStatus.cursorCycle),
        ]) {
      final result = await operation();
      expect(result.status, expected);
      expect(result.pages, isEmpty);
    }
  });
  test(
    'unknown or unrelated items block and do not expose partial results',
    () async {
      for (final type in ['mirrorline.call.future.v2', 'unrelated.v1']) {
        mailbox.pages[null] = (types: ['mirrorline.call.status.v1'], next: 'A');
        mailbox.pages['A'] = (types: [type], next: null);
        final result = await scan();
        expect(result.status, MainLookaheadStatus.blockedUnowned);
        expect(result.pages, isEmpty);
      }
    },
  );
  test('expiry and late session loss fail closed', () async {
    mailbox.pages[null] = (types: ['mirrorline.call.status.v1'], next: 'A');
    mailbox.pages['A'] = (types: ['mirrorline.call.info.v1'], next: null);
    mailbox.onPull = () {
      if (mailbox.pulls == 2) clock = DateTime.utc(2026, 1, 8);
    };
    expect((await scan()).status, MainLookaheadStatus.expired);
    clock = DateTime.utc(2026, 1, 2);
    mailbox.pulls = 0;
    mailbox.onPull = () {
      current = false;
    };
    final lost = await scan();
    expect(
      lost.status,
      isIn([
        MainLookaheadStatus.sessionUnavailable,
        MainLookaheadStatus.unavailable,
      ]),
    );
    expect(lost.pages, isEmpty);
  });
  test(
    'invalid cursor and oversize page fail without exposing pages',
    () async {
      final invalid = await lookahead.scan(
        cursor: 'x' * 513,
        beforeRequest: () async {},
        sessionCurrent: () => true,
      );
      expect(invalid.status, MainLookaheadStatus.invalidCursor);
      expect(invalid.pages, isEmpty);
      expect(mailbox.pulls, 0);
      mailbox.pages[null] = (
        types: List.filled(51, 'mirrorline.call.info.v1'),
        next: null,
      );
      final oversized = await scan();
      expect(oversized.status, MainLookaheadStatus.unavailable);
      expect(oversized.pages, isEmpty);
    },
  );

  test(
    'a fresh run reflects changed server membership, not prior cursor chain',
    () async {
      mailbox.pages[null] = (types: ['mirrorline.call.status.v1'], next: 'A');
      mailbox.pages['A'] = (types: ['mirrorline.call.incoming.v1'], next: null);
      final first = await scan();
      expect(first.pages, hasLength(2));
      mailbox.pages[null] = (
        types: ['mirrorline.call.incoming.v1'],
        next: null,
      );
      final next = await scan();
      expect(next.pages, hasLength(1));
      expect(next.pages.single.nextCursor, isNull);
      expect(
        next.pages.single.items.single.kind,
        UnifiedObservationKind.incomingCall,
      );
    },
  );
}
