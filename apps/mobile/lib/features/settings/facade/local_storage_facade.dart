import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/core/data/database.dart';

final localStorageFacadeProvider = Provider<LocalStorageFacade>(
  (ref) => LocalStorageFacade(),
);

/// Measures the local SQLite database and its WAL and shared-memory sidecars.
/// This includes all data in that database, not only history, and excludes
/// other application files and filesystem allocation overhead.
class LocalStorageFacade {
  LocalStorageFacade({Future<String> Function()? databasePath})
    : _databasePath = databasePath ?? _productionDatabasePath;

  final Future<String> Function() _databasePath;

  static Future<String> _productionDatabasePath() async =>
      (await AppDatabase.instance.database).path;

  Future<int> getDatabaseStorageBytes() async {
    final path = await _databasePath();
    var total = await File(path).length();
    for (final suffix in ['-wal', '-shm']) {
      try {
        total += await File('$path$suffix').length();
      } on FileSystemException catch (error) {
        // SQLite may remove either sidecar between measurements.
        if (error.osError?.errorCode != 2) rethrow;
      }
    }
    return total;
  }
}
