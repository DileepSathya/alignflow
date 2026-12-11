import 'error_notifications.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'add_clinic_dialog.dart';
import 'add_opportunity_dialog.dart';
import 'api.dart';
import 'opportunity_components.dart';
import 'opportunity_photo_service.dart';
import 'opportunity_theme.dart';
import 'opportunity_widgets.dart';

class OpportunityDetails extends StatefulWidget {
  const OpportunityDetails(
      {super.key,
      required this.api,
      required this.id,
      this.pickPhoto,
      this.pickPhotos});
  final Api api;
  final int id;
  final Future<OpportunityPhoto?> Function()? pickPhoto;
  final Future<List<OpportunityPhoto>> Function(int remaining)? pickPhotos;
  @override
  State<OpportunityDetails> createState() => _OpportunityDetailsState();
}

class _OpportunityDetailsState extends State<OpportunityDetails> {
  Map<String, dynamic>? detail;
  List<Map<String, dynamic>> notes = [];
  String? next;
  String? _detailError;
  String? get detailError => _detailError;
  set detailError(String? value) {
    _detailError = value;
    if (value != null) ErrorNotifications.show(value);
  }

  String? _noteError;
  String? get noteError => _noteError;
  set noteError(String? value) {
    _noteError = value;
    if (value != null) ErrorNotifications.show(value);
  }

  String? _photoError;
  String? get photoError => _photoError;
  set photoError(String? value) {
    _photoError = value;
    if (value != null) ErrorNotifications.show(value);
  }

  String? _linkError;
  String? get linkError => _linkError;
  set linkError(String? value) {
    _linkError = value;
    if (value != null) ErrorNotifications.show(value);
  }

  bool loadingNotes = true,
      loadingDetail = true,
      picking = false,
      uploading = false,
      removing = false;
  final pendingPhotos = <OpportunityPhoto>[];
  String get path => '/api/opportunities/${widget.id}';
  List<Map<String, dynamic>> get photos =>
      (detail?['photos'] as List? ?? []).cast<Map<String, dynamic>>();
  @override
  void initState() {
    super.initState();
    load();
    loadNotes();
  }

  Future<void> load() async {
    setState(() {
      loadingDetail = detail == null;
      detailError = null;
    });
    try {
      final result = await widget.api.request('GET', path);
      if (mounted) setState(() => detail = result);
    } catch (e) {
      if (mounted) setState(() => detailError = e.toString());
    } finally {
      if (mounted) setState(() => loadingDetail = false);
    }
  }

  Future<void> loadNotes({bool more = false}) async {
    setState(() {
      loadingNotes = true;
      noteError = null;
    });
    try {
      final result = await widget.api
          .request('GET', '$path/notes${more ? '?before=$next' : ''}');
      if (!mounted) return;
      setState(() {
        notes = [
          if (more) ...notes,
          ...(result['notes'] as List).cast<Map<String, dynamic>>()
        ];
        next = result['next'] as String?;
      });
    } catch (e) {
      if (mounted) setState(() => noteError = e.toString());
    } finally {
      if (mounted) setState(() => loadingNotes = false);
    }
  }

