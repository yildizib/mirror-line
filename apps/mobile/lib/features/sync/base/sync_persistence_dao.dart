import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/features/calls/domain/relay_call_observation.dart';
import 'package:mirrorline/features/sync/base/call_scope_token.dart';
import 'package:mirrorline/core/security/key_store.dart';
import 'package:mirrorline/core/security/local_storage_crypto.dart';
import 'package:mirrorline/features/sync/domain/sync_persistence_models.dart';
import 'package:mirrorline/features/sync/domain/stored_relay_observation.dart';
import 'package:mirrorline/features/sync/domain/stored_main_call_update.dart';
import 'package:mirrorline/features/sync/domain/stored_main_call_checkpoint.dart';
import 'package:sqflite/sqflite.dart';

typedef _ConsumedEvidence = ({
  Map<String, Object?> proof,
  Map<String, Object?> checkpoint,
  Map<String, Object?> index,
  Map<String, Object?> history,
});

bool _sameSqlRow(Map<String, Object?> a, Map<String, Object?> b) {
  if (a.length != b.length) return false;
  for (final key in a.keys) {
    final left = a[key], right = b[key];
    if (left is Uint8List && right is Uint8List) {
      if (!listEquals(left, right)) return false;
    } else if (left != right) {
      return false;
    }
  }
  return true;
}

