import 'package:alignflow/api.dart';
import 'package:alignflow/app_router.dart';
import 'package:alignflow/demo_style.dart';
import 'package:alignflow/dispatch_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class DispatchApi extends Api {
  final batches = [
    {'quantity': 4, 'status': 'qc_approved'},
    {'quantity': 6, 'status': 'manufactured'},
  ];
  final clinic = {'name': 'Test clinic', 'contact': '555', 'business_address': 'Main Street'};
  bool failSubmit = true;

  @override
  Future<void> restore() async {}

  @override
  Future<Map<String, dynamic>> request(String method, String path,
      [Map<String, dynamic>? data]) async {
    final order = {'order_id': 'ORD-1', 'clinic': clinic, 'batches': batches};
    if (path.endsWith('/complete')) {
      if (failSubmit) throw ApiException('Dispatch failed');
      final index = (data!['batch_number'] as int) - 1;
      batches[index]['status'] = 'dispatch_completed';
      return {'order': order};
    }
    if (path.endsWith('/dispatched-orders')) {
      final done = batches.last['status'] == 'dispatch_completed';
      return {'orders': [if (batches.first['status'] == 'dispatch_completed')
        {...order, 'next_batch_number': done ? null : 2,
          'next_batch_status': done ? null : batches.last['status'],
          'aligner_quantity': 10, 'dispatched_count': done ? 10 : 4, 'remaining_count': done ? 0 : 6}]};
    }
    if (path.endsWith('/orders')) return {'orders': [order]};
    if (path.endsWith('/ORD-1')) return {'order': order};
    throw StateError(path);
  }
}

void main() {
  testWidgets('Wide web keeps a long batch list beside a full-height packing card', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 480);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = DispatchApi();
    api.batches.addAll(List.generate(18, (_) => {'quantity': 2, 'status': 'upcoming'}));
    await tester.pumpWidget(MaterialApp(home: DispatchDetailsPage(
      api: api, orderId: 'ORD-1', useWebLayout: true)));
    await tester.pumpAndSettle();
    Rect batchRect(int number) => tester.getRect(find.ancestor(
      of: find.text('Batch $number'), matching: find.byType(InkWell)).first);
    final first = batchRect(1);
    final second = batchRect(2);
    final card = tester.getRect(find.byType(DemoPanel));
    expect(second.left, first.left);
    expect(second.top, greaterThan(first.bottom));
    expect(card.left, greaterThan(first.right));
    expect(card.width, greaterThan(1280 / 2));
    expect(card.bottom, 480 - 24);
    await tester.ensureVisible(find.text('Batch 20'));
    expect(find.text('Batch 20').hitTestable(), findsOneWidget);
    expect(find.text('1. Check the Shipping address').hitTestable(), findsOneWidget);
    final submit = find.text('Dispatch batch 1 · 4 aligners →');
    await tester.ensureVisible(submit);
    await tester.pumpAndSettle();
    expect(card.contains(tester.getCenter(submit)), isTrue);
    expect(find.text('Batch 20').hitTestable(), findsOneWidget);
  });

  for (final width in [390.0, 1280.0]) {
    testWidgets('Dispatch, QC lock and final shipment at width $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = DispatchApi();
      final router = AppRouter(api);
      await tester.pumpWidget(MaterialApp.router(routerDelegate: router,
        routeInformationParser: AppRouteParser()));
      router.login({'role': 'dispatch', 'username': 'Dispatcher'});
      await tester.pumpAndSettle();

      Future<void> open() async {
        await tester.tap(find.text('View'));
        await tester.pumpAndSettle();
      }
      Future<void> submit(int batch, int quantity) async {
        final button = find.text('Dispatch batch $batch · $quantity aligners →');
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Confirm dispatch'));
        await tester.pumpAndSettle();
      }
      Future<void> enter(int quantity) async {
        await tester.enterText(find.byType(TextField).first, '$quantity');
        await tester.enterText(find.byType(TextField).last, 'REF-$quantity');
        await tester.pumpAndSettle();
      }

      await open();
      await enter(4);
      await submit(1, 4);
      expect(find.text('Dispatch failed'), findsOneWidget);
      expect(find.text('REF-4'), findsOneWidget);
      api.failSubmit = false;
      await submit(1, 4);
      expect(router.path, '/dispatch/dispatched-orders');
      if (width > 900) expect(find.text('STATUS'), findsOneWidget);
      expect(find.text('4/10 aligners dispatched'), findsOneWidget);
      expect(find.text('6 aligners remaining'), findsOneWidget);
      await open();
      expect(find.textContaining('QC approval is pending'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.textContaining('Dispatch batch 2'), findsNothing);

      api.batches.last['status'] = 'qc_approved';
      router.go('/dispatch/dispatched-orders');
      await tester.pumpAndSettle();
      await open();
      await enter(6);
      await submit(2, 6);
      expect(router.path, '/dispatch/dispatched-orders');
      expect(find.text('Fully dispatched'), findsOneWidget);
      expect(find.text('10/10 aligners dispatched'), findsOneWidget);
      expect(find.text('0 aligners remaining'), findsOneWidget);
    });
  }
}
