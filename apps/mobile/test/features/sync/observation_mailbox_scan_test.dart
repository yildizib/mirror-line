import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/features/account/base/account_http_transport.dart';
import 'package:mirrorline/features/calls/domain/relay_call_observation.dart';
import 'package:mirrorline/features/key_lifecycle/facade/key_lifecycle_facade.dart';
import 'package:mirrorline/features/sms/domain/relay_sms_payload.dart';
import 'package:mirrorline/features/sync/base/protocol_v1/signed_envelope.dart';
import 'package:mirrorline/features/sync/base/relay_mailbox_gateway.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';
import 'package:mirrorline/features/sync/facade/encrypted_relay_facade.dart';
import 'package:mirrorline/features/sync/facade/relay_mailbox_facade.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _user = '11111111-1111-4111-8111-111111111111';
const _source = '22222222-2222-4222-8222-222222222222';
const _main = '33333333-3333-4333-8333-333333333333';
const _message = '44444444-4444-4444-8444-444444444444';
const _receipt = '55555555-5555-4555-8555-555555555555';

class _UnusedKeys implements KeyLifecycleFacade {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Pages implements AccountHttpTransport {
  int acks = 0;
  int firstCount = 50;
  String recipient = _main;
  final requests = <String?>[];
  Map<String, Object?> envelope(String type) =>
      jsonDecode(
            SignedEnvelope(
              protocolVersion: 1,
              senderUserId: _user,
              senderDeviceId: _source,
              recipientUserId: _user,
              recipientDeviceId: recipient,
              senderKeyVersion: 1,
              recipientKeyVersion: 1,
              messageId: _message,
              messageType: type,
              createdAt: 1767225600000,
              nonce: base64Encode(Uint8List(12)),
              ciphertext: base64Encode(Uint8List(16)),
              signature: base64Encode(Uint8List(64)),
            ).encode(),
          )
          as Map<String, Object?>;
  @override
  Future<AccountHttpResponse> send(AccountHttpRequest request) async {
    if (request.path.endsWith('/ack')) {
      acks++;
      return const AccountHttpResponse(statusCode: 200);
    }
    final cursor = Uri.parse(request.path).queryParameters['cursor'];
    requests.add(cursor);
    Map<String, Object?> item(String type) => {
      'envelopeId':
          type == RelayCallObservation.messageType ||
              type == RelaySmsIncomingPayload.messageType
          ? _receipt
          : '66666666-6666-4666-8666-666666666666',
      'acceptedAt': '2026-01-01T00:00:00Z',
      'expiresAt': '2026-01-08T00:00:00Z',
      'envelope': envelope(type),
    };
    return AccountHttpResponse(
      statusCode: 200,
      body: {
        'envelopes': cursor == null
            ? List.generate(firstCount, (_) => item('other.v1'))
            : [
                item(RelayCallObservation.messageType),
                item(RelaySmsIncomingPayload.messageType),
                item('mirrorline.call.status.v1'),
                item('mirrorline.call.info.v1'),
                item('mirrorline.call.rejected.v1'),
                item('mirrorline.sms.outgoing.v1'),
                item('mirrorline.sms.status.v1'),
                item('mirrorline.call.future.v2'),
                item('mirrorline.sms.future.v2'),
              ],
        'nextCursor': cursor == null ? 'page-2' : null,
      },
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'unified scan preserves mixed raw page and opaque owner binding',
    () async {
      sqfliteFfiInit();
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          singleInstance: false,
          version: AppDatabase.schemaVersion,
          onCreate: AppDatabase.instance.createTables,
        ),
      );
      addTearDown(db.close);
      final dao = SyncPersistenceDao.forDatabase(db);
      final transport = _Pages();
      var current = true;
      EncryptedRelayFacade facade() => EncryptedRelayFacade(
        keys: _UnusedKeys(),
        mailbox: RelayMailboxFacade(
          userId: _user,
          deviceId: _main,
          gateway: RelayMailboxGateway(transport),
          accessToken: () async => 'token',
        ),
        dao: dao,
        sessionCurrent: () async => current,
      );
      final owner = facade();
      final first = await owner.scanUnifiedObservationPage(
        beforeRequest: () async {},
      );
      expect(first.items, hasLength(50));
      expect(
        first.items.every(
          (item) => item.kind == UnifiedObservationKind.unrelated,
        ),
        isTrue,
      );
      expect(first.nextCursor, 'page-2');
      final page = await owner.scanUnifiedObservationPage(
        cursor: first.nextCursor,
        beforeRequest: () async {},
      );
      expect(page.items.map((item) => item.kind), [
        UnifiedObservationKind.incomingCall,
        UnifiedObservationKind.incomingSms,
        UnifiedObservationKind.callStatus,
        UnifiedObservationKind.callInfo,
        UnifiedObservationKind.unknown,
        UnifiedObservationKind.unknown,
        UnifiedObservationKind.unknown,
        UnifiedObservationKind.unknown,
        UnifiedObservationKind.unknown,
      ]);
      expect(page.nextCursor, isNull);
      expect(() => page.items.clear(), throwsUnsupportedError);
      expect(
        (await owner.bindUnifiedObservation(
          page.items.first,
          beforeRequest: () async {},
        )).messageType,
        RelayCallObservation.messageType,
      );
      expect(
        (await owner.bindUnifiedObservation(
          page.items.first,
          beforeRequest: () async {},
        )).messageType,
        RelayCallObservation.messageType,
      );
      await expectLater(
        facade().bindUnifiedObservation(
          page.items.first,
          beforeRequest: () async {},
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      await expectLater(
        owner.bindUnifiedObservation(
          page.items.last,
          beforeRequest: () async {},
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      await expectLater(
        owner.bindUnifiedObservation(
          first.items.first,
          beforeRequest: () async {},
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      await expectLater(
        owner.bindUnifiedObservation(
          page.items.first,
          beforeRequest: () async {
            current = false;
          },
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      current = true;
      await expectLater(
        owner.scanUnifiedObservationPage(
          beforeRequest: () async {
            current = false;
          },
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      current = true;
      transport.recipient = _source;
      await expectLater(
        owner.scanUnifiedObservationPage(beforeRequest: () async {}),
        throwsA(isA<RelayMailboxException>()),
      );
      transport.recipient = _main;
      transport.firstCount = 51;
      await expectLater(
        owner.scanUnifiedObservationPage(beforeRequest: () async {}),
        throwsA(isA<RelayMailboxException>()),
      );
      expect(transport.acks, 0);
      expect(await db.query('relay_envelope'), isEmpty);
      expect(await db.query('replay_tombstone'), isEmpty);
      expect(await db.query('observation_mailbox_cursor'), isEmpty);
      expect(transport.requests.take(2), [null, 'page-2']);
    },
  );

  test(
    'scan fails closed if guard or session changes before request',
    () async {
      sqfliteFfiInit();
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          singleInstance: false,
          version: AppDatabase.schemaVersion,
          onCreate: AppDatabase.instance.createTables,
        ),
      );
      addTearDown(db.close);
      final transport = _Pages();
      var current = true;
      final facade = EncryptedRelayFacade(
        keys: _UnusedKeys(),
        mailbox: RelayMailboxFacade(
          userId: _user,
          deviceId: _main,
          gateway: RelayMailboxGateway(transport),
          accessToken: () async => 'token',
        ),
        dao: SyncPersistenceDao.forDatabase(db),
        sessionCurrent: () async => current,
      );
      await expectLater(
        facade.scanObservationPage(
          beforeRequest: () async => throw StateError('withdrawn'),
        ),
        throwsStateError,
      );
      expect(transport.requests, isEmpty);
      await expectLater(
        facade.scanObservationPage(
          beforeRequest: () async {
            current = false;
          },
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      expect(transport.requests, isEmpty);
    },
  );
  test(
    'mixed mailbox pages continue without claiming or ACKing observations',
    () async {
      sqfliteFfiInit();
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          singleInstance: false,
          version: AppDatabase.schemaVersion,
          onCreate: AppDatabase.instance.createTables,
        ),
      );
      addTearDown(db.close);
      final transport = _Pages();
      final facade = EncryptedRelayFacade(
        keys: _UnusedKeys(),
        mailbox: RelayMailboxFacade(
          userId: _user,
          deviceId: _main,
          gateway: RelayMailboxGateway(transport),
          accessToken: () async => 'token',
        ),
        dao: SyncPersistenceDao.forDatabase(db),
        sessionCurrent: () async => true,
      );
      var checks = 0;
      Future<void> guard() async {
        checks++;
      }

      final first = await facade.scanObservationPage(beforeRequest: guard);
      expect(first.observations, isEmpty);
      expect(first.hasCallUpdates, isFalse);
      expect(first.nextCursor, 'page-2');
      final second = await facade.scanObservationPage(
        cursor: first.nextCursor,
        beforeRequest: guard,
      );
      expect(second.observations.map((e) => e.messageType), [
        RelayCallObservation.messageType,
        RelaySmsIncomingPayload.messageType,
      ]);
      expect(second.hasCallUpdates, isTrue);
      expect(second.nextCursor, isNull);
      expect(transport.requests, [null, 'page-2']);
      expect(checks, greaterThanOrEqualTo(4));
      expect(transport.acks, 0);
      expect(await db.query('relay_envelope'), isEmpty);
      expect(await db.query('replay_tombstone'), isEmpty);
    },
  );
  test(
    'generic pull skips all call and SMS types before dispatch, claim or ACK',
    () async {
      sqfliteFfiInit();
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          singleInstance: false,
          version: AppDatabase.schemaVersion,
          onCreate: AppDatabase.instance.createTables,
        ),
      );
      addTearDown(db.close);
      final transport = _Pages();
      final dao = SyncPersistenceDao.forDatabase(db);
      await dao.saveServerIdentity(_user, _main);
      await dao.updateMailboxCursor(_user, _main, 'page-2', 1);
      final facade = EncryptedRelayFacade(
        keys: _UnusedKeys(),
        mailbox: RelayMailboxFacade(
          userId: _user,
          deviceId: _main,
          gateway: RelayMailboxGateway(transport),
          accessToken: () async => 'token',
        ),
        dao: dao,
        sessionCurrent: () async => true,
        clock: () => DateTime.utc(2026),
      );
      var calls = 0;
      final result = await facade.pullNext((_, _, _) async {
        calls++;
      });
      expect(result.dispatched, 0);
      expect(calls, 0);
      expect(transport.acks, 0);
      expect(await db.query('relay_envelope'), isEmpty);
      expect(await db.query('replay_tombstone'), isEmpty);
    },
  );
}
