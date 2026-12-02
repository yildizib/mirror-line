import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Handles an actual native product event after composition installs a handler.
typedef NativeProductEventDispatcher =
    Future<void> Function(String type, Map<dynamic, dynamic> data);

/// A missing application composition is an error, not a silent event drop.
final nativeProductEventDispatcherProvider =
    Provider<NativeProductEventDispatcher>(
      (_) =>
          (_, _) async =>
              throw StateError('Native event dispatcher unavailable'),
    );
