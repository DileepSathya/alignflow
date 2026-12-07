import 'dart:async';

import 'package:alignflow/api.dart';
import 'package:alignflow/orders_page.dart';
import 'package:alignflow/plan_counts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _PlanApi extends Api {
  final saving = Completer<void>();
  Map<String, dynamic>? counts;
  bool submitted = false;

  @override
  Future<Map<String, dynamic>> request(String method, String path,
      [Map<String, dynamic>? data]) async {
    if (path.endsWith('/planners')) return {'users': []};
    if (method == 'PUT') {
      expect(path, '/api/orders/ORD-1/plan-versions/1/quantities');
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
        'issues': [],
        'documents': [],
        'status': submitted ? 'plan_completed' : 'planning_in_progress',
        'assigned_planner': {'id': 1, 'name': 'Planner'},
        'planner_assignment_open': true,
        'plan_version': 1,
        'plan_versions': [
          {'version': 1, 'quantities': counts}
        ],
      },
    };
  }
}

void main() {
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
