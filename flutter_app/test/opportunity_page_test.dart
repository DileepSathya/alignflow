import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:alignflow/api.dart';
import 'package:alignflow/opportunity_page.dart';
import 'package:alignflow/opportunity_theme.dart';
import 'package:alignflow/marketing_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class OpportunityApi extends Api {
  final queries = <Uri>[];
  bool fail = false;
  Completer<Map<String, dynamic>>? pending;
  final records = <Map<String, dynamic>>[
    {
      'opportunity_id': 1,
      'clinic_name': 'Sathya clinic',
      'doctor_name': 'Sathya',
      'contact_number': '8522092242',
      'city': 'Tirupati',
      'state': 'Andhra Pradesh',
      'created_at': '2026-12-10T12:52:00',
      'status': 'client'
    },
  ];
  @override
  Future<Map<String, dynamic>> request(String method, String path,
      [Map<String, dynamic>? data]) async {
    if (path == '/api/clinics')
      return {
        'clinics': List.generate(5, (i) => {'id': i})
      };
    if (path.startsWith('/api/orders?')) return {'total': 20};
    if (fail) throw Exception('Offline');
    if (path.endsWith('/summary'))
      return {
        'total': records.length,
        'opportunities': 0,
        'clients': records.length,
        'states': ['Andhra Pradesh']
      };
    final uri = Uri.parse(path);
    queries.add(uri);
    if (pending != null) return pending!.future;
    final p = uri.queryParameters;
    final filtered = records
        .where((row) =>
            (p['status'] == '' || row['status'] == p['status']) &&
            (p['state'] == '' || row['state'] == p['state']) &&
            (p['city'] == '' ||
                row['city'].toString().toLowerCase() ==
                    p['city']!.toLowerCase()) &&
            ['clinic_name', 'doctor_name', 'contact_number'].any((key) =>
                row[key]
                    .toString()
                    .toLowerCase()
                    .contains((p['q'] ?? '').toLowerCase())))
        .toList();
    return {'opportunities': filtered, 'total': filtered.length};
  }
}

Future<void> showPage(WidgetTester tester, OpportunityApi api,
    {Size size = const Size(1112, 740)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(
      theme: OpportunityTheme.data,
      home: Scaffold(body: OpportunityPage(api: api))));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    final font = FontLoader('Inter')
      ..addFont(rootBundle.load('assets/fonts/Inter.ttf'));
    await font.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });
  testWidgets(
      'tiles filter immediately; search and location combine; clearing restores all rows',
      (tester) async {
    final api = OpportunityApi();
    await showPage(tester, api);
    expect(find.text('Showing 1 of 1'), findsOneWidget);
    expect(find.text('10 Dec 2026, 12:52'), findsOneWidget);
    await tester.tap(find.text('Opportunities'));
    await tester.pumpAndSettle();
    expect(api.queries.last.queryParameters['status'], 'opportunity');
    expect(find.text('No results for these filters'), findsOneWidget);
    expect(find.text('Showing 0 of 1'), findsOneWidget);
    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'SATHYA');
    await tester.pump(const Duration(milliseconds: 299));
    expect(api.queries.last.queryParameters['q'], '');
    await tester.pump(const Duration(milliseconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Showing 1 of 1'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Hyderabad');
    await tester.pump(const Duration(milliseconds: 301));
    await tester.pumpAndSettle();
    expect(api.queries.last.queryParameters['q'], 'SATHYA');
    expect(api.queries.last.queryParameters['city'], 'Hyderabad');
    expect(find.text('Showing 0 of 1'), findsOneWidget);
    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();
    expect(find.text('Showing 1 of 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('phone cards fit 390px and include creation date',
      (tester) async {
    await showPage(tester, OpportunityApi(), size: const Size(358, 780));
    expect(find.byType(Table), findsNothing);
    expect(find.text('Sathya clinic'), findsOneWidget);
    expect(find.text('10 Dec 2026, 12:52'), findsOneWidget);
    expect(find.text('View'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('loading, no data and retry keep filters available',
      (tester) async {
    final api = OpportunityApi()..pending = Completer<Map<String, dynamic>>();
    await showPage(tester, api);
    expect(find.bySemanticsLabel('Loading opportunities'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
    api.pending!.complete({'opportunities': [], 'total': 0});
    api.pending = null;
    await tester.pumpAndSettle();
    api.fail = true;
    await tester.tap(find.text('Clients'));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't load opportunities. Try again."), findsOneWidget);
    api.fail = false;
    api.records.clear();
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('No opportunities yet'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('desktop workspace renders reference layout', (tester) async {
    tester.view.physicalSize = const Size(1440, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final key = GlobalKey();
    await tester.pumpWidget(MaterialApp(
        theme: OpportunityTheme.data,
        home: RepaintBoundary(
            key: key,
            child: MarketingPage(
                api: OpportunityApi(),
                user: const {'username': 'mark_1'},
                onLogout: () {},
                initialSection: 'Opportunity'))));
    await tester.pumpAndSettle();
    expect(find.text('Showing 1 of 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
    final logo = tester.widget<Image>(find.byType(Image).first);
    await tester.runAsync(() => precacheImage(logo.image, key.currentContext!));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('../.local/opportunity-desktop.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(find.byType(Table), findsNothing);
    expect(find.text('Showing 1 of 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('../.local/opportunity-phone.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    expect(find.text('Marketing team'), findsOneWidget);
    expect(find.text('Log out'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