class SyncPersistenceDao {
  SyncPersistenceDao({
    DateTime Function()? clock,
    Future<SecretKey> Function()? keyLoader,
    Future<String> Function(SecretKey, String)? encrypt,
    Future<String?> Function(SecretKey, String)? decrypt,
  }) : _testDb = null,
       _clock = clock ?? DateTime.now,
       _keyLoader = keyLoader ?? KeyStore.ensureLocalDatabaseKey,
       _encrypt = encrypt ?? LocalStorageCrypto.encrypt,
       _decrypt = decrypt ?? LocalStorageCrypto.decrypt;
  @visibleForTesting
  SyncPersistenceDao.forDatabase(
    this._testDb, {
    DateTime Function()? clock,
    Future<SecretKey> Function()? keyLoader,
    Future<String> Function(SecretKey, String)? encrypt,
    Future<String?> Function(SecretKey, String)? decrypt,
  }) : _clock = clock ?? DateTime.now,
       _keyLoader = keyLoader ?? KeyStore.ensureLocalDatabaseKey,
       _encrypt = encrypt ?? LocalStorageCrypto.encrypt,
       _decrypt = decrypt ?? LocalStorageCrypto.decrypt;
  final Database? _testDb;
  final DateTime Function() _clock;
  final Future<SecretKey> Function() _keyLoader;
  final Future<String> Function(SecretKey, String) _encrypt;
  final Future<String?> Function(SecretKey, String) _decrypt;
  Future<Database> get _db async =>
      _testDb ?? await AppDatabase.instance.database;

  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
  );
  static Future<void> _admissionTail = Future.value();
  void _identity(String userId, String deviceId) {
    if (!_uuid.hasMatch(userId) || !_uuid.hasMatch(deviceId)) {
      throw ArgumentError('Server identity must be UUIDs.');
    }
  }

  void _bytes(Uint8List value, int length, String field) {
    if (value.length != length) {
      throw ArgumentError('$field has invalid length.');
    }
  }

  bool _isBusy(DatabaseException error) {
    final message = error.toString().toLowerCase();
    return message.contains('database is locked') ||
        message.contains('database is busy') ||
        message.contains('sqlite_busy');
  }

  Future<T> _admit<T>(Future<T> Function() operation) async {
    final predecessor = _admissionTail;
    final release = Completer<void>();
    _admissionTail = release.future;
    await predecessor;
    try {
      for (var attempt = 0; attempt < 5; attempt++) {
        try {
          return await operation();
        } on DatabaseException catch (error) {
          if (!_isBusy(error) || attempt == 4) rethrow;
          await Future<void>.delayed(
            Duration(milliseconds: 10 * (attempt + 1)),
          );
        }
      }
      throw StateError('Unreachable admission retry state.');
    } finally {
      release.complete();
    }
  }

  Future<void> saveServerIdentity(String userId, String deviceId) async {
    _identity(userId, deviceId);
    final db = await _db;
    await db.insert('server_identity', {
      'user_id': userId,
      'device_id': deviceId,
      'created_at': _clock().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  Future<void> addPublicKeyVersion({
    required String userId,
    required String deviceId,
    required int version,
    required Uint8List signingPublicKey,
    required Uint8List encryptionPublicKey,
    required Uint8List fingerprint,
    required DeviceKeyStatus status,
  }) async {
    _identity(userId, deviceId);
    _bytes(signingPublicKey, 32, 'signing public key');
    _bytes(encryptionPublicKey, 32, 'encryption public key');
    _bytes(fingerprint, 32, 'fingerprint');
    if (version <= 0) {
      throw ArgumentError.value(version, 'version');
    }
    final db = await _db;
    await db.transaction((txn) async {
      final latest = await txn.rawQuery(
        'SELECT MAX(version) AS version FROM device_key_version WHERE user_id = ? AND device_id = ?',
        [userId, deviceId],
      );
      final max = latest.single['version'] as int?;
      if (max != null && version <= max) {
        throw StateError('Key versions must increase.');
      }
      if (status == DeviceKeyStatus.active) {
        await txn.update(
          'device_key_version',
          {
            'status': 'retiring',
            'retiring_at': _clock().millisecondsSinceEpoch,
          },
          where: 'user_id = ? AND device_id = ? AND status = ?',
          whereArgs: [userId, deviceId, 'active'],
        );
      }
      await txn.insert('device_key_version', {
        'user_id': userId,
        'device_id': deviceId,
        'version': version,
        'signing_public_key': signingPublicKey,
        'encryption_public_key': encryptionPublicKey,
        'fingerprint': fingerprint,
        'status': status.name,
        'created_at': _clock().millisecondsSinceEpoch,
        'activated_at': status == DeviceKeyStatus.active
            ? _clock().millisecondsSinceEpoch
            : null,
      });
    });
  }

  Future<void> updateMailboxCursor(
    String userId,
    String deviceId,
    String cursor,
    int sequence,
  ) async {
    _identity(userId, deviceId);
    if (cursor.isEmpty || cursor.length > 512 || sequence < 0) {
      throw ArgumentError('Invalid mailbox cursor.');
    }
    final db = await _db;
    final now = _clock().millisecondsSinceEpoch;
    await db.transaction((txn) async {
      final existing = await txn.query(
        'mailbox_cursor',
        where: 'user_id = ? AND device_id = ?',
        whereArgs: [userId, deviceId],
      );
      if (existing.isNotEmpty) {
        final oldSequence = existing.single['sequence'] as int;
        final oldCursor = existing.single['cursor'] as String;
        if (sequence < oldSequence ||
            (sequence == oldSequence && cursor != oldCursor)) {
          throw StateError('Mailbox cursor conflict.');
        }
        if (sequence == oldSequence) return;
      }
      if (existing.isNotEmpty) {
        await txn.update(
          'mailbox_cursor',
          {'cursor': cursor, 'sequence': sequence, 'updated_at': now},
          where: 'user_id = ? AND device_id = ?',
          whereArgs: [userId, deviceId],
        );
      } else {
        await txn.insert('mailbox_cursor', {
          'user_id': userId,
          'device_id': deviceId,
          'cursor': cursor,
          'sequence': sequence,
          'updated_at': now,
        });
      }
    });
  }

  /// Store public metadata for an already authenticated key. The secure vault
  /// remains authoritative; this table supplies immutable envelope references.
  Future<void> rememberTrustedKey({
    required String userId,
    required String deviceId,
    required int version,
    required Uint8List signingPublicKey,
    required Uint8List encryptionPublicKey,
    required Uint8List fingerprint,
  }) async {
    _identity(userId, deviceId);
    _bytes(signingPublicKey, 32, 'signing public key');
    _bytes(encryptionPublicKey, 32, 'encryption public key');
    _bytes(fingerprint, 32, 'fingerprint');
    if (version <= 0) throw ArgumentError.value(version);
    await _admit(() async {
      final db = await _db;
      await db.transaction((txn) async {
        await txn.insert('server_identity', {
          'user_id': userId,
          'device_id': deviceId,
          'created_at': _clock().millisecondsSinceEpoch,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
        final rows = await txn.query(
          'device_key_version',
          where: 'user_id = ? AND device_id = ? AND version = ?',
          whereArgs: [userId, deviceId, version],
        );
        if (rows.isNotEmpty) {
          final row = rows.single;
          if (!listEquals(
                row['signing_public_key'] as Uint8List,
                signingPublicKey,
              ) ||
              !listEquals(
                row['encryption_public_key'] as Uint8List,
                encryptionPublicKey,
              )) {
            throw StateError('Conflicting trusted key metadata.');
          }
          return;
        }
        await txn.insert('device_key_version', {
          'user_id': userId,
          'device_id': deviceId,
          'version': version,
          'signing_public_key': signingPublicKey,
          'encryption_public_key': encryptionPublicKey,
          'fingerprint': fingerprint,
          // Public metadata in this DAO does not authorize signing or sending.
          'status': 'retired',
          'created_at': _clock().millisecondsSinceEpoch,
        });
      });
    });
  }

  Future<({String cursor, int sequence})?> mailboxCursor(
    String userId,
    String deviceId,
  ) async {
    _identity(userId, deviceId);
    final rows = await (await _db).query(
      'mailbox_cursor',
      columns: ['cursor', 'sequence'],
      where: 'user_id = ? AND device_id = ?',
      whereArgs: [userId, deviceId],
    );
    final row = rows.singleOrNull;
    return row == null
        ? null
        : (cursor: row['cursor']! as String, sequence: row['sequence']! as int);
  }

  Future<void> clearMailboxCursor(String userId, String deviceId) async {
    _identity(userId, deviceId);
    await (await _db).delete(
      'mailbox_cursor',
      where: 'user_id = ? AND device_id = ?',
      whereArgs: [userId, deviceId],
    );
  }

  /// Independent observation scan cursor. Revision zero denotes no row; a
  /// null cursor denotes the start of a new scan without resetting revision.
  Future<({String? cursor, int revision})> observationMailboxCursor(
    String userId,
    String deviceId,
  ) async {
    _identity(userId, deviceId);
    final rows = await (await _db).query(
      'observation_mailbox_cursor',
      where: 'user_id = ? AND device_id = ?',
      whereArgs: [userId, deviceId],
    );
    final row = rows.singleOrNull;
    return row == null
        ? (cursor: null, revision: 0)
        : (cursor: row['cursor'] as String?, revision: row['revision']! as int);
  }

  /// Advances only the exact observed revision. A stale caller cannot clear
  /// or overwrite later progress. The caller must first durably process and
  /// ACK every relevant item on the page; this primitive does not do so.
  /// [admissionCurrent] must be synchronous, in-memory and side-effect-free.
  Future<bool> compareAndSetObservationCursor({
    required String userId,
    required String deviceId,
    required int expectedRevision,
    required String? nextCursor,
    required Future<void> Function() beforeCommit,
    required bool Function() admissionCurrent,
  }) async {
    _identity(userId, deviceId);
    if (expectedRevision < 0 ||
        expectedRevision >= 9223372036854775807 ||
        (nextCursor != null &&
            (nextCursor.isEmpty || nextCursor.length > 512))) {
      throw ArgumentError('Invalid observation cursor.');
    }
    await beforeCommit();
    return _admit(() async {
      void checkAdmission() {
        if (!admissionCurrent()) throw StateError('Cursor admission denied');
      }

      return (await _db).transaction((txn) async {
        checkAdmission();
        final rows = await txn.query(
          'observation_mailbox_cursor',
          where: 'user_id = ? AND device_id = ?',
          whereArgs: [userId, deviceId],
        );
        final row = rows.singleOrNull;
        if ((row?['revision'] as int? ?? 0) != expectedRevision) return false;
        if (nextCursor != null && nextCursor == row?['cursor']) {
          throw StateError('Repeated observation cursor.');
        }
        if (row == null) {
          await txn.insert('observation_mailbox_cursor', {
            'user_id': userId,
            'device_id': deviceId,
            'cursor': nextCursor,
            'revision': 1,
          });
        } else {
          await txn.update(
            'observation_mailbox_cursor',
            {'cursor': nextCursor, 'revision': expectedRevision + 1},
            where: 'user_id = ? AND device_id = ?',
            whereArgs: [userId, deviceId],
          );
        }
        checkAdmission();
        return true;
      });
    });
  }

  void _validateEnvelope(
    RelayEnvelopeRecord value, {
    bool syntheticTest = false,
  }) {
    if (syntheticTest &&
        (value.direction != 'outbox' ||
            value.messageType != syntheticTestMessageType)) {
      throw ArgumentError('Invalid synthetic test envelope.');
    }
    _identity(value.senderUserId, value.senderDeviceId);
    _identity(value.recipientUserId, value.recipientDeviceId);
    if (value.direction != 'inbox' && value.direction != 'outbox') {
      throw ArgumentError('Invalid envelope direction.');
    }
    if (value.messageId.isEmpty ||
        value.messageId.length > 128 ||
        value.messageType.isEmpty ||
        value.messageType.length > 64 ||
        value.ciphertext.length > 1024 * 1024) {
      throw ArgumentError('Invalid envelope metadata.');
    }
    _bytes(value.nonce, 12, 'nonce');
    _bytes(value.signature, 64, 'signature');
    _bytes(value.digest, 32, 'digest');
    if (!_uuid.hasMatch(value.messageId)) {
      throw ArgumentError('Envelope message id must be a UUID.');
    }
    if (value.protocolVersion != 1 ||
        value.senderKeyVersion <= 0 ||
        value.recipientKeyVersion <= 0) {
      throw ArgumentError('Invalid envelope version.');
    }
    if ((value.acceptedAt == null) != (value.expiresAt == null) ||
        (value.acceptedAt != null &&
            value.expiresAt!.difference(value.acceptedAt!) !=
                const Duration(days: 7))) {
      throw ArgumentError('Invalid server envelope expiry.');
    }
    if (value.senderUserId != value.recipientUserId) {
      throw ArgumentError('Envelope identities must belong to one user.');
    }
    if (value.ciphertext.length < 16) {
      throw ArgumentError('Invalid ciphertext.');
    }
  }

  /// Returns null for a new call, or the last admitted sequence.
  Future<int?> lastCallSequence({
    required String userId,
    required String sourceDeviceId,
    required String peerDeviceId,
    required Uint8List callToken,
  }) async {
    _identity(userId, sourceDeviceId);
    _identity(userId, peerDeviceId);
    _bytes(callToken, 32, 'call token');
    final db = await _db;
    final rows = await db.query(
      'source_call_sequence',
      columns: ['last_sequence'],
      where:
          'user_id = ? AND source_device_id = ? AND peer_device_id = ? AND call_token = ?',
      whereArgs: [userId, sourceDeviceId, peerDeviceId, callToken],
    );
    if (rows.isEmpty) return null;
    return rows.single['last_sequence'] as int;
  }

  /// Atomically admits one pre-encrypted, signed call envelope and sequence.
  /// The token must be an opaque, precomputed 32-byte keyed identifier.
  /// The synchronous predicate must be side-effect-free and must stay current
  /// throughout this transaction; a denial throws and rolls back all writes.
  Future<bool> admitCallEnvelope({
    required RelayEnvelopeRecord envelope,
    required Uint8List callToken,
    required int sequence,
    required bool Function() admissionCurrent,
  }) async {
    _validateEnvelope(envelope);
    _bytes(callToken, 32, 'call token');
    const incoming = 'mirrorline.call.incoming.v1';
    const updates = {'mirrorline.call.status.v1', 'mirrorline.call.info.v1'};
    if (envelope.direction != 'outbox' ||
        !(envelope.messageType == incoming
            ? sequence == 0
            : updates.contains(envelope.messageType) && sequence > 0) ||
        sequence > 2147483647) {
      throw ArgumentError('Invalid call envelope admission.');
    }
    final db = await _db;
    return _admit(
      () => db.transaction((txn) async {
        void check() {
          if (!admissionCurrent()) throw StateError('Call admission denied.');
        }

        check();
        final scope = [
          envelope.senderUserId,
          envelope.senderDeviceId,
          envelope.recipientDeviceId,
          callToken,
        ];
        const where =
            'user_id = ? AND source_device_id = ? AND peer_device_id = ? AND call_token = ?';
        final counters = await txn.query(
          'source_call_sequence',
          where: where,
          whereArgs: scope,
        );
        final last = counters.isEmpty
            ? null
            : counters.single['last_sequence'] as int;
        if (last == null
            ? sequence != 0
            : last == 2147483647 || sequence != last + 1) {
          return false;
        }
        final ids = [
          envelope.senderUserId,
          envelope.senderDeviceId,
          envelope.messageId,
        ];
        const idWhere =
            'sender_user_id = ? AND sender_device_id = ? AND message_id = ?';
        if ((await txn.query(
              'replay_tombstone',
              where: idWhere,
              whereArgs: ids,
            )).isNotEmpty ||
            (await txn.query(
              'relay_envelope',
              where: idWhere,
              whereArgs: ids,
            )).isNotEmpty) {
          return false;
        }
        check();
        await txn.insert('relay_envelope', {
          'direction': envelope.direction,
          'message_id': envelope.messageId,
          'protocol_version': envelope.protocolVersion,
          'message_type': envelope.messageType,
          'sender_user_id': envelope.senderUserId,
          'sender_device_id': envelope.senderDeviceId,
          'recipient_user_id': envelope.recipientUserId,
          'recipient_device_id': envelope.recipientDeviceId,
          'sender_key_version': envelope.senderKeyVersion,
          'recipient_key_version': envelope.recipientKeyVersion,
          'nonce': envelope.nonce,
          'ciphertext': envelope.ciphertext,
          'signature': envelope.signature,
          'digest': envelope.digest,
          'accepted_at': envelope.acceptedAt?.millisecondsSinceEpoch,
          'expires_at': envelope.expiresAt?.millisecondsSinceEpoch,
          'replay_recorded_at': _clock().millisecondsSinceEpoch,
          'created_at': envelope.createdAt.millisecondsSinceEpoch,
        });
        check();
        if (last == null) {
          await txn.insert('source_call_sequence', {
            'user_id': scope[0],
            'source_device_id': scope[1],
            'peer_device_id': scope[2],
            'call_token': callToken,
            'last_sequence': sequence,
          });
        } else {
          await txn.update(
            'source_call_sequence',
            {'last_sequence': sequence},
            where: where,
            whereArgs: scope,
          );
        }
        check();
        return true;
      }),
    );
  }

  Future<ReplayDisposition> storeEnvelope(
    RelayEnvelopeRecord value, {
    bool syntheticTest = false,
    bool Function()? admissionCurrent,
  }) async {
    _validateEnvelope(value, syntheticTest: syntheticTest);
    final db = await _db;
    return _admit(
      () => db.transaction((txn) async {
        final tombstone = await txn.query(
          'replay_tombstone',
          columns: ['digest'],
          where:
              'sender_user_id = ? AND sender_device_id = ? AND message_id = ?',
          whereArgs: [
            value.senderUserId,
            value.senderDeviceId,
            value.messageId,
          ],
        );
        if (tombstone.isNotEmpty) {
          return listEquals(
                tombstone.single['digest'] as Uint8List,
                value.digest,
              )
              ? ReplayDisposition.idempotent
              : ReplayDisposition.conflict;
        }
        if (admissionCurrent != null && !admissionCurrent()) {
          throw StateError('Envelope admission no longer current.');
        }
        final inserted = await txn.insert('relay_envelope', {
          'direction': value.direction,
          'message_id': value.messageId,
          'protocol_version': value.protocolVersion,
          'message_type': value.messageType,
          'sender_user_id': value.senderUserId,
          'sender_device_id': value.senderDeviceId,
          'recipient_user_id': value.recipientUserId,
          'recipient_device_id': value.recipientDeviceId,
          'sender_key_version': value.senderKeyVersion,
          'recipient_key_version': value.recipientKeyVersion,
          'nonce': value.nonce,
          'ciphertext': value.ciphertext,
          'signature': value.signature,
          'digest': value.digest,
          'accepted_at': value.acceptedAt?.millisecondsSinceEpoch,
          'expires_at': value.expiresAt?.millisecondsSinceEpoch,
          'replay_recorded_at': _clock().millisecondsSinceEpoch,
          'created_at': value.createdAt.millisecondsSinceEpoch,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
        if (admissionCurrent != null && !admissionCurrent()) {
          throw StateError('Envelope admission no longer current.');
        }
        if (inserted != 0) {
          final replay = await txn.query(
            'replay_tombstone',
            columns: ['digest'],
            where:
                'sender_user_id = ? AND sender_device_id = ? AND message_id = ?',
            whereArgs: [
              value.senderUserId,
              value.senderDeviceId,
              value.messageId,
            ],
          );
          if (replay.isEmpty) {
            if (syntheticTest) {
              await txn.insert('test_relay_status', {
                'user_id': value.senderUserId,
                'device_id': value.senderDeviceId,
                'peer_device_id': value.recipientDeviceId,
                'sender_device_id': value.senderDeviceId,
                'message_id': value.messageId,
                'status': 'queued',
                'updated_at': _clock().millisecondsSinceEpoch,
              });
            }
            if (admissionCurrent != null && !admissionCurrent()) {
              throw StateError('Envelope admission no longer current.');
            }
            return ReplayDisposition.accepted;
          }
          await txn.delete(
            'relay_envelope',
            where:
                'sender_user_id = ? AND sender_device_id = ? AND message_id = ?',
            whereArgs: [
              value.senderUserId,
              value.senderDeviceId,
              value.messageId,
            ],
          );
          return listEquals(replay.single['digest'] as Uint8List, value.digest)
              ? ReplayDisposition.idempotent
              : ReplayDisposition.conflict;
        }
        final racedTombstone = await txn.query(
          'replay_tombstone',
          columns: ['digest'],
          where:
              'sender_user_id = ? AND sender_device_id = ? AND message_id = ?',
          whereArgs: [
            value.senderUserId,
            value.senderDeviceId,
            value.messageId,
          ],
        );
        final raced = racedTombstone.isNotEmpty
            ? racedTombstone
            : await txn.query(
                'relay_envelope',
                columns: ['digest'],
                where:
                    'sender_user_id = ? AND sender_device_id = ? AND message_id = ?',
                whereArgs: [
                  value.senderUserId,
                  value.senderDeviceId,
                  value.messageId,
                ],
              );
        if (raced.isEmpty) {
          throw StateError('Envelope admission did not persist a result.');
        }
        if (racedTombstone.isNotEmpty) {
          await txn.delete(
            'relay_envelope',
            where:
                'sender_user_id = ? AND sender_device_id = ? AND message_id = ?',
            whereArgs: [
              value.senderUserId,
              value.senderDeviceId,
              value.messageId,
            ],
          );
        }
        return listEquals(raced.single['digest'] as Uint8List, value.digest)
            ? ReplayDisposition.idempotent
            : ReplayDisposition.conflict;
      }),
    );
  }

  Future<ReplayDisposition> recordReplay(
    String userId,
    String deviceId,
    String messageId,
    Uint8List digest,
  ) async {
    _identity(userId, deviceId);
    _bytes(digest, 32, 'digest');
    if (!_uuid.hasMatch(messageId)) {
      throw ArgumentError('Invalid message id.');
    }
    final db = await _db;
    return _admit(
      () => db.transaction((txn) async {
        final existing = await txn.query(
          'replay_tombstone',
          where:
              'sender_user_id = ? AND sender_device_id = ? AND message_id = ?',
          whereArgs: [userId, deviceId, messageId],
        );
        if (existing.isNotEmpty) {
          return listEquals(existing.single['digest'] as Uint8List, digest)
              ? ReplayDisposition.idempotent
              : ReplayDisposition.conflict;
        }
        final envelope = await txn.query(
          'relay_envelope',
          columns: ['digest'],
          where:
              'sender_user_id = ? AND sender_device_id = ? AND message_id = ?',
          whereArgs: [userId, deviceId, messageId],
        );
        if (envelope.isNotEmpty) {
          return listEquals(envelope.single['digest'] as Uint8List, digest)
              ? ReplayDisposition.idempotent
              : ReplayDisposition.conflict;
        }
        final inserted = await txn.insert('replay_tombstone', {
          'sender_user_id': userId,
          'sender_device_id': deviceId,
          'message_id': messageId,
          'digest': digest,
          'accepted_at': _clock().millisecondsSinceEpoch,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
        if (inserted != 0) return ReplayDisposition.accepted;
        final raced = await txn.query(
          'replay_tombstone',
          columns: ['digest'],
          where:
              'sender_user_id = ? AND sender_device_id = ? AND message_id = ?',
          whereArgs: [userId, deviceId, messageId],
        );
        if (raced.isEmpty) {
          throw StateError('Replay admission did not persist a result.');
        }
        return listEquals(raced.single['digest'] as Uint8List, digest)
            ? ReplayDisposition.idempotent
            : ReplayDisposition.conflict;
      }),
    );
  }

  Future<List<RelayEnvelopeRecord>> pendingEnvelopes(
    String direction, {
    String? userId,
    String? deviceId,
    String? peerDeviceId,
    String? messageType,
    String? excludedMessageType,
    int? limit,
    bool syntheticTestOnly = false,
  }) async {
    if (direction != 'inbox' && direction != 'outbox') {
      throw ArgumentError.value(direction);
    }
    if ((userId == null) != (deviceId == null)) {
      throw ArgumentError('Both identity fields are required.');
    }
    if (userId != null) _identity(userId, deviceId!);
    final owner = direction == 'outbox' ? 'sender' : 'recipient';
    final rows = await (await _db).query(
      'relay_envelope',
      where:
          'direction = ? AND acked_at IS NULL AND dispatch_claimed_at IS NULL AND '
          '(expires_at IS NULL OR expires_at > ?)'
          '${userId == null ? '' : ' AND ${owner}_user_id = ? AND ${owner}_device_id = ?'}'
          '${peerDeviceId == null ? '' : ' AND ${direction == 'outbox' ? 'recipient' : 'sender'}_device_id = ?'}'
          '${messageType == null ? '' : ' AND message_type = ?'}'
          '${excludedMessageType == null ? '' : ' AND message_type != ?'}'
          "${syntheticTestOnly ? " AND EXISTS (SELECT 1 FROM test_relay_status s WHERE s.user_id = relay_envelope.sender_user_id AND s.device_id = relay_envelope.sender_device_id AND s.sender_device_id = relay_envelope.sender_device_id AND s.message_id = relay_envelope.message_id AND s.status = 'queued')" : ''}",
      whereArgs: [
        direction,
        _clock().millisecondsSinceEpoch,
        if (userId != null) ...[userId, deviceId],
        ?peerDeviceId,
        ?messageType,
        ?excludedMessageType,
      ],
      limit: limit,
    );
    return rows.map(_envelope).toList();
  }

  /// Exact owner, target and type lookup for an observation outbox row.
  Future<RelayEnvelopeRecord?> pendingObservation({
    required String userId,
    required String deviceId,
    required String peerDeviceId,
    required String messageId,
    required String messageType,
  }) async {
    _identity(userId, deviceId);
    _identity(userId, peerDeviceId);
    if (!_uuid.hasMatch(messageId) ||
        (messageType != 'mirrorline.call.incoming.v1' &&
            messageType != 'mirrorline.call.status.v1' &&
            messageType != 'mirrorline.call.info.v1' &&
            messageType != 'mirrorline.sms.incoming.v1')) {
      throw ArgumentError('Invalid observation identity or type.');
    }
    final rows = await (await _db).query(
      'relay_envelope',
      where:
          'direction = ? AND sender_user_id = ? AND sender_device_id = ? '
          'AND recipient_user_id = ? AND recipient_device_id = ? '
          'AND message_id = ? AND message_type = ? AND acked_at IS NULL '
          'AND dispatch_claimed_at IS NULL AND (expires_at IS NULL OR expires_at > ?)',
      whereArgs: [
        'outbox',
        userId,
        deviceId,
        userId,
        peerDeviceId,
        messageId,
        messageType,
        _clock().millisecondsSinceEpoch,
      ],
      limit: 1,
    );
    return rows.isEmpty ? null : _envelope(rows.single);
  }

  Future<String?> testCursor(
    String userId,
    String deviceId,
    String peer,
  ) async {
    final db = await _db;
    await db.delete(
      'test_relay_cursor',
      where: 'updated_at <= ?',
      whereArgs: [
        _clock().subtract(const Duration(days: 8)).millisecondsSinceEpoch,
      ],
    );
    final rows = await db.query(
      'test_relay_cursor',
      where: 'user_id = ? AND device_id = ? AND peer_device_id = ?',
      whereArgs: [userId, deviceId, peer],
    );
    return rows.isEmpty ? null : rows.single['cursor'] as String;
  }

  Future<void> setTestCursor(
    String userId,
    String deviceId,
    String peer,
    String? cursor,
  ) async {
    final db = await _db;
    if (cursor == null) {
      await db.delete(
        'test_relay_cursor',
        where: 'user_id = ? AND device_id = ? AND peer_device_id = ?',
        whereArgs: [userId, deviceId, peer],
      );
    } else {
      await db.insert('test_relay_cursor', {
        'user_id': userId,
        'device_id': deviceId,
        'peer_device_id': peer,
        'cursor': cursor,
        'updated_at': _clock().millisecondsSinceEpoch,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  Future<({int queued, int accepted, int received, int uncertain})> testCounts(
    String userId,
    String deviceId,
    String peer,
  ) async {
    final db = await _db;
    // Match replay tombstone retention; queued rows remain while sendable.
    await db.delete(
      'test_relay_status',
      where: "status != 'queued' AND updated_at <= ?",
      whereArgs: [
        _clock().subtract(const Duration(days: 8)).millisecondsSinceEpoch,
      ],
    );
    final rows = await db.rawQuery(
      'SELECT status, COUNT(*) AS n FROM test_relay_status '
      'WHERE user_id = ? AND device_id = ? AND peer_device_id = ? GROUP BY status',
      [userId, deviceId, peer],
    );
    final counts = {
      for (final row in rows) row['status'] as String: row['n'] as int,
    };
    return (
      queued: counts['queued'] ?? 0,
      accepted: counts['accepted'] ?? 0,
      received: counts['received'] ?? 0,
      uncertain: counts['uncertain'] ?? 0,
    );
  }

  /// Completes only a previously authenticated synthetic inbox or a sent
  /// synthetic outbox, atomically preserving its scoped result and replay.
  Future<bool> completeTestEnvelope(RelayEnvelopeRecord row) async {
    if (row.messageType != syntheticTestMessageType ||
        (row.direction != 'inbox' && row.direction != 'outbox') ||
        row.senderUserId != row.recipientUserId) {
      throw ArgumentError('Invalid test type.');
    }
    final db = await _db;
    return _admit(
      () => db.transaction((txn) async {
        final existing = await txn.query(
          'relay_envelope',
          where:
              'sender_user_id = ? AND sender_device_id = ? AND message_id = ? AND direction = ? AND message_type = ? AND recipient_user_id = ? AND recipient_device_id = ?',
          whereArgs: [
            row.senderUserId,
            row.senderDeviceId,
            row.messageId,
            row.direction,
            syntheticTestMessageType,
            row.recipientUserId,
            row.recipientDeviceId,
          ],
        );
        if (existing.isEmpty ||
            existing.single['dispatch_claimed_at'] != null ||
            (row.direction == 'inbox' &&
                (existing.single['expires_at'] == null ||
                    (existing.single['expires_at'] as int) <=
                        _clock().millisecondsSinceEpoch)) ||
            !listEquals(existing.single['digest'] as Uint8List, row.digest)) {
          return false;
        }
        final inbox = row.direction == 'inbox';
        if (!inbox) {
          final status = await txn.query(
            'test_relay_status',
            where:
                "user_id = ? AND device_id = ? AND peer_device_id = ? AND sender_device_id = ? AND message_id = ? AND status = 'queued'",
            whereArgs: [
              row.senderUserId,
              row.senderDeviceId,
              row.recipientDeviceId,
              row.senderDeviceId,
              row.messageId,
            ],
          );
          if (status.isEmpty) return false;
        }
        await txn.insert('replay_tombstone', {
          'sender_user_id': row.senderUserId,
          'sender_device_id': row.senderDeviceId,
          'message_id': row.messageId,
          'digest': row.digest,
          'accepted_at': _clock().millisecondsSinceEpoch,
          'dispatched_to_device_id': inbox ? row.recipientDeviceId : null,
        }, conflictAlgorithm: ConflictAlgorithm.abort);
        await txn.insert('test_relay_status', {
          'user_id': row.senderUserId,
          'device_id': inbox ? row.recipientDeviceId : row.senderDeviceId,
          'peer_device_id': inbox ? row.senderDeviceId : row.recipientDeviceId,
          'sender_device_id': row.senderDeviceId,
          'message_id': row.messageId,
          'status': inbox ? 'received' : 'accepted',
          'updated_at': _clock().millisecondsSinceEpoch,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        await txn.delete(
          'relay_envelope',
          where:
              'sender_user_id = ? AND sender_device_id = ? AND message_id = ?',
          whereArgs: [row.senderUserId, row.senderDeviceId, row.messageId],
        );
        return true;
      }),
    );
  }

  /// Preserve an already claimed inbox as uncertain without executing it again.
  Future<void> rememberUncertainTest(RelayEnvelopeRecord row) async {
    if (row.direction != 'inbox' ||
        row.messageType != syntheticTestMessageType) {
      throw ArgumentError('Invalid synthetic inbox envelope.');
    }
    final db = await _db;
    await _admit(
      () => db.transaction((txn) async {
        final rows = await txn.query(
          'relay_envelope',
          where:
              "direction = 'inbox' AND message_type = ? AND sender_user_id = ? "
              'AND sender_device_id = ? AND recipient_device_id = ? '
              'AND message_id = ? AND dispatch_claimed_at IS NOT NULL',
          whereArgs: [
            syntheticTestMessageType,
            row.senderUserId,
            row.senderDeviceId,
            row.recipientDeviceId,
            row.messageId,
          ],
        );
        if (rows.isEmpty ||
            !listEquals(rows.single['digest'] as Uint8List, row.digest)) {
          return;
        }
        await txn.insert('test_relay_status', {
          'user_id': row.recipientUserId,
          'device_id': row.recipientDeviceId,
          'peer_device_id': row.senderDeviceId,
          'sender_device_id': row.senderDeviceId,
          'message_id': row.messageId,
          'status': 'uncertain',
          'updated_at': _clock().millisecondsSinceEpoch,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }),
    );
  }

  /// Deletes only locally held prototype ciphertext. The caller must stop and
  /// await sends first; this cannot retract envelopes accepted by the server.
  Future<int> discardNotificationOutbox({
    required String userId,
    required String deviceId,
    Set<String>? messageIds,
  }) async {
    _identity(userId, deviceId);
    if (messageIds != null && messageIds.any((id) => !_uuid.hasMatch(id))) {
      throw ArgumentError('Invalid message id.');
    }
    if (messageIds != null && messageIds.isEmpty) return 0;
    final db = await _db;
    return _admit(
      () => db.transaction((txn) async {
        final rows = await txn.query(
          'relay_envelope',
          columns: ['message_id'],
          where:
              "direction = 'outbox' AND sender_user_id = ? AND sender_device_id = ? AND message_type = ?",
          whereArgs: [userId, deviceId, 'mirrorline.notification.v1'],
        );
        var removed = 0;
        for (final row in rows) {
          final id = row['message_id']! as String;
          if (messageIds != null && !messageIds.contains(id)) continue;
          removed += await txn.delete(
            'relay_envelope',
            where:
                "direction = 'outbox' AND sender_user_id = ? AND sender_device_id = ? AND message_type = ? AND message_id = ?",
            whereArgs: [userId, deviceId, 'mirrorline.notification.v1', id],
          );
        }
        return removed;
      }),
    );
  }

  /// Commits a verified notification and replay completion in one transaction.
  /// The event fields must already be encrypted with the local database key.
  Future<ReplayDisposition> completeNotificationInbox(
    RelayEnvelopeRecord row,
    Map<String, Object?> encryptedValues, {
    Future<void> Function()? beforeCommit,
  }) async {
    _identity(row.senderUserId, row.senderDeviceId);
    _identity(row.recipientUserId, row.recipientDeviceId);
    _bytes(row.digest, 32, 'digest');
    if (row.direction != 'inbox' ||
        row.messageType != 'mirrorline.notification.v1' ||
        row.senderUserId != row.recipientUserId ||
        !_uuid.hasMatch(row.messageId)) {
      throw ArgumentError('Invalid notification envelope.');
    }
    const fields = {
      'id',
      'native_id',
      'package_name',
      'app_name',
      'title',
      'text',
      'encrypted',
      'timestamp',
      'created_at',
    };
    if (encryptedValues.length != fields.length ||
        encryptedValues.keys.any((key) => !fields.contains(key)) ||
        encryptedValues['id'] is! String ||
        encryptedValues['encrypted'] != '' ||
        encryptedValues['timestamp'] is! int ||
        encryptedValues['created_at'] is! int) {
      throw ArgumentError('Invalid notification values.');
    }
    for (final field in [
      'native_id',
      'package_name',
      'app_name',
      'title',
      'text',
    ]) {
      final value = encryptedValues[field];
      if (value is! String ||
          (value.isNotEmpty && !LocalStorageCrypto.isEncrypted(value))) {
        throw ArgumentError('Notification field must be encrypted.');
      }
    }
    final digest = sha256.convert(
      utf8.encode(
        '${row.senderUserId}|${row.senderDeviceId}|${row.messageId}|${row.recipientDeviceId}',
      ),
    );
    final eventId = 'relay:$digest';
    final db = await _db;
    return _admit(
      () => db.transaction((txn) async {
        final args = [row.senderUserId, row.senderDeviceId, row.messageId];
        const where =
            'sender_user_id = ? AND sender_device_id = ? AND message_id = ?';
        final tombstones = await txn.query(
          'replay_tombstone',
          where: where,
          whereArgs: args,
        );
        if (tombstones.isNotEmpty) {
          final tombstone = tombstones.single;
          return listEquals(tombstone['digest'] as Uint8List, row.digest) &&
                  tombstone['dispatched_to_device_id'] == row.recipientDeviceId
              ? ReplayDisposition.idempotent
              : ReplayDisposition.conflict;
        }
        final records = await txn.query(
          'relay_envelope',
          where: where,
          whereArgs: args,
        );
        if (records.length != 1) return ReplayDisposition.conflict;
        final saved = records.single;
        if (saved['direction'] != 'inbox' ||
            saved['message_type'] != row.messageType ||
            saved['recipient_user_id'] != row.recipientUserId ||
            saved['recipient_device_id'] != row.recipientDeviceId ||
            saved['dispatch_claimed_at'] != null ||
            saved['acked_at'] != null ||
            saved['expires_at'] == null ||
            (saved['expires_at'] as int) <= _clock().millisecondsSinceEpoch ||
            !listEquals(saved['digest'] as Uint8List, row.digest)) {
          return ReplayDisposition.conflict;
        }
        if (beforeCommit != null) await beforeCommit();
        await txn.insert('notification_event', {
          ...encryptedValues,
          'id': eventId,
          'owner_user_id': row.recipientUserId,
          'owner_device_id': row.recipientDeviceId,
        }, conflictAlgorithm: ConflictAlgorithm.abort);
        if (beforeCommit != null) await beforeCommit();
        await txn.insert('replay_tombstone', {
          'sender_user_id': row.senderUserId,
          'sender_device_id': row.senderDeviceId,
          'message_id': row.messageId,
          'digest': row.digest,
          'accepted_at': saved['replay_recorded_at'],
          'dispatched_to_device_id': row.recipientDeviceId,
        }, conflictAlgorithm: ConflictAlgorithm.abort);
        await txn.delete('relay_envelope', where: where, whereArgs: args);
        if (beforeCommit != null) await beforeCommit();
        return ReplayDisposition.accepted;
      }),
    );
  }

  /// Encrypts a canonical, metadata-bound update before SQLite admission.
  /// The caller authenticates/authorizes and derives the scoped token. This
  /// primitive neither receives nor acknowledges a mailbox message.
  Future<ReplayDisposition> encryptAndStageMainCallUpdate(
    RelayEnvelopeRecord row, {
    required Uint8List callToken,
    required int sequence,
    required String validatedPayload,
    required int observedAt,
    required int deadline,
    required int createdAt,
    required Future<void> Function() beforeCommit,
    required bool Function() admissionCurrent,
  }) async {
    final token = Uint8List.fromList(callToken);
    final wrapped = StoredMainCallUpdate(
      ownerUserId: row.recipientUserId,
      ownerDeviceId: row.recipientDeviceId,
      senderUserId: row.senderUserId,
      senderDeviceId: row.senderDeviceId,
      messageId: row.messageId,
      messageType: row.messageType,
      callToken: token,
      digest: row.digest,
      createdAt: createdAt,
      sequence: sequence,
      observedAt: observedAt,
      notAfter: deadline,
      payload: validatedPayload,
    ).encode();
    await beforeCommit();
    final key = await _keyLoader();
    await beforeCommit();
    final evidence = await _validateConsumedEvidence(row, token, sequence, key);
    await beforeCommit();
    final encrypted = await _encrypt(key, wrapped);
    await beforeCommit();
    return _stageMainCallUpdate(
      row,
      callToken: token,
      sequence: sequence,
      encryptedPayload: encrypted,
      observedAt: observedAt,
      deadline: deadline,
      createdAt: createdAt,
      admissionCurrent: admissionCurrent,
      consumedEvidence: evidence,
    );
  }

  // Decrypt and bind proof outside SQLite; transaction admission rechecks every
  // captured row byte-for-byte to fence concurrent replacement or deletion.
  Future<_ConsumedEvidence?> _validateConsumedEvidence(
    RelayEnvelopeRecord row,
    Uint8List token,
    int sequence,
    SecretKey key,
  ) async {
    final db = await _db;
    final candidate = await db.transaction((txn) async {
      final proof = await txn.query(
        'main_call_consumed_update',
        where: 'sender_user_id = ? AND sender_device_id = ? AND message_id = ?',
        whereArgs: [row.senderUserId, row.senderDeviceId, row.messageId],
        limit: 2,
      );
      if (proof.length != 1) return null;
      final cp = await _readMainCallCheckpointRow(
        txn,
        row.recipientUserId,
        row.recipientDeviceId,
        row.senderDeviceId,
        token,
      );
      if (cp == null) return null;
      final indexed = await _readIndexedMainCall(
        txn,
        row.recipientUserId,
        row.recipientDeviceId,
        row.senderDeviceId,
        token,
      );
      if (indexed == null ||
          indexed.index['incoming_message_id'] != cp['incoming_message_id']) {
        return null;
      }
      return (
        proof: proof.single,
        checkpoint: cp,
        index: indexed.index,
        history: indexed.history,
      );
    });
    if (candidate == null) return null;
    try {
      final proofRow = candidate.proof;
      final cp = candidate.checkpoint;
      if (proofRow['owner_user_id'] != row.recipientUserId ||
          proofRow['owner_device_id'] != row.recipientDeviceId ||
          proofRow['sender_user_id'] != row.senderUserId ||
          proofRow['sender_device_id'] != row.senderDeviceId ||
          proofRow['call_token'] is! Uint8List ||
          !listEquals(proofRow['call_token'] as Uint8List, token) ||
          proofRow['incoming_message_id'] != cp['incoming_message_id'] ||
          proofRow['sequence'] != sequence ||
          proofRow['digest'] is! Uint8List ||
          !listEquals(proofRow['digest'] as Uint8List, row.digest) ||
          (cp['last_sequence']! as int) < sequence ||
          proofRow['encrypted_proof'] is! String ||
          !LocalStorageCrypto.isEncrypted(
            proofRow['encrypted_proof']! as String,
          )) {
        return null;
      }
      final scope = MainCallCheckpointScope(
        ownerUserId: row.recipientUserId,
        ownerDeviceId: row.recipientDeviceId,
        senderUserId: row.senderUserId,
        senderDeviceId: row.senderDeviceId,
        callToken: token,
        incomingMessageId: cp['incoming_message_id']! as String,
      );
      final proofText = await _decrypt(
        key,
        proofRow['encrypted_proof']! as String,
      );
      final checkpointText = await _decrypt(
        key,
        cp['encrypted_payload']! as String,
      );
      final historyText = await _decrypt(
        key,
        candidate.history['encrypted_payload']! as String,
      );
      if (proofText == null || checkpointText == null || historyText == null) {
        return null;
      }
      final proof = StoredMainCallConsumedProof.decode(proofText);
      final checkpoint = StoredMainCallCheckpoint.decode(checkpointText);
      final history = StoredRelayObservation.decode(historyText);
      if (!proof.matches(
            scope: scope,
            sequence: sequence,
            messageId: row.messageId,
            digest: row.digest,
          ) ||
          !checkpoint.matches(
            scope: scope,
            lastSequence: cp['last_sequence']! as int,
            revision: cp['revision']! as int,
          ) ||
          history.ownerUserId != row.recipientUserId ||
          history.ownerDeviceId != row.recipientDeviceId ||
          history.senderUserId != row.senderUserId ||
          history.senderDeviceId != row.senderDeviceId ||
          history.messageId != cp['incoming_message_id'] ||
          history.messageId != candidate.history['message_id'] ||
          history.observedAt != candidate.history['observed_at'] ||
          history.observedAt != candidate.index['observed_at'] ||
          history.messageType != RelayCallObservation.messageType) {
        return null;
      }
      final incoming = RelayCallObservation.decode(
        utf8.encode(history.payload),
      );
      if (incoming.callId != checkpoint.callId ||
          !listEquals(
            await CallScopeToken.deriveMain(
              localKey: key,
              ownerUserId: row.recipientUserId,
              mainDeviceId: row.recipientDeviceId,
              sourceDeviceId: row.senderDeviceId,
              callId: incoming.callId,
            ),
            token,
          )) {
        return null;
      }
      return candidate;
    } on FormatException {
      return null;
    } on ArgumentError {
      return null;
    }
  }

  /// Read-only evidence check for an exact consumed call update. The caller
  /// authenticates the envelope and rechecks role/trust before calling. The
  /// encrypted proof and linked checkpoint/history are revalidated, then all
  /// rows and replay evidence are compared inside a synchronous-fenced SQLite
  /// transaction. This method never ACKs or changes persistent state.
  Future<bool> verifyConsumedMainCallUpdate(
    RelayEnvelopeRecord row, {
    required Uint8List callToken,
    required int sequence,
    required Future<void> Function() beforeCheck,
    required bool Function() admissionCurrent,
  }) async {
    _identity(row.senderUserId, row.senderDeviceId);
    _identity(row.recipientUserId, row.recipientDeviceId);
    _bytes(row.digest, 32, 'digest');
    _bytes(callToken, 32, 'call token');
    if (row.direction != 'inbox' ||
        row.senderUserId != row.recipientUserId ||
        row.senderDeviceId == row.recipientDeviceId ||
        !_uuid.hasMatch(row.messageId) ||
        (row.messageType != 'mirrorline.call.status.v1' &&
            row.messageType != 'mirrorline.call.info.v1') ||
        sequence < 1 ||
        sequence > 2147483647) {
      throw ArgumentError('Invalid consumed call update.');
    }
    final token = Uint8List.fromList(callToken);
    await beforeCheck();
    final key = await _keyLoader();
    await beforeCheck();
    final evidence = await _validateConsumedEvidence(row, token, sequence, key);
    await beforeCheck();
    if (evidence == null) return false;
    final db = await _db;
    return _admit(
      () => db.transaction((txn) async {
        void check() {
          if (!admissionCurrent()) {
            throw StateError('Evidence admission denied.');
          }
        }

        check();
        final ids = [row.senderUserId, row.senderDeviceId, row.messageId];
        const idWhere =
            'sender_user_id = ? AND sender_device_id = ? AND message_id = ?';
        final tombstone = await txn.query(
          'replay_tombstone',
          where: idWhere,
          whereArgs: ids,
          limit: 2,
        );
        final pending = await txn.query(
          'main_call_pending',
          where: idWhere,
          whereArgs: ids,
          limit: 2,
        );
        final proof = await txn.query(
          'main_call_consumed_update',
          where: idWhere,
          whereArgs: ids,
          limit: 2,
        );
        final scope = [
          row.recipientUserId,
          row.recipientDeviceId,
          row.senderUserId,
          row.senderDeviceId,
          token,
        ];
        const scopeWhere =
            'owner_user_id = ? AND owner_device_id = ? AND sender_user_id = ? AND sender_device_id = ? AND call_token = ?';
        final checkpoint = await txn.query(
          'main_call_checkpoint',
          where: scopeWhere,
          whereArgs: scope,
          limit: 2,
        );
        final index = await txn.query(
          'main_call_index',
          where:
              'owner_user_id = ? AND owner_device_id = ? AND sender_device_id = ? AND call_token = ?',
          whereArgs: [
            row.recipientUserId,
            row.recipientDeviceId,
            row.senderDeviceId,
            token,
          ],
          limit: 2,
        );
        final history = await txn.query(
          'relay_call_observation',
          where:
              'owner_user_id = ? AND owner_device_id = ? AND sender_user_id = ? AND sender_device_id = ? AND message_id = ?',
          whereArgs: [
            ...scope.take(4),
            evidence.checkpoint['incoming_message_id'],
          ],
          limit: 2,
        );
        check();
        return tombstone.length == 1 &&
            tombstone.single['digest'] is Uint8List &&
            listEquals(tombstone.single['digest'] as Uint8List, row.digest) &&
            tombstone.single['dispatched_to_device_id'] ==
                row.recipientDeviceId &&
            pending.isEmpty &&
            proof.length == 1 &&
            checkpoint.length == 1 &&
            index.length == 1 &&
            history.length == 1 &&
            _sameSqlRow(proof.single, evidence.proof) &&
            _sameSqlRow(checkpoint.single, evidence.checkpoint) &&
            _sameSqlRow(index.single, evidence.index) &&
            _sameSqlRow(history.single, evidence.history);
      }),
    );
  }

  /// Stages an authenticated call update without dispatching or acknowledging it.
  /// Authorization, canonical validation and local encryption happen before this
  /// call. The encrypted wrapper must bind the scope, token, sequence, message
  /// identity and deadline. The caller verifies authenticated payload freshness
  /// and that its observedAt/notAfter match these parameters. The guard may
  /// not perform I/O.
  /// Pending entries are never automatically evicted; retention is undecided.
  Future<ReplayDisposition> stageMainCallUpdate(
    RelayEnvelopeRecord row, {
    required Uint8List callToken,
    required int sequence,
    required String encryptedPayload,
    required int observedAt,
    required int deadline,
    required int createdAt,
    required bool Function() admissionCurrent,
  }) => _stageMainCallUpdate(
    row,
    callToken: callToken,
    sequence: sequence,
    encryptedPayload: encryptedPayload,
    observedAt: observedAt,
    deadline: deadline,
    createdAt: createdAt,
    admissionCurrent: admissionCurrent,
  );

  Future<ReplayDisposition> _stageMainCallUpdate(
    RelayEnvelopeRecord row, {
    required Uint8List callToken,
    required int sequence,
    required String encryptedPayload,
    required int observedAt,
    required int deadline,
    required int createdAt,
    required bool Function() admissionCurrent,
    _ConsumedEvidence? consumedEvidence,
  }) async {
    _identity(row.senderUserId, row.senderDeviceId);
    _identity(row.recipientUserId, row.recipientDeviceId);
    _bytes(row.digest, 32, 'digest');
    _bytes(callToken, 32, 'call token');
    if (row.direction != 'inbox' ||
        row.senderUserId != row.recipientUserId ||
        row.senderDeviceId == row.recipientDeviceId ||
        !_uuid.hasMatch(row.messageId) ||
        (row.messageType != 'mirrorline.call.status.v1' &&
            row.messageType != 'mirrorline.call.info.v1') ||
        sequence < 1 ||
        sequence > 2147483647 ||
        createdAt < 0 ||
        observedAt < 0 ||
        deadline <= observedAt ||
        deadline - observedAt > 600000 ||
        deadline <= createdAt ||
        encryptedPayload.length > 16000 ||
        !LocalStorageCrypto.isEncrypted(encryptedPayload)) {
      throw ArgumentError('Invalid pending call update.');
    }
    final token = Uint8List.fromList(callToken);
    final db = await _db;
    return _admit(
      () => db.transaction((txn) async {
        void check() {
          if (!admissionCurrent()) {
            throw StateError('Call update admission denied');
          }
        }

        check();
        final now = _clock().millisecondsSinceEpoch;
        if (createdAt > now || deadline <= now) {
          return ReplayDisposition.conflict;
        }
        final ids = [row.senderUserId, row.senderDeviceId, row.messageId];
        const idWhere =
            'sender_user_id = ? AND sender_device_id = ? AND message_id = ?';
        final tombstones = await txn.query(
          'replay_tombstone',
          where: idWhere,
          whereArgs: ids,
        );
        final consumedRows = await txn.query(
          'main_call_consumed_update',
          where: idWhere,
          whereArgs: ids,
          limit: 2,
        );
        if (tombstones.isEmpty && consumedRows.isNotEmpty) {
          return ReplayDisposition.conflict;
        }
        if (tombstones.isNotEmpty) {
          final pending = await txn.query(
            'main_call_pending',
            where: idWhere,
            whereArgs: ids,
          );
          check();
          final tombstone = tombstones.single;
          if (pending.isNotEmpty && consumedRows.isNotEmpty) {
            return ReplayDisposition.conflict;
          }
          if (pending.isEmpty && consumedEvidence != null) {
            if (!listEquals(tombstone['digest'] as Uint8List, row.digest) ||
                tombstone['dispatched_to_device_id'] != row.recipientDeviceId) {
              return ReplayDisposition.conflict;
            }
            final proof = consumedRows;
            final scope = [
              row.recipientUserId,
              row.recipientDeviceId,
              row.senderUserId,
              row.senderDeviceId,
              token,
            ];
            const scopeWhere =
                'owner_user_id = ? AND owner_device_id = ? AND sender_user_id = ? AND sender_device_id = ? AND call_token = ?';
            final checkpoint = await txn.query(
              'main_call_checkpoint',
              where: scopeWhere,
              whereArgs: scope,
            );
            final index = await txn.query(
              'main_call_index',
              where:
                  'owner_user_id = ? AND owner_device_id = ? AND sender_device_id = ? AND call_token = ?',
              whereArgs: [
                row.recipientUserId,
                row.recipientDeviceId,
                row.senderDeviceId,
                token,
              ],
            );
            final history = await txn.query(
              'relay_call_observation',
              where:
                  'owner_user_id = ? AND owner_device_id = ? AND sender_user_id = ? AND sender_device_id = ? AND message_id = ?',
              whereArgs: [
                ...scope.take(4),
                consumedEvidence.checkpoint['incoming_message_id'],
              ],
            );
            check();
            return proof.length == 1 &&
                    checkpoint.length == 1 &&
                    index.length == 1 &&
                    history.length == 1 &&
                    _sameSqlRow(proof.single, consumedEvidence.proof) &&
                    _sameSqlRow(
                      checkpoint.single,
                      consumedEvidence.checkpoint,
                    ) &&
                    _sameSqlRow(index.single, consumedEvidence.index) &&
                    _sameSqlRow(history.single, consumedEvidence.history)
                ? ReplayDisposition.idempotent
                : ReplayDisposition.conflict;
          }
          if (pending.length != 1) return ReplayDisposition.conflict;
          final saved = pending.single;
          return listEquals(tombstone['digest'] as Uint8List, row.digest) &&
                  tombstone['dispatched_to_device_id'] ==
                      row.recipientDeviceId &&
                  saved['owner_user_id'] == row.recipientUserId &&
                  saved['owner_device_id'] == row.recipientDeviceId &&
                  listEquals(saved['call_token'] as Uint8List, token) &&
                  saved['sequence'] == sequence &&
                  saved['deadline'] == deadline &&
                  saved['created_at'] == createdAt &&
                  listEquals(saved['digest'] as Uint8List, row.digest)
              ? ReplayDisposition.idempotent
              : ReplayDisposition.conflict;
        }
        final records = await txn.query(
          'relay_envelope',
          where: idWhere,
          whereArgs: ids,
        );
        if (records.length != 1) return ReplayDisposition.conflict;
        final saved = records.single;
        final expiry = saved['expires_at'] as int?;
        if (saved['direction'] != 'inbox' ||
            saved['message_type'] != row.messageType ||
            saved['recipient_user_id'] != row.recipientUserId ||
            saved['recipient_device_id'] != row.recipientDeviceId ||
            saved['dispatch_claimed_at'] != null ||
            saved['acked_at'] != null ||
            expiry == null ||
            expiry <= now ||
            deadline > expiry ||
            !listEquals(saved['digest'] as Uint8List, row.digest)) {
          return ReplayDisposition.conflict;
        }
        final owner = [row.recipientUserId, row.recipientDeviceId];
        final scope = [...owner, row.senderUserId, row.senderDeviceId, token];
        const ownerWhere = 'owner_user_id = ? AND owner_device_id = ?';
        const scopeWhere =
            '$ownerWhere AND sender_user_id = ? AND sender_device_id = ? AND call_token = ?';
        // A compacted sequence remains reserved even after its pending row was
        // removed. A new message ID must never reuse consumed/checkpointed work.
        final consumedSequence = await txn.query(
          'main_call_consumed_update',
          where: '$scopeWhere AND sequence = ?',
          whereArgs: [...scope, sequence],
          limit: 1,
        );
        final checkpoint = await _readMainCallCheckpointRow(
          txn,
          row.recipientUserId,
          row.recipientDeviceId,
          row.senderDeviceId,
          token,
        );
        if (consumedSequence.isNotEmpty ||
            (checkpoint != null &&
                (checkpoint['last_sequence']! as int) >= sequence)) {
          return ReplayDisposition.conflict;
        }
        final sameSequence = await txn.query(
          'main_call_pending',
          where: '$scopeWhere AND sequence = ?',
          whereArgs: [...scope, sequence],
        );
        final ownerCount = Sqflite.firstIntValue(
          await txn.rawQuery(
            'SELECT COUNT(*) FROM main_call_pending WHERE $ownerWhere',
            owner,
          ),
        )!;
        final callCount = Sqflite.firstIntValue(
          await txn.rawQuery(
            'SELECT COUNT(*) FROM main_call_pending WHERE $scopeWhere',
            scope,
          ),
        )!;
        if (sameSequence.isNotEmpty || ownerCount >= 1024 || callCount >= 64) {
          return ReplayDisposition.conflict;
        }
        check();
        await txn.insert('main_call_pending', {
          'owner_user_id': owner[0],
          'owner_device_id': owner[1],
          'sender_user_id': row.senderUserId,
          'sender_device_id': row.senderDeviceId,
          'call_token': token,
          'sequence': sequence,
          'message_id': row.messageId,
          'digest': row.digest,
          'encrypted_payload': encryptedPayload,
          'deadline': deadline,
          'created_at': createdAt,
        });
        check();
        await txn.insert('replay_tombstone', {
          'sender_user_id': row.senderUserId,
          'sender_device_id': row.senderDeviceId,
          'message_id': row.messageId,
          'digest': row.digest,
          'accepted_at': saved['replay_recorded_at'],
          'dispatched_to_device_id': row.recipientDeviceId,
        });
        check();
        final removed = await txn.delete(
          'relay_envelope',
          where: idWhere,
          whereArgs: ids,
        );
        if (removed != 1) throw StateError('Inbox changed during admission.');
        check();
        return ReplayDisposition.accepted;
      }),
    );
  }

  /// Reads one exact scoped index and its linked encrypted incoming history.
  /// A missing index is not an error; a broken link is corruption.
  Future<({Map<String, Object?> index, Map<String, Object?> history})?>
  readIndexedMainCall({
    required String userId,
    required String mainDeviceId,
    required String sourceDeviceId,
    required Uint8List callToken,
  }) async {
    _identity(userId, mainDeviceId);
    _identity(userId, sourceDeviceId);
    _bytes(callToken, 32, 'call token');
    if (mainDeviceId == sourceDeviceId) throw ArgumentError('Invalid scope.');
    final token = Uint8List.fromList(callToken);
    final db = await _db;
    return db.transaction(
      (txn) => _readIndexedMainCall(
        txn,
        userId,
        mainDeviceId,
        sourceDeviceId,
        token,
      ),
    );
  }

  Future<({Map<String, Object?> index, Map<String, Object?> history})?>
  _readIndexedMainCall(
    DatabaseExecutor txn,
    String userId,
    String mainDeviceId,
    String sourceDeviceId,
    Uint8List token,
  ) async {
    final index = await txn.query(
      'main_call_index',
      where:
          'owner_user_id = ? AND owner_device_id = ? AND sender_device_id = ? AND call_token = ?',
      whereArgs: [userId, mainDeviceId, sourceDeviceId, token],
      limit: 2,
    );
    if (index.isEmpty) return null;
    if (index.length != 1 ||
        index.single['incoming_message_id'] is! String ||
        !_uuid.hasMatch(index.single['incoming_message_id']! as String) ||
        index.single['observed_at'] is! int ||
        (index.single['observed_at']! as int) < 0 ||
        index.single['call_token'] is! Uint8List ||
        !listEquals(index.single['call_token'] as Uint8List, token)) {
      throw StateError('Invalid call index.');
    }
    final history = await txn.query(
      'relay_call_observation',
      where:
          'owner_user_id = ? AND owner_device_id = ? AND sender_user_id = ? AND sender_device_id = ? AND message_id = ?',
      whereArgs: [
        userId,
        mainDeviceId,
        userId,
        sourceDeviceId,
        index.single['incoming_message_id'],
      ],
      limit: 2,
    );
    if (history.length != 1 ||
        history.single['observed_at'] != index.single['observed_at'] ||
        history.single['encrypted_payload'] is! String ||
        !LocalStorageCrypto.isEncrypted(
          history.single['encrypted_payload']! as String,
        )) {
      throw StateError('Invalid indexed call history.');
    }
    return (index: index.single, history: history.single);
  }

  /// Facade-only read of indexed history and pending rows from one snapshot.
  Future<
    ({
      Map<String, Object?> index,
      Map<String, Object?> history,
      List<Map<String, Object?>> pending,
      Map<String, Object?>? checkpoint,
    })?
  >
  readMainCallSnapshot({
    required String userId,
    required String mainDeviceId,
    required String sourceDeviceId,
    required Uint8List callToken,
  }) async {
    _identity(userId, mainDeviceId);
    _identity(userId, sourceDeviceId);
    _bytes(callToken, 32, 'call token');
    if (mainDeviceId == sourceDeviceId) throw ArgumentError('Invalid scope.');
    final token = Uint8List.fromList(callToken);
    final db = await _db;
    return db.transaction((txn) async {
      final checkpoint = await _readMainCallCheckpointRow(
        txn,
        userId,
        mainDeviceId,
        sourceDeviceId,
        token,
      );
      final indexed = await _readIndexedMainCall(
        txn,
        userId,
        mainDeviceId,
        sourceDeviceId,
        token,
      );
      if (indexed == null) {
        if (checkpoint != null) throw StateError('Invalid checkpoint link.');
        return null;
      }
      if (checkpoint != null &&
          checkpoint['incoming_message_id'] !=
              indexed.index['incoming_message_id']) {
        throw StateError('Invalid checkpoint link.');
      }
      final pending = await _readMainCallPending(
        txn,
        userId,
        mainDeviceId,
        sourceDeviceId,
        token,
      );
      return (
        index: indexed.index,
        history: indexed.history,
        pending: pending,
        checkpoint: checkpoint,
      );
    });
  }

  /// Facade-only exact checkpoint/index/history snapshot. Missing checkpoint
  /// returns null; an existing checkpoint with broken incoming linkage fails.
  Future<
    ({
      Map<String, Object?> checkpoint,
      Map<String, Object?> index,
      Map<String, Object?> history,
    })?
  >
  readMainCallCheckpoint({
    required String userId,
    required String mainDeviceId,
    required String sourceDeviceId,
    required Uint8List callToken,
  }) async {
    _identity(userId, mainDeviceId);
    _identity(userId, sourceDeviceId);
    _bytes(callToken, 32, 'call token');
    if (mainDeviceId == sourceDeviceId) throw ArgumentError('Invalid scope.');
    final token = Uint8List.fromList(callToken);
    final db = await _db;
    return db.transaction((txn) async {
      final row = await _readMainCallCheckpointRow(
        txn,
        userId,
        mainDeviceId,
        sourceDeviceId,
        token,
      );
      if (row == null) return null;
      final indexed = await _readIndexedMainCall(
        txn,
        userId,
        mainDeviceId,
        sourceDeviceId,
        token,
      );
      if (indexed == null ||
          indexed.index['incoming_message_id'] != row['incoming_message_id']) {
        throw StateError('Invalid checkpoint link.');
      }
      return (checkpoint: row, index: indexed.index, history: indexed.history);
    });
  }

  Future<Map<String, Object?>?> _readMainCallCheckpointRow(
    DatabaseExecutor txn,
    String userId,
    String mainDeviceId,
    String sourceDeviceId,
    Uint8List token,
  ) async {
    final rows = await txn.query(
      'main_call_checkpoint',
      where:
          'owner_user_id = ? AND owner_device_id = ? AND sender_user_id = ? AND sender_device_id = ? AND call_token = ?',
      whereArgs: [userId, mainDeviceId, userId, sourceDeviceId, token],
      limit: 2,
    );
    if (rows.isEmpty) return null;
    if (rows.length != 1) throw StateError('Invalid checkpoint scope.');
    final row = rows.single;
    if (row['incoming_message_id'] is! String ||
        !_uuid.hasMatch(row['incoming_message_id']! as String) ||
        row['call_token'] is! Uint8List ||
        !listEquals(row['call_token'] as Uint8List, token) ||
        row['last_sequence'] is! int ||
        (row['last_sequence']! as int) < 0 ||
        (row['last_sequence']! as int) > 2147483647 ||
        row['revision'] is! int ||
        (row['revision']! as int) < 1 ||
        (row['revision']! as int) > 2147483647 ||
        row['encrypted_payload'] is! String ||
        (row['encrypted_payload']! as String).length > 16000 ||
        !LocalStorageCrypto.isEncrypted(row['encrypted_payload']! as String)) {
      throw StateError('Invalid call checkpoint.');
    }
    return row;
  }

  /// Unwired Base-only compaction primitive. Caller must authenticate scope,
  /// decrypt/validate/fold the complete supplied contiguous prefix and bind
  /// each supplied ciphertext to its metadata *before* calling. This method
  /// does no crypto or network I/O and does not authorize or ACK anything.
  /// A false result means the captured snapshot conflicted before any writes;
  /// guard denial or failed writes throw and roll the entire transaction back.
  Future<bool> compactMainCallPending({
    required String userId,
    required String mainDeviceId,
    required String sourceDeviceId,
    required Uint8List callToken,
    required Map<String, Object?> expectedIndex,
    required Map<String, Object?> expectedHistory,
    required Map<String, Object?>? expectedCheckpoint,
    required List<({Map<String, Object?> pending, String encryptedProof})>
    selected,
    required String encryptedCheckpoint,
    required bool Function() admissionCurrent,
  }) async {
    _identity(userId, mainDeviceId);
    _identity(userId, sourceDeviceId);
    _bytes(callToken, 32, 'call token');
    if (mainDeviceId == sourceDeviceId ||
        selected.isEmpty ||
        selected.length > 64 ||
        encryptedCheckpoint.length > 16000 ||
        !LocalStorageCrypto.isEncrypted(encryptedCheckpoint)) {
      throw ArgumentError('Invalid compaction input.');
    }
    Map<String, Object?> copyRow(Map<String, Object?> row) => {
      for (final entry in row.entries)
        entry.key: entry.value is Uint8List
            ? Uint8List.fromList(entry.value! as Uint8List)
            : entry.value,
    };
    final token = Uint8List.fromList(callToken);
    final index = copyRow(expectedIndex);
    final history = copyRow(expectedHistory);
    final prior = expectedCheckpoint == null
        ? null
        : copyRow(expectedCheckpoint);
    final items = [
      for (final item in selected)
        (pending: copyRow(item.pending), encryptedProof: item.encryptedProof),
    ];
    final incomingId = index['incoming_message_id'];
    final oldSequence = prior == null ? 0 : prior['last_sequence'];
    final oldRevision = prior == null ? 0 : prior['revision'];
    if (incomingId is! String ||
        !_uuid.hasMatch(incomingId) ||
        oldSequence is! int ||
        oldSequence < 0 ||
        oldSequence > 2147483647 ||
        oldRevision is! int ||
        oldRevision < 0 ||
        oldRevision >= 2147483647 ||
        oldSequence + items.length > 2147483647) {
      throw ArgumentError('Invalid checkpoint metadata.');
    }
    for (var i = 0; i < items.length; i++) {
      final row = items[i].pending;
      if (row['sequence'] != oldSequence + i + 1 ||
          row['owner_user_id'] != userId ||
          row['owner_device_id'] != mainDeviceId ||
          row['sender_user_id'] != userId ||
          row['sender_device_id'] != sourceDeviceId ||
          row['call_token'] is! Uint8List ||
          !listEquals(row['call_token'] as Uint8List, token) ||
          row['message_id'] is! String ||
          !_uuid.hasMatch(row['message_id']! as String) ||
          row['digest'] is! Uint8List ||
          (row['digest']! as Uint8List).length != 32 ||
          row['encrypted_payload'] is! String ||
          row['deadline'] is! int ||
          row['created_at'] is! int ||
          items[i].encryptedProof.length > 16000 ||
          !LocalStorageCrypto.isEncrypted(items[i].encryptedProof)) {
        throw ArgumentError('Invalid compaction selection.');
      }
    }
    final db = await _db;
    return _admit(
      () => db.transaction((txn) async {
        void check() {
          if (!admissionCurrent()) {
            throw StateError('Compaction admission denied.');
          }
        }

        check();
        final indexed = await _readIndexedMainCall(
          txn,
          userId,
          mainDeviceId,
          sourceDeviceId,
          token,
        );
        if (indexed == null ||
            !_sameSqlRow(index, indexed.index) ||
            !_sameSqlRow(history, indexed.history)) {
          return false;
        }
        final current = await _readMainCallCheckpointRow(
          txn,
          userId,
          mainDeviceId,
          sourceDeviceId,
          token,
        );
        if ((prior == null) != (current == null) ||
            (prior != null &&
                current != null &&
                !_sameSqlRow(prior, current))) {
          return false;
        }
        if (current != null && current['incoming_message_id'] != incomingId) {
          return false;
        }
        final scope = [userId, mainDeviceId, userId, sourceDeviceId, token];
        const scopeWhere =
            'owner_user_id = ? AND owner_device_id = ? AND sender_user_id = ? AND sender_device_id = ? AND call_token = ?';
        final newSequence = oldSequence + items.length;
        final pending = await txn.query(
          'main_call_pending',
          where: '$scopeWhere AND sequence <= ?',
          whereArgs: [...scope, newSequence],
          orderBy: 'sequence ASC',
          limit: 65,
        );
        if (pending.length != items.length) return false;
        final count = Sqflite.firstIntValue(
          await txn.rawQuery(
            'SELECT COUNT(*) FROM main_call_consumed_update WHERE owner_user_id = ? AND owner_device_id = ?',
            [userId, mainDeviceId],
          ),
        )!;
        if (count + items.length > 1024) return false;
        for (var i = 0; i < items.length; i++) {
          if (!_sameSqlRow(pending[i], items[i].pending)) return false;
          final id = pending[i]['message_id'];
          final tombstone = await txn.query(
            'replay_tombstone',
            where:
                'sender_user_id = ? AND sender_device_id = ? AND message_id = ?',
            whereArgs: [userId, sourceDeviceId, id],
            limit: 2,
          );
          if (tombstone.length != 1 ||
              tombstone.single['digest'] is! Uint8List ||
              !listEquals(
                tombstone.single['digest'] as Uint8List,
                pending[i]['digest'] as Uint8List,
              ) ||
              tombstone.single['dispatched_to_device_id'] != mainDeviceId) {
            return false;
          }
        }
        check();
        for (final item in items) {
          final row = item.pending;
          await txn.insert('main_call_consumed_update', {
            'owner_user_id': userId,
            'owner_device_id': mainDeviceId,
            'sender_user_id': userId,
            'sender_device_id': sourceDeviceId,
            'call_token': token,
            'incoming_message_id': incomingId,
            'sequence': row['sequence'],
            'message_id': row['message_id'],
            'digest': row['digest'],
            'encrypted_proof': item.encryptedProof,
          }, conflictAlgorithm: ConflictAlgorithm.abort);
          check();
        }
        if (prior == null) {
          await txn.insert('main_call_checkpoint', {
            'owner_user_id': userId,
            'owner_device_id': mainDeviceId,
            'sender_user_id': userId,
            'sender_device_id': sourceDeviceId,
            'call_token': token,
            'incoming_message_id': incomingId,
            'last_sequence': newSequence,
            'revision': 1,
            'encrypted_payload': encryptedCheckpoint,
          }, conflictAlgorithm: ConflictAlgorithm.abort);
        } else {
          final changed = await txn.update(
            'main_call_checkpoint',
            {
              'last_sequence': newSequence,
              'revision': oldRevision + 1,
              'encrypted_payload': encryptedCheckpoint,
            },
            where:
                '$scopeWhere AND incoming_message_id = ? AND revision = ? AND last_sequence = ? AND encrypted_payload = ?',
            whereArgs: [
              ...scope,
              incomingId,
              oldRevision,
              oldSequence,
              prior['encrypted_payload'],
            ],
          );
          if (changed != 1) {
            throw StateError('Checkpoint changed during compaction.');
          }
        }
        check();
        for (final item in items) {
          final row = item.pending;
          final removed = await txn.delete(
            'main_call_pending',
            where:
                '$scopeWhere AND sequence = ? AND message_id = ? AND digest = ? AND encrypted_payload = ? AND deadline = ? AND created_at = ?',
            whereArgs: [
              ...scope,
              row['sequence'],
              row['message_id'],
              row['digest'],
              row['encrypted_payload'],
              row['deadline'],
              row['created_at'],
            ],
          );
          if (removed != 1) {
            throw StateError('Pending changed during compaction.');
          }
          check();
        }
        return true;
      }),
    );
  }

  /// Exact owner/Source/call scope only; ciphertext is returned for a Facade
  /// to decrypt and bind to independently derived scope metadata.
  Future<List<Map<String, Object?>>> readMainCallPending({
    required String userId,
    required String mainDeviceId,
    required String sourceDeviceId,
    required Uint8List callToken,
  }) async {
    _identity(userId, mainDeviceId);
    _identity(userId, sourceDeviceId);
    _bytes(callToken, 32, 'call token');
    if (mainDeviceId == sourceDeviceId) throw ArgumentError('Invalid scope.');
    final token = Uint8List.fromList(callToken);
    return _readMainCallPending(
      await _db,
      userId,
      mainDeviceId,
      sourceDeviceId,
      token,
    );
  }

  Future<List<Map<String, Object?>>> _readMainCallPending(
    DatabaseExecutor db,
    String userId,
    String mainDeviceId,
    String sourceDeviceId,
    Uint8List callToken,
  ) async {
    final rows = await db.query(
      'main_call_pending',
      where:
          'owner_user_id = ? AND owner_device_id = ? AND sender_user_id = ? '
          'AND sender_device_id = ? AND call_token = ?',
      whereArgs: [userId, mainDeviceId, userId, sourceDeviceId, callToken],
      orderBy: 'sequence ASC',
      limit: 65,
    );
    if (rows.length > 64) throw StateError('Pending call limit exceeded.');
    var previous = 0;
    for (final row in rows) {
      final sequence = row['sequence'];
      final deadline = row['deadline'];
      final createdAt = row['created_at'];
      if (sequence is! int ||
          sequence <= previous ||
          sequence > 2147483647 ||
          deadline is! int ||
          createdAt is! int ||
          createdAt < 0 ||
          deadline <= createdAt ||
          row['message_id'] is! String ||
          !_uuid.hasMatch(row['message_id']! as String) ||
          row['digest'] is! Uint8List ||
          (row['digest']! as Uint8List).length != 32 ||
          row['call_token'] is! Uint8List ||
          !listEquals(row['call_token'] as Uint8List, callToken) ||
          row['encrypted_payload'] is! String ||
          (row['encrypted_payload']! as String).length > 16000 ||
          !LocalStorageCrypto.isEncrypted(
            row['encrypted_payload']! as String,
          )) {
        throw StateError('Invalid pending call row.');
      }
      previous = sequence;
    }
    return List.unmodifiable(rows);
  }

  /// Unwired incoming-call projection. The caller authenticates the envelope,
  /// authorizes the current session, verifies freshness and permitted clock
  /// skew, and supplies canonical plaintext. This method does not ACK, merge pending updates, or perform platform actions.
  Future<ReplayDisposition> encryptAndCompleteIndexedCall(
    RelayEnvelopeRecord row, {
    required String validatedPayload,
    required Future<void> Function() beforeCommit,
    required bool Function() admissionCurrent,
  }) async {
    _identity(row.senderUserId, row.senderDeviceId);
    _identity(row.recipientUserId, row.recipientDeviceId);
    _bytes(row.digest, 32, 'digest');
    if (row.direction != 'inbox' ||
        row.messageType != RelayCallObservation.messageType ||
        row.senderUserId != row.recipientUserId ||
        row.senderDeviceId == row.recipientDeviceId ||
        !_uuid.hasMatch(row.messageId)) {
      throw ArgumentError('Invalid incoming call envelope.');
    }
    final observation = RelayCallObservation.decode(
      utf8.encode(validatedPayload),
    );
    await beforeCommit();
    final key = await _keyLoader();
    final token = await CallScopeToken.deriveMain(
      localKey: key,
      ownerUserId: row.recipientUserId,
      mainDeviceId: row.recipientDeviceId,
      sourceDeviceId: row.senderDeviceId,
      callId: observation.callId,
    );
    final wrapped = StoredRelayObservation(
      ownerUserId: row.recipientUserId,
      ownerDeviceId: row.recipientDeviceId,
      senderUserId: row.senderUserId,
      senderDeviceId: row.senderDeviceId,
      messageId: row.messageId,
      observedAt: observation.observedAt,
      messageType: row.messageType,
      payload: validatedPayload,
    ).encode();
    final encrypted = await _encrypt(key, wrapped);
    if (!LocalStorageCrypto.isEncrypted(encrypted)) {
      throw StateError('Invalid encrypted projection.');
    }
    await beforeCommit();
    final db = await _db;
    return _admit(
      () => db.transaction((txn) async {
        void check() {
          if (!admissionCurrent()) throw StateError('Call admission denied');
        }

        check();
        final now = _clock().millisecondsSinceEpoch;
        if (observation.notAfter <= now) {
          return ReplayDisposition.conflict;
        }
        final ids = [row.senderUserId, row.senderDeviceId, row.messageId];
        const idWhere =
            'sender_user_id = ? AND sender_device_id = ? AND message_id = ?';
        final scope = [
          row.recipientUserId,
          row.recipientDeviceId,
          row.senderDeviceId,
          token,
        ];
        const scopeWhere =
            'owner_user_id = ? AND owner_device_id = ? AND sender_device_id = ? AND call_token = ?';
        final tombstones = await txn.query(
          'replay_tombstone',
          where: idWhere,
          whereArgs: ids,
        );
        if (tombstones.isNotEmpty) {
          final indices = await txn.query(
            'main_call_index',
            where: scopeWhere,
            whereArgs: scope,
          );
          final history = await txn.query(
            'relay_call_observation',
            where: 'owner_user_id = ? AND owner_device_id = ? AND $idWhere',
            whereArgs: [row.recipientUserId, row.recipientDeviceId, ...ids],
          );
          check();
          final tombstone = tombstones.single;
          return listEquals(tombstone['digest'] as Uint8List, row.digest) &&
                  tombstone['dispatched_to_device_id'] ==
                      row.recipientDeviceId &&
                  indices.length == 1 &&
                  indices.single['incoming_message_id'] == row.messageId &&
                  indices.single['observed_at'] == observation.observedAt &&
                  history.length == 1
              ? ReplayDisposition.idempotent
              : ReplayDisposition.conflict;
        }
        final records = await txn.query(
          'relay_envelope',
          where: idWhere,
          whereArgs: ids,
        );
        if (records.length != 1) return ReplayDisposition.conflict;
        final saved = records.single;
        if (saved['direction'] != 'inbox' ||
            saved['message_type'] != row.messageType ||
            saved['recipient_user_id'] != row.recipientUserId ||
            saved['recipient_device_id'] != row.recipientDeviceId ||
            saved['dispatch_claimed_at'] != null ||
            saved['acked_at'] != null ||
            saved['expires_at'] == null ||
            (saved['expires_at'] as int) <= now ||
            !listEquals(saved['digest'] as Uint8List, row.digest)) {
          return ReplayDisposition.conflict;
        }
        if ((await txn.query(
          'main_call_index',
          where: scopeWhere,
          whereArgs: scope,
        )).isNotEmpty) {
          return ReplayDisposition.conflict;
        }
        check();
        await txn.insert('relay_call_observation', {
          'owner_user_id': row.recipientUserId,
          'owner_device_id': row.recipientDeviceId,
          'sender_user_id': row.senderUserId,
          'sender_device_id': row.senderDeviceId,
          'message_id': row.messageId,
          'encrypted_payload': encrypted,
          'observed_at': observation.observedAt,
        });
        check();
        await txn.insert('main_call_index', {
          'owner_user_id': row.recipientUserId,
          'owner_device_id': row.recipientDeviceId,
          'sender_device_id': row.senderDeviceId,
          'call_token': token,
          'incoming_message_id': row.messageId,
          'observed_at': observation.observedAt,
        });
        check();
        await txn.insert('replay_tombstone', {
          'sender_user_id': row.senderUserId,
          'sender_device_id': row.senderDeviceId,
          'message_id': row.messageId,
          'digest': row.digest,
          'accepted_at': saved['replay_recorded_at'],
          'dispatched_to_device_id': row.recipientDeviceId,
        });
        check();
        final removed = await txn.delete(
          'relay_envelope',
          where: idWhere,
          whereArgs: ids,
        );
        if (removed != 1) throw StateError('Inbox changed during admission.');
        check();
        return ReplayDisposition.accepted;
      }),
    );
  }

  /// Encrypts a validated payload with the local database key before admission.
  /// The caller must authenticate, authorize and validate the plaintext first.
  /// This does not acknowledge a mailbox message.
  Future<ReplayDisposition> encryptAndCompleteRelayObservation(
    RelayEnvelopeRecord row, {
    required String validatedPayload,
    required int observedAt,
    required Future<void> Function() beforeCommit,
    required bool Function() admissionCurrent,
  }) async {
    if (validatedPayload.isEmpty ||
        utf8.encode(validatedPayload).length > 6000) {
      throw ArgumentError('Invalid observation payload.');
    }
    await beforeCommit();
    final wrapped = StoredRelayObservation(
      ownerUserId: row.recipientUserId,
      ownerDeviceId: row.recipientDeviceId,
      senderUserId: row.senderUserId,
      senderDeviceId: row.senderDeviceId,
      messageId: row.messageId,
      observedAt: observedAt,
      messageType: row.messageType,
      payload: validatedPayload,
    ).encode();
    final encrypted = await _encrypt(await _keyLoader(), wrapped);
    await beforeCommit();
    return completeRelayObservation(
      row,
      encryptedPayload: encrypted,
      observedAt: observedAt,
      admissionCurrent: admissionCurrent,
    );
  }

  /// Unwired projection primitive: callers must authenticate, authorize, and
  /// validate product data before invoking it. It never sends a mailbox ACK.
  /// [admissionCurrent] must be synchronous, in-memory and side-effect-free;
  /// it runs inside the SQLite transaction and cannot perform I/O.
  Future<ReplayDisposition> completeRelayObservation(
    RelayEnvelopeRecord row, {
    required String encryptedPayload,
    required int observedAt,
    required bool Function() admissionCurrent,
  }) async {
    _identity(row.senderUserId, row.senderDeviceId);
    _identity(row.recipientUserId, row.recipientDeviceId);
    _bytes(row.digest, 32, 'digest');
    final table = switch (row.messageType) {
      'mirrorline.call.incoming.v1' => 'relay_call_observation',
      'mirrorline.sms.incoming.v1' => 'relay_sms_observation',
      _ => throw ArgumentError('Unsupported observation type.'),
    };
    if (row.direction != 'inbox' ||
        row.senderUserId != row.recipientUserId ||
        row.senderDeviceId == row.recipientDeviceId ||
        !_uuid.hasMatch(row.messageId) ||
        observedAt < 0 ||
        observedAt > 8640000000000000 ||
        !LocalStorageCrypto.isEncrypted(encryptedPayload)) {
      throw ArgumentError('Invalid observation.');
    }
    void checkAdmission() {
      if (!admissionCurrent()) throw StateError('Observation admission denied');
    }

    final db = await _db;
    return _admit(
      () => db.transaction((txn) async {
        checkAdmission();
        final args = [row.senderUserId, row.senderDeviceId, row.messageId];
        const where =
            'sender_user_id = ? AND sender_device_id = ? AND message_id = ?';
        final tombstones = await txn.query(
          'replay_tombstone',
          where: where,
          whereArgs: args,
        );
        if (tombstones.isNotEmpty) {
          checkAdmission();
          final saved = tombstones.single;
          return listEquals(saved['digest'] as Uint8List, row.digest) &&
                  saved['dispatched_to_device_id'] == row.recipientDeviceId
              ? ReplayDisposition.idempotent
              : ReplayDisposition.conflict;
        }
        final records = await txn.query(
          'relay_envelope',
          where: where,
          whereArgs: args,
        );
        if (records.length != 1) return ReplayDisposition.conflict;
        final saved = records.single;
        if (saved['direction'] != 'inbox' ||
            saved['message_type'] != row.messageType ||
            saved['recipient_user_id'] != row.recipientUserId ||
            saved['recipient_device_id'] != row.recipientDeviceId ||
            saved['dispatch_claimed_at'] != null ||
            saved['acked_at'] != null ||
            saved['expires_at'] == null ||
            (saved['expires_at'] as int) <= _clock().millisecondsSinceEpoch ||
            !listEquals(saved['digest'] as Uint8List, row.digest)) {
          return ReplayDisposition.conflict;
        }
        checkAdmission();
        await txn.insert(table, {
          'owner_user_id': row.recipientUserId,
          'owner_device_id': row.recipientDeviceId,
          'sender_user_id': row.senderUserId,
          'sender_device_id': row.senderDeviceId,
          'message_id': row.messageId,
          'encrypted_payload': encryptedPayload,
          'observed_at': observedAt,
        }, conflictAlgorithm: ConflictAlgorithm.abort);
        checkAdmission();
        await txn.insert('replay_tombstone', {
          'sender_user_id': row.senderUserId,
          'sender_device_id': row.senderDeviceId,
          'message_id': row.messageId,
          'digest': row.digest,
          'accepted_at': saved['replay_recorded_at'],
          'dispatched_to_device_id': row.recipientDeviceId,
        }, conflictAlgorithm: ConflictAlgorithm.abort);
        await txn.delete('relay_envelope', where: where, whereArgs: args);
        checkAdmission();
        return ReplayDisposition.accepted;
      }),
    );
  }

  /// Captures exact SMS evidence in one synchronous-fenced SQLite snapshot.
  /// A later caller must compare the complete captured rows after decrypting.
  Future<({Map<String, Object?> history, Map<String, Object?> tombstone})?>
  readSmsObservationEvidence(
    RelayEnvelopeRecord row, {
    required bool Function() admissionCurrent,
    ({Map<String, Object?> history, Map<String, Object?> tombstone})? expected,
  }) async {
    _identity(row.senderUserId, row.senderDeviceId);
    _identity(row.recipientUserId, row.recipientDeviceId);
    _bytes(row.digest, 32, 'digest');
    if (row.direction != 'inbox' ||
        row.messageType != 'mirrorline.sms.incoming.v1' ||
        row.senderUserId != row.recipientUserId ||
        row.senderDeviceId == row.recipientDeviceId ||
        !_uuid.hasMatch(row.messageId)) {
      throw ArgumentError('Invalid SMS evidence scope.');
    }
    final db = await _db;
    return db.transaction((txn) async {
      void check() {
        if (!admissionCurrent()) throw StateError('SMS evidence denied.');
      }

      check();
      final ids = [row.senderUserId, row.senderDeviceId, row.messageId];
      const idWhere =
          'sender_user_id = ? AND sender_device_id = ? AND message_id = ?';
      final tombstones = await txn.query(
        'replay_tombstone',
        where: idWhere,
        whereArgs: ids,
        limit: 2,
      );
      final history = await txn.query(
        'relay_sms_observation',
        where: 'owner_user_id = ? AND owner_device_id = ? AND $idWhere',
        whereArgs: [row.recipientUserId, row.recipientDeviceId, ...ids],
        limit: 2,
      );
      check();
      if (tombstones.length != 1 || history.length != 1) return null;
      final tombstone = tombstones.single;
      final saved = history.single;
      if (tombstone['digest'] is! Uint8List ||
          !listEquals(tombstone['digest'] as Uint8List, row.digest) ||
          tombstone['dispatched_to_device_id'] != row.recipientDeviceId) {
        return null;
      }
      if (expected != null &&
          (!_sameSqlRow(tombstone, expected.tombstone) ||
              !_sameSqlRow(saved, expected.history))) {
        return null;
      }
      return (
        history: Map<String, Object?>.unmodifiable(saved),
        tombstone: Map<String, Object?>.unmodifiable(tombstone),
      );
    }, exclusive: false);
  }

  /// Exact incoming-call evidence in one synchronous-fenced snapshot.
  Future<
    ({
      Map<String, Object?> history,
      Map<String, Object?> tombstone,
      Map<String, Object?> index,
    })?
  >
  readCallObservationEvidence(
    RelayEnvelopeRecord row, {
    required Uint8List callToken,
    required bool Function() admissionCurrent,
    ({
      Map<String, Object?> history,
      Map<String, Object?> tombstone,
      Map<String, Object?> index,
    })?
    expected,
  }) async {
    _identity(row.senderUserId, row.senderDeviceId);
    _identity(row.recipientUserId, row.recipientDeviceId);
    _bytes(row.digest, 32, 'digest');
    _bytes(callToken, 32, 'call token');
    if (row.direction != 'inbox' ||
        row.messageType != RelayCallObservation.messageType ||
        row.senderUserId != row.recipientUserId ||
        row.senderDeviceId == row.recipientDeviceId ||
        !_uuid.hasMatch(row.messageId)) {
      throw ArgumentError('Invalid call evidence scope.');
    }
    final token = Uint8List.fromList(callToken);
    final db = await _db;
    return db.transaction((txn) async {
      void check() {
        if (!admissionCurrent()) throw StateError('Call evidence denied.');
      }

      check();
      final ids = [row.senderUserId, row.senderDeviceId, row.messageId];
      const idWhere =
          'sender_user_id = ? AND sender_device_id = ? AND message_id = ?';
      final tombstones = await txn.query(
        'replay_tombstone',
        where: idWhere,
        whereArgs: ids,
        limit: 2,
      );
      final history = await txn.query(
        'relay_call_observation',
        where: 'owner_user_id = ? AND owner_device_id = ? AND $idWhere',
        whereArgs: [row.recipientUserId, row.recipientDeviceId, ...ids],
        limit: 2,
      );
      final index = await txn.query(
        'main_call_index',
        where:
            'owner_user_id = ? AND owner_device_id = ? AND sender_device_id = ? AND call_token = ?',
        whereArgs: [
          row.recipientUserId,
          row.recipientDeviceId,
          row.senderDeviceId,
          token,
        ],
        limit: 2,
      );
      check();
      if (tombstones.length != 1 || history.length != 1 || index.length != 1) {
        return null;
      }
      final tombstone = tombstones.single;
      final saved = history.single;
      final indexed = index.single;
      if (tombstone['digest'] is! Uint8List ||
          !listEquals(tombstone['digest'] as Uint8List, row.digest) ||
          tombstone['dispatched_to_device_id'] != row.recipientDeviceId ||
          indexed['incoming_message_id'] != row.messageId) {
        return null;
      }
      if (expected != null &&
          (!_sameSqlRow(tombstone, expected.tombstone) ||
              !_sameSqlRow(saved, expected.history) ||
              !_sameSqlRow(indexed, expected.index))) {
        return null;
      }
      return (
        history: Map<String, Object?>.unmodifiable(saved),
        tombstone: Map<String, Object?>.unmodifiable(tombstone),
        index: Map<String, Object?>.unmodifiable(indexed),
      );
    }, exclusive: false);
  }

  /// Returns encrypted projections only for the exact account/device scope.
  Future<List<Map<String, Object?>>> relayObservations({
    required String userId,
    required String deviceId,
    required bool calls,
    int limit = 50,
    RelayObservationCursor? before,
  }) async {
    _identity(userId, deviceId);
    if (limit < 1 || limit > 100) throw ArgumentError('Invalid page limit.');
    if (before != null) {
      _identity(userId, before.senderDeviceId);
      if (!_uuid.hasMatch(before.messageId) ||
          before.observedAt < 0 ||
          before.observedAt > 8640000000000000) {
        throw ArgumentError('Invalid observation cursor.');
      }
    }
    return (await _db).query(
      calls ? 'relay_call_observation' : 'relay_sms_observation',
      where:
          'owner_user_id = ? AND owner_device_id = ?'
          '${before == null ? '' : ' AND (observed_at < ? OR '
                    '(observed_at = ? AND sender_device_id < ?) OR '
                    '(observed_at = ? AND sender_device_id = ? AND message_id < ?))'}',
      whereArgs: [
        userId,
        deviceId,
        if (before != null) ...[
          before.observedAt,
          before.observedAt,
          before.senderDeviceId,
          before.observedAt,
          before.senderDeviceId,
          before.messageId,
        ],
      ],
      orderBy: 'observed_at DESC, sender_device_id DESC, message_id DESC',
      limit: limit,
    );
  }

  /// Explicit owner-only purge. When [beforeOrAt] is set, retains newer rows.
  Future<int> deleteRelayObservations({
    required String userId,
    required String deviceId,
    DateTime? beforeOrAt,
    required Future<void> Function() beforeCommit,
  }) async {
    _identity(userId, deviceId);
    return _admit(
      () async => (await _db).transaction((txn) async {
        await beforeCommit();
        var removed = 0;
        for (final table in [
          'relay_call_observation',
          'relay_sms_observation',
        ]) {
          removed += await txn.delete(
            table,
            where:
                'owner_user_id = ? AND owner_device_id = ?'
                '${beforeOrAt == null ? '' : ' AND observed_at <= ?'}',
            whereArgs: [
              userId,
              deviceId,
              if (beforeOrAt != null) beforeOrAt.millisecondsSinceEpoch,
            ],
          );
        }
        await beforeCommit();
        return removed;
      }),
    );
  }

  /// Fence an external dispatch before invoking a non-transactional handler.
  /// An interrupted claim stays recoverable as an uncertain outcome and must
  /// never be executed automatically a second time.
  Future<bool> claimInboxDispatch(RelayEnvelopeRecord value) async =>
      await (await _db).update(
        'relay_envelope',
        {'dispatch_claimed_at': _clock().millisecondsSinceEpoch},
        where:
            "direction = 'inbox' AND dispatch_claimed_at IS NULL AND acked_at IS NULL AND "
            'sender_user_id = ? AND sender_device_id = ? AND message_id = ? '
            'AND recipient_user_id = ? AND recipient_device_id = ? '
            'AND expires_at > ?',
        whereArgs: [
          value.senderUserId,
          value.senderDeviceId,
          value.messageId,
          value.recipientUserId,
          value.recipientDeviceId,
          _clock().millisecondsSinceEpoch,
        ],
      ) ==
      1;

  Future<bool> completedReplay(RelayEnvelopeRecord value) async {
    final rows = await (await _db).query(
      'replay_tombstone',
      columns: ['digest'],
      where:
          'sender_user_id = ? AND sender_device_id = ? AND message_id = ? '
          'AND dispatched_to_device_id = ?',
      whereArgs: [
        value.senderUserId,
        value.senderDeviceId,
        value.messageId,
        value.recipientDeviceId,
      ],
    );
    return rows.isNotEmpty &&
        listEquals(rows.single['digest'] as Uint8List, value.digest);
  }

  /// Unwired local retention, unrelated to server acceptance or recall.
  /// [ownerCurrent] must be synchronous, side-effect-free and in-memory.
  Future<int> cleanupObservationOutbox({
    required String userId,
    required String deviceId,
    required bool Function() ownerCurrent,
  }) async {
    _identity(userId, deviceId);
    final now = _clock().millisecondsSinceEpoch;
    final callCutoff = now - const Duration(minutes: 10).inMilliseconds;
    final smsCutoff = now - const Duration(hours: 24).inMilliseconds;
    const eligibility =
        'direction = ? AND sender_user_id = ? AND sender_device_id = ? AND '
        '((message_type IN (?, ?, ?) AND replay_recorded_at <= ?) OR '
        '(message_type = ? AND replay_recorded_at <= ?))';
    final args = [
      'outbox',
      userId,
      deviceId,
      'mirrorline.call.incoming.v1',
      'mirrorline.call.status.v1',
      'mirrorline.call.info.v1',
      callCutoff,
      'mirrorline.sms.incoming.v1',
      smsCutoff,
    ];
    void check() {
      if (!ownerCurrent()) {
        throw StateError('Owner session is no longer current.');
      }
    }

    return _admit(
      () async => (await _db).transaction((txn) async {
        check();
        final rows = await txn.query(
          'relay_envelope',
          columns: [
            'id',
            'sender_user_id',
            'sender_device_id',
            'message_id',
            'digest',
            'replay_recorded_at',
          ],
          where: eligibility,
          whereArgs: args,
          orderBy: 'replay_recorded_at ASC, id ASC',
          limit: 100,
        );
        var removed = 0;
        for (final row in rows) {
          check();
          final identity = [userId, deviceId, row['message_id']];
          const identityWhere =
              'sender_user_id = ? AND sender_device_id = ? AND message_id = ?';
          final existing = await txn.query(
            'replay_tombstone',
            columns: ['digest'],
            where: identityWhere,
            whereArgs: identity,
          );
          if (existing.isNotEmpty &&
              !listEquals(
                existing.single['digest'] as Uint8List,
                row['digest'] as Uint8List,
              )) {
            throw StateError('Conflicting replay tombstone.');
          }
          check();
          await txn.insert('replay_tombstone', {
            'sender_user_id': userId, 'sender_device_id': deviceId,
            'message_id': row['message_id'], 'digest': row['digest'],
            // Local replay-retention time, not a server receipt timestamp.
            'accepted_at': now,
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
          check();
          final deleted = await txn.delete(
            'relay_envelope',
            where:
                'id = ? AND $eligibility AND replay_recorded_at = ? AND digest = ?',
            whereArgs: [
              row['id'],
              ...args,
              row['replay_recorded_at'],
              row['digest'],
            ],
          );
          if (deleted != 1) throw StateError('Observation outbox row changed.');
          removed += deleted;
        }
        check();
        return removed;
      }),
    );
  }

  Future<int> expireEnvelopes() async {
    final db = await _db;
    return _admit(
      () => db.transaction((txn) async {
        final rows = await txn.query(
          'relay_envelope',
          columns: [
            'sender_user_id',
            'sender_device_id',
            'message_id',
            'digest',
            'replay_recorded_at',
          ],
          where: 'expires_at IS NOT NULL AND expires_at <= ?',
          whereArgs: [_clock().millisecondsSinceEpoch],
        );
        for (final row in rows) {
          final existing = await txn.query(
            'replay_tombstone',
            columns: ['digest'],
            where:
                'sender_user_id = ? AND sender_device_id = ? AND message_id = ?',
            whereArgs: [
              row['sender_user_id'],
              row['sender_device_id'],
              row['message_id'],
            ],
          );
          if (existing.isNotEmpty &&
              !listEquals(
                existing.single['digest'] as Uint8List,
                row['digest'] as Uint8List,
              )) {
            throw StateError('Conflicting replay tombstone.');
          }
          await txn.insert('replay_tombstone', {
            'sender_user_id': row['sender_user_id'],
            'sender_device_id': row['sender_device_id'],
            'message_id': row['message_id'],
            'digest': row['digest'],
            'accepted_at': row['replay_recorded_at'],
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        }
        return txn.delete(
          'relay_envelope',
          where: 'expires_at IS NOT NULL AND expires_at <= ?',
          whereArgs: [_clock().millisecondsSinceEpoch],
        );
      }),
    );
  }

  /// Acknowledgement purges ciphertext while retaining the sender/message
  /// digest tombstone for replay protection.
  Future<bool> acknowledgeEnvelope(
    String senderUserId,
    String senderDeviceId,
    String messageId,
  ) async {
    _identity(senderUserId, senderDeviceId);
    if (!_uuid.hasMatch(messageId)) throw ArgumentError('Invalid message id.');
    final db = await _db;
    return _admit(
      () => db.transaction((txn) async {
        final rows = await txn.query(
          'relay_envelope',
          columns: [
            'digest',
            'replay_recorded_at',
            'direction',
            'dispatch_claimed_at',
            'recipient_device_id',
          ],
          where:
              'sender_user_id = ? AND sender_device_id = ? AND message_id = ?',
          whereArgs: [senderUserId, senderDeviceId, messageId],
        );
        if (rows.isEmpty) {
          final tombstone = await txn.query(
            'replay_tombstone',
            where:
                'sender_user_id = ? AND sender_device_id = ? AND message_id = ?',
            whereArgs: [senderUserId, senderDeviceId, messageId],
          );
          return tombstone.isNotEmpty;
        }
        final existing = await txn.query(
          'replay_tombstone',
          columns: ['digest'],
          where:
              'sender_user_id = ? AND sender_device_id = ? AND message_id = ?',
          whereArgs: [senderUserId, senderDeviceId, messageId],
        );
        if (existing.isNotEmpty &&
            !listEquals(
              existing.single['digest'] as Uint8List,
              rows.single['digest'] as Uint8List,
            )) {
          throw StateError('Conflicting replay tombstone.');
        }
        await txn.insert('replay_tombstone', {
          'sender_user_id': senderUserId,
          'sender_device_id': senderDeviceId,
          'message_id': messageId,
          'digest': rows.single['digest'],
          'accepted_at': rows.single['replay_recorded_at'],
          'dispatched_to_device_id':
              rows.single['direction'] == 'inbox' &&
                  rows.single['dispatch_claimed_at'] != null
              ? rows.single['recipient_device_id']
              : null,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
        await txn.delete(
          'relay_envelope',
          where:
              'sender_user_id = ? AND sender_device_id = ? AND message_id = ?',
          whereArgs: [senderUserId, senderDeviceId, messageId],
        );
        return true;
      }),
    );
  }

  RelayEnvelopeRecord _envelope(Map<String, Object?> row) =>
      RelayEnvelopeRecord(
        direction: row['direction']! as String,
        messageId: row['message_id']! as String,
        protocolVersion: row['protocol_version']! as int,
        messageType: row['message_type']! as String,
        senderUserId: row['sender_user_id']! as String,
        senderDeviceId: row['sender_device_id']! as String,
        recipientUserId: row['recipient_user_id']! as String,
        recipientDeviceId: row['recipient_device_id']! as String,
        senderKeyVersion: row['sender_key_version']! as int,
        recipientKeyVersion: row['recipient_key_version']! as int,
        nonce: row['nonce']! as Uint8List,
        ciphertext: row['ciphertext']! as Uint8List,
        signature: row['signature']! as Uint8List,
        digest: row['digest']! as Uint8List,
        createdAt: DateTime.fromMillisecondsSinceEpoch(
          row['created_at']! as int,
          isUtc: true,
        ),
        acceptedAt: row['accepted_at'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(
                row['accepted_at']! as int,
                isUtc: true,
              ),
        expiresAt: row['expires_at'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(
                row['expires_at']! as int,
                isUtc: true,
              ),
      );

  Future<int> cleanupReplay() async {
    final db = await _db;
    final cutoff = _clock()
        .subtract(const Duration(days: 8))
        .millisecondsSinceEpoch;
    return db.transaction((txn) async {
      final removed = await txn.delete(
        'replay_tombstone',
        where: 'accepted_at <= ?',
        whereArgs: [cutoff],
      );
      await txn.delete(
        'test_relay_status',
        where: "status != 'queued' AND updated_at <= ?",
        whereArgs: [cutoff],
      );
      await txn.delete(
        'test_relay_cursor',
        where: 'updated_at <= ?',
        whereArgs: [cutoff],
      );
      return removed;
    });
  }

  /// History settings apply only to notifications owned by this account/device.
  Future<int> scopedHistoryDays(String userId, String deviceId) async {
    _identity(userId, deviceId);
    final rows = await (await _db).query(
      'scoped_history_policy',
      columns: ['retention_days'],
      where: 'user_id = ? AND device_id = ?',
      whereArgs: [userId, deviceId],
    );
    return rows.isEmpty ? 30 : rows.single['retention_days']! as int;
  }

  Future<int> scopedHistoryRecordCount(String userId, String deviceId) async {
    _identity(userId, deviceId);
    final rows = await (await _db).rawQuery(
      'SELECT COUNT(*) AS total FROM notification_event WHERE owner_user_id = ? AND owner_device_id = ?',
      [userId, deviceId],
    );
    return rows.single['total']! as int;
  }

  Future<int> applyScopedHistoryPolicy(
    String userId,
    String deviceId,
    LocalHistoryRetention policy, {
    Future<void> Function()? beforeCommit,
  }) async {
    _identity(userId, deviceId);
    return _admit(
      () async => (await _db).transaction((txn) async {
        if (beforeCommit != null) await beforeCommit();
        await txn.insert('scoped_history_policy', {
          'user_id': userId,
          'device_id': deviceId,
          'retention_days': policy.days,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        final removed = await _deleteScopedHistory(
          txn,
          userId,
          deviceId,
          days: policy.days,
        );
        if (beforeCommit != null) await beforeCommit();
        return removed;
      }),
    );
  }

  Future<int> clearScopedHistory(
    String userId,
    String deviceId, {
    Future<void> Function()? beforeCommit,
  }) async {
    _identity(userId, deviceId);
    return _admit(
      () async => (await _db).transaction((txn) async {
        if (beforeCommit != null) await beforeCommit();
        final removed = await _deleteScopedHistory(txn, userId, deviceId);
        if (beforeCommit != null) await beforeCommit();
        return removed;
      }),
    );
  }

  Future<int> cleanupScopedHistory(
    String userId,
    String deviceId, {
    Future<void> Function()? beforeCommit,
  }) async {
    _identity(userId, deviceId);
    return _admit(
      () async => (await _db).transaction((txn) async {
        if (beforeCommit != null) await beforeCommit();
        final rows = await txn.query(
          'scoped_history_policy',
          columns: ['retention_days'],
          where: 'user_id = ? AND device_id = ?',
          whereArgs: [userId, deviceId],
        );
        final days = rows.isEmpty ? 30 : rows.single['retention_days']! as int;
        final removed = await _deleteScopedHistory(
          txn,
          userId,
          deviceId,
          days: days,
        );
        if (beforeCommit != null) await beforeCommit();
        return removed;
      }),
    );
  }

  Future<int> _deleteScopedHistory(
    Transaction txn,
    String userId,
    String deviceId, {
    int? days,
  }) => txn.delete(
    'notification_event',
    where:
        'owner_user_id = ? AND owner_device_id = ?'
        '${days == null ? '' : ' AND timestamp <= ?'}',
    whereArgs: [
      userId,
      deviceId,
      if (days != null)
        _clock().subtract(Duration(days: days)).millisecondsSinceEpoch,
    ],
  );

  /// Clears histories and policies while preserving relay transport, replay
  /// and identity metadata.
  Future<int> resetAllDeviceHistory() =>
      _admit(() async => (await _db).transaction(_resetAllDeviceHistory));

  Future<int> _resetAllDeviceHistory(Transaction txn) async {
    var removed = await _deleteHistory(txn);
    removed += await txn.delete('relay_call_observation');
    removed += await txn.delete('relay_sms_observation');
    await txn.delete('scoped_history_policy');
    await txn.update('local_history_policy', {
      'retention_days': 30,
    }, where: 'id = 1');
    return removed;
  }

  /// Explicit full-device reset: all local history and relay metadata are
  /// removed in one transaction before the caller clears secure keys.
  Future<int> resetAllDeviceData() => _admit(
    () async => (await _db).transaction((txn) async {
      var removed = await _resetAllDeviceHistory(txn);
      for (final table in [
        'source_sms_capture',
        'test_relay_status',
        'test_relay_cursor',
        'main_call_consumed_update',
        'main_call_checkpoint',
        'main_call_index',
        'main_call_pending',
        'source_call_sequence',
        'relay_envelope',
        'replay_tombstone',
        'mailbox_cursor',
        'observation_mailbox_cursor',
        'device_key_version',
        'server_identity',
      ]) {
        removed += await txn.delete(table);
      }
      return removed;
    }),
  );

  /// Counts the records cleared by local history without loading their contents.
  Future<int> historyRecordCount() async {
    final rows = await (await _db).rawQuery('''
      SELECT (SELECT COUNT(*) FROM local_history_entry) +
             (SELECT COUNT(*) FROM call_event) +
             (SELECT COUNT(*) FROM sms_message) +
             (SELECT COUNT(*) FROM notification_event) AS total
    ''');
    return rows.single['total']! as int;
  }

  Future<LocalHistoryRetention> historyPolicy() async {
    final r = await (await _db).query('local_history_policy', where: 'id = 1');
    return LocalHistoryRetention.values.byName(
      'days${r.single['retention_days']}',
    );
  }

  Future<void> setHistoryPolicy(LocalHistoryRetention policy) async =>
      (await _db).update('local_history_policy', {
        'retention_days': policy.days,
      }, where: 'id = 1');

  /// The choice and the resulting purge commit together.
  Future<int> applyHistoryPolicy(LocalHistoryRetention policy) async {
    final db = await _db;
    return db.transaction((txn) async {
      await txn.update('local_history_policy', {
        'retention_days': policy.days,
      }, where: 'id = 1');
      return _deleteHistory(txn, days: policy.days);
    });
  }

  Future<int> clearHistory() async =>
      (await _db).transaction((txn) => _deleteHistory(txn));
  Future<void> addLocalHistory(String plaintext, {DateTime? occurredAt}) async {
    if (plaintext.isEmpty || plaintext.length > 1024 * 1024) {
      throw ArgumentError('Invalid local history payload.');
    }
    final encrypted = await _encrypt(await _keyLoader(), plaintext);
    await addEncryptedLocalHistory(encrypted, occurredAt: occurredAt);
  }

  Future<void> addEncryptedLocalHistory(
    String encrypted, {
    DateTime? occurredAt,
  }) async {
    if (!LocalStorageCrypto.isEncrypted(encrypted) ||
        encrypted.length > 2 * 1024 * 1024) {
      throw ArgumentError('History must be versioned ciphertext.');
    }
    await (await _db).insert('local_history_entry', {
      'encrypted_payload': encrypted,
      'occurred_at': (occurredAt ?? _clock()).millisecondsSinceEpoch,
    });
  }

  Future<List<String>> encryptedLocalHistory() async => (await _db)
      .query('local_history_entry', orderBy: 'occurred_at ASC')
      .then(
        (rows) =>
            rows.map((row) => row['encrypted_payload']! as String).toList(),
      );
  Future<List<String>> readLocalHistory() async {
    final key = await _keyLoader();
    final result = <String>[];
    for (final encrypted in await encryptedLocalHistory()) {
      final value = await _decrypt(key, encrypted);
      if (value == null) throw StateError('Cannot decrypt local history.');
      result.add(value);
    }
    return result;
  }

  Future<int> cleanupHistory() async {
    final db = await _db;
    return db.transaction((txn) async {
      final policy = await txn.query('local_history_policy', where: 'id = 1');
      return _deleteHistory(txn, days: policy.single['retention_days']! as int);
    });
  }

  Future<int> _deleteHistory(Transaction txn, {int? days}) async {
    final cutoff = days == null
        ? null
        : _clock().subtract(Duration(days: days)).millisecondsSinceEpoch;
    var removed = 0;
    for (final (table, timestamp) in [
      ('local_history_entry', 'occurred_at'),
      ('call_event', 'timestamp'),
      ('sms_message', 'timestamp'),
      ('notification_event', 'timestamp'),
    ]) {
      removed += await txn.delete(
        table,
        where: cutoff == null ? null : '$timestamp <= ?',
        whereArgs: cutoff == null ? null : [cutoff],
      );
    }
    return removed;
  }
}
