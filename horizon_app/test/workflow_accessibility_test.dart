import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horizon_app/services/horizon_service.dart';
import 'package:horizon_app/theme.dart';
import 'package:horizon_app/widgets/booking_form_dialog.dart';
import 'package:horizon_app/widgets/quantity_stepper.dart';

void main() {
  testWidgets('quantity controls have named 48 pixel targets', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(lightPalette),
        home: Scaffold(
          body: Center(
            child: QuantityStepper(
              label: 'return quantity for Bolt kit',
              quantity: 1,
              onDecrease: () {},
              onIncrease: () {},
            ),
          ),
        ),
      ),
    );

    expect(
      find.byTooltip('Increase return quantity for Bolt kit'),
      findsOneWidget,
    );
    expect(
      find.byTooltip('Decrease return quantity for Bolt kit'),
      findsOneWidget,
    );
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    semantics.dispose();
  });

  testWidgets('booking conflict keeps the form usable at 200% text size', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final attempts = <(DateTime, DateTime, String)>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(lightPalette),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(2)),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => BookingFormDialog(
                  equipmentName: 'Test - Bench drill',
                  onBook: (start, end, purpose) async {
                    attempts.add((start, end, purpose));
                    if (attempts.length == 1) {
                      throw HorizonError(
                        'That slot overlaps an existing booking.',
                      );
                    }
                  },
                ),
              ),
              child: const Text('Open booking'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open booking'));
    await tester.pumpAndSettle();
    final purpose = find.byType(TextField);
    await tester.ensureVisible(purpose);
    await tester.enterText(purpose, 'Preview conflict test');
    await tester.tap(find.text('Book slot'));
    await tester.pumpAndSettle();
    expect(
      find.text('That slot overlaps an existing booking.'),
      findsOneWidget,
    );
    expect(find.text('Preview conflict test'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Book slot'));
    await tester.pumpAndSettle();
    expect(find.text('Book a slot'), findsNothing);
    expect(attempts, hasLength(2));
    expect(attempts.first, attempts.last);
    expect(attempts.last.$3, 'Preview conflict test');
  });
}
