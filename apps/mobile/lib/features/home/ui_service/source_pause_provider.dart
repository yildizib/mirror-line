import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/sync/facade/source_pause_facade.dart';

export 'package:mirrorline/features/sync/facade/source_pause_facade.dart';

final sourcePauseStateProvider = FutureProvider.autoDispose<DateTime?>((
  ref,
) async {
  final until = await ref.read(sourcePauseFacadeProvider).read();
  if (until != null) {
    final delay = until.difference(DateTime.now());
    final timer = Timer(delay.isNegative ? Duration.zero : delay, () {
      ref.invalidateSelf();
    });
    ref.onDispose(timer.cancel);
  }
  return until;
});
