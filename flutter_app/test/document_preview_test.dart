import 'dart:async';
import 'dart:typed_data';
import 'package:alignflow/document_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Unknown formats retain download fallback', (tester) async {
    var downloaded = false;
    await tester.pumpWidget(MaterialApp(
        home: DocumentPreview(
            name: 'scan.stl',
            load: () async => Uint8List(0),
            onDownload: () => downloaded = true)));
    await tester.pumpAndSettle();
    expect(find.text('Download this file to open it in a compatible viewer.'),
        findsOneWidget);
    await tester.tap(find.byTooltip('Download file'));
    expect(downloaded, isTrue);
  });
  testWidgets('Authenticated fetch failure offers download', (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: DocumentPreview(
            name: 'scan.png',
            load: () async => throw Exception('Denied'),
            onDownload: () {})));
    await tester.pumpAndSettle();
    expect(find.textContaining('Preview unavailable.'), findsOneWidget);
  });
  testWidgets('Closing before fetch finishes is safe', (tester) async {
    final pending = Completer<Uint8List>();
    await tester.pumpWidget(MaterialApp(
        home: DocumentPreview(
            name: 'scan.png', load: () => pending.future, onDownload: () {})));
    await tester.pumpWidget(const SizedBox());
    pending.complete(Uint8List(0));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
