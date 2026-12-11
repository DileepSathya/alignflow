import 'error_notifications.dart';
import 'package:flutter/material.dart';
import 'api.dart';
import 'opportunity_widgets.dart';
import 'opportunity_page.dart';

class AddClinicDialog extends StatefulWidget {
  const AddClinicDialog(
      {super.key, required this.api, this.initialOpportunity});
  final Map<String, dynamic>? initialOpportunity;
  final Api api;
  @override
  State<AddClinicDialog> createState() => _AddClinicDialogState();
}

class _Doctor {
  final name = TextEditingController();
  final role = TextEditingController();
  final phone = TextEditingController();
  final email = TextEditingController();
  bool get empty =>
      [name, role, phone, email].every((c) => c.text.trim().isEmpty);
  Map<String, String> get json => {
        'name': name.text.trim(),
        'clinical_role': role.text.trim(),
        'mobile_number': phone.text.trim(),
        'email': email.text.trim()
      };
  void dispose() {
    for (final c in [name, role, phone, email]) {
      c.dispose();
    }
  }
}

class _AddClinicDialogState extends State<AddClinicDialog> {
  final clinicKey = GlobalKey<FormState>();
  final adminKey = GlobalKey<FormState>();
  final clinic = TextEditingController(),
      contact = TextEditingController(),
      email = TextEditingController(),
      address = TextEditingController(),
      state = TextEditingController(),
      city = TextEditingController(),
      username = TextEditingController(),
      password = TextEditingController();
  final doctors = <_Doctor>[_Doctor()];
  static const states = opportunityStates;
  int step = 0, open = 0;
  bool submitted = false, saving = false, showPassword = false;
  String? usernameError;
  String? _error;
  String? get error => _error;
  set error(String? value) {
    _error = value;
    if (value != null) ErrorNotifications.show(value);
  }

