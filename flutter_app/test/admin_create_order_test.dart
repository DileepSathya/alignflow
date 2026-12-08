import 'package:alignflow/admin_workspace.dart';
import 'package:alignflow/api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _OrderApi extends Api {
  final listQueries = <Uri>[];
  Map<String, dynamic>? submitted;

  @override
  Future<Map<String, dynamic>> request(String method, String path,
      [Map<String, dynamic>? data]) async {
    final uri = Uri.parse(path);
    if (path == '/api/clinics') {
      return {
        'clinics': [
          {
            'id': 2,
            'clinic_name': 'Test clinic',
            'clinicians': [
              {'clinician_id': 3, 'name': 'Test clinician'}
            ]
          }
        ]
      };
    }
    if (uri.path == '/api/admin/overview') {
      return {'total_orders': submitted == null ? 0 : 1, 'review_pending': 12};
    }
    if (uri.path == '/api/orders' && method == 'GET') {
      listQueries.add(uri);
      return {'orders': [], 'total': 0};
    }
    if (path == '/api/orders' && method == 'POST') {
      submitted = data;
      return {
        'order': {'order_id': 'ORD-000001'}
      };
    }
    throw StateError('Unexpected request: $method $path');
  }
}

void main() {
  testWidgets('attention card opens the corresponding paginated queue',
      (tester) async {
    final api = _OrderApi();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: AdminOrdersView(api: api, userId: 7)),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Doctor reviews pending'));
    await tester.pumpAndSettle();
    final filters = api.listQueries.last.queryParameters;
    expect(filters, containsPair('admin_bucket', 'review_pending'));
    expect(filters, isNot(contains('oldest_first')));
    expect(filters, containsPair('page', '1'));
  });

  testWidgets('admin navigation scrolls on short screens', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1100, 420);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
        home: AdminWorkspace(
            api: _OrderApi(),
            user: const {'id': 7},
            onLogout: () {},
            initialSection: 'Planning')));
    await tester.pumpAndSettle();
    final menu = find.ancestor(
        of: find.text('Administrator'), matching: find.byType(ListView));
    await tester.drag(menu, const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(find.text('Performance').hitTestable(), findsOneWidget);
    expect(find.text('Log out').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('admin submission refreshes the overview and filtered list',
      (tester) async {
    final api = _OrderApi();
    int? count;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: AdminOrdersView(
                api: api,
                userId: 7,
                onOverviewChanged: (data) =>
                    count = data['total_orders'] as int))));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'previous patient');
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    final queriesBeforeCreation = api.listQueries.length;
    await tester.tap(find.text('Create order'));
    await tester.pumpAndSettle();
    expect(find.text('Scan Documents'), findsOneWidget);
    expect(find.text('Patient ID (optional)'), findsNothing);
    expect(find.textContaining('Could not load required files'), findsNothing);
    expect(
        tester
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Submit for planner review'))
            .onPressed,
        isNull);
    final fields = find.descendant(
        of: find.byType(Dialog), matching: find.byType(TextField));
    await tester.enterText(fields.at(0), 'Patient');
    await tester.enterText(fields.at(1), '9876543210');
    final clinician =
        find.widgetWithText(DropdownButtonFormField<int>, 'Doctor');
    await tester.ensureVisible(clinician);
    await tester.tap(clinician);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Test clinician').last);
    await tester.pumpAndSettle();
    await tester.enterText(fields.last, 'Case notes');
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(api.submitted!.containsKey('patient_id'), isFalse);
    expect(api.submitted?['clinic_id'], 2);
    expect(api.submitted?['clinician_id'], 3);
    expect(count, 1);
    expect(api.listQueries.length, queriesBeforeCreation + 1);
    expect(api.listQueries.last.queryParameters['q'], 'previous patient');
  });
}
