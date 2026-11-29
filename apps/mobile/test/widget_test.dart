import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/app/app.dart';

void main() {
  testWidgets('App launches smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: MirrorLineApp()));
    // Account authentication is now the launch root; do not initialize the
    // signed-in HomeScreen (and its runtime connections) in this smoke test.
    expect(find.text('Sign in'), findsWidgets);
  });
}
