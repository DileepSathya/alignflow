import 'package:alignflow/api.dart';
import 'package:alignflow/clinic_signup.dart';
import 'package:alignflow/marketing_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _ClinicApi extends Api {
  Map<String, dynamic>? submitted;
  String? path;
  @override
  Future<Map<String, dynamic>> request(String method, String path,
      [Map<String, dynamic>? data]) async {
    this.path = path;
    submitted = data;
    return {};
  }
}

void main() {
  const labels = [
    'Clinic name',
    'Clinic contact number (optional)',
    'Clinic email (optional)',
    'Clinic address',
    'State',
    'City',
    'Clinic admin username',
    'Clinic admin password',
    'Doctor name',
    'Doctor contact number (optional)',
    'Doctor email (optional)',
    'Doctor designation',
  ];
  for (final signup in [false, true]) {
    testWidgets(
        '${signup ? 'Public' : 'Staff'} registration sends optional contacts empty',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = _ClinicApi();
      await tester.pumpWidget(MaterialApp(
          home: signup
              ? ClinicSignupPage(api: api)
              : Scaffold(body: ClinicDialog(api: api))));
      final fields = find.byType(TextField);
      expect(fields, findsNWidgets(12));
      expect(
          tester
              .widgetList<TextField>(fields)
              .map((f) => f.decoration!.labelText),
          labels);
      expect(find.text('Add doctor'), findsOneWidget);
      final values = {
        0: ' Clinic ',
        3: ' Address ',
        4: ' Telangana ',
        5: ' Hyderabad ',
        6: ' clinic_admin ',
        7: ' password123 ',
        8: ' Doctor ',
        11: ' Orthodontist '
      };
      for (final entry in values.entries) {
        await tester.enterText(fields.at(entry.key), entry.value);
      }
      final submit =
          find.widgetWithText(FilledButton, signup ? 'Register' : 'Add clinic');
      await tester.enterText(fields.at(5), ' ');
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(api.submitted, isNull);
      await tester.enterText(fields.at(5), ' Hyderabad ');
      await tester.enterText(fields.at(2), 'invalid');
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(api.submitted, isNull);
      await tester.enterText(fields.at(2), '');
      await tester.enterText(fields.at(11), ' ');
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(api.submitted, isNull);
      await tester.enterText(fields.at(11), ' Orthodontist ');
      await tester.ensureVisible(find.text('Add doctor'));
      await tester.tap(find.text('Add doctor'));
      await tester.pumpAndSettle();
      expect(fields, findsNWidgets(16));
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(api.submitted, isNull);
      await tester.enterText(fields.at(12), ' Second doctor ');
      await tester.enterText(fields.at(15), ' Dentist ');
      await tester.enterText(fields.at(14), 'invalid');
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(api.submitted, isNull);
      await tester.enterText(fields.at(14), '');
      await tester.ensureVisible(find.text('Add doctor'));
      await tester.tap(find.text('Add doctor'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byTooltip('Remove doctor').last);
      await tester.tap(find.byTooltip('Remove doctor').last);
      await tester.pumpAndSettle();
      expect(fields, findsNWidgets(16));
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(api.path, signup ? '/api/clinic-signup' : '/api/clinics');
      expect(api.submitted!['state'], 'Telangana');
      expect(api.submitted!['city'], 'Hyderabad');
      expect(api.submitted!['contact_number'], '');
      expect(api.submitted!['email'], '');
      expect(api.submitted![signup ? 'password' : 'admin_password'],
          ' password123 ');
      if (signup) {
        expect(api.submitted!['clinician_mobile'], '');
        expect(api.submitted!['clinician_email'], '');
      } else {
        final doctor = (api.submitted!['clinicians'] as List).first;
        expect(doctor['mobile_number'], '');
        expect(doctor['email'], '');
        expect(doctor['clinical_role'], 'Orthodontist');
      }
      final extraDoctors = signup
          ? api.submitted!['additional_clinicians'] as List
          : (api.submitted!['clinicians'] as List).skip(1).toList();
      expect(extraDoctors, hasLength(1));
      expect(extraDoctors.single['name'], 'Second doctor');
      expect(extraDoctors.single['clinical_role'], 'Dentist');
      expect(extraDoctors.single['email'], '');
      expect(extraDoctors.single['mobile_number'], '');
      expect(extraDoctors.single.containsKey('username'), isFalse);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'legacy clinic edits preserve the admin login without requiring locations',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = _ClinicApi();
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ClinicDialog(api: api, clinic: {
      'id': 5,
      'clinic_name': 'Legacy',
      'business_address': 'Address',
      'admin_id': 9,
      'clinicians': [
        {
          'clinician_id': 9,
          'account_id': 12,
          'name': 'Doctor',
          'clinical_role': 'doctor'
        }
      ],
    }))));
    expect(
        find.widgetWithText(TextField, 'Clinic admin password'), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, 'Save changes'));
    await tester.pumpAndSettle();
    expect(api.path, '/api/clinics/5');
    expect(api.submitted!.containsKey('admin_password'), isFalse);
    expect(api.submitted!['state'], '');
    expect(tester.takeException(), isNull);
  });
}
