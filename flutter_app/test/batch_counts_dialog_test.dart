import 'package:alignflow/batch_counts_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shows remaining and overage while controlling approval', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () => showBatchCountsDialog(context, batchNumber: 1,
          available: const {'templates': 2, 'upper_aligners': 3,
            'lower_aligners': 2, 'retainers': 1}),
        child: const Text('Open'),
      ),
    ))));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('0', findRichText: true), findsNWidgets(4));
    expect(find.text('Remaining 2'), findsNWidgets(2));
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);

    await tester.enterText(find.byType(TextFormField).first, '1');
    await tester.pump();
    expect(find.text('Remaining 1'), findsNWidgets(2));
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNotNull);

    await tester.enterText(find.byType(TextFormField).first, '4');
    await tester.pump();
    expect(find.text('Exceeds by 2'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
  });
}
