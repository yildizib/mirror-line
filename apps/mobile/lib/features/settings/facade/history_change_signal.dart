import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Changes only after a committed local history deletion.
final historyChangeSignalProvider = StateProvider<int>((ref) => 0);
