import 'package:flutter/material.dart';
import 'api.dart';

class ClinicSignupPage extends StatefulWidget {
  final Api api;
  const ClinicSignupPage({super.key, required this.api});
  @override
  State<ClinicSignupPage> createState() => _ClinicSignupPageState();
}

class _ClinicSignupPageState extends State<ClinicSignupPage> {
  static const labels = {
    'clinic_name': 'Clinic name',
    'contact_number': 'Clinic contact number (optional)',
    'email': 'Clinic email (optional)',
    'business_address': 'Clinic address',
    'state': 'State',
    'city': 'City',
    'username': 'Clinic admin username',
    'password': 'Clinic admin password',
    'clinician_name': 'Doctor name',
    'clinician_mobile': 'Doctor contact number (optional)',
    'clinician_email': 'Doctor email (optional)',
    'clinical_role': 'Doctor designation',
  };
  static const optionalFields = {
    'contact_number',
    'email',
    'clinician_mobile',
    'clinician_email',
  };
  final fields = {
    for (final key in labels.keys) key: TextEditingController(),
  };
  static const doctorLabels = {
    'name': 'Doctor name',
    'mobile_number': 'Doctor contact number (optional)',
    'email': 'Doctor email (optional)',
    'clinical_role': 'Doctor designation',
  };
  final additionalDoctors = <Map<String, TextEditingController>>[];
  bool busy = false;
  bool submitted = false;
  String? message;

  @override
  void dispose() {
    for (final controller in fields.values) {
      controller.dispose();
    }
    for (final doctor in additionalDoctors) {
      for (final controller in doctor.values) {
        controller.dispose();
      }
    }
    super.dispose();
  }

  Future<void> submit() async {
    if (fields.entries.any((e) =>
        !optionalFields.contains(e.key) && e.value.text.trim().isEmpty)) {
      setState(() => message = 'Complete all required fields.');
      return;
    }
    if (!RegExp(r'^[A-Za-z0-9._-]{2,30}$')
        .hasMatch(fields['username']!.text.trim())) {
      setState(() => message =
          'Use 2–30 letters, digits, dots, underscores or hyphens for the admin username.');
      return;
    }
    if (fields['password']!.text.length < 8) {
      setState(() =>
          message = 'Clinic admin password must have at least 8 characters.');
      return;
    }
    for (final key in ['email', 'clinician_email']) {
      final email = fields[key]!.text.trim();
      if (email.isNotEmpty &&
          !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
        setState(() => message =
            'Enter a valid ${labels[key]!.replaceAll(' (optional)', '').toLowerCase()}.');
        return;
      }
    }
    for (final doctor in additionalDoctors) {
      if (doctor['name']!.text.trim().isEmpty ||
          doctor['clinical_role']!.text.trim().isEmpty) {
        setState(() => message = 'Complete each doctor name and designation.');
        return;
      }
      final email = doctor['email']!.text.trim();
      if (email.isNotEmpty &&
          !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
        setState(() => message = 'Enter a valid doctor email address.');
        return;
      }
    }
    setState(() {
      busy = true;
      message = null;
    });
    try {
      await widget.api.request('POST', '/api/clinic-signup', {
        for (final e in fields.entries)
          e.key: e.key == 'password' ? e.value.text : e.value.text.trim(),
        'additional_clinicians': [
          for (final doctor in additionalDoctors)
            {for (final e in doctor.entries) e.key: e.value.text.trim()},
        ],
      });
      if (mounted) {
        setState(() {
          submitted = true;
          message = 'Registration sent. You can log in after admin approval.';
        });
      }
    } catch (e) {
      if (mounted) setState(() => message = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Register clinic')),
      body: Center(
          child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: ListView(padding: const EdgeInsets.all(24), children: [
                for (final e in fields.entries)
                  Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: TextField(
                          controller: e.value,
                          enabled: !busy && !submitted,
                          obscureText: e.key == 'password',
                          autocorrect: e.key != 'password',
                          enableSuggestions: e.key != 'password',
                          keyboardType: e.key.contains('email')
                              ? TextInputType.emailAddress
                              : (e.key == 'contact_number' ||
                                      e.key == 'clinician_mobile')
                                  ? TextInputType.phone
                                  : TextInputType.text,
                          decoration:
                              InputDecoration(labelText: labels[e.key]))),
                for (final doctor in additionalDoctors) ...[
                  Row(children: [
                    Expanded(
                        child: Text(
                            'Doctor ${additionalDoctors.indexOf(doctor) + 2}')),
                    IconButton(
                        tooltip: 'Remove doctor',
                        onPressed: busy || submitted
                            ? null
                            : () {
                                setState(
                                    () => additionalDoctors.remove(doctor));
                                for (final controller in doctor.values) {
                                  controller.dispose();
                                }
                              },
                        icon: const Icon(Icons.delete_outline)),
                  ]),
                  for (final e in doctor.entries)
                    Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: TextField(
                            controller: e.value,
                            enabled: !busy && !submitted,
                            keyboardType: e.key == 'email'
                                ? TextInputType.emailAddress
                                : e.key == 'mobile_number'
                                    ? TextInputType.phone
                                    : TextInputType.text,
                            decoration: InputDecoration(
                                labelText: doctorLabels[e.key]))),
                ],
                TextButton.icon(
                    onPressed: busy || submitted
                        ? null
                        : () => setState(() {
                              additionalDoctors.add({
                                for (final key in doctorLabels.keys)
                                  key: TextEditingController(),
                              });
                            }),
                    icon: const Icon(Icons.add),
                    label: const Text('Add doctor')),
                if (message != null) Text(message!),
                FilledButton(
                    onPressed: busy || submitted ? null : submit,
                    child: Text(busy
                        ? 'Submitting...'
                        : submitted
                            ? 'Submitted'
                            : 'Register')),
              ]))));
}
