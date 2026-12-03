import 'package:alignflow/api.dart';
import 'package:alignflow/orders_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _IssueApi extends Api {
  int reads = 0;
  bool firstResolved = false;
  bool secondResolved = false;
  bool batches = false;
  bool workflowReadOnly = false;
  int unread = 0;
  String? postedPath;
  Map<String, dynamic>? postedBody;
  String? reply;
  List<Map<String, dynamic>> orderDocuments = [];
  int scanVersion = 1;

  @override
  Future<Map<String, dynamic>> request(String method, String path,
      [Map<String, dynamic>? data]) async {
    if (method == 'GET') reads++;
    if (path.endsWith('/read')) {
      expect(data!['through_reply_id'], 'r1');
      unread = 0;
      return {'read_through': 1};
    }
    if (method == 'POST') {
      postedPath = path;
      postedBody = data;
      if (path.endsWith('/scan-versions')) {
        scanVersion++;
      } else {
        reply = data!['text'] as String;
      }
    }
    if (method == 'PATCH' && path == '/api/orders/ORD-1/documents/legacy/category') {
      orderDocuments.singleWhere((file) => file['id'] == 'legacy')['category'] =
          data!['category'];
    }
    return {
      if (path.endsWith('/issues')) 'issue_id': 'new',
      'order': {
        'workflow_read_only': workflowReadOnly,
        'scan_version': scanVersion,
        'scan_versions': [for (var v = 1; v <= scanVersion; v++) {'version': v}],
        'patient_name': 'Test patient', 'clinic': {}, 'history': [],
        'status': 'clinician_issues', 'comments': [],
        if (batches) ...{
          'current_batch': 2,
          'batches': [{'status': 'qc_approved'}, {'status': 'clinician_issues'}],
        },
        'issues': [
          {'id': 'a', 'number': 1, 'text': 'First issue', 'batch_number': 1, 'resolved_at': firstResolved ? 'done' : null},
          {'id': 'b', 'number': 2, 'text': 'Second issue', 'batch_number': 2,
            'resolved_at': secondResolved ? 'done' : null, 'unread': unread, 'replies': [
            {'id': 'r1', 'text': 'Check scan', 'by': 'Planner'},
            if (reply != null) {'text': reply, 'by': 'Reviewer'}
          ]},
        ],
        'documents': [
          ...orderDocuments,
          if (reads > 1) {'id': 'pdf', 'issue_id': 'a', 'name': 'Scan.pdf'},
        ],
      },
    };
  }
}

