// ignore_for_file: prefer_initializing_formals

import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/core/security/key_store.dart';
import 'package:mirrorline/core/security/local_storage_crypto.dart';
import 'package:mirrorline/features/sms/domain/relay_sms_payload.dart';
import 'package:sqflite/sqflite.dart';

/// Local encrypted Source capture. A successful write grants no delivery right.
class SourceSmsCaptureDao {
  SourceSmsCaptureDao({
    Database? database,
    Future<SecretKey> Function()? keyLoader,
    Future<String> Function(SecretKey, String)? encrypt,
    Future<String?> Function(SecretKey, String)? decrypt,
  }) : _database = database,
       _keyLoader = keyLoader ?? KeyStore.ensureLocalDatabaseKey,
       _encrypt = encrypt ?? LocalStorageCrypto.encrypt,
       _decrypt = decrypt ?? LocalStorageCrypto.decrypt;
  final Database? _database;
  final Future<SecretKey> Function() _keyLoader;
  final Future<String> Function(SecretKey, String) _encrypt;
  final Future<String?> Function(SecretKey, String) _decrypt;
  Future<Database> get _db async =>
      _database ?? await AppDatabase.instance.database;

  void _validate(String user, String source, String event, int observedAt) {
    if ([user, source, event].any((v) => v.trim().isEmpty) ||
        user.length > 128 ||
        source.length > 128 ||
        event.length > 256 ||
        observedAt < 0 ||
        observedAt > 8640000000000000) {
      throw ArgumentError('Invalid capture scope');
    }
  }

  String _wrapper(
    String user,
    String source,
    String event,
    int observedAt,
    String payload,
  ) => jsonEncode({
    'version': 1,
    'user': user,
    'source': source,
    'event': event,
    'observedAt': observedAt,
    'payload': payload,
  });

  Future<String> _decode(SecretKey key, Map<String, Object?> row) async {
    final cipher = row['encrypted_payload'];
    if (cipher is! String || !LocalStorageCrypto.isEncrypted(cipher)) {
      throw StateError('Invalid capture ciphertext');
    }
    final plain = await _decrypt(key, cipher);
    if (plain == null) throw StateError('Cannot decrypt capture');
    final decoded = jsonDecode(plain);
    if (decoded is! Map<String, dynamic> ||
        decoded.length != 6 ||
        decoded['version'] != 1 ||
        decoded['payload'] is! String ||
        plain !=
            _wrapper(
              row['owner_user_id'] as String,
              row['source_device_id'] as String,
              row['event_id'] as String,
              row['observed_at'] as int,
              decoded['payload'] as String,
            )) {
      throw StateError('Invalid capture metadata');
    }
    final payload = decoded['payload'] as String;
    final sms = RelaySmsIncomingPayload.decode(utf8.encode(payload));
    if (sms.id != row['event_id'] || sms.timestamp != row['observed_at']) {
      throw StateError('Invalid capture payload metadata');
    }
    return payload;
  }

  Future<bool> put({
    required String user,
    required String source,
    required String event,
    required int observedAt,
    required String payload,
    required bool Function() current,
  }) async {
    _validate(user, source, event, observedAt);
    if (payload.isEmpty || utf8.encode(payload).length > 6000) {
      throw ArgumentError('Invalid capture');
    }
    final sms = RelaySmsIncomingPayload.decode(utf8.encode(payload));
    if (sms.id != event || sms.timestamp != observedAt) {
      throw ArgumentError('Capture payload metadata mismatch');
    }
    void check() {
      if (!current()) throw StateError('Capture scope changed');
    }

    check();
    final key = await _keyLoader();
    check();
    final cipher = await _encrypt(
      key,
      _wrapper(user, source, event, observedAt, payload),
    );
    check();
    if (!LocalStorageCrypto.isEncrypted(cipher)) {
      throw StateError('Invalid capture ciphertext');
    }
    final db = await _db;
    final existing = await db.transaction<Map<String, Object?>?>((txn) async {
      check();
      await txn.insert('source_sms_capture', {
        'owner_user_id': user,
        'source_device_id': source,
        'event_id': event,
        'observed_at': observedAt,
        'encrypted_payload': cipher,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      final changed = Sqflite.firstIntValue(
        await txn.rawQuery('SELECT changes()'),
      );
      check();
      if (changed == 1) return null;
      final rows = await txn.query(
        'source_sms_capture',
        where: 'owner_user_id = ? AND source_device_id = ? AND event_id = ?',
        whereArgs: [user, source, event],
      );
      check();
      if (rows.length != 1) throw StateError('Capture unavailable');
      return rows.single;
    });
    if (existing == null) return true;
    final saved = await _decode(key, existing);
    check();
    if (saved != payload || existing['observed_at'] != observedAt) {
      throw StateError('Capture conflict');
    }
    await _recheck(db, [existing], check);
    return false;
  }

  Future<void> _recheck(
    Database db,
    List<Map<String, Object?>> rows,
    void Function() check,
  ) => db.transaction((txn) async {
    check();
    for (final row in rows) {
      final current = await txn.query(
        'source_sms_capture',
        where: 'owner_user_id = ? AND source_device_id = ? AND event_id = ?',
        whereArgs: [
          row['owner_user_id'],
          row['source_device_id'],
          row['event_id'],
        ],
      );
      check();
      if (current.length != 1 ||
          current.single.length != row.length ||
          row.keys.any((key) => current.single[key] != row[key])) {
        throw StateError('Capture changed');
      }
    }
    check();
  });

  Future<List<String>> read({
    required String user,
    required String source,
    required int limit,
    required bool Function() current,
  }) async {
    _validate(user, source, 'read', 0);
    if (limit < 1 || limit > 50) throw ArgumentError('Invalid capture limit');
    void check() {
      if (!current()) throw StateError('Capture scope changed');
    }

    check();
    final key = await _keyLoader();
    check();
    final db = await _db;
    final rows = await db.query(
      'source_sms_capture',
      where: 'owner_user_id = ? AND source_device_id = ?',
      whereArgs: [user, source],
      orderBy: 'observed_at DESC, event_id DESC',
      limit: limit,
    );
    final values = <String>[];
    for (final row in rows) {
      values.add(await _decode(key, row));
      check();
    }
    await _recheck(db, rows, check);
    check();
    return List.unmodifiable(values);
  }
}