  Future<void> addPhoto() async {
    if (picking || uploading || removing || photos.length >= 4) return;
    setState(() {
      picking = true;
      photoError = null;
    });
    try {
      final remaining = 4 - photos.length;
      final List<OpportunityPhoto> selected;
      if (widget.pickPhotos != null) {
        selected = await widget.pickPhotos!(remaining);
      } else if (widget.pickPhoto != null) {
        final photo = await widget.pickPhoto!();
        selected = [if (photo != null) photo];
      } else {
        selected = await OpportunityPhotoService.pickMany(remaining: remaining);
      }
      if (!mounted || selected.isEmpty) return;
      OpportunityPhotoService.validateCount(selected.length, 4 - photos.length);
      pendingPhotos.addAll(selected);
      await uploadPhoto();
    } on PlatformException catch (e) {
      if (mounted) {
        setState(() => photoError =
            e.message ?? 'Could not open the photo picker. Please try again.');
      }
    } catch (e) {
      if (mounted) {
        setState(() =>
            photoError = 'Could not open the photo picker. Please try again.');
      }
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  Future<void> uploadPhoto() async {
    if (pendingPhotos.isEmpty || uploading) return;
    if (pendingPhotos.length > 4 - photos.length) {
      setState(() => photoError =
          OpportunityPhotoService.capacityMessage(4 - photos.length));
      return;
    }
    setState(() {
      uploading = true;
      photoError = null;
    });
    try {
      final result = await widget.api.addOpportunityPhotos(
          widget.id, pendingPhotos.map((photo) => photo.bytes).toList(),
          captures: [
            for (final photo in pendingPhotos)
              if (photo.capture != null) photo.capture!
          ]);
      if (!mounted) return;
      setState(() {
        detail = result;
        pendingPhotos.clear();
      });
    } catch (e) {
      if (mounted) {
        setState(() => photoError = "Couldn't upload the photo. Try again.");
      }
    } finally {
      if (mounted) setState(() => uploading = false);
    }
  }

  Future<bool> removePhoto(String id) async {
    setState(() {
      removing = true;
      photoError = null;
    });
    try {
      await widget.api.request('DELETE', '$path/photos/$id');
      if (!mounted) return false;
      setState(() {
        detail = {
          ...detail!,
          'photos': photos.where((photo) => photo['photo_id'] != id).toList()
        };
      });
      return true;
    } catch (e) {
      if (mounted) {
        setState(
            () => photoError = 'Could not remove the photo. Please try again.');
      }
      return false;
    } finally {
      if (mounted) setState(() => removing = false);
    }
  }

  Future<void> openPhoto(String id) async {
    await showDialog<void>(
        context: context,
        builder: (context) => _PhotoViewer(
            api: widget.api,
            opportunityId: widget.id,
            photoId: id,
            onRemove: () => removePhoto(id)));
  }

  Future<void> addNote() async {
    final phone = MediaQuery.sizeOf(context).width < 600;
    final saved = phone
        ? await showModalBottomSheet<bool>(
            context: context,
            isScrollControlled: true,
            useSafeArea: true,
            builder: (_) =>
                _AddNoteForm(api: widget.api, path: path, sheet: true))
        : await showDialog<bool>(
            context: context,
            barrierDismissible: false,
            builder: (_) => _AddNoteForm(api: widget.api, path: path));
    if (saved == true && mounted) await loadNotes();
  }

  Future<void> openLink(String scheme, String value) async {
    try {
      if (!await launchUrl(Uri(scheme: scheme, path: value))) {
        throw Exception('Unavailable');
      }
      if (mounted) setState(() => linkError = null);
    } catch (_) {
      if (mounted) {
        setState(() => linkError =
            'Could not open the ${scheme == 'tel' ? 'phone' : 'email'} app.');
      }
    }
  }

  Future<void> edit(bool convert) async {
    final row = detail!['opportunity'] as Map<String, dynamic>;
    final saved = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => convert
            ? AddClinicDialog(api: widget.api, initialOpportunity: row)
            : AddOpportunityDialog(
                api: widget.api,
                initial: row,
                photos: photos.map((p) => p['photo_id'] as String).toList()));
    if (saved == true && mounted) await load();
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: OpportunityTheme.data,
      child: Builder(builder: (context) {
        final width = MediaQuery.sizeOf(context).width;
        final phone = width < 600;
        final row = detail?['opportunity'] as Map<String, dynamic>?;
        return Scaffold(
            appBar: AppBar(
                backgroundColor: Colors.white,
                surfaceTintColor: Colors.transparent,
                toolbarHeight: phone ? 56 : 64,
                automaticallyImplyLeading: false,
                shape: const Border(
                    bottom: BorderSide(color: OpportunityTheme.outline)),
                titleSpacing: phone ? 8 : 24,
                title: Row(children: [
                  if (phone)
                    IconButton(
                        tooltip: 'Back to opportunities',
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.arrow_back))
                  else
                    TextButton.icon(
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.arrow_back, size: 20),
                        label: const Text('Back to opportunities')),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Semantics(
                          header: true,
                          child: Text(
                              row?['clinic_name']?.toString() ?? 'Opportunity',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 20, fontWeight: FontWeight.w600)))),
                ]),
                actions: [
                  if (row != null && row['status'] != 'client')
                    PopupMenuButton<String>(
                        tooltip: 'Opportunity actions',
                        onSelected: (action) => edit(action == 'convert'),
                        itemBuilder: (_) => const [
                              PopupMenuItem(
                                  value: 'edit', child: Text('Edit details')),
                              PopupMenuItem(
                                  value: 'convert',
                                  child: Text('Convert to Clinic')),
                            ])
                ]),
            body: SafeArea(
                top: false,
                child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1008),
                        child: ListView(
                            padding: EdgeInsets.symmetric(
                                horizontal: phone ? 16 : 24,
                                vertical: phone ? 16 : 32),
                            children: [
                              if (loadingDetail) ...[
                                for (var i = 0; i < 3; i++)
                                  Padding(
                                      padding:
                                          const EdgeInsets.only(bottom: 24),
                                      child: _skeleton())
                              ] else if (row == null)
                                _detailFailure(context)
                              else ...[
                                if (detailError != null)
                                  _inlineError(
                                      'Could not refresh this opportunity.',
                                      load),
                                Wrap(
                                    spacing: 16,
                                    runSpacing: 8,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      OpportunityStatus(
                                          row['status'] == 'client',
                                          large: true),
                                      Text(
                                          'Created ${opportunityDate(row['created_at'])}${row['creator_name'] == null ? '' : ' by ${row['creator_name']}'}',
                                          style: const TextStyle(
                                              fontSize: 14,
                                              color:
                                                  OpportunityTheme.secondary)),
                                    ]),
                                SizedBox(height: phone ? 16 : 24),
                                DetailSection(
                                    title: 'Clinic details',
                                    phone: phone,
                                    trailing: row['status'] == 'client'
                                        ? null
                                        : FilledButton.icon(
                                            onPressed:
                                                picking || uploading || removing
                                                    ? null
                                                    : () => edit(true),
                                            icon:
                                                const Icon(Icons.add, size: 18),
                                            label:
                                                const Text('Add to clinics')),
                                    child: LayoutBuilder(
                                        builder: (context, bounds) {
                                      final columns = width < 340
                                          ? 1
                                          : width < 1024
                                              ? 2
                                              : 3;
                                      final itemWidth = (bounds.maxWidth -
                                              (columns - 1) * 32) /
                                          columns;
                                      return Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            Wrap(
                                                spacing: 32,
                                                runSpacing: 24,
                                                children: [
                                                  for (final field in const {
                                                    'doctor_name': 'Doctor',
                                                    'contact_number': 'Contact',
                                                    'email': 'Email',
                                                    'address': 'Address',
                                                    'state': 'State',
                                                    'city': 'City'
                                                  }.entries)
                                                    SizedBox(
                                                        width: itemWidth,
                                                        child: LabelValue(
                                                            label: field.value,
                                                            value: row[field.key]
                                                                        ?.toString()
                                                                        .isNotEmpty ==
                                                                    true
                                                                ? '${row[field.key]}'
                                                                : '—',
                                                            onTap: row[field.key]?.toString().isNotEmpty ==
                                                                        true &&
                                                                    [
                                                                      'contact_number',
                                                                      'email'
                                                                    ].contains(field
                                                                        .key)
                                                                ? () => openLink(
                                                                    field.key == 'email'
                                                                        ? 'mailto'
                                                                        : 'tel',
                                                                    '${row[field.key]}')
                                                                : null)),
                                                ]),
                                            if (linkError != null)
                                              Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                          top: 12),
                                                  child:
                                                      const SizedBox.shrink()),
                                          ]);
                                    })),
                                SizedBox(height: phone ? 16 : 24),
                                photoSection(phone),
                                SizedBox(height: phone ? 16 : 24),
                                DetailSection(
                                    title: 'Follow-up history',
                                    phone: phone,
                                    flush: true,
                                    trailing: OutlinedButton.icon(
                                        onPressed: addNote,
                                        icon: const Icon(Icons.add, size: 18),
                                        label: const Text('Add new note')),
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          for (final note in notes)
                                            NoteTile(
                                                phone: phone,
                                                text: '${note['content']}',
                                                metadata:
                                                    '${note['author']} · ${opportunityDate(note['created_at'])}'),
                                          if (loadingNotes)
                                            Padding(
                                                padding:
                                                    const EdgeInsets.all(16),
                                                child: _skeleton()),
                                          if (!loadingNotes &&
                                              notes.isEmpty &&
                                              noteError == null)
                                            const Padding(
                                                padding: EdgeInsets.all(24),
                                                child: Text('No follow-ups yet',
                                                    style: TextStyle(
                                                        color: OpportunityTheme
                                                            .secondary))),
                                          if (noteError != null)
                                            _inlineError(
                                                'Could not load follow-ups.',
                                                () => loadNotes(
                                                    more: next != null)),
                                          if (next != null &&
                                              !loadingNotes &&
                                              noteError == null)
                                            TextButton(
                                                onPressed: () =>
                                                    loadNotes(more: true),
                                                child: const Text(
                                                    'Load older notes')),
                                        ])),
                              ],
                            ])))));
      }));
  Widget _detailFailure(BuildContext context) => DetailSection(
      title: 'Opportunity unavailable',
      child: Column(children: [
        Text(detailError?.contains('not found') == true
            ? "We couldn't find this opportunity."
            : 'Could not load this opportunity.'),
        const SizedBox(height: 16),
        OutlinedButton(onPressed: load, child: const Text('Try again')),
        TextButton(
            onPressed: () => Navigator.of(context).maybePop(),
            child: const Text('Back to opportunities')),
      ]));
  Widget _inlineError(String message, VoidCallback retry) => Padding(
      padding: const EdgeInsets.all(16),
      child: Wrap(
          spacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            TextButton(onPressed: retry, child: const Text('Try again'))
          ]));
  Widget _skeleton() => Semantics(
      label: 'Loading',
      child: Container(
          height: 120,
          decoration: BoxDecoration(
              color: OpportunityTheme.muted,
              borderRadius: BorderRadius.circular(14))));

  Widget photoSection(bool phone) {
    final button = OutlinedButton.icon(
        onPressed: photos.length >= 4 ||
                picking ||
                uploading ||
                removing ||
                pendingPhotos.isNotEmpty
            ? null
            : addPhoto,
        icon: const Icon(Icons.file_upload_outlined, size: 18),
        label: Text(picking && !uploading ? 'Opening picker…' : 'Add photo'));
    return DetailSection(
        title: 'Photos',
        counter: '${photos.length}/4',
        phone: phone,
        trailing: phone ? null : button,
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          LayoutBuilder(builder: (context, bounds) {
            final thumbnailWidth = phone ? (bounds.maxWidth - 12) / 2 : 160.0;
            return Wrap(spacing: 12, runSpacing: 12, children: [
              for (final photo in photos)
                Semantics(
                    button: true,
                    label: 'Open clinic photo ${photos.indexOf(photo) + 1}',
                    child: SizedBox(
                        width: thumbnailWidth,
                        height: 120,
                        child: Material(
                            color: OpportunityTheme.tint,
                            clipBehavior: Clip.antiAlias,
                            borderRadius: BorderRadius.circular(10),
                            child: InkWell(
                                onTap: uploading || picking || removing
                                    ? null
                                    : () =>
                                        openPhoto(photo['photo_id'] as String),
                                child: OpportunityImage(
                                    api: widget.api,
                                    id: widget.id,
                                    photoId: photo['photo_id'] as String,
                                    fit: BoxFit.cover))))),
              for (final pendingPhoto in pendingPhotos)
                SizedBox(
                    width: thumbnailWidth,
                    height: 120,
                    child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Stack(fit: StackFit.expand, children: [
                          Image.memory(pendingPhoto.bytes, fit: BoxFit.cover),
                          if (uploading)
                            const ColoredBox(
                                color: Color(0x66000000),
                                child: Center(
                                    child: CircularProgressIndicator(
                                        semanticsLabel: 'Uploading photo'))),
                        ]))),
            ]);
          }),
          if (photos.isEmpty && pendingPhotos.isEmpty)
            const Text('No photos yet',
                style: TextStyle(color: OpportunityTheme.secondary)),
          if (phone) ...[const SizedBox(height: 12), button],
          const SizedBox(height: 16),
          Text(
              photos.length >= 4
                  ? 'Photo limit reached. Remove a photo to add another.'
                  : 'You can add up to 4 photos.',
              style: const TextStyle(
                  fontSize: 13, color: OpportunityTheme.secondary)),
          if (photoError != null) ...[
            const SizedBox(height: 8),
            const SizedBox.shrink(),
            Wrap(children: [
              TextButton(
                  onPressed: pendingPhotos.isNotEmpty ? uploadPhoto : addPhoto,
                  child: const Text('Try again')),
              if (pendingPhotos.isNotEmpty)
                TextButton(
                    onPressed: () => setState(() {
                          pendingPhotos.clear();
                          photoError = null;
                        }),
                    child: const Text('Cancel upload'))
            ]),
          ],
        ]));
  }
}

