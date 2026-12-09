import 'dart:async';
import 'package:alignflow/batch_counts_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> open(WidgetTester t,
      {bool phone = false,
      double scale = 1,
      Future<void> Function(Map<String, int>)? save}) async {
    t.view.physicalSize = Size(phone ? 390 : 1200, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(MaterialApp(
        home: Builder(
            builder: (c) => MediaQuery(
                data: MediaQuery.of(c)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: Builder(
                    builder: (c) => Scaffold(
                        body: TextButton(
                            child: const Text('Open'),
                            onPressed: () => showBatchCountsDialog(c,
                                batchNumber: 2,
                                available: const {
                                  'templates': 2,
                                  'upper_aligners': 12,
                                  'lower_aligners': 10
                                },
                                allocated: const {
                                  'upper_aligners': 10,
                                  'lower_aligners': 8
                                },
                                onSubmit: save))))))));
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
  }

  testWidgets('Escape preserves edits until discard is confirmed', (t) async {
    await open(t);
    await t.enterText(find.byType(TextFormField).first, '1');
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.text('Discard quantities?'), findsOneWidget);
    await t.tap(find.text('Keep editing'));
    await t.pumpAndSettle();
    expect(find.text('1', findRichText: true), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    await t.tap(find.text('Discard'));
    await t.pumpAndSettle();
    expect(find.text('Batch 2 quantities'), findsNothing);
  });
  testWidgets('failure retains values and retry submits once while busy',
      (t) async {
    var calls = 0;
    final completion = Completer<void>();
    await open(t, save: (_) async {
      calls++;
      if (calls == 1) throw Exception();
      await completion.future;
    });
    await t.enterText(find.byType(TextFormField).first, '1');
    await t.pump();
    await t.tap(find.text('Request batch'));
    await t.pumpAndSettle();
    expect(find.text('Could not save this batch. Please try again.'),
        findsOneWidget);
    await t.tap(find.text('Request batch'));
    await t.pump();
    expect(calls, 2);
    expect(t.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    completion.complete();
    await t.pumpAndSettle();
    expect(find.text('Batch 2 quantities'), findsNothing);
  });
  testWidgets('phone sheet supports large text without overflow', (t) async {
    await open(t, phone: true, scale: 2);
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('Templates (combined)'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
