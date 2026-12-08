import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:alignflow/plan_counts.dart';
import 'package:alignflow/document_section_widgets.dart';

void main() {
  testWidgets('Collapsed document headers align with surrounding section rows',
      (tester) async {
    const key = ValueKey('document-section');
    const adjacentKey = ValueKey('adjacent-section');
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SizedBox(
                width: 780,
                child: Column(children: [
                  const Padding(
                      key: adjacentKey,
                      padding: EdgeInsets.all(16),
                      child: Row(children: [
                        Icon(Icons.person_outline, size: 20),
                        SizedBox(width: 12),
                        Expanded(child: Text('Patient & Casenotes')),
                        Icon(Icons.keyboard_arrow_down, size: 24)
                      ])),
                  DocumentSection(
                      key: key,
                      title: 'Scan documents',
                      latestVersion: 3,
                      collapsed: true,
                      onToggle: () {},
                      child: const Text('Hidden content')),
                ])))));
    expect(tester.getSize(find.byKey(key)),
        tester.getSize(find.byKey(adjacentKey)));
    expect(tester.getTopLeft(find.text('Scan documents')).dx,
        tester.getTopLeft(find.text('Patient & Casenotes')).dx);
    expect(tester.takeException(), isNull);
  });

  for (final width in [390.0, 719.0, 720.0, 880.0]) {
    testWidgets('Quantity layout at $width and minimum zero', (tester) async {
      tester.view.physicalSize = Size(width, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      Map<String, String>? saved;
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: SingleChildScrollView(
                  child: DocumentSection(
                      title: 'Plan',
                      latestVersion: 0,
                      collapsed: false,
                      onToggle: () {},
                      child: PlanCounts(
                          quantities: const {
                            'upper_templates': 0,
                            'lower_templates': 1,
                            'upper_aligners': 12,
                            'lower_aligners': 12,
                            'retainers': 1
                          },
                          editable: true,
                          busy: false,
                          onChanged: (v) => saved = v))))));
      expect(tester.takeException(), isNull);
      final minus = tester.widget<IconButton>(find.byWidgetPredicate(
          (w) => w is IconButton && w.tooltip == 'Decrease Upper templates'));
      expect(minus.onPressed, isNull);
      await tester.tap(find.byTooltip('Increase Upper templates'));
      await tester.pump();
      expect(saved?['upper_templates'], '1');
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('Collapsed section hides its contents', (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: DocumentSection(
                title: 'Scan documents',
                latestVersion: 2,
                collapsed: true,
                onToggle: () {},
                child: const Text('file contents')))));
    expect(find.text('file contents'), findsNothing);
    expect(find.text('Latest: V2'), findsOneWidget);
  });
}