class _PhotoViewer extends StatefulWidget {
  const _PhotoViewer(
      {required this.api,
      required this.opportunityId,
      required this.photoId,
      required this.onRemove});
  final Api api;
  final int opportunityId;
  final String photoId;
  final Future<bool> Function() onRemove;
  @override
  State<_PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<_PhotoViewer> {
  bool removing = false;
  String? _error;
  String? get error => _error;
  set error(String? value) {
    _error = value;
    if (value != null) ErrorNotifications.show(value);
  }

  @override
  Widget build(BuildContext context) => PopScope(
      canPop: !removing,
      child: Dialog(
          child: SizedBox(
              width: 800,
              child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Row(children: [
                      const Expanded(
                          child: Text('Clinic photo',
                              style: TextStyle(fontWeight: FontWeight.w600))),
                      IconButton(
                          tooltip: 'Close photo',
                          onPressed:
                              removing ? null : () => Navigator.pop(context),
                          icon: const Icon(Icons.close))
                    ]),
                    Flexible(
                        child: SizedBox(
                            height: 480,
                            child: InteractiveViewer(
                                child: OpportunityImage(
                                    api: widget.api,
                                    id: widget.opportunityId,
                                    photoId: widget.photoId)))),
                    if (error != null) const SizedBox.shrink(),
                    TextButton.icon(
                        onPressed: removing
                            ? null
                            : () async {
                                final confirmed = await showDialog<bool>(
                                    context: context,
                                    builder: (context) => AlertDialog(
                                            title: const Text('Remove photo?'),
                                            content: const Text(
                                                'This photo will be removed from the opportunity.'),
                                            actions: [
                                              TextButton(
                                                  onPressed: () =>
                                                      Navigator.pop(
                                                          context, false),
                                                  child: const Text('Cancel')),
                                              FilledButton(
                                                  onPressed: () =>
                                                      Navigator.pop(
                                                          context, true),
                                                  child: const Text('Remove')),
                                            ]));
                                if (confirmed != true || !mounted) return;
                                setState(() => removing = true);
                                final success = await widget.onRemove();
                                if (!context.mounted) return;
                                if (success) {
                                  Navigator.pop(context);
                                } else {
                                  setState(() {
                                    removing = false;
                                    error =
                                        'Could not remove the photo. Try again.';
                                  });
                                }
                              },
                        icon: const Icon(Icons.delete_outline),
                        label: Text(removing ? 'Removing…' : 'Remove photo')),
                  ])))));
}

