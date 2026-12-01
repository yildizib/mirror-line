import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/settings/facade/local_storage_facade.dart';

void main() {
  late Directory directory;
  late String path;
  late LocalStorageFacade facade;

  setUp(() async {
    final root = Directory('coverage');
    await root.create(recursive: true);
    directory = await root.createTemp('local_storage_test_');
    path = '${directory.path}/history.db';
    facade = LocalStorageFacade(databasePath: () async => path);
  });

  tearDown(() async {
    await directory.delete(recursive: true);
  });

  test('measures the database when sidecars are absent', () async {
    await File(path).writeAsBytes([1, 2, 3]);
    expect(await facade.getDatabaseStorageBytes(), 3);
  });

  test('includes both SQLite sidecars', () async {
    await File(path).writeAsBytes([1, 2, 3]);
    await File('$path-wal').writeAsBytes([1, 2]);
    await File('$path-shm').writeAsBytes([1, 2, 3, 4]);
    expect(await facade.getDatabaseStorageBytes(), 9);
  });

  test('propagates database read failures', () async {
    await expectLater(
      facade.getDatabaseStorageBytes(),
      throwsA(isA<FileSystemException>()),
    );
  });
}
