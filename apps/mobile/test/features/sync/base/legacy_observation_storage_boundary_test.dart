import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/features/calls/base/call_event_dao.dart';
import 'package:mirrorline/features/calls/domain/call_event.dart';
import 'package:mirrorline/features/sms/base/sms_message_dao.dart';
import 'package:mirrorline/features/sms/domain/sms_message.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'legacy call and SMS histories are unscoped and replace equal IDs',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      sqfliteFfiInit();
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: AppDatabase.schemaVersion,
          onConfigure: AppDatabase.instance.configureDatabase,
          onCreate: AppDatabase.instance.createTables,
        ),
      );
      addTearDown(db.close);
      for (final table in ['call_event', 'sms_message']) {
        final columns = (await db.rawQuery(
          'PRAGMA table_info($table)',
        )).map((row) => row['name']).toSet();
        expect(columns, isNot(contains('owner_user_id')));
        expect(columns, isNot(contains('owner_device_id')));
      }
      final calls = CallEventDao.forDatabase(db);
      final sms = SmsMessageDao.forDatabase(db);
      final now = DateTime.utc(2026);
      CallEvent call(String number) => CallEvent(
        id: 'same-id',
        direction: 'incoming',
        number: number,
        timestamp: now,
        encrypted: '',
        status: 'ringing',
        createdAt: now,
      );
      SmsMessage message(String body) => SmsMessage(
        id: 'same-id',
        threadId: '',
        address: '+1',
        body: body,
        encrypted: '',
        direction: 'incoming',
        status: 'received',
        timestamp: now,
        createdAt: now,
      );
      await calls.insert(call('first'));
      await sms.insert(message('first'));
      await calls.insert(call('second'));
      await sms.insert(message('second'));
      expect((await calls.getAll()).single.number, 'second');
      expect((await sms.getAll()).single.body, 'second');
    },
  );
}
