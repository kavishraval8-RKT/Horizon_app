import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horizon_app/theme.dart';
import 'package:horizon_app/widgets/booking_form_dialog.dart';

double contrast(Color a, Color b) {
  final luminances = [a.computeLuminance(), b.computeLuminance()]..sort();
  return (luminances.last + 0.05) / (luminances.first + 0.05);
}

void main() {
  for (final palette in [lightPalette, darkPalette]) {
    test('${palette.brightness.name} theme meets AA contrast', () {
      final theme = buildTheme(palette);
      final scheme = theme.colorScheme;

      void check(String name, Color foreground, Color background, double min) {
        expect(
          contrast(foreground, background),
          greaterThanOrEqualTo(min),
          reason: name,
        );
      }

      final statusColors = [palette.ok, palette.warn, palette.danger];
      final departmentColors = [palette.avionics, palette.mechanical];
      for (final bg in [
        palette.bg,
        palette.surface,
        scheme.surfaceContainerHighest,
      ]) {
        for (final fg in [
          palette.text,
          palette.muted,
          ...statusColors,
          ...departmentColors,
        ]) {
          check('Text or status on neutral surface', fg, bg, 4.5);
        }
        check('Active control border', scheme.outline, bg, 3);
        check('Unfilled control focus outline', palette.accent, bg, 3);
        check('Navigation selection', palette.accent, bg, 3);
      }
      for (final fg in [palette.text, palette.muted, ...statusColors]) {
        check('Status tag', fg, Color.lerp(palette.surface, fg, 0.09)!, 4.5);
      }
      for (final fg in [
        ...statusColors,
        ...departmentColors,
        palette.accent,
        palette.muted,
      ]) {
        check(
          'Tinted icon tile',
          fg,
          Color.lerp(palette.surface, fg, 0.16)!,
          3,
        );
      }
      for (final (fill, fg) in [
        (palette.accent, palette.onAccent),
        (palette.ok, palette.onAccent),
        (C.dangerFill, C.onDangerFill),
      ]) {
        check('Filled action or alert', fg, fill, 4.5);
        check(
          'Filled action when pressed',
          fg,
          Color.alphaBlend(fg.withValues(alpha: 0.10), fill),
          4.5,
        );
      }
      check('Selected calendar day', scheme.onPrimary, scheme.primary, 4.5);
      check(
        'Selected AM/PM',
        scheme.onTertiaryContainer,
        scheme.tertiaryContainer,
        4.5,
      );
      for (final states in <Set<WidgetState>>[
        {},
        {WidgetState.selected},
        {WidgetState.focused, WidgetState.selected},
      ]) {
        check(
          'Time picker hours and minutes',
          WidgetStateProperty.resolveAs(
            theme.timePickerTheme.hourMinuteTextColor!,
            states,
          ),
          WidgetStateProperty.resolveAs(
            theme.timePickerTheme.hourMinuteColor!,
            states,
          ),
          4.5,
        );
      }
      check(
        'Text selection',
        palette.text,
        Color.alphaBlend(
          theme.textSelectionTheme.selectionColor!,
          palette.surface,
        ),
        4.5,
      );
    });

    testWidgets('${palette.brightness.name} booking time cursor is visible', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(palette),
          home: Scaffold(
            body: BookingFormDialog(
              equipmentName: 'Bench drill',
              onBook: (_, _, _) async {},
            ),
          ),
        ),
      );
      await tester.tap(find.textContaining('Start time'));
      await tester.pumpAndSettle();
      final picker = tester.element(find.byType(TimePickerDialog));
      final selection = TextSelectionTheme.of(picker);
      expect(
        contrast(selection.cursorColor!, palette.accent),
        greaterThanOrEqualTo(3),
      );
      expect(
        contrast(
          palette.onAccent,
          Color.alphaBlend(selection.selectionColor!, palette.accent),
        ),
        greaterThanOrEqualTo(4.5),
      );
    });
  }

  testWidgets('focused card paints a high contrast keyboard outline', (
    tester,
  ) async {
    final originalPalette = C.p;
    C.p = lightPalette;
    addTearDown(() => C.p = originalPalette);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(lightPalette),
        home: Scaffold(
          body: FocusInkWell(onTap: () {}, child: const Text('Open category')),
        ),
      ),
    );
    final outline = find.descendant(
      of: find.byType(FocusOutline),
      matching: find.byType(DecoratedBox),
    );
    expect(outline, findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final decoration =
        tester.widget<DecoratedBox>(outline).decoration as BoxDecoration;
    expect(decoration.border!.top.color, lightPalette.accent);
  });
}
