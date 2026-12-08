import 'package:alignflow/orders_page.dart';
import 'package:alignflow/api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final width in [390.0, 600.0, 800.0, 1200.0]) {
    testWidgets('Create order validates and preserves entries at $width',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
          home: Builder(
              builder: (context) => Scaffold(
                  body: TextButton(
                      onPressed: () => showDialog(
                          context: context,
                          builder: (_) =>
                              CreateOrderDialog(api: Api(), clinics: const [
                                {
                                  'id': 1,
                                  'clinic_name': 'Clinic',
                                  'clinicians': [
                                    {'clinician_id': 2, 'name': 'Doctor'}
                                  ]
                                }
                              ])),
                      child: const Text('Open'))))));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(width < 600 ? 'Next' : 'Submit'));
      await tester.pumpAndSettle();
      expect(find.text('Enter the patient name'), findsOneWidget);
      final name = find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.labelText == 'Patient name');
      await tester.ensureVisible(name);
      await tester.enterText(name, 'Retained patient');
      if (width < 600) {
        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();
        expect(find.text('Case files'), findsOneWidget);
        await tester.tap(find.byIcon(Icons.arrow_back));
        await tester.pumpAndSettle();
        expect(find.text('Retained patient'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