class _AddNoteForm extends StatefulWidget {
  const _AddNoteForm(
      {required this.api, required this.path, this.sheet = false});
  final Api api;
  final String path;
  final bool sheet;
  @override
  State<_AddNoteForm> createState() => _AddNoteFormState();
}

class _AddNoteFormState extends State<_AddNoteForm> {
  final controller = TextEditingController();
  final form = GlobalKey<FormState>();
  String? _error;
  String? get error => _error;
  set error(String? value) {
    _error = value;
    if (value != null) ErrorNotifications.show(value);
  }

  bool saving = false;
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.api.request(
          'POST', '${widget.path}/notes', {'content': controller.text.trim()});
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final field = Form(
        key: form,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          NoteField(
              controller: controller, requiredNote: true, enabled: !saving),
          if (error != null) const SizedBox.shrink(),
        ]));
    final actions = [
      TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel')),
      FilledButton(
          onPressed: saving ? null : save,
          child: Text(saving ? 'Saving…' : 'Save')),
    ];
    return PopScope(
        canPop: !saving,
        child: widget.sheet
            ? Padding(
                padding: EdgeInsets.fromLTRB(
                    16, 24, 16, MediaQuery.viewInsetsOf(context).bottom + 16),
                child: SingleChildScrollView(
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                      const Text('Add new note',
                          style: TextStyle(
                              fontSize: 20, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 16),
                      field,
                      const SizedBox(height: 16),
                      Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: actions),
                    ])))
            : AlertDialog(
                title: const Text('Add new note'),
                content: SizedBox(width: 480, child: field),
                actions: actions));
  }
}
