import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/core/security/platform_secure_storage.dart';
import 'package:mirrorline/core/services/notification_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  test(
    'native notification initialization is configured for all platforms',
    () {
      final settings = NotificationService.initializationSettings;
      expect(settings.android, isNotNull);
      expect(settings.iOS, isNotNull);
      expect(settings.macOS, isNotNull);
      expect(settings.macOS!.requestAlertPermission, isFalse);
      expect(settings.linux, isNotNull);
      expect(settings.windows, isNotNull);
    },
  );

  test('macOS default uses local Keychain without requiring sharing', () {
    expect(
      macOsKeychainOptions.usesDataProtectionKeychain,
      const bool.fromEnvironment('MACOS_DATA_PROTECTION_KEYCHAIN'),
    );
    expect(macOsKeychainOptions.synchronizable, isFalse);
  });

  test('desktop SQLite factory supports actual database I/O', () async {
    final factory = AppDatabase.databaseFactoryForPlatform(
      TargetPlatform.linux,
    );
    expect(factory, same(databaseFactoryFfi));
    expect(
      AppDatabase.databaseFactoryForPlatform(TargetPlatform.windows),
      same(factory),
    );
    final db = await factory.openDatabase(inMemoryDatabasePath);
    addTearDown(db.close);
    await db.execute('CREATE TABLE sample (id INTEGER PRIMARY KEY)');
    await db.insert('sample', {'id': 1});
    expect(await db.query('sample'), [
      {'id': 1},
    ]);
  });
}
