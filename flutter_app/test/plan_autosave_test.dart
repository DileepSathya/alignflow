import 'dart:async';

import 'package:alignflow/api.dart';
import 'package:alignflow/orders_page.dart';
import 'package:alignflow/plan_counts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _PlanApi extends Api {
  _PlanApi({this.openIssue = false, this.versionAfterIssue = true});
  final bool openIssue;
  final bool versionAfterIssue;
  final saving = Completer<void>();
  Map<String, dynamic>? counts;
  bool submitted = false;

  @override
  Future<Map<String, dynamic>> request(String method, String path,
      [Map<String, dynamic>? data]) async {
    if (path.endsWith('/planners')) return {'users': []};
    if (method == 'PUT') {
      expect(path, '/api/orders/ORD-1/plan-versions/${openIssue ? 2 : 1}/quantities');
      counts = data;
      await saving.future;
    } else if (method == 'POST') {
      expect(path, '/api/orders/ORD-1/status');
      expect(saving.isCompleted, isTrue);
      submitted = true;
    }
    return {
      'order': {
        'patient_name': 'Test patient',
        'clinic': {},
        'history': [],
        'comments': [],
        'issues': [
          if (openIssue)
            {'id': 'issue-1', 'number': 1, 'text': 'Revise plan',
             'by': 'Reviewer', 'raised_to': 'planning',
             'resolved_at': null, 'at': '2026-12-07T10:00:00Z',
             'replies': []}
        ],
        'documents': [],
        'status': submitted ? 'plan_completed' : openIssue ? 'issue_raised' : 'planning_in_progress',
        'assigned_planner': {'id': 1, 'name': 'Planner'},
        'planner_assignment_open': true,
        'plan_version': openIssue ? 2 : 1,
        'plan_versions': [
          if (openIssue) {'version': 1, 'created_at': '2026-12-07T09:00:00Z'},
          {'version': openIssue ? 2 : 1,
           'created_at': openIssue
               ? versionAfterIssue ? '2026-12-07T10:01:00Z' : '2026-12-07T09:59:00Z'
               : '2026-12-07T09:00:00Z',
           'quantities': counts}
        ],
      },
    };
  }
}

void main() {
  for (final versionAfterIssue in [true, false]) {
    testWidgets('Open planning issue counts editable in new version = $versionAfterIssue',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1100, 2600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final api = _PlanApi(openIssue: true, versionAfterIssue: versionAfterIssue);
      await tester.pumpWidget(MaterialApp(home: OrderDetailPage(
        api: api, orderId: 'ORD-1', role: 'planning', userId: 1,
      )));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Plan (0)'));
      await tester.pumpAndSettle();
      final field = tester.widget<EditableText>(find.descendant(
        of: find.byType(PlanCounts), matching: find.byType(EditableText)).first);
      expect(field.readOnly, !versionAfterIssue);
      if (versionAfterIssue) {
        final fields = find.descendant(of: find.byType(PlanCounts),
            matching: find.byType(TextFormField));
        for (var i = 0; i < 4; i++) {
          await tester.enterText(fields.at(i), i.toString());
        }
        await tester.pump(const Duration(seconds: 1));
        expect(api.counts, isNotNull);
        api.saving.complete();
        await tester.pumpAndSettle();
      }
    });
  }
  for (final immediate in [true, false]) {
    testWidgets('Plan autosave with immediate submit = $immediate',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1100, 2600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final api = _PlanApi();
      await tester.pumpWidget(MaterialApp(
          home: OrderDetailPage(
        api: api,
        orderId: 'ORD-1',
        role: 'planning',
        userId: 1,
      )));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Plan (0)'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(OutlinedButton, 'Upload video'), findsOneWidget);
      final fields = find.descendant(
          of: find.byType(PlanCounts), matching: find.byType(TextFormField));
      for (var i = 0; i < 4; i++) {
        await tester.enterText(fields.at(i), i.toString());
      }
      if (immediate) {
        await tester.tap(find.text('Submit plan'));
      } else {
        await tester.pump(const Duration(seconds: 1));
      }
      await tester.pump();
      expect(api.counts, {
        'templates': 0,
        'upper_aligners': 1,
        'lower_aligners': 2,
        'retainers': 3,
      });
      expect(api.submitted, isFalse);
      api.saving.complete();
      await tester.pumpAndSettle();
      expect(api.submitted, immediate);
    });
  }
}
