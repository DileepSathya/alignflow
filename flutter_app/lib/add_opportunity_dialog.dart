import 'error_notifications.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'opportunity_theme.dart';
import 'package:desktop_drop/desktop_drop.dart';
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
  final focus = {
    for (final key in [...fields.keys, 'state', 'photos']) key: FocusNode()
  };
  final anchors = {
    for (final key in [...fields.keys, 'state', 'photos']) key: GlobalKey()
  };
  bool saving = false, picking = false, validated = false, closing = false;
  String? photoError;
  bool get dirty =>
      inputs.values.any((c) => c.text.isNotEmpty) ||
      photos.isNotEmpty ||
      notes.any((c) => c.text.isNotEmpty) ||
      state != widget.initial?['state'] ||
      retained.length != widget.photos.length;
  Future<void> close() async {
    if (closing) return;
    final discard = !dirty ||
        await showDialog<bool>(
                context: context,
                builder: (context) => AlertDialog(
                        title: const Text('Discard this opportunity?'),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(context, false),
                              child: const Text('Keep editing')),
                          FilledButton(
                              onPressed: () => Navigator.pop(context, true),
                              child: const Text('Discard')),
                        ])) ==
            true;
    if (discard && mounted) {
      setState(() => closing = true);
      Navigator.pop(context);
    }
  }

  String? validate(String name, String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) {
      return name == 'email'
          ? null
          : 'Enter ${name == 'contact_number' ? 'a contact number' : 'the ${fields[name]!.toLowerCase()}'}.';
    }
    final limit = {
      'clinic_name': 100,
      'doctor_name': 100,
      'address': 250,
      'city': 60
    }[name];
    if (limit != null && text.length > limit) {
      return 'Use $limit characters or fewer.';
    }
    if (name == 'email' &&
        !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(text)) {
      return 'Enter a valid email address.';
    }
    if (name == 'contact_number' && !RegExp(r'^\d{10}$').hasMatch(text)) {
      return 'Enter a 10-digit number.';
    }
    return null;
  }

  Future<void> firstError(String name) async {
    final target = anchors[name]!.currentContext;
    if (target != null) {
      await Scrollable.ensureVisible(target,
          duration: const Duration(milliseconds: 200));
    }
    if (mounted) focus[name]!.requestFocus();
  }

  String? _error;

  String? get error => _error;

  set error(String? value) {
    _error = value;
    if (value != null) ErrorNotifications.show(value);
  }

  int get count => retained.length + photos.length;
  int? get id => widget.initial?['opportunity_id'] as int?;

  @override
  void dispose() {
    for (final controller in [...inputs.values, ...notes]) {
      controller.dispose();
    }
    for (final node in focus.values) {
      node.dispose();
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
      setState(() {
        photos.addAll(selected);
        photoError = null;
      });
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
      if (mounted) {
        setState(() => error = 'Could not open the photo. Please try again.');
      }
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  Future<void> save() async {
    setState(() {
      validated = true;
      photoError = count == 0 ? 'Add at least one photo.' : null;
    });
    final valid = form.currentState!.validate();
    final invalid = [
      'clinic_name',
      'doctor_name',
      'contact_number',
      'email',
      'address',
      'state',
      'city',
      'photos'
    ].where((key) => key == 'state'
        ? state == null
        : key == 'photos'
            ? count == 0
            : validate(key, inputs[key]!.text) != null);
    if (!valid || count == 0) {
      if (invalid.isNotEmpty) await firstError(invalid.first);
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
      if (mounted) {
        setState(() => closing = true);
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => error = "Couldn't save the opportunity. Try again.");
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Widget label(String text) => Text(text,
      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500));
  Widget input(String name) => Column(
          key: anchors[name],
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            label(fields[name]!),
            const SizedBox(height: 6),
            OpportunityFocusRing(
                child: TextFormField(
                    controller: inputs[name],
                    focusNode: focus[name],
                    autofocus: name == 'clinic_name',
                    enabled: !saving,
                    autovalidateMode: validated
                        ? AutovalidateMode.onUserInteraction
                        : AutovalidateMode.disabled,
                    minLines: name == 'address' ? 2 : 1,
                    maxLines: name == 'address' ? 5 : 1,
                    autocorrect: !['clinic_name', 'doctor_name'].contains(name),
                    textInputAction: name == 'address'
                        ? TextInputAction.newline
                        : TextInputAction.next,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: name == 'contact_number'
                        ? TextInputType.phone
                        : name == 'email'
                            ? TextInputType.emailAddress
                            : name == 'address'
                                ? TextInputType.multiline
                                : TextInputType.text,
                    inputFormatters: name == 'contact_number'
                        ? [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(10)
                          ]
                        : null,
                    decoration: InputDecoration(
                        constraints: BoxConstraints(
                            minHeight: name == 'address' ? 76 : 44),
                        contentPadding: name == 'address'
                            ? const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 16)
                            : null,
                        semanticCounterText: fields[name],
                        hintText: const {
                          'clinic_name': 'clinic name',
                          'doctor_name': "Doctor's name",
                          'contact_number': '10-digit mobile number',
                          'email': 'name@example.com',
                          'address': 'Street, area, landmark',
                          'city': 'City'
                        }[name]),
                    validator: (value) => validate(name, value))),
          ]);
  Widget stateInput() => Column(
          key: anchors['state'],
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            label('State'),
            const SizedBox(height: 6),
            OpportunityFocusRing(
                child: DropdownButtonFormField<String>(
                    initialValue: state,
                    focusNode: focus['state'],
                    isExpanded: true,
                    autovalidateMode: validated
                        ? AutovalidateMode.onUserInteraction
                        : AutovalidateMode.disabled,
                    hint: const Text('Select state'),
                    decoration: const InputDecoration(
                        constraints: BoxConstraints(minHeight: 44)),
                    items: {...opportunityStates, if (state != null) state!}
                        .map((value) =>
                            DropdownMenuItem(value: value, child: Text(value)))
                        .toList(),
                    onChanged: saving
                        ? null
                        : (value) => setState(() => state = value),
                    validator: (value) =>
                        value == null ? 'Select a state.' : null)),
          ]);
  Future<void> drop(DropDoneDetails details) async {
    if (saving || picking) return;
    try {
      OpportunityPhotoService.validateCount(details.files.length, 4 - count);
      final selected = <OpportunityPhoto>[];
      for (final file in details.files) {
        if (!RegExp(r'\.(jpg|jpeg|png|webp)$', caseSensitive: false)
            .hasMatch(file.name)) {
          throw PlatformException(
              code: 'type', message: "This file type isn't supported.");
        }
        if (await file.length() > 12 * 1024 * 1024) {
          throw PlatformException(
              code: 'size', message: 'Each photo must be 12 MB or smaller.');
        }
        selected.add(OpportunityPhoto(await file.readAsBytes()));
      }
      if (mounted) {
        setState(() {
          photos.addAll(selected);
          photoError = null;
        });
      }
    } on PlatformException catch (e) {
      if (mounted) setState(() => photoError = e.message);
    } catch (_) {
      if (mounted) {
        setState(
            () => photoError = 'Could not open the photo. Please try again.');
      }
    }
  }

  Widget photoSection(bool phone) => Column(
          key: anchors['photos'],
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              label('Photos'),
              const Spacer(),
              Semantics(
                  liveRegion: true,
                  child: Text('$count/4',
                      style: const TextStyle(
                          fontSize: 13, color: OpportunityTheme.secondary)))
            ]),
            const SizedBox(height: 8),
            LayoutBuilder(
                builder: (context, box) =>
                    Wrap(spacing: 12, runSpacing: 12, children: [
                      for (final photoId in retained)
                        photoTile(
                            OpportunityImage(
                                api: widget.api, id: id!, photoId: photoId),
                            () => setState(() => retained.remove(photoId)),
                            phone ? (box.maxWidth - 12) / 2 : 160),
                      for (final photo in photos)
                        photoTile(
                            Image.memory(photo.bytes, fit: BoxFit.cover),
                            () => setState(() => photos.remove(photo)),
                            phone ? (box.maxWidth - 12) / 2 : 160),
                    ])),
            if (count > 0) const SizedBox(height: 12),
            DropTarget(
                onDragDone: drop,
                child: CustomPaint(
                    foregroundPainter: _UploadBorder(photoError != null),
                    child: Container(
                        padding: EdgeInsets.all(phone ? 16 : 20),
                        decoration: BoxDecoration(
                            color: OpportunityTheme.muted,
                            borderRadius: BorderRadius.circular(12)),
                        child: Column(
                            crossAxisAlignment: phone
                                ? CrossAxisAlignment.stretch
                                : CrossAxisAlignment.center,
                            children: [
                              const Center(
                                  child: CircleAvatar(
                                      radius: 20,
                                      backgroundColor: OpportunityTheme.tint,
                                      child: Icon(Icons.file_upload_outlined,
                                          color: OpportunityTheme.primary))),
                              const SizedBox(height: 12),
                              const Text('Add at least one photo',
                                  textAlign: TextAlign.center,
                                  style:
                                      TextStyle(fontWeight: FontWeight.w500)),
                              const SizedBox(height: 4),
                              Text(
                                  count == 4
                                      ? 'Photo limit reached. Remove a photo to add another.'
                                      : 'You can add up to 4 photos.',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                      fontSize: 13,
                                      color: OpportunityTheme.secondary)),
                              const SizedBox(height: 12),
                              OutlinedButton(
                                  onPressed: saving || picking || count >= 4
                                      ? null
                                      : pick,
                                  child: Text(picking
                                      ? 'Opening picker…'
                                      : 'Upload photo')),
                            ])))),
            if (photoError != null)
              Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Semantics(
                      liveRegion: true,
                      child: Text('⚠ $photoError',
                          style: const TextStyle(
                              color: Color(0xFFB3261E), fontSize: 13)))),
          ]);
  Widget photoTile(Widget image, VoidCallback remove, double width) => SizedBox(
      width: width,
      height: 120,
      child: Stack(fit: StackFit.expand, children: [
        ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: GestureDetector(
                onTap: () => showDialog<void>(
                    context: context,
                    builder: (_) => Dialog(
                        child: SizedBox(
                            width: 720,
                            height: 540,
                            child: InteractiveViewer(child: image)))),
                child: image)),
        Positioned(
            top: 0,
            right: 0,
            child: IconButton.filledTonal(
                tooltip: 'Remove photo',
                onPressed: saving || picking ? null : remove,
                icon: const Icon(Icons.close, size: 16))),
      ]));
  Widget footer(bool phone) {
    final cancel =
        OutlinedButton(onPressed: close, child: const Text('Cancel'));
    final saveButton = FilledButton(
        onPressed: saving || picking ? null : save,
        child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (saving) ...[
                const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2)),
                const SizedBox(width: 8)
              ],
              const Text('Save opportunity')
            ]));
    return Container(
        padding:
            EdgeInsets.symmetric(horizontal: phone ? 16 : 24, vertical: 16),
        decoration: BoxDecoration(
            color: phone ? Colors.white : OpportunityTheme.muted,
            border:
                const Border(top: BorderSide(color: OpportunityTheme.outline))),
        child: phone
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [saveButton, const SizedBox(height: 8), cancel])
            : Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [cancel, const SizedBox(width: 12), saveButton]));
  }

  Widget body(bool phone) => Padding(
      padding: EdgeInsets.all(phone ? 16 : 24),
      child: Form(
          key: form,
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (error != null) ...[
              Semantics(liveRegion: true, child: const SizedBox.shrink()),
              const SizedBox(height: 16)
            ],
            LayoutBuilder(
                builder: (context, box) =>
                    Wrap(spacing: 16, runSpacing: phone ? 16 : 24, children: [
                      for (final name in [
                        'clinic_name',
                        'doctor_name',
                        'contact_number',
                        'email',
                        'address',
                        'state',
                        'city'
                      ])
                        SizedBox(
                            width: phone || name == 'address'
                                ? box.maxWidth
                                : (box.maxWidth - 16) / 2,
                            child:
                                name == 'state' ? stateInput() : input(name)),
                    ])),
            SizedBox(height: phone ? 16 : 24),
            photoSection(phone),
            SizedBox(height: phone ? 16 : 24),
            if (id == null) ...[
              for (final note in notes)
                Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                              child: TextFormField(
                                  controller: note,
                                  enabled: !saving,
                                  minLines: 2,
                                  maxLines: 5,
                                  maxLength: 500,
                                  decoration: const InputDecoration(
                                      labelText: 'Note',
                                      constraints:
                                          BoxConstraints(minHeight: 76)))),
                          IconButton(
                              tooltip: 'Remove note',
                              onPressed: saving
                                  ? null
                                  : () {
                                      setState(() => notes.remove(note));
                                      note.dispose();
                                    },
                              icon: const Icon(Icons.close)),
                        ])),
              Flex(
                  direction: phone ? Axis.vertical : Axis.horizontal,
                  crossAxisAlignment: phone
                      ? CrossAxisAlignment.stretch
                      : CrossAxisAlignment.center,
                  children: [
                    if (phone)
                      Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            label('Follow-up note (optional)'),
                            const Text('Record what was discussed.',
                                style: TextStyle(
                                    fontSize: 13,
                                    color: OpportunityTheme.secondary))
                          ])
                    else
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            label('Follow-up note (optional)'),
                            const Text('Record what was discussed.',
                                style: TextStyle(
                                    fontSize: 13,
                                    color: OpportunityTheme.secondary))
                          ])),
                    if (phone) const SizedBox(height: 8),
                    OutlinedButton.icon(
                        onPressed: saving
                            ? null
                            : () => setState(
                                () => notes.add(TextEditingController())),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Add note')),
                  ]),
            ],
          ])));
  @override
  Widget build(BuildContext context) {
    final phone = MediaQuery.sizeOf(context).width < 600;
    final title = id == null ? 'Add new opportunity' : 'Edit opportunity';
    final header = Container(
        padding: EdgeInsets.symmetric(
            horizontal: phone ? 8 : 24, vertical: phone ? 6 : 20),
        decoration: const BoxDecoration(
            border:
                Border(bottom: BorderSide(color: OpportunityTheme.outline))),
        child: Row(children: [
          if (phone)
            IconButton(
                tooltip: 'Close',
                onPressed: close,
                icon: const Icon(Icons.close)),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(title,
                    style: TextStyle(
                        fontSize: phone ? 18 : 20,
                        fontWeight: FontWeight.w600)),
                if (!phone)
                  const Text('Add a clinic you are following up with.',
                      style: TextStyle(
                          fontSize: 13, color: OpportunityTheme.secondary))
              ])),
          if (!phone)
            IconButton(
                tooltip: 'Close',
                onPressed: close,
                icon: const Icon(Icons.close)),
        ]));
    return Theme(
        data: OpportunityTheme.data,
        child: PopScope(
            canPop: closing || !dirty,
            onPopInvokedWithResult: (didPop, result) {
              if (!didPop) close();
            },
            child: CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.escape): close
                },
                child: FocusTraversalGroup(
                    child: phone
                        ? Scaffold(
                            backgroundColor: Colors.white,
                            body: SafeArea(
                                child: Column(children: [
                              header,
                              Expanded(
                                  child: SingleChildScrollView(
                                      child: Column(children: [
                                body(phone),
                                footer(phone)
                              ])))
                            ])))
                        : Dialog(
                            backgroundColor: Colors.white,
                            surfaceTintColor: Colors.transparent,
                            insetPadding: const EdgeInsets.all(16),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16)),
                            clipBehavior: Clip.antiAlias,
                            child: SizedBox(
                                width: 680,
                                child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      header,
                                      Flexible(
                                          child: SingleChildScrollView(
                                              child: body(phone))),
                                      footer(phone)
                                    ])))))));
  }
}

class _UploadBorder extends CustomPainter {
  const _UploadBorder(this.error);
  final bool error;
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
          Offset.zero & size, const Radius.circular(12)));
    final paint = Paint()
      ..color = error ? const Color(0xFFB3261E) : const Color(0xFFB9C9CE)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final metric in path.computeMetrics()) {
      for (double distance = 0; distance < metric.length; distance += 9) {
        canvas.drawPath(metric.extractPath(distance, distance + 5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _UploadBorder oldDelegate) =>
      error != oldDelegate.error;
}
