import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/sync/service/legacy_sync_service.dart';

final homeConnectionStatusProvider = Provider<bool>(
  (ref) => ref.watch(legacyConnectedServiceProvider),
);
