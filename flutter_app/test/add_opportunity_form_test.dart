import 'package:alignflow/add_opportunity_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'opportunity_details_test.dart' show DetailApi, capture;

void main() {
  setUpAll(() async {
    await (FontLoader('Inter')
          ..addFont(rootBundle.load('assets/fonts/Inter.ttf')))
        .load();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });
  testWidgets('form fits web and phone and validates before saving',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    for (final width in [1000.0, 390.0]) {
      tester.view.physicalSize = Size(width, 1100);
      await tester.pumpWidget(RepaintBoundary(
          child: MaterialApp(
              home: Scaffold(
                  body: Builder(
                      builder: (context) => TextButton(
                          onPressed: () => showDialog<void>(
                              context: context,
                              barrierDismissible: false,
                              builder: (_) =>
                                  AddOpportunityDialog(api: DetailApi())),
                          child: const Text('Open')))))));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('Select state'), findsOneWidget);
      expect(find.text('Upload photo'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await capture(tester,
          width == 390 ? 'add-opportunity-phone' : 'add-opportunity-web');
      await tester.ensureVisible(find.text('Save opportunity'));
      await tester.tap(find.text('Save opportunity'));
      await tester.pumpAndSettle();
      expect(find.text('Enter the clinic name.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.enterText(find.byType(TextFormField).first, 'Test clinic');
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Discard this opportunity?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.byType(AddOpportunityDialog), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(find.byType(AddOpportunityDialog), findsNothing);
    }
  });
}
