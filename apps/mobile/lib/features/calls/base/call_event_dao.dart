import 'package:flutter/foundation.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/features/calls/domain/call_event.dart';
import 'package:mirrorline/core/security/key_store.dart';
import 'package:mirrorline/core/security/local_storage_crypto.dart';
import 'package:sqflite/sqflite.dart';

class CallEventDao {
  final AppDatabase _db = AppDatabase.instance;
  Database? _testDb;

  CallEventDao();

  @visibleForTesting
  CallEventDao.forDatabase(Database db) : _testDb = db;

  Future<Database> get _database async => _testDb ?? await _db.database;

  Future<void> insert(CallEvent event) async {
    final db = await _database;
    final values = await LocalStorageCrypto.encryptFields(
      await KeyStore.ensureLocalDatabaseKey(),
      event.toJson(),
      const ['number', 'contact_name'],
    );
    await db.insert(
      'call_event',
      values,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Admits a newly captured call only while its synchronous route fence is
  /// current on both sides of the SQLite insert. A lost guard rolls back.
  Future<void> insertGuarded(CallEvent event, bool Function() current) async {
    if (!current()) throw StateError('Call route unavailable');
    final values = await LocalStorageCrypto.encryptFields(
      await KeyStore.ensureLocalDatabaseKey(),
      event.toJson(),
      const ['number', 'contact_name'],
    );
    final db = await _database;
    if (!current()) throw StateError('Call route unavailable');
    await db.transaction((txn) async {
      if (!current()) throw StateError('Call route unavailable');
      await txn.insert(
        'call_event',
        values,
        conflictAlgorithm: ConflictAlgorithm.abort,
      );
      if (!current()) throw StateError('Call route unavailable');
    });
  }

  Future<CallEvent?> getById(String id) async {
    final db = await _database;
    final rows = await db.query(
      'call_event',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : _fromStorage(rows.single);
  }

  Future<List<CallEvent>> getAll() async {
    final db = await _database;
    final maps = await db.query(
      'call_event',
      orderBy: 'timestamp DESC, id DESC',
    );
    return Future.wait(maps.map(_fromStorage));
  }

  Future<List<CallEvent>> getRecent({
    required int limit,
    DateTime? since,
  }) async {
    final db = await _database;
    final where = since != null ? 'timestamp >= ?' : null;
    final whereArgs = since != null ? [since.millisecondsSinceEpoch] : null;
    final maps = await db.query(
      'call_event',
      where: where,
      whereArgs: whereArgs,
      orderBy: 'timestamp DESC, id DESC',
      limit: limit,
    );
    return Future.wait(maps.map(_fromStorage));
  }

  Future<List<CallEvent>> getOlder({
    required int limit,
    required int offset,
    DateTime? before,
  }) async {
    final db = await _database;
    String? where;
    List<Object>? whereArgs;
    if (before != null) {
      where = 'timestamp < ?';
      whereArgs = [before.millisecondsSinceEpoch];
    }
    final maps = await db.query(
      'call_event',
      where: where,
      whereArgs: whereArgs,
      orderBy: 'timestamp DESC, id DESC',
      limit: limit,
      offset: offset,
    );
    return Future.wait(maps.map(_fromStorage));
  }

  /// Updates only the exact locally admitted incoming row in one transaction.
  /// This does not assign ownership to legacy rows or fence later transports.
  Future<bool> updateCorrelatedNativeCall({
    required String id,
    required int createdAt,
    required bool Function() associationCurrent,
    String? status,
    String? number,
    String? contactName,
  }) async {
    final fields = <String, Object?>{};
    if (number != null && number.isNotEmpty) fields['number'] = number;
    if (contactName != null && contactName.isNotEmpty) {
      fields['contact_name'] = contactName;
    }
    final encrypted = fields.isEmpty
        ? <String, Object?>{}
        : await LocalStorageCrypto.encryptFields(
            await KeyStore.ensureLocalDatabaseKey(),
            fields,
            const ['number', 'contact_name'],
          );
    final db = await _database;
    return db.transaction((txn) async {
      if (!associationCurrent()) return false;
      final rows = await txn.query(
        'call_event',
        columns: ['status'],
        where: 'id = ? AND created_at = ? AND direction = ?',
        whereArgs: [id, createdAt, 'incoming'],
        limit: 1,
      );
      if (rows.isEmpty || rows.single['status'] == 'rejected') return false;
      final values = <String, Object?>{
        ...encrypted,
        'status': status ?? rows.single['status'],
      };
      final changed = await txn.update(
        'call_event',
        values,
        where: 'id = ? AND created_at = ? AND direction = ? AND status != ?',
        whereArgs: [id, createdAt, 'incoming', 'rejected'],
      );
      if (!associationCurrent()) {
        throw StateError('Native call association changed');
      }
      return changed == 1;
    });
  }

  Future<void> updateStatus(String id, String status) async {
    final db = await _database;
    await db.update(
      'call_event',
      {'status': status},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Patches number/contact_name in place (see CallFacade.updateCallerInfo).
  Future<void> updateCallerInfo(
    String id, {
    String? number,
    String? contactName,
  }) async {
    final values = <String, Object?>{};
    if (number != null && number.isNotEmpty) values['number'] = number;
    if (contactName != null && contactName.isNotEmpty) {
      values['contact_name'] = contactName;
    }
    if (values.isEmpty) return;
    final db = await _database;
    final encrypted = await LocalStorageCrypto.encryptFields(
      await KeyStore.ensureLocalDatabaseKey(),
      values,
      const ['number', 'contact_name'],
    );
    await db.update('call_event', encrypted, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> delete(String id) async {
    final db = await _database;
    await db.delete('call_event', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteAll() async {
    final db = await _database;
    await db.delete('call_event');
  }

  Future<CallEvent> _fromStorage(Map<String, Object?> row) async {
    final values = await LocalStorageCrypto.decryptFields(
      KeyStore.ensureLocalDatabaseKey,
      Map<String, dynamic>.from(row),
      const ['number', 'contact_name'],
    );
    return CallEvent.fromJson(values);
  }
}
