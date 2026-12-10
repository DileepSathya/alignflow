import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:alignflow/api.dart';
import 'package:alignflow/add_clinic_dialog.dart';
import 'package:alignflow/app_router.dart';
import 'package:alignflow/opportunity_page.dart';
import 'package:alignflow/opportunity_photo_service.dart';
import 'package:alignflow/opportunity_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'opportunity_page_test.dart' show OpportunityApi;

class DetailApi extends OpportunityApi {
  DetailApi() {
    records.single.addAll({
      'email': 'sathya@gmail.com',
      'address': '1-50.32-1.21',
      'creator_name': 'mark_1'
    });
  }
  final photos = <Map<String, dynamic>>[];
  final notes = <Map<String, dynamic>>[
    {
      'content': 'cal from clinic',
      'author': 'mark_1',
      'created_at': '2026-12-10T12:52:00'
    },
    {
      'content': 'juyt',
      'author': 'mark_1',
      'created_at': '2026-12-10T12:51:00'
    },
  ];
  Completer<void>? upload;
  bool failUpload = false;
  int uploads = 0;
  Map<String, dynamic> get detail => {
        'opportunity': records.single,
        'photos': [...photos]
      };
  @override
  Future<void> restore() async {}
  @override
  Future<Map<String, dynamic>> request(String method, String path,
      [Map<String, dynamic>? data]) async {
    if (path.startsWith('/api/opportunities/1/notes')) {
      if (method == 'POST')
        notes.insert(0, {
          'content': data!['content'],
          'author': 'mark_1',
          'created_at': '2026-12-10T13:52:00'
        });
      return {
        'notes': [...notes],
        'next': null
      };
    }
    if (path.startsWith('/api/opportunities/1/photos/') && method == 'DELETE') {
      photos.removeWhere((photo) => photo['photo_id'] == path.split('/').last);
      return {};
    }
    if (path == '/api/opportunities/1') return detail;
    if (path.startsWith('/api/opportunities/') && !path.endsWith('summary'))
      throw ApiException('Opportunity not found');
    return super.request(method, path, data);
  }

  @override
  Future<Map<String, dynamic>> addOpportunityPhotos(
      int id, List<Uint8List> bytes,
      {List<Map<String, dynamic>> captures = const []}) async {
    uploads++;
    if (upload != null) await upload!.future;
    if (failUpload) throw ApiException('Offline');
    for (final _ in bytes) {
      photos.add({'photo_id': 'photo-${photos.length}'});
    }
    return detail;
  }

  @override
  Future<Uint8List> fetchOpportunityPhoto(String path) async => photoBytes;
}

final photoBytes =
    File('../documents/vclear aligners logo/cropped-Logo-768x239.png')
        .readAsBytesSync();

Future<void> showDetail(WidgetTester tester, DetailApi api,
    {double width = 1440,
    Future<OpportunityPhoto?> Function()? pick,
    Future<List<OpportunityPhoto>> Function(int)? pickMany}) async {
  tester.view.physicalSize = Size(width, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(
      theme: OpportunityTheme.data,
      home: OpportunityDetails(
          api: api, id: 1, pickPhoto: pick, pickPhotos: pickMany)));
  await tester.pumpAndSettle();
}

