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

class _ScriptedPages implements AccountHttpTransport {
  _ScriptedPages(this.next);
  final Map<String?, String?> next;
  Future<void> Function()? onPull;
  bool invalid = false;
  int acks = 0;
  @override
  Future<AccountHttpResponse> send(AccountHttpRequest request) async {
    if (request.path.endsWith('/ack')) {
      acks++;
      return const AccountHttpResponse(statusCode: 200);
    }
    await onPull?.call();
    final cursor = Uri.parse(request.path).queryParameters['cursor'];
    if (invalid) {
      return const AccountHttpResponse(
        statusCode: 400,
        body: {'code': 'MAILBOX_CURSOR_INVALID'},
      );
    }
    return AccountHttpResponse(
      statusCode: 200,
      body: {
        'envelopes': [
          {
            'envelopeId': _receipt,
            'acceptedAt': '2026-01-01T00:00:00Z',
            'expiresAt': '2026-01-08T00:00:00Z',
            'envelope': _Pages().envelope('unrelated.v1'),
          },
        ],
        'nextCursor': next[cursor],
      },
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'coordinator rejects cursor cycles and invalid cursor resets without touching other owners',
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
      final transport = _ScriptedPages({null: 'A', 'A': 'B', 'B': 'A'});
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
      );
      Future<bool> authorize({
        required ObservationEnvelopeIdentity envelope,
        required int observedAt,
        required int notAfter,
        required ObservationPurpose purpose,
      }) async => false;
      await expectLater(
        facade.drainObservationPages(
          admissionCurrent: () => true,
          beforeRequest: () async {},
          authorize: authorize,
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      expect(await dao.observationMailboxCursor(_user, _main), (
        cursor: 'B',
        revision: 2,
      ));
      expect(transport.acks, 0);
      const other = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
      expect(
        await dao.compareAndSetObservationCursor(
          userId: other,
          deviceId: _main,
          expectedRevision: 0,
          nextCursor: 'other',
          beforeCommit: () async {},
          admissionCurrent: () => true,
        ),
        isTrue,
      );
      transport.invalid = true;
      final reset = await facade.drainObservationPages(
        admissionCurrent: () => true,
        beforeRequest: () async {},
        authorize: authorize,
      );
      expect(reset.status, ObservationDrainStatus.cursorReset);
      expect(await dao.observationMailboxCursor(_user, _main), (
        cursor: null,
        revision: 3,
      ));
      expect(await dao.observationMailboxCursor(other, _main), (
        cursor: 'other',
        revision: 1,
      ));
      expect(transport.acks, 0);
    },
  );

  test(
    'coordinator stops on concurrent cursor change or withdrawn session',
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
      final transport = _ScriptedPages({null: 'A'});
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
      );
      Future<bool> authorize({
        required ObservationEnvelopeIdentity envelope,
        required int observedAt,
        required int notAfter,
        required ObservationPurpose purpose,
      }) async => false;
      transport.onPull = () async {
        transport.onPull = null;
        await dao.compareAndSetObservationCursor(
          userId: _user,
          deviceId: _main,
          expectedRevision: 0,
          nextCursor: 'other-worker',
          beforeCommit: () async {},
          admissionCurrent: () => true,
        );
      };
      final result = await facade.drainObservationPages(
        admissionCurrent: () => true,
        beforeRequest: () async {},
        authorize: authorize,
      );
      expect(result.status, ObservationDrainStatus.superseded);
      expect(await dao.observationMailboxCursor(_user, _main), (
        cursor: 'other-worker',
        revision: 1,
      ));
      await expectLater(
        facade.drainObservationPages(
          admissionCurrent: () => true,
          beforeRequest: () async => throw StateError('withdrawn'),
          authorize: authorize,
        ),
        throwsStateError,
      );
      expect(await dao.observationMailboxCursor(_user, _main), (
        cursor: 'other-worker',
        revision: 1,
      ));
      var generation = 1;
      const capturedGeneration = 1;
      var checks = 0;
      bool current() {
        if (++checks == 2) generation++;
        return generation == capturedGeneration;
      }

      await expectLater(
        facade.drainObservationPages(
          admissionCurrent: current,
          beforeRequest: () async {},
          authorize: authorize,
        ),
        throwsStateError,
      );
      expect(await dao.observationMailboxCursor(_user, _main), (
        cursor: 'other-worker',
        revision: 1,
      ));
      transport.invalid = true;
      generation = capturedGeneration;
      checks = 0;
      await expectLater(
        facade.drainObservationPages(
          admissionCurrent: current,
          beforeRequest: () async {},
          authorize: authorize,
        ),
        throwsStateError,
      );
      expect(await dao.observationMailboxCursor(_user, _main), (
        cursor: 'other-worker',
        revision: 1,
      ));
      transport.onPull = () async {
        transport.onPull = null;
        await dao.compareAndSetObservationCursor(
          userId: _user,
          deviceId: _main,
          expectedRevision: 1,
          nextCursor: 'newer-worker',
          beforeCommit: () async {},
          admissionCurrent: () => true,
        );
      };
      final resetRace = await facade.drainObservationPages(
        admissionCurrent: () => true,
        beforeRequest: () async {},
        authorize: authorize,
      );
      expect(resetRace.status, ObservationDrainStatus.superseded);
      expect(await dao.observationMailboxCursor(_user, _main), (
        cursor: 'newer-worker',
        revision: 2,
      ));
      expect(transport.acks, 0);
    },
  );
  test(
    'coordinator bounds traversal and returns persisted continuation',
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
      final transport = _ScriptedPages({null: 'A', 'A': 'B', 'B': null});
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
      );
      Future<bool> authorize({
        required ObservationEnvelopeIdentity envelope,
        required int observedAt,
        required int notAfter,
        required ObservationPurpose purpose,
      }) async => false;
      final result = await facade.drainObservationPages(
        admissionCurrent: () => true,
        beforeRequest: () async {},
        authorize: authorize,
        maxPages: 2,
      );
      expect(result.status, ObservationDrainStatus.more);
      expect(result.pages, 2);
      expect(await dao.observationMailboxCursor(_user, _main), (
        cursor: 'B',
        revision: 2,
      ));
      expect(transport.acks, 0);
    },
  );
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
