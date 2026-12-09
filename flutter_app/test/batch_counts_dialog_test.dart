import 'package:alignflow/batch_counts_dialog.dart';
import 'package:alignflow/batch_allocation.dart';
import 'package:alignflow/orders_page.dart' show formatBatchCounts;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('saved ranges follow each arch independently across four batches', () {
    final batches = [
      for (final (upper, lower) in [(10, 8), (6, 0), (6, 4), (0, 6)])
        {
          'quantities': {
            'upper_aligners': upper,
            'lower_aligners': lower,
            'templates': 0,
            'retainers': 0
          }
        },
    ];
    final offsets = batchOffsets(batches);
    final expected = [
      'Upper 10 (U1–U10)  |  Lower 8 (L1–L8)',
      'Upper 6 (U11–U16)  |  Lower 0',
      'Upper 6 (U17–U22)  |  Lower 4 (L9–L12)',
      'Upper 0  |  Lower 6 (L13–L18)',
    ];
    for (var i = 0; i < batches.length; i++) {
      expect(formatBatchCounts(batches[i]['quantities'], offsets[i]),
          'Templates 0  |  ${expected[i]}  |  Retainers 0');
    }
  });
  testWidgets('shows remaining and overage while controlling approval',
      (tester) async {
    tester.view.resetPhysicalSize();
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
      builder: (context) => TextButton(
        onPressed: () => showBatchCountsDialog(context,
            batchNumber: 1,
            allocated: batchOffsets([]).first,
            available: const {
              'templates': 2,
              'upper_aligners': 3,
              'lower_aligners': 2,
              'retainers': 1
            }),
        child: const Text('Open'),
      ),
    ))));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('0', findRichText: true), findsNWidgets(4));
    expect(find.text('Remaining 2'), findsNWidgets(2));
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull);

    await tester.enterText(find.byType(TextFormField).first, '1');
    await tester.pump();
    expect(find.text('Remaining 1'), findsNWidgets(2));
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNotNull);

    await tester.enterText(find.byType(TextFormField).first, '4');
    await tester.pump();
    expect(find.text('Exceeds by 2 · 2 available'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull);
  });

  testWidgets('later batch previews edits and discards cancelled counts',
      (tester) async {
    tester.view.resetPhysicalSize();
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final allocated = {'upper_aligners': 10, 'lower_aligners': 8};
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => TextButton(
                onPressed: () => showBatchCountsDialog(context,
                        batchNumber: 2,
                        allocated: allocated,
                        available: const {
                          'upper_aligners': 12,
                          'lower_aligners': 10
                        }),
                child: const Text('Open')))));
    for (var attempt = 0; attempt < 2; attempt++) {
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), '6');
      await tester.enterText(fields.at(1), '4');
      await tester.pump();
      expect(find.text('U11–U16 · Remaining 6'), findsOneWidget);
      expect(find.text('L9–L12 · Remaining 6'), findsOneWidget);
      await tester.enterText(fields.at(1), '11');
      await tester.pumpAndSettle();
      expect(find.text('Exceeds by 1 · 10 available'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
          isNull);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
    }
  });
}