void main() {
  testWidgets('production can inspect an early order in read-only mode', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1000, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _IssueApi()..workflowReadOnly = true;
    await tester.pumpWidget(MaterialApp(home: OrderDetailPage(
        api: api, orderId: 'ORD-1', role: 'production', openIssues: true)));
    await tester.pumpAndSettle();
    expect(find.text('Issue #1 · Open'), findsOneWidget);
    expect(find.text('Raise issue'), findsNothing);
    await tester.tap(find.text('Scan Documents (0)'));
    await tester.pumpAndSettle();
    expect(find.text('No documents in V1.'), findsOneWidget);
    expect(find.text('Create new version'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  for (final role in ['clinician', 'production']) {
    testWidgets('$role raises an issue with the correct routing', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1000, 2400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final api = _IssueApi();
      await tester.pumpWidget(MaterialApp(home: OrderDetailPage(
          api: api, orderId: 'ORD-1', role: role, openIssues: true)));
      await tester.pumpAndSettle();
      if (role == 'production') {
        await tester.tap(find.byType(DropdownButton<String>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Marketing').last);
        await tester.pumpAndSettle();
      } else {
        expect(find.text('Assign issue to'), findsNothing);
      }
      await tester.enterText(find.widgetWithText(TextField, 'Describe the issue'), 'Check instructions');
      await tester.tap(find.text('Raise issue'));
      await tester.pumpAndSettle();
      expect(api.postedPath, '/api/orders/ORD-1/issues');
      expect(api.postedBody, {'text': 'Check instructions', if (role == 'production') 'raised_to': 'marketing'});
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('document panels show separate counts and admins can classify legacy files', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1000, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _IssueApi()
      ..orderDocuments = [
        {'id': 'scan', 'name': 'Upper.stl', 'category': 'scan'},
        {'id': 'plan', 'name': 'Treatment.pdf', 'category': 'plan'},
        {'id': 'legacy', 'name': 'Earlier.pdf'},
        {'id': 'issue', 'name': 'Screenshot.png', 'issue_id': 'a'},
      ];
    await tester.pumpWidget(MaterialApp(
      home: OrderDetailPage(api: api, orderId: 'ORD-1', role: 'admin'),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Scan Documents (2)'));
    await tester.tap(find.text('Plan Documents (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Create new version'), findsOneWidget);
    expect(find.text('Upload documents'), findsOneWidget);
    expect(find.text('Add plan documents'), findsOneWidget);
    expect(find.textContaining('Needs classification'), findsOneWidget);
    expect(find.text('Screenshot.png'), findsNothing);
    await tester.tap(find.byTooltip('Classify document'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Assign to Plan Documents'));
    await tester.pumpAndSettle();
    expect(find.text('Scan Documents (1)'), findsOneWidget);
    expect(find.text('Plan Documents (2)'), findsOneWidget);
    expect(find.textContaining('Needs classification'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('scan versions default to latest, browse history and create empty version', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1000, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _IssueApi()
      ..scanVersion = 2
      ..orderDocuments = [
        {'id': 'old', 'name': 'Old.stl', 'category': 'scan', 'scan_version': 1},
        {'id': 'new', 'name': 'New.stl', 'category': 'scan', 'scan_version': 2},
      ];
    await tester.pumpWidget(MaterialApp(home: OrderDetailPage(api: api, orderId: 'ORD-1', role: 'admin')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Scan Documents (1)'));
    await tester.pumpAndSettle();
    expect(find.text('New.stl'), findsOneWidget);
    expect(find.text('Old.stl'), findsNothing);
    await tester.tap(find.byType(DropdownButton<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('V1').last);
    await tester.pumpAndSettle();
    expect(find.text('Old.stl'), findsOneWidget);
    expect(find.text('New.stl'), findsNothing);
    expect(find.text('Upload documents'), findsNothing);
    await tester.tap(find.text('Create new version'));
    await tester.pumpAndSettle();
    expect(api.postedPath, '/api/orders/ORD-1/scan-versions');
    expect(find.text('V3 (Latest)'), findsOneWidget);
    expect(find.text('No documents in V3.'), findsOneWidget);
    expect(find.text('Upload documents'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('opening issues refreshes attachments and replies target the selected issue', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1000, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _IssueApi();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(MaterialApp(home: OrderDetailPage(api: api, orderId: 'ORD-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Issues (2)'));
    await tester.pumpAndSettle();
    expect(find.text('Scan.pdf'), findsNothing);
    expect(find.text('Conversations'), findsNothing);
    await tester.tap(find.text('Issue #1 · Open'));
    await tester.tap(find.text('Issue #2 · Open'));
    await tester.pumpAndSettle();
    expect(find.text('Scan.pdf'), findsOneWidget);
    expect(find.text('1 unread'), findsNothing);
    api.unread = 1;
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(find.text('1 unread'), findsNWidgets(2));
    expect(find.text('Post reply'), findsNothing);
    await tester.tap(find.text('Conversations').last);
    await tester.pumpAndSettle();
    expect(find.text('1 unread'), findsNothing);
    expect(find.text('Attachments (0)'), findsNothing);
    await tester.enterText(find.widgetWithText(TextField, 'Reply to this issue'), 'Review complete');
    await tester.pump();
    await tester.tap(find.text('Post reply').last);
    await tester.pumpAndSettle();
    expect(api.postedPath, '/api/orders/ORD-1/issues/b/replies');
    expect(find.text('Conversations'), findsNWidgets(2));
    await tester.tap(find.text('Conversations').last);
    await tester.pumpAndSettle();
    expect(find.text('Review complete'), findsNothing);
    expect(find.text('Post reply'), findsNothing);
    await tester.tap(find.text('Conversations').last);
    await tester.pumpAndSettle();
    expect(find.text('Review complete'), findsOneWidget);

    api.firstResolved = true;
    api.batches = true;
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(find.text('Issue #2 · Open'), findsOneWidget);
    expect(find.text('Issue #1 · Resolved'), findsNothing);
    await tester.tap(find.textContaining('Batch 1/2'));
    await tester.pumpAndSettle();
    expect(find.text('Issue #1 · Resolved'), findsOneWidget);
    expect(find.text('Issue #2 · Open'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('only the single open issue expands and resolved threads are read-only', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1000, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _IssueApi()..firstResolved = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(MaterialApp(home: OrderDetailPage(api: api, orderId: 'ORD-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Issues (2)'));
    await tester.pumpAndSettle();
    expect(find.text('First issue'), findsNothing);
    expect(find.text('Second issue'), findsOneWidget);
    api.secondResolved = true;
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(find.text('Conversations'), findsNothing);
    await tester.tap(find.text('Issue #2 · Resolved'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Conversations'));
    await tester.pumpAndSettle();
    expect(find.text('Check scan'), findsOneWidget);
    expect(find.text('Post reply'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
