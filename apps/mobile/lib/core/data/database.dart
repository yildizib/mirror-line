import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:mirrorline/core/services/local_storage_migration.dart';
import 'package:sqflite/sqflite.dart';

class AppDatabase {
  static final AppDatabase instance = AppDatabase._internal();
  static Database? _database;
  static const int schemaVersion = 19;

  AppDatabase._internal();

  Future<Database> get database async {
    _database ??= await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final documentsDirectory = await getApplicationDocumentsDirectory();
    final path = join(documentsDirectory.path, 'mirrorline.db');

    final database = await databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onConfigure: configureDatabase,
        onCreate: createTables,
        onUpgrade: upgradeTables,
      ),
    );
    await LocalStorageMigrationCoordinator().migrate(database);
    return database;
  }

  /// Keeps every database connection consistent with the production setup.
  ///
  /// The timeout and WAL journal mode allow independent readers/writers to
  /// reconcile idempotent admissions rather than leaking transient SQLite
  /// busy errors to sync callers.
  @visibleForTesting
  Future<void> configureDatabase(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
    await db.execute('PRAGMA busy_timeout = 5000');
    await db.execute('PRAGMA journal_mode = WAL');
  }

  /// Exposed (not private) so migration tests can exercise the exact same
  /// upgrade path a real device would go through -- see
  /// test/database_migration_test.dart.
  @visibleForTesting
  Future<void> upgradeTables(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) {
      await db.execute(
        'ALTER TABLE peer ADD COLUMN device_name TEXT NOT NULL DEFAULT "";',
      );
    }
    if (oldVersion < 3) {
      await db.execute(
        'ALTER TABLE peer ADD COLUMN public_key TEXT NOT NULL DEFAULT "";',
      );
    }
    if (oldVersion < 4) {
      await db.execute(
        'ALTER TABLE call_event ADD COLUMN contact_name TEXT NOT NULL DEFAULT "";',
      );
      await db.execute(
        'ALTER TABLE sms_message ADD COLUMN contact_name TEXT NOT NULL DEFAULT "";',
      );
    }
    if (oldVersion < 5) {
      await _createLegacyNetworkTable(db);
    }
    if (oldVersion < 6) {
      await db.execute('''
        CREATE TABLE notification_event (
          id TEXT PRIMARY KEY,
          native_id TEXT NOT NULL,
          package_name TEXT NOT NULL,
          app_name TEXT NOT NULL DEFAULT "",
          title TEXT NOT NULL DEFAULT "",
          text TEXT NOT NULL DEFAULT "",
          encrypted TEXT NOT NULL,
          timestamp INTEGER NOT NULL,
          created_at INTEGER NOT NULL
        )
      ''');
    }
    if (oldVersion < 7) {
      final queueTable = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table' "
        "AND name = 'offline_queue'",
      );
      if (queueTable.isNotEmpty) {
        await db.execute(
          'ALTER TABLE offline_queue ADD COLUMN dedupe_key TEXT',
        );
      }
    }
    if (oldVersion < 8) {
      await _createSyncPersistenceTables(
        db,
        includeDispatchClaim: newVersion >= 9,
      );
    }
    if (oldVersion == 8 && newVersion >= 9) {
      await db.execute(
        'ALTER TABLE relay_envelope ADD COLUMN dispatch_claimed_at INTEGER',
      );
      await db.execute(
        'ALTER TABLE replay_tombstone ADD COLUMN dispatched_to_device_id TEXT',
      );
    }
    if (oldVersion < 10 && newVersion >= 10) {
      await _createTestRelayTables(db);
    }
    if (oldVersion < 11 && newVersion >= 11) {
      await db.execute(
        'ALTER TABLE notification_event ADD COLUMN owner_user_id TEXT',
      );
      await db.execute(
        'ALTER TABLE notification_event ADD COLUMN owner_device_id TEXT',
      );
    }
    if (oldVersion < 12 && newVersion >= 12) {
      await _createScopedHistoryPolicy(db);
    }
    if (oldVersion < 13 && newVersion >= 13) {
      await _createRelayObservationTables(db);
    }
    if (oldVersion < 14 && newVersion >= 14) {
      await _createObservationCursorTable(db);
    }
    if (oldVersion < 15 && newVersion >= 15) {
      await _createCallSequenceTable(db);
    }
    if (oldVersion < 16 && newVersion >= 16) {
      await _createMainCallPendingTable(db);
    }
    if (oldVersion < 17 && newVersion >= 17) {
      await _createMainCallIndexTable(db);
    }
    if (oldVersion < 18 && newVersion >= 18) {
      await _createMainCallCheckpointTables(db);
    }
    if (oldVersion < 19 && newVersion >= 19) {
      await _createSourceSmsCaptureTable(db);
    }
  }

  /// Exposed (not private) so tests can create a fresh-install schema
  /// directly -- see test/database_migration_test.dart.
  @visibleForTesting
  Future<void> createTables(Database db, int version) async {
    await db.execute('''
      CREATE TABLE peer (
        id TEXT PRIMARY KEY,
        device_name TEXT NOT NULL DEFAULT "",
        role TEXT NOT NULL,
        ip TEXT NOT NULL,
        port INTEGER NOT NULL,
        key TEXT NOT NULL,
        public_key TEXT NOT NULL DEFAULT "",
        created_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE call_event (
        id TEXT PRIMARY KEY,
        direction TEXT NOT NULL,
        number TEXT NOT NULL,
        contact_name TEXT NOT NULL DEFAULT "",
        timestamp INTEGER NOT NULL,
        encrypted TEXT NOT NULL,
        status TEXT NOT NULL,
        created_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE sms_message (
        id TEXT PRIMARY KEY,
        thread_id TEXT NOT NULL,
        address TEXT NOT NULL,
        contact_name TEXT NOT NULL DEFAULT "",
        body TEXT NOT NULL,
        encrypted TEXT NOT NULL,
        direction TEXT NOT NULL,
        status TEXT NOT NULL,
        timestamp INTEGER NOT NULL,
        created_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE offline_queue (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        type TEXT NOT NULL,
        payload TEXT NOT NULL,
        dedupe_key TEXT,
        retry_count INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL
      )
    ''');

    await _createLegacyNetworkTable(db);

    await db.execute('''
      CREATE TABLE notification_event (
        id TEXT PRIMARY KEY,
        native_id TEXT NOT NULL,
        package_name TEXT NOT NULL,
        app_name TEXT NOT NULL DEFAULT "",
        title TEXT NOT NULL DEFAULT "",
        text TEXT NOT NULL DEFAULT "",
        encrypted TEXT NOT NULL,
        timestamp INTEGER NOT NULL,
        created_at INTEGER NOT NULL
        ${version >= 11 ? ', owner_user_id TEXT, owner_device_id TEXT' : ''}
      )
    ''');
    await _createSyncPersistenceTables(db, includeDispatchClaim: version >= 9);
    if (version >= 10) await _createTestRelayTables(db);
    if (version >= 12) await _createScopedHistoryPolicy(db);
    if (version >= 13) await _createRelayObservationTables(db);
    if (version >= 14) await _createObservationCursorTable(db);
    if (version >= 15) await _createCallSequenceTable(db);
    if (version >= 16) await _createMainCallPendingTable(db);
    if (version >= 17) await _createMainCallIndexTable(db);
    if (version >= 18) await _createMainCallCheckpointTables(db);
    if (version >= 19) await _createSourceSmsCaptureTable(db);
  }

  Future<void> _createSourceSmsCaptureTable(Database db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS source_sms_capture (
      owner_user_id TEXT NOT NULL, source_device_id TEXT NOT NULL,
      event_id TEXT NOT NULL, encrypted_payload TEXT NOT NULL,
      observed_at INTEGER NOT NULL,
      PRIMARY KEY(owner_user_id, source_device_id, event_id)
    )''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS source_sms_capture_order '
      'ON source_sms_capture(owner_user_id, source_device_id, observed_at DESC, event_id DESC)',
    );
  }

  Future<void> _createMainCallCheckpointTables(Database db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS main_call_checkpoint (
      owner_user_id TEXT NOT NULL, owner_device_id TEXT NOT NULL,
      sender_user_id TEXT NOT NULL, sender_device_id TEXT NOT NULL,
      call_token BLOB NOT NULL CHECK(length(call_token) = 32),
      incoming_message_id TEXT NOT NULL,
      last_sequence INTEGER NOT NULL CHECK(last_sequence BETWEEN 0 AND 2147483647),
      revision INTEGER NOT NULL CHECK(revision BETWEEN 1 AND 2147483647),
      encrypted_payload TEXT NOT NULL CHECK(length(encrypted_payload) <= 16000),
      PRIMARY KEY(owner_user_id, owner_device_id, sender_user_id, sender_device_id, call_token),
      UNIQUE(owner_user_id, owner_device_id, sender_user_id, sender_device_id, incoming_message_id),
      CHECK(owner_user_id = sender_user_id AND owner_device_id != sender_device_id)
    )''');
    await db.execute('''CREATE TABLE IF NOT EXISTS main_call_consumed_update (
      owner_user_id TEXT NOT NULL, owner_device_id TEXT NOT NULL,
      sender_user_id TEXT NOT NULL, sender_device_id TEXT NOT NULL,
      call_token BLOB NOT NULL CHECK(length(call_token) = 32),
      incoming_message_id TEXT NOT NULL,
      sequence INTEGER NOT NULL CHECK(sequence BETWEEN 1 AND 2147483647),
      message_id TEXT NOT NULL, digest BLOB NOT NULL CHECK(length(digest) = 32),
      encrypted_proof TEXT NOT NULL CHECK(length(encrypted_proof) <= 16000),
      PRIMARY KEY(owner_user_id, owner_device_id, sender_user_id, sender_device_id, call_token, sequence),
      UNIQUE(sender_user_id, sender_device_id, message_id),
      CHECK(owner_user_id = sender_user_id AND owner_device_id != sender_device_id)
    )''');
  }

  Future<void> _createMainCallIndexTable(Database db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS main_call_index (
      owner_user_id TEXT NOT NULL, owner_device_id TEXT NOT NULL,
      sender_device_id TEXT NOT NULL,
      call_token BLOB NOT NULL CHECK(length(call_token) = 32),
      incoming_message_id TEXT NOT NULL, observed_at INTEGER NOT NULL CHECK(observed_at >= 0),
      PRIMARY KEY(owner_user_id, owner_device_id, sender_device_id, call_token),
      UNIQUE(owner_user_id, owner_device_id, sender_device_id, incoming_message_id)
    )''');
  }

  Future<void> _createMainCallPendingTable(Database db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS main_call_pending (
      owner_user_id TEXT NOT NULL, owner_device_id TEXT NOT NULL,
      sender_user_id TEXT NOT NULL, sender_device_id TEXT NOT NULL,
      call_token BLOB NOT NULL CHECK(length(call_token) = 32),
      sequence INTEGER NOT NULL CHECK(sequence BETWEEN 1 AND 2147483647),
      message_id TEXT NOT NULL, digest BLOB NOT NULL CHECK(length(digest) = 32),
      encrypted_payload TEXT NOT NULL, deadline INTEGER NOT NULL,
      created_at INTEGER NOT NULL CHECK(created_at >= 0 AND deadline > created_at),
      PRIMARY KEY(owner_user_id, owner_device_id, sender_user_id,
                  sender_device_id, call_token, sequence),
      UNIQUE(sender_user_id, sender_device_id, message_id)
    )''');
  }

  Future<void> _createCallSequenceTable(Database db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS source_call_sequence (
      user_id TEXT NOT NULL, source_device_id TEXT NOT NULL,
      peer_device_id TEXT NOT NULL, call_token BLOB NOT NULL CHECK(length(call_token) = 32),
      last_sequence INTEGER NOT NULL CHECK(last_sequence BETWEEN 0 AND 2147483647),
      PRIMARY KEY(user_id, source_device_id, peer_device_id, call_token)
    )''');
  }

  Future<void> _createObservationCursorTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS observation_mailbox_cursor (
        user_id TEXT NOT NULL,
        device_id TEXT NOT NULL,
        cursor TEXT,
        revision INTEGER NOT NULL CHECK(revision > 0),
        PRIMARY KEY(user_id, device_id)
      )
    ''');
  }

  Future<void> _createRelayObservationTables(Database db) async {
    for (final table in ['relay_call_observation', 'relay_sms_observation']) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS $table (
          owner_user_id TEXT NOT NULL,
          owner_device_id TEXT NOT NULL,
          sender_user_id TEXT NOT NULL,
          sender_device_id TEXT NOT NULL,
          message_id TEXT NOT NULL,
          encrypted_payload TEXT NOT NULL,
          observed_at INTEGER NOT NULL,
          PRIMARY KEY (owner_user_id, owner_device_id, sender_user_id,
                       sender_device_id, message_id)
        )
      ''');
      await db.execute(
        'CREATE INDEX IF NOT EXISTS ${table}_owner_order ON $table '
        '(owner_user_id, owner_device_id, observed_at DESC, '
        'sender_device_id DESC, message_id DESC)',
      );
    }
  }

  Future<void> _createScopedHistoryPolicy(Database db) async {
    await db.execute("""CREATE TABLE IF NOT EXISTS scoped_history_policy (
      user_id TEXT NOT NULL, device_id TEXT NOT NULL,
      retention_days INTEGER NOT NULL CHECK(retention_days IN (7, 30, 90, 180)),
      PRIMARY KEY (user_id, device_id)
    )""");
  }

  Future<void> _createTestRelayTables(Database db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS test_relay_status (
      user_id TEXT NOT NULL, device_id TEXT NOT NULL, peer_device_id TEXT NOT NULL,
      sender_device_id TEXT NOT NULL, message_id TEXT NOT NULL,
      status TEXT NOT NULL CHECK(status IN ('queued','accepted','received','uncertain')),
      updated_at INTEGER NOT NULL,
      PRIMARY KEY(user_id, device_id, sender_device_id, message_id)
    )''');
    await db.execute('''CREATE TABLE IF NOT EXISTS test_relay_cursor (
      user_id TEXT NOT NULL, device_id TEXT NOT NULL, peer_device_id TEXT NOT NULL,
      cursor TEXT NOT NULL, updated_at INTEGER NOT NULL,
      PRIMARY KEY(user_id, device_id, peer_device_id)
    )''');
  }

  // Historical upgrades must preserve this compatibility schema even when
  // a future schema version retires legacy network records.
  Future<void> _createLegacyNetworkTable(Database db) => db.execute('''
    CREATE TABLE known_network (
      peer_id TEXT NOT NULL,
      subnet_prefix TEXT NOT NULL,
      ip TEXT NOT NULL,
      port INTEGER NOT NULL,
      last_seen_at INTEGER NOT NULL,
      PRIMARY KEY (peer_id, subnet_prefix)
    )
  ''');

  Future<void> _createSyncPersistenceTables(
    Database db, {
    required bool includeDispatchClaim,
  }) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS server_identity (
      user_id TEXT NOT NULL, device_id TEXT NOT NULL,
      created_at INTEGER NOT NULL,
      PRIMARY KEY (user_id, device_id)
    )''');
    await db.execute('''CREATE TABLE IF NOT EXISTS device_key_version (
      user_id TEXT NOT NULL, device_id TEXT NOT NULL, version INTEGER NOT NULL CHECK(version > 0),
      signing_public_key BLOB NOT NULL CHECK(length(signing_public_key) = 32),
      encryption_public_key BLOB NOT NULL CHECK(length(encryption_public_key) = 32),
      fingerprint BLOB NOT NULL CHECK(length(fingerprint) = 32),
      status TEXT NOT NULL CHECK(status IN ('pending','active','retiring','retired','revoked')),
      created_at INTEGER NOT NULL, activated_at INTEGER, retiring_at INTEGER, retired_at INTEGER, revoked_at INTEGER,
      PRIMARY KEY (user_id, device_id, version),
      FOREIGN KEY (user_id, device_id) REFERENCES server_identity(user_id, device_id) ON DELETE CASCADE
    )''');
    await db.execute('''CREATE UNIQUE INDEX IF NOT EXISTS one_active_device_key
      ON device_key_version(user_id, device_id) WHERE status = 'active' ''');
    await db.execute('''CREATE TABLE IF NOT EXISTS mailbox_cursor (
      user_id TEXT NOT NULL, device_id TEXT NOT NULL, cursor TEXT NOT NULL, sequence INTEGER NOT NULL CHECK(sequence >= 0),
      updated_at INTEGER NOT NULL, PRIMARY KEY (user_id, device_id),
      FOREIGN KEY (user_id, device_id) REFERENCES server_identity(user_id, device_id) ON DELETE CASCADE
    )''');
    await db.execute('''CREATE TABLE IF NOT EXISTS relay_envelope (
      id INTEGER PRIMARY KEY AUTOINCREMENT, direction TEXT NOT NULL CHECK(direction IN ('outbox','inbox')),
      message_id TEXT NOT NULL, protocol_version INTEGER NOT NULL CHECK(protocol_version = 1),
      message_type TEXT NOT NULL, sender_user_id TEXT NOT NULL, sender_device_id TEXT NOT NULL,
      recipient_user_id TEXT NOT NULL, recipient_device_id TEXT NOT NULL,
      sender_key_version INTEGER NOT NULL CHECK(sender_key_version > 0),
      recipient_key_version INTEGER NOT NULL CHECK(recipient_key_version > 0),
      nonce BLOB NOT NULL CHECK(length(nonce) = 12), ciphertext BLOB NOT NULL CHECK(length(ciphertext) >= 16),
      signature BLOB NOT NULL CHECK(length(signature) = 64), digest BLOB NOT NULL CHECK(length(digest) = 32),
       accepted_at INTEGER, expires_at INTEGER, acked_at INTEGER,
       ${includeDispatchClaim ? 'dispatch_claimed_at INTEGER,' : ''}
      replay_recorded_at INTEGER NOT NULL, created_at INTEGER NOT NULL,
      CHECK(sender_user_id = recipient_user_id),
      CHECK((accepted_at IS NULL AND expires_at IS NULL) OR
        (accepted_at IS NOT NULL AND expires_at IS NOT NULL AND
          expires_at = accepted_at + 604800000)),
      UNIQUE(sender_user_id, sender_device_id, message_id)
      ,FOREIGN KEY(sender_user_id, sender_device_id, sender_key_version)
        REFERENCES device_key_version(user_id, device_id, version)
      ,FOREIGN KEY(recipient_user_id, recipient_device_id, recipient_key_version)
        REFERENCES device_key_version(user_id, device_id, version)
    )''');
    await db.execute('''CREATE TABLE IF NOT EXISTS replay_tombstone (
      sender_user_id TEXT NOT NULL, sender_device_id TEXT NOT NULL, message_id TEXT NOT NULL,
       digest BLOB NOT NULL CHECK(length(digest) = 32), accepted_at INTEGER NOT NULL,
       ${includeDispatchClaim ? 'dispatched_to_device_id TEXT,' : ''}
      PRIMARY KEY(sender_user_id, sender_device_id, message_id)
    )''');
    await db.execute('''CREATE TABLE IF NOT EXISTS local_history_policy (
      id INTEGER PRIMARY KEY CHECK(id = 1), retention_days INTEGER NOT NULL DEFAULT 30
      CHECK(retention_days IN (7, 30, 90, 180))
    )''');
    await db.execute(
      'INSERT OR IGNORE INTO local_history_policy(id, retention_days) VALUES (1, 30)',
    );
    await db.execute('''CREATE TABLE IF NOT EXISTS local_history_entry (
      id INTEGER PRIMARY KEY AUTOINCREMENT, encrypted_payload TEXT NOT NULL, occurred_at INTEGER NOT NULL
    )''');
  }

  Future<void> close() async {
    await _database?.close();
    _database = null;
  }

  /// Clears user data and restores the default local-history retention.
  @visibleForTesting
  Future<void> resetDatabase(Database db) => db.transaction((txn) async {
    await txn.delete('relay_call_observation');
    await txn.delete('relay_sms_observation');
    await txn.delete('source_sms_capture');
    await txn.delete('scoped_history_policy');
    await txn.delete('test_relay_status');
    await txn.delete('test_relay_cursor');
    await txn.delete('main_call_consumed_update');
    await txn.delete('main_call_checkpoint');
    await txn.delete('main_call_index');
    await txn.delete('main_call_pending');
    await txn.delete('source_call_sequence');
    await txn.delete('relay_envelope');
    await txn.delete('replay_tombstone');
    await txn.delete('mailbox_cursor');
    await txn.delete('observation_mailbox_cursor');
    await txn.delete('device_key_version');
    await txn.delete('server_identity');
    await txn.delete('local_history_entry');
    await txn.update('local_history_policy', {
      'retention_days': 30,
    }, where: 'id = 1');
    await txn.delete('peer');
    await txn.delete('call_event');
    await txn.delete('sms_message');
    await txn.delete('offline_queue');
    await txn.delete('known_network');
    await txn.delete('notification_event');
  });
}
