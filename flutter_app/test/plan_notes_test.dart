import 'package:alignflow/plan_notes.dart';
import 'package:alignflow/plan_note_format.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Only admins and the assigned planner can edit reports', () {
    const assigned = {'id': 7};
    expect(canEditPlanReport('admin', 2, assigned), isTrue);
    expect(canEditPlanReport('planning', 7, assigned), isTrue);
    expect(canEditPlanReport('planning', 8, assigned), isFalse);
    expect(canEditPlanReport('planning', null, assigned), isFalse);
    expect(canEditPlanReport('clinic_admin', 7, assigned), isFalse);
  });

  test('Gmail markup includes section styles and escapes edited case details',
      () {
    final html = planNoteHtml(treatmentPlanNote(
        patient: 'A < B & C', doctor: '', clinic: '', quantities: null));
    expect(html, contains('A &lt; B &amp; C'));
    expect(html,
        contains('color:#073763;font-weight:bold;text-decoration:underline'));
    expect(html, contains('color:#274e13;font-weight:bold;font-style:italic'));
    expect(html, contains('color:#0000ff;font-weight:bold;font-style:italic'));
    expect(html, contains('<br>'));
    expect(html, contains('<a href="tel:9866300700"'));
    expect(html, contains('<a href="mailto:info@vclearaligners.com"'));
    expect(html, contains('<a href="https://www.vclearaligners.com"'));
  });

  test('Missing quantities stay blank while a recorded zero is retained', () {
    String note(Map quantities) => treatmentPlanNote(
        patient: '', doctor: '', clinic: '', quantities: quantities);

    final counts = {'upper_aligners': '0', 'lower_aligners': 4, 'templates': 2};
    expect(note(counts), contains('Upper aligners: 0    Upper templates: \n'));
    expect(note(counts), contains('Retainers: \nTotal trays: \n'));
    expect(note({...counts, 'retainers': 2}), contains('Total trays: 8\n'));
  });

  testWidgets('Copy for Gmail copies the edited multiline body',
      (tester) async {
    String? clipboard;
    final messenger = tester.binding.defaultBinaryMessenger;
    const channel = MethodChannel('alignflow/plan_notes');
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'copy');
      expect(call.arguments['html'], contains('text-decoration:underline'));
      expect(call.arguments['html'], contains('reviewed'));
      expect(call.arguments['html'], contains('<a href="tel:+919876543210"'));
      clipboard = call.arguments['text'];
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
      body: PlanNotesDialog(version: 2, initialText: 'Client name: Lee'),
    )));
    expect(find.text('Reports · V2'), findsOneWidget);
    const edited =
        'Client name: Lee\nRequirement: reviewed\nPhone: +91 98765 43210';
    await tester.enterText(find.byType(TextField), edited);
    await tester.tap(find.text('Copy for Gmail'));
    await tester.pumpAndSettle();
    expect(clipboard, edited);
    expect(find.text('Copied to clipboard.'), findsOneWidget);
  });

  testWidgets('Clinic admin report offers a TXT download', (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
      body: PlanNotesDialog(
          version: 2,
          initialText: 'Client name: Lee',
          download: true,
          editable: false),
    )));
    expect(find.text('Reports · V2'), findsOneWidget);
    expect(find.text('Download TXT'), findsOneWidget);
    expect(find.text('Copy for Gmail'), findsNothing);
    expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isTrue);
  });
}
