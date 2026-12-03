import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/core/security/platform_secure_storage.dart';
import 'package:mirrorline/core/services/notification_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  test(
    'native notification initialization is configured for Android and iOS',
    () {
      final settings = NotificationService.initializationSettings;
      expect(settings.android, isNotNull);
      expect(settings.iOS, isNotNull);
    },
  );

  test(
    'injected host SQLite opens the production schema and performs I/O',
    () async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      final db = await databaseFactory.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: AppDatabase.schemaVersion,
          onConfigure: AppDatabase.instance.configureDatabase,
          onCreate: AppDatabase.instance.createTables,
        ),
      );
      addTearDown(db.close);
      expect(AppDatabase.schemaVersion, 17);
      expect(await db.getVersion(), AppDatabase.schemaVersion);
      expect(
        await db.rawQuery(
          "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'peer'",
        ),
        isNotEmpty,
      );
      await db.execute('CREATE TABLE sample (id INTEGER PRIMARY KEY)');
      await db.insert('sample', {'id': 1});
      expect(await db.query('sample'), [
        {'id': 1},
      ]);
    },
  );

  test('platform secure storage preserves read/write behavior', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final storage = platformSecureStorage;
    await storage.write(key: 'regression-key', value: 'regression-value');
    expect(await storage.read(key: 'regression-key'), 'regression-value');
    await storage.delete(key: 'regression-key');
    expect(await storage.read(key: 'regression-key'), isNull);
  });
}
