import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/theme/theme.dart';

double _contrast(Color foreground, Color background) {
  // Resolve translucent colors as painted over the actual opaque background.
  final painted = Color.alphaBlend(foreground, background);
  final a = painted.computeLuminance();
  final b = background.computeLuminance();
  return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05);
}

void _expectContrast(
  String pair,
  Color foreground,
  Color background,
  double min,
) {
  final ratio = _contrast(foreground, background);
  expect(
    ratio,
    greaterThanOrEqualTo(min),
    reason: '$pair has contrast ${ratio.toStringAsFixed(2)}:1; needs $min:1',
  );
}

void main() {
  for (final brightness in Brightness.values) {
    group('${brightness.name} theme', () {
      final theme = buildMirrorLineTheme(brightness);
      final scheme = theme.colorScheme;

      // These are concrete combinations used by screens and theme components,
      // not a claim that every possible combination meets contrast guidance.
      final textPairs = <String, (Color, Color)>{
        'onPrimary on primary': (scheme.onPrimary, scheme.primary),
        'onPrimaryContainer on primaryContainer': (
          scheme.onPrimaryContainer,
          scheme.primaryContainer,
        ),
        'onSurface on surface': (scheme.onSurface, scheme.surface),
        'onSurface on scaffold': (
          scheme.onSurface,
          theme.scaffoldBackgroundColor,
        ),
        'onSurfaceVariant on scaffold': (
          scheme.onSurfaceVariant,
          theme.scaffoldBackgroundColor,
        ),
        'onSurfaceVariant on surface': (
          scheme.onSurfaceVariant,
          scheme.surface,
        ),
        'onSurfaceVariant on card': (
          scheme.onSurfaceVariant,
          theme.cardTheme.color!,
        ),
        'onSurfaceVariant on navigation bar': (
          scheme.onSurfaceVariant,
          theme.navigationBarTheme.backgroundColor!,
        ),
        'neutral pairing message': (
          scheme.onSurfaceVariant,
          scheme.surfaceContainerHighest,
        ),
        'error message': (scheme.onErrorContainer, scheme.errorContainer),
        'success message': (
          theme.status.onSuccessContainer,
          theme.status.successContainer,
        ),
        'warning message': (
          theme.status.onWarningContainer,
          theme.status.warningContainer,
        ),
      };
      for (final entry in textPairs.entries) {
        test('${entry.key} meets normal text contrast', () {
          _expectContrast(entry.key, entry.value.$1, entry.value.$2, 4.5);
        });
      }

      test('input borders distinguish enabled and focused fields', () {
        final decoration = theme.inputDecorationTheme;
        final fill = decoration.fillColor!;
        final enabled = decoration.enabledBorder!.borderSide;
        final focused = decoration.focusedBorder!.borderSide;

        expect(enabled.style, isNot(BorderStyle.none));
        expect(enabled.width, greaterThan(0));
        expect(focused.style, isNot(BorderStyle.none));
        expect(focused.width, greaterThan(0));
        _expectContrast('enabled field border on fill', enabled.color, fill, 3);
        _expectContrast(
          'enabled field border on scaffold',
          enabled.color,
          theme.scaffoldBackgroundColor,
          3,
        );
        _expectContrast('focused field border on fill', focused.color, fill, 3);
        _expectContrast(
          'focused field border on scaffold',
          focused.color,
          theme.scaffoldBackgroundColor,
          3,
        );
        expect(
          focused.color != enabled.color || focused.width != enabled.width,
          isTrue,
          reason: 'Focused and enabled borders must be distinguishable.',
        );
      });

      testWidgets('resolved button text and outline contrast', (tester) async {
        late BuildContext buttonContext;
        const button = OutlinedButton(onPressed: _noop, child: Text('Action'));
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  buttonContext = context;
                  return button;
                },
              ),
            ),
          ),
        );

        final defaults = button.defaultStyleOf(buttonContext);
        final style = theme.outlinedButtonTheme.style!;
        const enabled = <WidgetState>{};
        final side =
            style.side?.resolve(enabled) ?? defaults.side!.resolve(enabled)!;
        final foreground =
            style.foregroundColor?.resolve(enabled) ??
            defaults.foregroundColor!.resolve(enabled)!;
        expect(side.style, isNot(BorderStyle.none));
        expect(side.width, greaterThan(0));
        _expectContrast(
          'outlined button border on scaffold',
          side.color,
          theme.scaffoldBackgroundColor,
          3,
        );
        _expectContrast(
          'outlined button text on scaffold',
          foreground,
          theme.scaffoldBackgroundColor,
          4.5,
        );
      });

      test('keyboard focus rings remain distinct on surrounding surfaces', () {
        const focused = {WidgetState.focused};
        const disabled = {WidgetState.disabled, WidgetState.focused};
        for (final (name, style) in [
          ('filled', theme.filledButtonTheme.style!),
          ('outlined', theme.outlinedButtonTheme.style!),
          ('text', theme.textButtonTheme.style!),
        ]) {
          final side = style.side!.resolve(focused)!;
          expect(side.style, BorderStyle.solid);
          expect(side.width, greaterThanOrEqualTo(2));
          expect(side, isNot(style.side!.resolve({})));
          expect(style.side!.resolve(disabled), isNull);
          _expectContrast(
            '$name focus ring against surrounding scaffold',
            side.color,
            theme.scaffoldBackgroundColor,
            3,
          );
          _expectContrast(
            '$name focus ring against surrounding card',
            side.color,
            theme.cardTheme.color!,
            3,
          );
        }
      });
    });
  }
}

void _noop() {}
