import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logger/logger.dart';
import 'package:mirrorline/app/app.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/core/services/notification_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(ProviderScope(child: MirrorLineApp(initialization: _initialize())));
}

Future<void> _initialize() async {
  try {
    await AppDatabase.instance.database;
  } catch (e) {
    Logger().e('Database initialization or migration failed: $e');
  }

  try {
    await NotificationService.init();
  } catch (e) {
    Logger().e('NotificationService init failed: $e');
  }
}
