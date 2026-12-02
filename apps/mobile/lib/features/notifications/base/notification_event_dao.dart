import 'package:flutter/foundation.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/features/notifications/domain/notification_event.dart';
import 'package:mirrorline/core/security/key_store.dart';
import 'package:mirrorline/core/security/local_storage_crypto.dart';
import 'package:sqflite/sqflite.dart';

/// Local account/device owning relay history. Legacy rows have no owner.
class NotificationHistoryScope {
  const NotificationHistoryScope({
    required this.userId,
    required this.deviceId,
  });
  final String userId;
  final String deviceId;
}

class NotificationEventDao {
  final AppDatabase _db = AppDatabase.instance;
  Database? _testDb;

  NotificationEventDao();

  @visibleForTesting
  NotificationEventDao.forDatabase(Database db) : _testDb = db;

  Future<Database> get _database async => _testDb ?? await _db.database;

  Future<void> insert(NotificationEvent event) async {
    if (event.id.startsWith('relay:')) {
      throw ArgumentError('Reserved notification event id.');
    }
    final db = await _database;
    final values = await encryptForStorage(event);
    await db.insert(
      'notification_event',
      values,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Encrypts sensitive fields before a caller starts its SQLite transaction.
  Future<Map<String, Object?>> encryptForStorage(
    NotificationEvent event,
  ) async => LocalStorageCrypto.encryptFields(
    await KeyStore.ensureLocalDatabaseKey(),
    event.toJson(),
    const ['native_id', 'package_name', 'app_name', 'title', 'text'],
  );

  String _scopeWhere(NotificationHistoryScope? scope) => scope == null
      ? '(owner_user_id IS NULL AND owner_device_id IS NULL)'
      : '((owner_user_id IS NULL AND owner_device_id IS NULL) OR '
            '(owner_user_id = ? AND owner_device_id = ?))';

  List<Object> _scopeArgs(NotificationHistoryScope? scope) =>
      scope == null ? [] : [scope.userId, scope.deviceId];

  /// Read one event without loading its entire package or a paginated page.
  Future<NotificationEvent?> getById(
    String id, {
    NotificationHistoryScope? scope,
  }) async {
    final rows = await (await _database).query(
      'notification_event',
      where: 'id = ? AND ${_scopeWhere(scope)}',
      whereArgs: [id, ..._scopeArgs(scope)],
      limit: 1,
    );
    return rows.isEmpty ? null : _fromStorage(rows.single);
  }

  Future<List<NotificationEvent>> getAll({
    NotificationHistoryScope? scope,
  }) async {
    final db = await _database;
    final maps = await db.query(
      'notification_event',
      where: _scopeWhere(scope),
      whereArgs: _scopeArgs(scope),
      orderBy: 'timestamp DESC, id DESC',
    );
    return Future.wait(maps.map(_fromStorage));
  }

  Future<List<NotificationEvent>> getRecent({
    required int limit,
    DateTime? since,
    NotificationHistoryScope? scope,
  }) async {
    final db = await _database;
    final maps = await db.query(
      'notification_event',
      where:
          '${_scopeWhere(scope)}${since == null ? '' : ' AND timestamp >= ?'}',
      whereArgs: [
        ..._scopeArgs(scope),
        if (since != null) since.millisecondsSinceEpoch,
      ],
      orderBy: 'timestamp DESC, id DESC',
      limit: limit,
    );
    return Future.wait(maps.map(_fromStorage));
  }

  Future<List<NotificationEvent>> getOlder({
    required int limit,
    required int offset,
    DateTime? before,
    NotificationHistoryScope? scope,
  }) async {
    final db = await _database;
    final maps = await db.query(
      'notification_event',
      where:
          '${_scopeWhere(scope)}${before == null ? '' : ' AND timestamp < ?'}',
      whereArgs: [
        ..._scopeArgs(scope),
        if (before != null) before.millisecondsSinceEpoch,
      ],
      orderBy: 'timestamp DESC, id DESC',
      limit: limit,
      offset: offset,
    );
    return Future.wait(maps.map(_fromStorage));
  }

  Future<void> delete(String id, {NotificationHistoryScope? scope}) async {
    final db = await _database;
    await db.delete(
      'notification_event',
      where: 'id = ? AND ${_scopeWhere(scope)}',
      whereArgs: [id, ..._scopeArgs(scope)],
    );
  }

  /// Deletes matching native keys only within the current history scope.
  Future<void> deleteByNativeId(
    String packageName,
    String nativeId, {
    NotificationHistoryScope? scope,
  }) async {
    final db = await _database;
    final rows = await db.query(
      'notification_event',
      where: _scopeWhere(scope),
      whereArgs: _scopeArgs(scope),
    );
    final events = await Future.wait(rows.map(_fromStorage));
    for (final event in events.where(
      (event) => event.packageName == packageName && event.nativeId == nativeId,
    )) {
      await delete(event.id, scope: scope);
    }
  }

  Future<void> deleteAll() async {
    final db = await _database;
    await db.delete('notification_event');
  }

  Future<NotificationEvent> _fromStorage(Map<String, Object?> row) async {
    final values = await LocalStorageCrypto.decryptFields(
      KeyStore.ensureLocalDatabaseKey,
      Map<String, dynamic>.from(row),
      const ['native_id', 'package_name', 'app_name', 'title', 'text'],
    );
    return NotificationEvent.fromJson(values);
  }
}
