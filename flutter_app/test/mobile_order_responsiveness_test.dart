import 'dart:async';

import 'package:alignflow/api.dart';
import 'package:alignflow/dropped_document.dart';
import 'package:alignflow/orders_page.dart';
import 'package:cross_file/cross_file.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Picker extends FilePickerPlatform {
  List<PlatformFile> files = [];
  @override
  Future<List<PlatformFile>> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async =>
      files;
}

class _Api extends Api {
  final versions = {'scan': 0, 'xray': 0, 'photograph': 0};
  final documents = <Map<String, dynamic>>[];
  final issues = <Map<String, dynamic>>[];
  final comments = <Map<String, dynamic>>[];
  Completer<void>? pending;
  int writes = 0;
  int reads = 0;
  bool fail = false;

  Map<String, dynamic> result() => {
        'order': {
          'patient_name': 'Mobile patient',
          'clinic': {},
          'history': [],
          'status': 'scanner_review',
          'can_prepare_documents': true,
          'documents': List.of(documents),
          'issues': List.of(issues),
          'comments': List.of(comments),
          for (final category in versions.keys) ...{
            '${category}_version': versions[category],
            '${category}_versions': [
              for (var v = 1; v <= versions[category]!; v++) {'version': v},
            ],
          },
        },
      };

  @override
  Future<Map<String, dynamic>> request(String method, String path,
      [Map<String, dynamic>? data]) async {
    if (path.endsWith('/planners')) return {'users': []};
    if (method == 'GET') {
      reads++;
      return result();
    }
    writes++;
    await pending?.future;
    if (fail) throw ApiException('Please retry this operation.');
    for (final category in versions.keys) {
      if (path.endsWith('/$category-versions'))
        versions[category] = versions[category]! + 1;
    }
    if (path.endsWith('/issues')) {
      issues.add({
        'id': 'issue-${issues.length}',
        'number': issues.length + 1,
        'text': data!['text'],
        'by': 'Marketing',
        'raised_to': data['raised_to'],
        'resolved_at': null,
        'replies': []
      });
      return {...result(), 'issue_id': issues.last['id']};
    }
    if (path.endsWith('/comments')) {
      comments.add({'text': data!['text'], 'by': 'Marketing', 'at': 'Now'});
    }
    return result();
  }

  @override
  Future<Map<String, dynamic>> uploadOrderFile(
      String orderId, PlatformFile file,
      {String? checklistId,
      String? issueId,
      String? category,
      int? scanVersion,
      int? planVersion,
      int? imageVersion}) async {
    writes++;
    await pending?.future;
    if (fail) throw ApiException('Please retry this upload.');
    documents.add({
      'id': 'file-${documents.length}',
      'name': file.name,
      'category': category,
      'issue_id': issueId,
      'by': 'Marketing',
      'role': 'marketing',
      if (category != null)
        '${category}_version': scanVersion ?? imageVersion ?? planVersion
    });
    return result();
  }
}