Future<void> capture(WidgetTester tester, String name) async {
  await tester.runAsync(() async {
    final boundary = find
        .byType(RepaintBoundary)
        .first
        .evaluate()
        .first
        .renderObject! as RenderRepaintBoundary;
    final image = await boundary.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('../.local/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  setUpAll(() async {
    await (FontLoader('Inter')
          ..addFont(rootBundle.load('assets/fonts/Inter.ttf')))
        .load();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });
  testWidgets('detail cards fit desktop, tablet, phone and narrow layouts',
      (tester) async {
    await showDetail(tester, DetailApi());
    for (final width in [1440.0, 800.0, 390.0, 320.0]) {
      tester.view.physicalSize = Size(width, 1100);
      await tester.pumpAndSettle();
      expect(find.text('Clinic details'), findsOneWidget);
      expect(find.text('sathya@gmail.com'), findsOneWidget);
      expect(find.text('No photos yet'), findsOneWidget);
      expect(find.text('cal from clinic'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(tester.takeException(), isNull);
      if (width == 1440) await capture(tester, 'opportunity-detail-desktop');
      if (width == 390) await capture(tester, 'opportunity-detail-phone');
    }
  });
  testWidgets('photos show progress, retry, four-photo limit and removal',
      (tester) async {
    final api = DetailApi()
      ..upload = Completer<void>()
      ..failUpload = true;
    var picked = 0;
    await showDetail(tester, api, pick: () async {
      picked++;
      return OpportunityPhoto(photoBytes);
    });
    await tester.tap(find.text('Add photo'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    api.upload!.complete();
    await tester.pumpAndSettle();
    expect(find.text("Couldn't upload the photo. Try again."), findsOneWidget);
    api.failUpload = false;
    api.upload = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(picked, 1);
    expect(api.uploads, 2);
    expect(find.text('1/4'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('Add photo'));
      await tester.pumpAndSettle();
    }
    expect(find.text('4/4'), findsOneWidget);
    expect(find.text('Photo limit reached. Remove a photo to add another.'),
        findsOneWidget);
    expect(
        tester
            .widget<OutlinedButton>(
                find.widgetWithText(OutlinedButton, 'Add photo'))
            .onPressed,
        isNull);
    await tester.tap(find.bySemanticsLabel('Open clinic photo 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove photo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(find.text('3/4'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('mobile notes use a sheet and save typed text', (tester) async {
    final api = DetailApi();
    await showDetail(tester, api, width: 390);
    await tester.ensureVisible(find.text('Add new note'));
    await tester.tap(find.text('Add new note'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a note'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), 'Followed up today');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(api.notes.first['content'], 'Followed up today');
    expect(find.text('Followed up today'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
      'multiple photos upload together and over-capacity selection uploads nothing',
      (tester) async {
    final api = DetailApi();
    var selectionCount = 2;
    var capacity = 0;
    await showDetail(tester, api, pickMany: (remaining) async {
      capacity = remaining;
      return List.generate(selectionCount, (_) => OpportunityPhoto(photoBytes));
    });
    await tester.tap(find.text('Add photo'));
    await tester.pumpAndSettle();
    expect(find.text('2/4'), findsOneWidget);
    expect(api.uploads, 1);
    selectionCount = 3;
    await tester.tap(find.text('Add photo'));
    await tester.pumpAndSettle();
    expect(capacity, 2);
    expect(find.text('Only 2 files allowed.'), findsOneWidget);
    expect(api.uploads, 1);
    expect(api.photos.length, 2);
    selectionCount = 2;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('4/4'), findsOneWidget);
    expect(find.text('Only 2 files allowed.'), findsNothing);
    expect(api.uploads, 2);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
      'direct Add to clinics action opens conversion with existing details',
      (tester) async {
    final api = DetailApi();
    api.records.single['status'] = 'opportunity';
    await showDetail(tester, api);
    final button = find.widgetWithText(FilledButton, 'Add to clinics');
    expect(button, findsOneWidget);
    expect(tester.getRect(button).top,
        lessThan(tester.getRect(find.text('Doctor')).top));
    await tester.tap(button);
    await tester.pumpAndSettle();
    final dialog = tester.widget<AddClinicDialog>(find.byType(AddClinicDialog));
    expect(dialog.initialOpportunity?['opportunity_id'], 1);
    expect(dialog.initialOpportunity?['clinic_name'], 'Sathya clinic');
    expect(tester.takeException(), isNull);
  });
  testWidgets('back keeps filters and deep links handle unknown ids',
      (tester) async {
    final api = DetailApi();
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = AppRouter(api);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
        theme: OpportunityTheme.data,
        routerDelegate: router,
        routeInformationParser: AppRouteParser()));
    await tester.pumpAndSettle();
    router.login({'role': 'marketing', 'username': 'mark_1', 'id': 1});
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Sathya');
    await tester.pump(const Duration(milliseconds: 301));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tirupati'));
    await tester.pumpAndSettle();
    expect(router.path, '/marketing/opportunities/1');
    expect(find.text('Clinic details'), findsOneWidget);
    await tester.tap(find.text('Back to opportunities'));
    await tester.pumpAndSettle();
    expect(router.path, '/marketing/opportunities');
    expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        'Sathya');
    await router.setNewRoutePath(const AppRoutePath('/opportunities/999'));
    await tester.pumpAndSettle();
    expect(find.text("We couldn't find this opportunity."), findsOneWidget);
    await tester.tap(find.text('Back to opportunities').last);
    await tester.pumpAndSettle();
    expect(find.text('Showing 1 of 1'), findsOneWidget);
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
    await tester.tap(find.text('Sathya clinic'));
    await tester.pumpAndSettle();
    expect(router.path, '/marketing/opportunities/1');
    expect(find.byType(NavigationBar), findsNothing);
    await tester.tap(find.byTooltip('Back to opportunities'));
    await tester.pumpAndSettle();
    expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        'Sathya');
    expect(tester.takeException(), isNull);
  });
}