  _Doctor? removedDoctor;
  int? removedIndex;
  final scrollController = ScrollController();
  final clinicFocus = FocusNode(),
      contactFocus = FocusNode(),
      emailFocus = FocusNode(),
      addressFocus = FocusNode(),
      stateFocus = FocusNode(),
      cityFocus = FocusNode(),
      usernameFocus = FocusNode(),
      passwordFocus = FocusNode(),
      doctorFocus = FocusNode();
  bool useOpportunity = false;
  int? opportunityId;
  String? opportunityLabel;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialOpportunity;
    if (initial != null) chooseOpportunity(initial);
  }

  void chooseOpportunity(Map<String, dynamic> row) {
    useOpportunity = true;
    opportunityId = row['opportunity_id'] as int;
    opportunityLabel =
        '${row['clinic_name']} · ${row['doctor_name']} · ${row['city']}';
    clinic.text = row['clinic_name'] as String;
    contact.text = row['contact_number'] as String;
    email.text = row['email'] as String? ?? '';
    address.text = row['address'] as String;
    state.text = row['state'] as String;
    city.text = row['city'] as String;
    doctors.first.name.text = row['doctor_name'] as String;
    doctors.first.phone.text = contact.text;
    error = null;
  }

  Future<void> pickOpportunity() async {
    final row = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Select Opportunity'),
        content: SizedBox(
            width: 540,
            height: 420,
            child: OpportunityPage(api: widget.api, picker: true)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'))
        ],
      ),
    );
    if (mounted && row != null) setState(() => chooseOpportunity(row));
  }

  @override
  void dispose() {
    for (final c in [
      clinic,
      contact,
      email,
      address,
      state,
      city,
      username,
      password
    ]) {
      c.dispose();
    }
    for (final d in doctors) {
      d.dispose();
    }
    removedDoctor?.dispose();
    scrollController.dispose();
    for (final node in [
      clinicFocus,
      contactFocus,
      emailFocus,
      addressFocus,
      stateFocus,
      cityFocus,
      usernameFocus,
      passwordFocus,
      doctorFocus
    ]) {
      node.dispose();
    }
    super.dispose();
  }

  void focusFirstError() {
    FocusNode? target;
    if (step == 0) {
      if (clinic.text.trim().isEmpty) {
        target = clinicFocus;
      } else if (phone(contact.text) != null) {
        target = contactFocus;
      } else if (mail(email.text) != null) {
        target = emailFocus;
      } else if (address.text.trim().isEmpty) {
        target = addressFocus;
      } else if (state.text.trim().isEmpty) {
        target = stateFocus;
      } else if (city.text.trim().isEmpty) {
        target = cityFocus;
      }
    } else {
      if (username.text.trim().isEmpty || usernameError != null) {
        target = usernameFocus;
      } else if (password.text.length < 8) {
        target = passwordFocus;
      } else {
        target = doctorFocus;
      }
    }
    final selected = target;
    if (selected == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      selected.requestFocus();
      final fieldContext = selected.context;
      if (fieldContext != null) {
        Scrollable.ensureVisible(fieldContext,
            duration: const Duration(milliseconds: 250), alignment: 0.1);
      }
    });
  }

  String? required(String? v, String message) =>
      v == null || v.trim().isEmpty ? message : null;
  String? phone(String? v) => v != null &&
          v.trim().isNotEmpty &&
          !RegExp(r'^\d{10}$').hasMatch(v.trim())
      ? 'Enter a 10-digit number'
      : null;
  String? mail(String? v) => v != null &&
          v.trim().isNotEmpty &&
          !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v.trim())
      ? 'Enter a complete email address'
      : null;
  Widget field(TextEditingController c, String label, String hint,
          String? Function(String?) validator,
          {TextInputType? keyboard,
          bool obscure = false,
          String? helper,
          Widget? suffix,
          ValueChanged<String>? changed,
          FocusNode? focus,
          Key? key}) =>
      TextFormField(
          key: key,
          controller: c,
          focusNode: focus,
          enabled: !saving,
          keyboardType: keyboard,
          obscureText: obscure,
          validator: validator,
          onChanged: changed,
          autovalidateMode: submitted
              ? AutovalidateMode.onUserInteraction
              : AutovalidateMode.disabled,
          decoration: InputDecoration(
              labelText: label,
              hintText: hint,
              floatingLabelBehavior: FloatingLabelBehavior.always,
              helperText: helper,
              suffixIcon: suffix));
  Widget fieldsRow(List<Widget> fields, bool narrow) => narrow
      ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < fields.length; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            fields[i]
          ]
        ])
      : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var i = 0; i < fields.length; i++) ...[
            if (i > 0) const SizedBox(width: 12),
            Expanded(child: fields[i])
          ]
        ]);
  Widget location(String label, TextEditingController c, List<String> values,
          bool enabled, ValueChanged<String>? changed) =>
      DropdownMenu<String>(
          controller: c,
          focusNode: stateFocus,
          enabled: enabled && !saving,
          enableFilter: true,
          requestFocusOnTap: true,
          label: Text(label),
          hintText:
              enabled ? 'Select ${label.toLowerCase()}' : 'Select state first',
          inputDecorationTheme: Theme.of(context).inputDecorationTheme.copyWith(
                floatingLabelBehavior: FloatingLabelBehavior.always,
              ),
          expandedInsets: EdgeInsets.zero,
          dropdownMenuEntries:
              values.map((v) => DropdownMenuEntry(value: v, label: v)).toList(),
          onSelected: (v) {
            if (v != null) {
              changed?.call(v);
              setState(() {});
            }
          });
  bool validateStep1() {
    setState(() => submitted = true);
    final fieldsValid = clinicKey.currentState!.validate();
    final valid = fieldsValid && state.text.trim().isNotEmpty;
    if (!valid) focusFirstError();
    return valid;
  }

  void next() {
    if (useOpportunity && opportunityId == null) {
      setState(() => error = 'Select an existing opportunity.');
      return;
    }
    if (validateStep1()) {
      setState(() {
        step = 1;
        submitted = false;
        error = null;
      });
    }
  }

  void addDoctor() {
    setState(() => submitted = true);
    if (adminKey.currentState!.validate()) {
      setState(() {
        doctors.add(_Doctor());
        open = doctors.length - 1;
        submitted = false;
      });
      focusDoctor();
    } else {
      focusFirstError();
    }
  }

  void focusDoctor() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          doctorFocus.requestFocus();
          if (doctorFocus.context != null) {
            Scrollable.ensureVisible(doctorFocus.context!,
                duration: const Duration(milliseconds: 250));
          }
        }
      });

  void editDoctor(int index) {
    setState(() => submitted = true);
    if (adminKey.currentState!.validate()) {
      setState(() {
        open = index;
        submitted = false;
      });
      focusDoctor();
    } else {
      focusFirstError();
    }
  }

  void removeDoctor(int index) {
    if (saving || doctors.length == 1) return;
    final removed = doctors.removeAt(index);
    removedDoctor?.dispose();
    removedDoctor = removed;
    removedIndex = index;
    setState(() {
      if (open == index) {
        open = index < doctors.length ? index : doctors.length - 1;
      } else if (open > index) {
        open--;
      }
    });
  }

  void undoRemove() {
    final removed = removedDoctor;
    final index = removedIndex;
    if (removed == null || index == null) return;
    setState(() {
      doctors.insert(index, removed);
      open = index;
      removedDoctor = null;
      removedIndex = null;
    });
  }

  Future<void> save() async {
    if (saving) return;
    if (open > 0 && doctors[open].empty) {
      final discarded = doctors.removeAt(open);
      setState(() {
        open = doctors.length - 1;
        submitted = false;
      });
      discarded.dispose();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) save();
      });
      return;
    }
    setState(() => submitted = true);
    if (!adminKey.currentState!.validate()) {
      focusFirstError();
      return;
    }
    setState(() {
      saving = true;
      error = null;
      usernameError = null;
    });
    try {
      await widget.api.request('POST', '/api/clinics', {
        if (useOpportunity) 'opportunity_id': opportunityId,
        'clinic_name': clinic.text.trim(),
        'contact_number': contact.text.trim(),
        'email': email.text.trim(),
        'business_address': address.text.trim(),
        'state': state.text.trim(),
        'city': city.text.trim(),
        'admin_username': username.text.trim(),
        'admin_password': password.text,
        'clinicians': doctors.map((d) => d.json).toList()
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      final reason = e.toString();
      setState(() {
        if (reason.toLowerCase().contains('username')) {
          usernameError = 'This username is taken';
        } else {
          error = reason;
          if (RegExp(r'state|city|clinic name|address', caseSensitive: false)
              .hasMatch(reason)) {
            step = 0;
          }
        }
      });
      if (usernameError != null) adminKey.currentState?.validate();
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> dismiss() async {
    if (saving) return;
    if ([clinic, contact, email, address, state, city, username, password]
            .every((c) => c.text.isEmpty) &&
        doctors.every((d) => d.empty)) {
      Navigator.pop(context);
      return;
    }
    final discard = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('Discard clinic?'),
                content: const Text('Entered information will be lost.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Keep editing')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Discard'))
                ]));
    if (discard == true && mounted) Navigator.pop(context);
  }

  Widget clinicForm(bool narrow) => Form(
      key: clinicKey,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 8, children: [
          ChoiceChip(
            label: const Text('New Clinic'),
            selected: !useOpportunity,
            onSelected: (_) => setState(() {
              if (useOpportunity && opportunityId != null) {
                for (final controller in [
                  clinic,
                  contact,
                  email,
                  address,
                  state,
                  city,
                  doctors.first.name,
                  doctors.first.phone
                ]) {
                  controller.clear();
                }
              }
              useOpportunity = false;
              opportunityId = null;
              opportunityLabel = null;
              error = null;
            }),
          ),
          ChoiceChip(
            label: const Text('Existing Opportunity'),
            selected: useOpportunity,
            onSelected: (_) => setState(() {
              useOpportunity = true;
              error = null;
            }),
          ),
        ]),
        if (useOpportunity)
          OutlinedButton(
            onPressed: pickOpportunity,
            child: Text(opportunityLabel ?? 'Select Opportunity'),
          ),
        const SizedBox(height: 10),
        const Text('Clinic details'),
        const SizedBox(height: 10),
        fieldsRow([
          field(clinic, 'Clinic name', 'Enter name',
              (v) => required(v, 'Enter the clinic name'),
              focus: clinicFocus),
          field(contact, 'Contact number (optional)', '10-digit number', phone,
              keyboard: TextInputType.phone, focus: contactFocus)
        ], narrow),
        const SizedBox(height: 12),
        fieldsRow([
          field(email, 'Email (optional)', 'name@example.com', mail,
              keyboard: TextInputType.emailAddress, focus: emailFocus),
          field(address, 'Address', 'Building, street, area',
              (v) => required(v, 'Enter the address'),
              focus: addressFocus)
        ], narrow),
        const SizedBox(height: 20),
        const Text('Location'),
        const SizedBox(height: 10),
        fieldsRow([
          location('State', state, states, true, (_) => city.clear()),
          field(
              city, 'City', 'Enter city', (v) => required(v, 'Enter the city'),
              focus: cityFocus)
        ], narrow),
        if (submitted && state.text.trim().isEmpty)
          const Text('Select a state', style: TextStyle(color: Colors.red)),
      ]));
  Widget doctorFields(_Doctor d, bool narrow) => Column(children: [
        fieldsRow([
          field(d.name, 'Doctor name', 'Enter name',
              (v) => required(v, "Enter the doctor's name"),
              focus: doctorFocus, key: ValueKey(d)),
          field(d.role, 'Designation', 'e.g. Orthodontist',
              (v) => required(v, 'Enter a designation'))
        ], narrow),
        const SizedBox(height: 12),
        fieldsRow([
          field(d.phone, 'Contact number (optional)', '10-digit number', phone,
              keyboard: TextInputType.phone),
          field(d.email, 'Email (optional)', 'name@example.com', mail,
              keyboard: TextInputType.emailAddress)
        ], narrow),
      ]);
  Widget adminForm(bool narrow) => Form(
      key: adminKey,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Admin account'),
        const SizedBox(height: 10),
        field(username, 'Username', 'Choose a username',
            (v) => usernameError ?? required(v, 'Enter a username'),
            focus: usernameFocus, changed: (_) {
          if (usernameError != null) setState(() => usernameError = null);
        }),
        const SizedBox(height: 12),
        field(
            password,
            'Password',
            'Create a password',
            (v) =>
                v == null || v.length < 8 ? 'Use at least 8 characters' : null,
            obscure: !showPassword,
            focus: passwordFocus,
            helper: 'At least 8 characters',
            suffix: IconButton(
                tooltip: showPassword ? 'Hide password' : 'Show password',
                onPressed: saving
                    ? null
                    : () => setState(() => showPassword = !showPassword),
                icon: Icon(
                    showPassword ? Icons.visibility_off : Icons.visibility))),
        const SizedBox(height: 20),
        const Text('Doctors'),
        const SizedBox(height: 10),
        for (var i = 0; i < doctors.length; i++)
          Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                  child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(children: [
                        Row(children: [
                          Expanded(
                              child: Text(
                                  open == i
                                      ? 'Doctor ${i + 1}'
                                      : '${doctors[i].name.text} · ${doctors[i].role.text}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600))),
                          if (open != i)
                            IconButton(
                                tooltip: 'Edit doctor ${i + 1}',
                                onPressed: saving ? null : () => editDoctor(i),
                                icon: const Icon(Icons.edit_outlined)),
                          if (doctors.length > 1)
                            IconButton(
                                tooltip: 'Remove doctor ${i + 1}',
                                onPressed:
                                    saving ? null : () => removeDoctor(i),
                                icon: const Icon(Icons.delete_outline))
                        ]),
                        if (open == i) doctorFields(doctors[i], narrow),
                      ])))),
        OutlinedButton.icon(
            onPressed: saving ? null : addDoctor,
            icon: const Icon(Icons.add),
            label: const Text('Add doctor')),
      ]));
  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final body =
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
            child: Text('Add clinic',
                style: TextStyle(
                    fontSize: narrow ? 20 : 24, fontWeight: FontWeight.w500))),
        IconButton(
            tooltip: 'Close dialog',
            onPressed: saving ? null : dismiss,
            icon: const Icon(Icons.close))
      ]),
      const SizedBox(height: 12),
      Text(step == 0 ? 'Clinic · 1 of 2' : 'Admin and doctors · 2 of 2'),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(
            child: Container(
                height: 4, color: Theme.of(context).colorScheme.primary)),
        const SizedBox(width: 8),
        Expanded(
            child: Container(
                height: 4,
                color: step == 1
                    ? Theme.of(context).colorScheme.primary
                    : const Color(0xFFB9C7CB)))
      ]),
      const SizedBox(height: 16),
      Expanded(
          child: SingleChildScrollView(
              controller: scrollController,
              child: step == 0 ? clinicForm(narrow) : adminForm(narrow))),
      if (step == 1 && removedDoctor != null)
        Row(children: [
          const Expanded(child: Text('Doctor removed')),
          TextButton(
              onPressed: saving ? null : undoRemove, child: const Text('Undo'))
        ]),
      if (error != null)
        Padding(
            padding: const EdgeInsets.only(top: 8),
            child: const SizedBox.shrink()),
      const SizedBox(height: 12),
      Row(children: [
        TextButton(
            onPressed: saving
                ? null
                : (step == 0 ? dismiss : () => setState(() => step = 0)),
            child: Text(step == 0 ? 'Cancel' : 'Back')),
        if (!narrow) const Spacer(),
        if (narrow) const SizedBox(width: 12),
        if (narrow)
          Expanded(
              child: FilledButton(
                  onPressed: saving ? null : (step == 0 ? next : save),
                  child: saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : Text(step == 0 ? 'Next' : 'Add clinic')))
        else
          FilledButton(
              onPressed: saving ? null : (step == 0 ? next : save),
              child: saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(step == 0 ? 'Next' : 'Add clinic'))
      ]),
    ]);
    return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop && !saving) {
            if (step == 1) {
              setState(() => step = 0);
            } else {
              dismiss();
            }
          }
        },
        child: narrow
            ? Dialog.fullscreen(
                child: Padding(padding: const EdgeInsets.all(16), child: body))
            : Dialog(
                child: ConstrainedBox(
                    constraints:
                        const BoxConstraints(maxWidth: 720, maxHeight: 760),
                    child: Padding(
                        padding: const EdgeInsets.all(28), child: body))));
  }
}
