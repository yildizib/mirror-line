import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logger/logger.dart';
import 'package:mirrorline/app/app.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/core/services/notification_service.dart';
import 'package:mirrorline/features/sync/facade/legacy_queue_failure_event.dart';
import 'package:mirrorline/features/sync/facade/native_product_event_dispatcher.dart';
import 'package:mirrorline/features/sync/service/legacy_queue_failure_service.dart';
import 'package:mirrorline/features/sync/service/native_product_event_service.dart';
import 'package:mirrorline/features/sync/facade/verified_product_event.dart';
import 'package:mirrorline/features/sync/service/verified_product_event_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    ProviderScope(
      overrides: [
        legacyQueueFailureDispatcherProvider.overrideWith(
          (ref) => ref.read(legacyQueueFailureServiceProvider).dispatch,
        ),
        verifiedProductEventDispatcherProvider.overrideWith(
          (ref) => ref.read(verifiedProductEventServiceProvider).dispatch,
        ),
        nativeProductEventDispatcherProvider.overrideWith(
          (ref) => ref.read(nativeProductEventServiceProvider).dispatch,
        ),
      ],
      child: MirrorLineApp(initialization: _initialize()),
    ),
  );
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
