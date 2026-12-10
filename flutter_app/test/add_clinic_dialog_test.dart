import 'dart:async';
import 'package:alignflow/add_clinic_dialog.dart';
import 'package:alignflow/api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeApi extends Api {
  Map<String, dynamic>? submitted;
  List<Map<String, dynamic>> opportunities = [];
  Completer<Map<String, dynamic>>? pending;
  Object? failure;
  @override
  Future<Map<String, dynamic>> request(String method, String path,
      [Map<String, dynamic>? data]) async {
    if (path.startsWith('/api/opportunities?')) {
      return {'opportunities': opportunities, 'total': opportunities.length};
    }
    submitted = data;
    if (pending != null) return pending!.future;
    if (failure != null) throw failure!;
    return {};
  }
}

Future<void> showForm(WidgetTester tester, FakeApi api,
    {Size size = const Size(900, 1000)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;

  await tester.pumpWidget(MaterialApp(
      home: Scaffold(
          body: Builder(
              builder: (context) => TextButton(
                  onPressed: () => showDialog<bool>(
                      context: context,
                      barrierDismissible: false,
                      builder: (_) => AddClinicDialog(api: api)),
                  child: const Text('Open'))))));
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

Future<void> fillClinic(WidgetTester tester) async {
  await tester.enterText(
      find.widgetWithText(TextFormField, 'Clinic name'), 'Clinic');
  await tester.enterText(
      find.widgetWithText(TextFormField, 'Address'), 'Address');
  await tester.enterText(
      find.widgetWithText(TextFormField, 'City'), 'Hyderabad');
  await tester.tap(find.byType(DropdownMenu<String>));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('Telangana').last);
  await tester.tap(find.text('Telangana').last);
  await tester.pumpAndSettle();
  await tester.enterText(
      find.widgetWithText(TextFormField, 'City'), 'Hyderabad');
  await tester.tap(find.text('Next'));
  await tester.pumpAndSettle();
}

Future<void> fillAdmin(WidgetTester tester) async {
  await tester.enterText(
      find.widgetWithText(TextFormField, 'Username'), 'clinic_admin');
  await tester.enterText(
      find.widgetWithText(TextFormField, 'Password'), 'password123');
  await tester.enterText(
      find.widgetWithText(TextFormField, 'Doctor name'), 'Doctor');
  await tester.enterText(
      find.widgetWithText(TextFormField, 'Designation'), 'Orthodontist');
}

void main() {
  testWidgets(
      'Existing Opportunity autofills editable clinic and clinician fields',
      (tester) async {
    final api = FakeApi()
      ..opportunities = [
        {
          'opportunity_id': 42,
          'clinic_name': 'Example Dental',
          'doctor_name': 'Dr Rao',
          'contact_number': '9876543210',
          'email': null,
          'address': 'Example Street',
          'state': 'Telangana',
          'city': 'Hyderabad',
          'status': 'opportunity',
        }
      ];
    await showForm(tester, api);
    expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'New Clinic'))
            .selected,
        isTrue);
    await tester.tap(find.text('Existing Opportunity'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select Opportunity'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Example Dental'));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<TextFormField>(
                find.widgetWithText(TextFormField, 'Clinic name'))
            .controller!
            .text,
        'Example Dental');
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<TextFormField>(
                find.widgetWithText(TextFormField, 'Doctor name'))
            .controller!
            .text,
        'Dr Rao');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Username'), 'clinic_admin');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Password'), 'password123');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Designation'), 'Orthodontist');
    await tester.tap(find.widgetWithText(FilledButton, 'Add clinic'));
    await tester.pumpAndSettle();
    expect(api.submitted?['opportunity_id'], 42);
    expect((api.submitted?['clinicians'] as List).first['mobile_number'],
        '9876543210');
  });

  testWidgets('City is typed, PIN is absent, and Step 1 validates location',
      (tester) async {
    await showForm(tester, FakeApi());
    expect(find.textContaining('PIN code'), findsNothing);
    expect(find.widgetWithText(TextFormField, 'City'), findsOneWidget);
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Clinic name'), 'Clinic');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Address'), 'Address');
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Select a state'), findsWidgets);
    expect(find.text('Admin account'), findsNothing);
    await fillClinic(tester);
    expect(find.text('Admin account'), findsOneWidget);
  });

  testWidgets('extra empty doctor is discarded and request sends typed city',
      (tester) async {
    final api = FakeApi();
    await showForm(tester, api);
    await fillClinic(tester);
    await fillAdmin(tester);
    await tester.tap(find.text('Add doctor'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add clinic'));
    await tester.pumpAndSettle();
    expect(api.submitted?['city'], 'Hyderabad');
    expect((api.submitted?['clinicians'] as List).length, 1);
  });

  testWidgets('failed submission keeps data and shows username error',
      (tester) async {
    final api = FakeApi()..failure = ApiException('Username already exists');
    await showForm(tester, api);
    await fillClinic(tester);
    await fillAdmin(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Add clinic'));
    await tester.pumpAndSettle();
    expect(find.text('This username is taken'), findsOneWidget);
    expect(find.text('Doctor'), findsWidgets);
  });

  testWidgets('saving disables buttons and shows a spinner', (tester) async {
    final api = FakeApi()..pending = Completer<Map<String, dynamic>>();
    await showForm(tester, api);
    await fillClinic(tester);
    await fillAdmin(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Add clinic'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(
        tester.widget<FilledButton>(find.byType(FilledButton).last).onPressed,
        null);
    api.pending!.complete({});
    await tester.pumpAndSettle();
  });

  testWidgets(
      'doctor editor validates before switching and removal can be undone',
      (tester) async {
    await showForm(tester, FakeApi());
    await fillClinic(tester);
    await fillAdmin(tester);
    await tester.tap(find.text('Add doctor'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit doctor 1'));
    await tester.pumpAndSettle();
    expect(find.text("Enter the doctor's name"), findsOneWidget);
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Doctor name'), 'Second doctor');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Designation'), 'Dentist');
    await tester.tap(find.byTooltip('Edit doctor 1'));
    await tester.pumpAndSettle();
    expect(find.text('Doctor 1'), findsOneWidget);
    await tester.tap(find.byTooltip('Remove doctor 2'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Remove doctor 2'), findsNothing);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Remove doctor 2'), findsOneWidget);
  });
  testWidgets('phone uses a fullscreen dialog and retains values on Back',
      (tester) async {
    await showForm(tester, FakeApi(), size: const Size(390, 800));
    expect(find.byType(Dialog), findsOneWidget);
    await fillClinic(tester);
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<TextFormField>(find.widgetWithText(TextFormField, 'City'))
            .controller!
            .text,
        'Hyderabad');
  });
}