Future<void> open(WidgetTester tester, _Api api, String section,
    {double width = 390}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 1100);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pumpWidget(MaterialApp(
      home: OrderDetailPage(api: api, orderId: 'ORD-1', role: 'marketing')));
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(find.text(section), 400,
      scrollable: find.byType(Scrollable).first);
  await tester.tap(find.text(section));
  await tester.pumpAndSettle();
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FilePickerPlatform original;
  late _Picker picker;
  setUp(() {
    original = FilePickerPlatform.instance;
    picker = _Picker();
    FilePickerPlatform.instance = picker;
  });
  tearDown(() => FilePickerPlatform.instance = original);

  testWidgets(
      'all mobile document categories select and create versions immediately',
      (tester) async {
    final api = _Api();
    await open(tester, api, 'Case Documents');
    for (final label in ['Scan documents', 'X-ray', 'Photographs']) {
      await tapVisible(tester, find.text(label));
      expect(find.text('New version'), findsOneWidget);
      api.pending = Completer<void>();
      await tapVisible(tester, find.text('New version'));
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(
          tester
              .widget<OutlinedButton>(
                  find.widgetWithText(OutlinedButton, 'New version'))
              .onPressed,
          isNull);
      api.pending!.complete();
      await tester.pumpAndSettle();
      expect(find.text('No documents in V1.'), findsOneWidget);
      expect(find.text('Upload documents'), findsOneWidget);
    }
    expect(api.writes, 3);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Case Documents'), findsOneWidget);
    expect(find.text('New version'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'mobile uploads show progress, failure, and retry results in place',
      (tester) async {
    final api = _Api()..versions['scan'] = 1;
    picker.files = [DroppedDocument(XFile('scan.stl'))];
    await open(tester, api, 'Case Documents');
    await tapVisible(tester, find.text('Scan documents'));
    api.pending = Completer<void>();
    api.fail = true;
    await tapVisible(tester, find.text('Upload documents'));
    await tester.pump();
    expect(find.text('Uploading scan.stl'), findsOneWidget);
    api.pending!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Retry 1 remaining file(s)'), findsOneWidget);
    api.fail = false;
    await tapVisible(tester, find.text('Retry 1 remaining file(s)'));
    await tester.pumpAndSettle();
    expect(find.text('scan.stl'), findsOneWidget);
    expect(find.text('Uploading scan.stl'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets(
      'mobile issue recipient, attachments, submit and polling update in place',
      (tester) async {
    final api = _Api();
    await open(tester, api, 'Issues (0)');
    await tapVisible(tester, find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Planning').last);
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Raise issue'))
            .onPressed,
        isNotNull);
    picker.files = [DroppedDocument(XFile('issue.png'))];
    await tapVisible(tester, find.text('Upload documents'));
    await tester.pumpAndSettle();
    expect(find.text('issue.png'), findsOneWidget);
    await tester.enterText(
        find.widgetWithText(TextField, 'Describe the issue'), 'Check the scan');
    api.pending = Completer<void>();
    await tapVisible(tester, find.text('Raise issue'));
    expect(find.text('Please wait…'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(api.writes, 1);
    api.pending!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Issues (1)'), findsOneWidget);
    expect(find.text('Check the scan'), findsOneWidget);
    expect(api.writes, 2);
    final reads = api.reads;
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(api.reads, greaterThan(reads));
    await tester.pageBack();
    await tester.pumpAndSettle();
    final closedReads = api.reads;
    await tester.pump(const Duration(seconds: 10));
    expect(api.reads, closedReads);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('mobile comments appear immediately and remain after Back',
      (tester) async {
    final api = _Api();
    await open(tester, api, 'Comments (0)');
    await tester.enterText(
        find.widgetWithText(TextField, 'Write a comment'), 'New comment');
    api.pending = Completer<void>();
    await tapVisible(tester, find.text('Post comment'));
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    api.pending!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Comments (1)'), findsOneWidget);
    expect(find.text('New comment'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Comments (1)'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('mobile version errors recover and completion after Back is safe',
      (tester) async {
    final api = _Api();
    await open(tester, api, 'Case Documents', width: 599);
    await tapVisible(tester, find.text('Scan documents'));
    api.pending = Completer<void>();
    api.fail = true;
    final create = tester
        .widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, 'New version'))
        .onPressed!;
    create();
    create();
    await tester.pump();
    expect(api.writes, 1);
    api.pending!.complete();
    await tester.pumpAndSettle();
    expect(find.textContaining('Please retry this operation.'), findsOneWidget);
    expect(
        tester
            .widget<OutlinedButton>(
                find.widgetWithText(OutlinedButton, 'New version'))
            .onPressed,
        isNotNull);
    api.fail = false;
    api.pending = Completer<void>();
    await tapVisible(tester, find.text('New version'));
    await tester.pageBack();
    await tester.pump();
    api.pending!.complete();
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Case Documents'));
    await tester.pumpAndSettle();
    expect(find.text('No documents in V1.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets(
      'mobile issue validation and failure preserve the draft for retry',
      (tester) async {
    final api = _Api();
    await open(tester, api, 'Issues (0)');
    await tapVisible(tester, find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Planning').last);
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Raise issue'));
    expect(find.text('Describe the issue before submitting.'), findsOneWidget);
    final field = find.widgetWithText(TextField, 'Describe the issue');
    await tester.enterText(field, 'Keep this draft');
    api.fail = true;
    await tapVisible(tester, find.text('Raise issue'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Please retry this operation.'), findsOneWidget);
    expect(tester.widget<TextField>(field).controller!.text, 'Keep this draft');
    api.fail = false;
    await tapVisible(tester, find.text('Raise issue'));
    await tester.pumpAndSettle();
    expect(find.text('Issues (1)'), findsOneWidget);
    expect(api.issues.length, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  });
}
