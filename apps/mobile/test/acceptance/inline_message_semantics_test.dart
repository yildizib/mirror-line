import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/account/ui/widgets/auth_widgets.dart';

void main() {
  testWidgets('inline message is announced once as a live region', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    const message = 'Could not copy report.';
    await tester.pumpWidget(
      MaterialApp(
        theme: buildMirrorLineTheme(Brightness.light),
        home: const Scaffold(body: InlineMessage(message: message)),
      ),
    );

    expect(find.text(message), findsOneWidget);
    final node = tester.getSemantics(find.byType(InlineMessage));
    final data = node.getSemanticsData();
    semantics.dispose();
    expect(data.flagsCollection.isLiveRegion, isTrue);
    expect(data.label, message);
  });
}
