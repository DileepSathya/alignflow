import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'opportunity_photo_service.dart';
import 'opportunity_widgets.dart';

class AddOpportunityDialog extends StatefulWidget {
  const AddOpportunityDialog(
      {super.key, required this.api, this.initial, this.photos = const []});
  final Api api;
  final Map<String, dynamic>? initial;
  final List<String> photos;

  @override
  State<AddOpportunityDialog> createState() => _AddOpportunityDialogState();
}

class _AddOpportunityDialogState extends State<AddOpportunityDialog> {
  static const fields = {
    'clinic_name': 'Clinic name',
    'doctor_name': 'Doctor name',
    'contact_number': 'Contact number',
    'email': 'Email (optional)',
    'address': 'Address',
    'city': 'City',
  };
  final form = GlobalKey<FormState>();
  late final inputs = {
    for (final key in fields.keys)
      key: TextEditingController(text: widget.initial?[key]?.toString()),
  };
  late final retained = [...widget.photos];
  late String? state = widget.initial?['state'] as String?;
  final photos = <OpportunityPhoto>[];
  final notes = <TextEditingController>[];
  bool saving = false, picking = false;
  String? error;
  int get count => retained.length + photos.length;
  int? get id => widget.initial?['opportunity_id'] as int?;

  @override
  void dispose() {
    for (final controller in [...inputs.values, ...notes]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> pick() async {
    if (count >= 4 || picking) return;
    setState(() {
      picking = true;
      error = null;
    });
    try {
      final selected =
          await OpportunityPhotoService.pickMany(remaining: 4 - count);
      if (!mounted) return;
      OpportunityPhotoService.validateCount(selected.length, 4 - count);
      setState(() => photos.addAll(selected));
    } on PlatformException catch (e) {
      if (!mounted) return;
      final settings =
          ['camera_denied', 'location_denied', 'gps_disabled'].contains(e.code);
      await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
                title: Text(switch (e.code) {
                  'camera_denied' => 'Camera permission disabled',
                  'location_denied' => 'Location permission disabled',
                  'gps_disabled' => 'Location services disabled',
                  _ => 'Could not add photo',
                }),
                content: Text(e.message ?? 'Please try again.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Close')),
                  if (settings)
                    TextButton(
                        onPressed: () async {
                          Navigator.pop(context);
                          await OpportunityPhotoService.settings(e.code);
                        },
                        child: const Text('Open Settings')),
                ],
              ));
    } catch (e) {
      if (mounted)
        setState(() => error = 'Could not open the photo. Please try again.');
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    if (count == 0) {
      setState(() => error = 'Add at least one photo.');
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.api.saveOpportunity({
        for (final field in inputs.entries) field.key: field.value.text.trim(),
        'state': state,
        if (id != null) 'expected_updated_at': widget.initial!['updated_at'],
        'platform': OpportunityPhotoService.android ? 'android' : 'web',
        'retain_photos': retained,
        'captures': [
          for (final photo in photos)
            if (photo.capture != null) photo.capture
        ],
        'notes': [
          for (final note in notes)
            if (note.text.trim().isNotEmpty) {'content': note.text.trim()}
        ],
      }, [
        for (final photo in photos) photo.bytes
      ], opportunityId: id);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Widget input(String name) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          controller: inputs[name],
          enabled: !saving,
          maxLines: name == 'address' ? 2 : 1,
          keyboardType: name == 'contact_number'
              ? TextInputType.phone
              : name == 'email'
                  ? TextInputType.emailAddress
                  : TextInputType.text,
          decoration: InputDecoration(labelText: fields[name]),
          validator: (value) {
            final text = value?.trim() ?? '';
            if (text.isEmpty) return name == 'email' ? null : 'Required';
            if (name == 'email' &&
                !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(text)) {
              return 'Enter a valid email address';
            }
            if (name == 'contact_number' &&
                (!RegExp(r'^\+?[0-9 ()-]{7,24}$').hasMatch(text) ||
                    !RegExp(r'^\d{7,15}$')
                        .hasMatch(text.replaceAll(RegExp(r'\D'), '')))) {
              return 'Enter a valid contact number';
            }
            return null;
          },
        ),
      );

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !saving && !picking,
        child: AlertDialog(
          title: Text(id == null ? 'Add New Opportunity' : 'Edit Opportunity'),
          scrollable: true,
          content: SizedBox(
              width: 560,
              child: Form(
                  key: form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final name
                          in fields.keys.where((name) => name != 'city'))
                        input(name),
                      DropdownButtonFormField<String>(
                        initialValue: state,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'State'),
                        items: {...opportunityStates, if (state != null) state!}
                            .map((value) => DropdownMenuItem(
                                value: value, child: Text(value)))
                            .toList(),
                        onChanged: saving
                            ? null
                            : (value) => setState(() => state = value),
                        validator: (value) =>
                            value == null ? 'Select a state' : null,
                      ),
                      input('city'),
                      Text('Photos ($count/4)'),
                      const Text('Add at least one photo.'),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        for (final photoId in retained)
                          photoTile(
                              OpportunityImage(
                                  key: ValueKey(photoId),
                                  api: widget.api,
                                  id: id!,
                                  photoId: photoId),
                              () => setState(() => retained.remove(photoId))),
                        for (final photo in photos)
                          photoTile(
                              Image.memory(photo.bytes, fit: BoxFit.cover),
                              () => setState(() => photos.remove(photo))),
                      ]),
                      Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed:
                                count == 4 || picking || saving ? null : pick,
                            icon: Icon(OpportunityPhotoService.android
                                ? Icons.camera_alt_outlined
                                : Icons.upload),
                            label: Text(picking
                                ? 'Getting photo…'
                                : OpportunityPhotoService.android
                                    ? 'Take Photo'
                                    : 'Upload Photo'),
                          )),
                      if (id == null) ...[
                        for (final note in notes)
                          NoteField(
                              key: ObjectKey(note),
                              controller: note,
                              enabled: !saving),
                        Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: saving
                                  ? null
                                  : () => setState(
                                      () => notes.add(TextEditingController())),
                              icon: const Icon(Icons.add),
                              label: const Text('Add New Note'),
                            )),
                      ],
                      if (error != null)
                        Text(error!,
                            style: TextStyle(
                                color: Theme.of(context).colorScheme.error)),
                    ],
                  ))),
          actions: [
            TextButton(
                onPressed:
                    saving || picking ? null : () => Navigator.pop(context),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: saving || picking ? null : save,
                child: Text(saving ? 'Saving…' : 'Save Opportunity')),
          ],
        ),
      );

  Widget photoTile(Widget image, VoidCallback remove) => SizedBox(
        width: 88,
        height: 88,
        child: Stack(fit: StackFit.expand, children: [
          image,
          Positioned(
              top: 0,
              right: 0,
              child: IconButton.filledTonal(
                tooltip: 'Remove photo',
                onPressed: saving || picking ? null : remove,
                icon: const Icon(Icons.close, size: 16),
              )),
        ]),
      );
}
