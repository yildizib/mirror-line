import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/sync/facade/replay_retention_composition_provider.dart';

/// The app root owns the cleanup lifetime, including signed-out startup.
final replayRetentionProvider = Provider.autoDispose<void>((ref) {
  final retention = ref.watch(replayRetentionFacadeProvider);
  retention.start();
  ref.onDispose(retention.stop);
});
