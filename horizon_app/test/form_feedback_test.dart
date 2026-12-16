import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horizon_app/screens/progress_screen.dart';
import 'package:horizon_app/screens/requests_screen.dart';
import 'package:horizon_app/theme.dart';

void main() {
  testWidgets('progress feedback remains inside the open form', (tester) async {
    await tester.pumpWidget(MaterialApp(home: const ProgressScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Submit Progress'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Submit').hitTestable());
    await tester.pumpAndSettle();
    expect(
      find.widgetWithText(TextFormField, 'Enter tasks completed.'),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextFormField).first, 'Test progress');
    await tester.tap(find.text('Submit').hitTestable());
    await tester.pumpAndSettle();
    expect(find.byType(InlineFormError), findsOneWidget);
    expect(find.text('Sign in again to submit this report.'), findsOneWidget);
    expect(find.text('Test progress'), findsOneWidget);
  });

  testWidgets('request validation displays errors on the matching fields', (
    tester,
  ) async {
    await tester.pumpWidget(MaterialApp(home: const RequestsScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Submit Request'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Submit Request').hitTestable());
    await tester.pumpAndSettle();
    for (final error in [
      'Enter an item name.',
      'Enter a valid whole number of items.',
      'Enter a justification.',
    ]) {
      expect(find.widgetWithText(TextFormField, error), findsOneWidget);
    }
  });
}
