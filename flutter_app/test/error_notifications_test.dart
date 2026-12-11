import 'package:alignflow/error_notifications.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Each card starts exiting at its own five-second deadline',
      (t) async {
    await t.pumpWidget(MaterialApp(
        builder: (_, child) => ErrorNotificationOverlay(child: child!),
        home: const Scaffold()));
    ErrorNotifications.show('A');
    await t.pump();
    await t.pump(const Duration(seconds: 2));
    ErrorNotifications.show('B');
    await t.pump();
    await t.pump(const Duration(milliseconds: 2999));
    expect(find.text('A'), findsOneWidget);
    expect(ErrorNotifications.closing.value, isEmpty);
    await t.pump(const Duration(milliseconds: 1));
    expect(ErrorNotifications.closing.value, hasLength(1));
    await t.pump(const Duration(milliseconds: 220));
    expect(find.text('A'), findsNothing);
    expect(find.text('B'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 1779));
    expect(ErrorNotifications.closing.value, isEmpty);
    await t.pump(const Duration(milliseconds: 1));
    expect(ErrorNotifications.closing.value, hasLength(1));
    await t.pump(const Duration(milliseconds: 220));
    expect(find.text('B'), findsNothing);
  });
  for (final width in [390.0, 1280.0]) {
    testWidgets('Stack, dismiss, navigate and expire at $width', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, 800);
      addTearDown(t.view.reset);
      final nav = GlobalKey<NavigatorState>();
      await t.pumpWidget(MaterialApp(
        navigatorKey: nav,
        builder: (_, child) => ErrorNotificationOverlay(child: child!),
        home: const Scaffold(body: Text('Home')),
      ));
      ErrorNotifications.show('first');
      await t.pump();
      await t.pump(const Duration(seconds: 2));
      nav.currentState!.push(MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Next'))));
      await t.pumpAndSettle();
      expect(find.text('first'), findsOneWidget);
      showDialog<void>(
          context: t.element(find.text('Next')),
          builder: (_) => const AlertDialog(title: Text('Dialog')));
      await t.pumpAndSettle();
      for (final message in ['second', 'third', 'fourth']) {
        ErrorNotifications.show(message);
      }
      await t.pumpAndSettle();
      final close = find.byIcon(Icons.close);
      expect(close, findsNWidgets(width < 600 ? 3 : 4));
      final newest = t.getTopLeft(find.text('fourth'));
      final gap = t.getTopLeft(find.text('third')).dy - newest.dy;
      expect(newest.dx, width < 600 ? lessThan(60) : greaterThan(900));
      expect(gap, width < 600 ? closeTo(10, 1) : greaterThan(40));
      await t.tap(close.hitTestable().first);
      await t.pumpAndSettle();
      expect(find.text('fourth'), findsNothing);
      expect(find.text('Dialog'), findsOneWidget);
      expect(find.text('first'), findsOneWidget);
      await t.pump(const Duration(seconds: 3));
      await t.pumpAndSettle();
      expect(find.text('first'), findsNothing);
      expect(find.text('second'), findsOneWidget);
      await t.pump(const Duration(seconds: 2));
      await t.pumpAndSettle();
      expect(close, findsNothing);
    });
  }
}
