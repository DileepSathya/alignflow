import 'package:alignflow/api.dart';
import 'package:alignflow/scanner_checklist.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class ReviewApi extends Api {
  final calls = <Map<String, dynamic>>[];
  @override
  Future<Map<String, dynamic>> request(String method, String path,
      [Map<String, dynamic>? body]) async {
    calls.add({'method': method, 'path': path, 'body': body});
    return {};
  }
}

void main() {
  final scan = {'id': 'scan', 'name': 'upper.stl', 'category': 'scan'};
  late ReviewApi api;
  Future<void> show(WidgetTester tester,
      {String role = 'scanner',
      String status = 'scanner_review',
      List? documents,
      Map? missing,
      bool canPrepare = true}) async {
    api = ReviewApi();
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
      child: ScannerChecklist(
          api: api,
          role: role,
          onChanged: () async {},
          order: {
            'order_id': 'ORD-1',
            'status': status,
            'review_revision': 3,
            'documents': [...?documents, {'id': 'xray', 'name': 'xray.jpg', 'category': 'xray'}, {'id': 'photo', 'name': 'photo.jpg', 'category': 'photograph'}],
            'missing_request': missing,
            'can_prepare_documents': canPrepare,
            'checklist': [
              {
                'label': 'Old requirement',
                'text': 'Keep these instructions',
                'mandatory': true,
                'document_ids': []
              }
            ],
          }),
    ))));
  }

  FilledButton submit(WidgetTester tester) => tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Submit for planner review'));

  testWidgets(
      'submission requires a Scan Document and no mapping controls remain',
      (tester) async {
    await show(tester, documents: [
      {'id': 'plan', 'name': 'plan.pdf', 'category': 'plan'}
    ]);
    expect(submit(tester).onPressed, isNull);
    expect(find.textContaining('Select files'), findsNothing);
    expect(find.textContaining('Mandatory files'), findsNothing);
    expect(
        find.text('Old requirement: Keep these instructions'), findsOneWidget);
  });

  testWidgets('unmapped scan submits directly for each preparer role',
      (tester) async {
    for (final role in [
      'scanner',
      'marketing',
      'clinician',
      'clinic_admin',
      'admin'
    ]) {
      await show(tester, role: role, documents: [scan]);
      expect(submit(tester).onPressed, isNotNull);
      await tester.tap(find.text('Submit for planner review'));
      await tester.pumpAndSettle();
      expect(
          api.calls.single['path'], '/api/orders/ORD-1/document-review/submit');
    }
  });

  testWidgets('unassigned clinician cannot submit', (tester) async {
    await show(tester, role: 'clinician', documents: [scan], canPrepare: false);
    expect(find.text('Submit for planner review'), findsNothing);
  });

  testWidgets('corrections require a new Scan Document', (tester) async {
    final request = {
      'scan_document_ids': ['scan'],
      'items': [],
      'by': 'Planner',
      'note': 'Add lower arch'
    };
    await show(tester,
        status: 'scanner_missing', documents: [scan], missing: request);
    expect(submit(tester).onPressed, isNull);
    await show(tester,
        status: 'scanner_missing',
        documents: [
          scan,
          {'id': 'new', 'name': 'lower.stl', 'category': 'scan'}
        ],
        missing: request);
    expect(submit(tester).onPressed, isNotNull);
  });

  testWidgets('planner can request missing documents without selecting a file',
      (tester) async {
    await show(tester,
        role: 'planning', status: 'planner_document_review', documents: [scan]);
    await tester.tap(find.text('Raise issues'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Upload lower arch');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(api.calls.single['body'],
        {'document_ids': [], 'note': 'Upload lower arch', 'revision': 3});
  });

  testWidgets('planner flags actual uploaded documents', (tester) async {
    await show(tester,
        role: 'planning', status: 'planner_document_review', documents: [scan]);
    await tester.tap(find.text('upper.stl'));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Approve documents'))
            .onPressed,
        isNull);
    await tester.tap(find.text('Raise issues'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Replace this scan');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(api.calls.single['body']['document_ids'], ['scan']);
  });
}
