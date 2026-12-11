import 'dart:typed_data';
import 'package:cross_file/cross_file.dart';
import 'package:file_picker/file_picker.dart';
import 'package:alignflow/document_section_widgets.dart';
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
      expect(path,
          '/api/orders/ORD-1/plan-versions/${openIssue ? 2 : 1}/quantities');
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
            {
              'id': 'issue-1',
              'number': 1,
              'text': 'Revise plan',
              'by': 'Reviewer',
              'raised_to': 'planning',
              'resolved_at': null,
              'at': '2026-12-07T10:00:00Z',
              'replies': []
            }
        ],
        'documents': [],
        'status': submitted
            ? 'plan_completed'
            : openIssue
                ? 'issue_raised'
                : 'planning_in_progress',
        'assigned_planner': {'id': 1, 'name': 'Planner'},
        'planner_assignment_open': true,
        'plan_version': openIssue ? 2 : 1,
        'plan_versions': [
          if (openIssue) {'version': 1, 'created_at': '2026-12-07T09:00:00Z'},
          {
            'version': openIssue ? 2 : 1,
            'created_at': openIssue
                ? versionAfterIssue
                    ? '2026-12-07T10:01:00Z'
                    : '2026-12-07T09:59:00Z'
                : '2026-12-07T09:00:00Z',
            'quantities': counts
          }
        ],
      },
    };
  }
}

class _UploadApi extends _PlanApi {
  final uploaded = <String>[];
  final versions = <int?>[];
  bool fail = true;
  @override
  Future<Map<String, dynamic>> uploadOrderFile(
      String orderId, PlatformFile file,
      {String? checklistId,
      String? issueId,
      String? category,
      int? scanVersion,
      int? planVersion,
      int? imageVersion}) async {
    versions.add(planVersion);
    if (file.name == 'second.png' && fail) {
      fail = false;
      throw ApiException('Temporary failure');
    }
    uploaded.add(file.name);
    return request('GET', '/api/orders/$orderId');
  }
}

class _DeleteApi extends _PlanApi {
  bool deleted = false;
  @override
  Future<Map<String, dynamic>> request(String method, String path,
      [Map<String, dynamic>? data]) async {
    if (method == 'DELETE') {
      deleted = true;
      return {};
    }
    final result = await super.request(method, path, data);
    if (result['order'] != null)
      result['order']['documents'] = [
        if (!deleted)
          {
            'id': 'doc-1',
            'name': 'plan.png',
            'category': 'plan',
            'plan_version': 1,
            'role': 'planning',
            'by': 'Planner'
          }
      ];
    return result;
  }
}

void main() {
  testWidgets('Attachment deletion requires explicit confirmation',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1100, 2600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _DeleteApi();
    await tester.pumpWidget(MaterialApp(
        home: OrderDetailPage(
            api: api, orderId: 'ORD-1', role: 'planning', userId: 1)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plan'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    expect(api.deleted, isFalse);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(api.deleted, isFalse);
    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(api.deleted, isTrue);
    expect(find.text('plan.png'), findsNothing);
  });

  testWidgets('Dropped batch retries only failed files on its original version',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1100, 2600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _UploadApi();
    await tester.pumpWidget(MaterialApp(
        home: OrderDetailPage(
            api: api, orderId: 'ORD-1', role: 'planning', userId: 1)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plan'));
    await tester.pumpAndSettle();
    final area = tester.widget<UploadDropArea>(find.byType(UploadDropArea));
    area.onDrop!([
      XFile.fromData(Uint8List.fromList([1]),
          name: 'first.png', path: 'first.png'),
      XFile.fromData(Uint8List.fromList([2]),
          name: 'second.png', path: 'second.png')
    ]);
    await tester.pumpAndSettle();
    expect(api.uploaded, ['first.png']);
    await tester.tap(find.text('Retry 1 remaining file(s)'));
    await tester.pumpAndSettle();
    expect(api.uploaded, ['first.png', 'second.png']);
    expect(api.versions, [1, 1, 1]);
    await tester.pump(const Duration(seconds: 6));
  });

  for (final versionAfterIssue in [true, false]) {
    testWidgets(
        'Open planning issue counts editable in new version = $versionAfterIssue',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1100, 2600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final api =
          _PlanApi(openIssue: true, versionAfterIssue: versionAfterIssue);
      await tester.pumpWidget(MaterialApp(
          home: OrderDetailPage(
        api: api,
        orderId: 'ORD-1',
        role: 'planning',
        userId: 1,
      )));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Plan'));
      await tester.pumpAndSettle();
      final field = tester.widget<EditableText>(find
          .descendant(
              of: find.byType(PlanCounts), matching: find.byType(EditableText))
          .first);
      expect(field.readOnly, !versionAfterIssue);
      if (versionAfterIssue) {
        final fields = find.descendant(
            of: find.byType(PlanCounts), matching: find.byType(TextFormField));
        for (var i = 0; i < 5; i++) {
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
      await tester.tap(find.text('Plan'));
      await tester.pumpAndSettle();
      expect(
          find.widgetWithText(OutlinedButton, 'Upload video'), findsOneWidget);
      const labels = ['Upper templates', 'Lower templates',
        'Upper aligners', 'Lower aligners', 'Retainers'];
      for (var i = 0; i < labels.length; i++) {
        final field = find.descendant(
            of: find.ancestor(of: find.text(labels[i]),
                matching: find.byType(Column)).first,
            matching: find.byType(TextFormField));
        await tester.enterText(field, i.toString());
      }
      if (immediate) {
        await tester.tap(find.text('Submit plan'));
      } else {
        await tester.pump(const Duration(seconds: 1));
      }
      await tester.pump();
      expect(api.counts, {
        'upper_templates': 0,
        'lower_templates': 1,
        'upper_aligners': 2,
        'lower_aligners': 3,
        'retainers': 4,
      });
      expect(api.submitted, isFalse);
      api.saving.complete();
      await tester.pumpAndSettle();
      expect(api.submitted, immediate);
    });
  }
}
