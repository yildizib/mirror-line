import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/app/app.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';
import 'package:mirrorline/features/sync/facade/replay_retention_composition_provider.dart';
import 'package:mirrorline/features/sync/facade/replay_retention_facade.dart';

void main() {
  testWidgets('App launches smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          replayRetentionFacadeProvider.overrideWithValue(
            ReplayRetentionFacade(dao: _ReplayDao()),
          ),
        ],
        child: const MirrorLineApp(),
      ),
    );
    // Account authentication is now the launch root; do not initialize the
    // signed-in HomeScreen (and its runtime connections) in this smoke test.
    expect(find.text('Sign in'), findsWidgets);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}

class _ReplayDao extends SyncPersistenceDao {
  @override
  Future<int> cleanupReplay() async => 0;
}
