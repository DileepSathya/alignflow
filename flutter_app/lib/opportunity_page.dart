import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'add_clinic_dialog.dart';
import 'add_opportunity_dialog.dart';
import 'api.dart';
import 'opportunity_widgets.dart';
import 'opportunity_theme.dart';

class OpportunityPage extends StatefulWidget {
  const OpportunityPage(
      {super.key,
      required this.api,
      this.onCountChanged,
      this.onDataChanged,
      this.picker = false});
  final Api api;
  final ValueChanged<int>? onCountChanged;
  final VoidCallback? onDataChanged;
  final bool picker;
  @override
  State<OpportunityPage> createState() => _OpportunityPageState();
}

class _OpportunityPageState extends State<OpportunityPage> {
  final search = TextEditingController(), city = TextEditingController();
  String status = '', state = '';
  Timer? debounce;
  int page = 1, generation = 0, total = 0;
  bool loading = true;
  Map<String, dynamic> summary = {};
  List<Map<String, dynamic>> rows = [];
  String? error;
  int? hoveredRow;
  @override
  void initState() {
    super.initState();
    refresh();
  }

  @override
  void dispose() {
    debounce?.cancel();
    search.dispose();
    city.dispose();
    super.dispose();
  }

  void filter({bool immediate = false}) {
    debounce?.cancel();
    page = 1;
    generation++;
    if (immediate) {
      refresh();
    } else {
      debounce = Timer(const Duration(milliseconds: 300), refresh);
    }
  }

  Future<void> refresh() async {
    final current = ++generation;
    setState(() {
      loading = true;
      error = null;
    });
    final query = Uri(queryParameters: {
      'q': search.text,
      'state': state,
      'city': city.text,
      'status': widget.picker ? 'opportunity' : status,
      'page': '$page'
    }).query;
    try {
      final results = await Future.wait([
        widget.api.request('GET', '/api/opportunities?$query'),
        if (!widget.picker)
          widget.api.request('GET', '/api/opportunities/summary'),
      ]);
      if (!mounted || current != generation) return;
      setState(() {
        rows = (results.first['opportunities'] as List)
            .cast<Map<String, dynamic>>();
        total = results.first['total'] as int;
        if (!widget.picker) summary = results.last;
      });
      if (summary['opportunities'] case int count) {
        widget.onCountChanged?.call(count);
      }
    } catch (e) {
      if (mounted && current == generation) {
        setState(() => error = e.toString());
      }
    } finally {
      if (mounted && current == generation) {
        setState(() => loading = false);
      }
    }
  }

  void clearFilters() {
    search.clear();
    city.clear();
    setState(() {
      state = '';
      status = '';
    });
    filter(immediate: true);
  }

  Future<void> add() async {
    if (await showDialog<bool>(
                context: context,
                barrierDismissible: false,
                builder: (_) => AddOpportunityDialog(api: widget.api)) ==
            true &&
        mounted) {
      widget.onDataChanged?.call();
      filter(immediate: true);
    }
  }

  Future<void> open(Map<String, dynamic> row) async {
    if (widget.picker) {
      Navigator.pop(context, row);
      return;
    }
    await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => OpportunityDetails(
            api: widget.api, id: row['opportunity_id'] as int)));
    if (mounted) {
      widget.onDataChanged?.call();
      refresh();
    }
  }

  Widget addButton() => FilledButton.icon(
      onPressed: add,
      icon: const Icon(Icons.add, size: 18),
      label: const Text('Add new opportunity'));
  Widget tile(String label, String value, String key, double width) {
    final selected = status == key;
    return Semantics(
        selected: selected,
        button: true,
        child: SizedBox(
            width: width,
            child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: OpportunityTheme.ink,
                    alignment: Alignment.centerLeft,
                    padding: EdgeInsets.symmetric(
                        horizontal: width < 140 ? 8 : 18, vertical: 12),
                    side: BorderSide(
                        color: selected
                            ? OpportunityTheme.primary
                            : OpportunityTheme.outline,
                        width: selected ? 2 : 1),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12))),
                onPressed: () {
                  setState(() => status = key);
                  filter(immediate: true);
                },
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: OpportunityTheme.secondary)),
                      Text(loading ? '—' : value,
                          style: const TextStyle(
                              fontSize: 22, fontWeight: FontWeight.w600)),
                    ]))));
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: OpportunityTheme.data,
      child: Builder(
          builder: (context) => LayoutBuilder(builder: (context, limits) {
                final phone = limits.maxWidth < 600 || widget.picker;
                final tileWidth =
                    phone ? math.max(0.0, (limits.maxWidth - 24) / 3) : 140.0;
                final states =
                    (summary['states'] as List? ?? []).cast<String>();
                final inlineFilters = limits.maxWidth >= 664;
                final locationWidth = inlineFilters
                    ? math.max(180.0, (limits.maxWidth - 24) * .26)
                    : (limits.maxWidth - 12) / 2;
                return SingleChildScrollView(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                      if (!widget.picker) ...[
                        Flex(
                            direction: phone ? Axis.vertical : Axis.horizontal,
                            crossAxisAlignment: phone
                                ? CrossAxisAlignment.stretch
                                : CrossAxisAlignment.center,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Semantics(
                                        header: true,
                                        child: Text('Opportunity',
                                            style: Theme.of(context)
                                                .textTheme
                                                .headlineSmall)),
                                    const SizedBox(height: 4),
                                    const Text(
                                        'Track clinics from first contact to client.',
                                        style: TextStyle(
                                            color: OpportunityTheme.secondary)),
                                  ]),
                              if (phone) const SizedBox(height: 16),
                              addButton(),
                            ]),
                        const SizedBox(height: 24),
                        Wrap(spacing: 12, runSpacing: 12, children: [
                          tile('Total', '${summary['total'] ?? 0}', '',
                              tileWidth),
                          tile(
                              'Opportunities',
                              '${summary['opportunities'] ?? 0}',
                              'opportunity',
                              tileWidth),
                          tile('Clients', '${summary['clients'] ?? 0}',
                              'client', tileWidth),
                        ]),
                        const SizedBox(height: 24),
                      ],
                      Wrap(spacing: 12, runSpacing: 12, children: [
                        SizedBox(
                            width: inlineFilters && !widget.picker
                                ? limits.maxWidth - 24 - locationWidth * 2
                                : limits.maxWidth,
                            child: OpportunityFocusRing(
                                child: TextField(
                                    controller: search,
                                    onChanged: (_) => filter(),
                                    decoration: const InputDecoration(
                                        prefixIcon:
                                            Icon(Icons.search, size: 18),
                                        hintText:
                                            'Search clinic, doctor or contact')))),
                        if (!widget.picker) ...[
                          SizedBox(
                              width: locationWidth,
                              child: OpportunityFocusRing(
                                  child: DropdownButtonFormField<String>(
                                      key: ValueKey(state),
                                      initialValue: state,
                                      isExpanded: true,
                                      decoration: const InputDecoration(),
                                      icon: const Icon(
                                          Icons.keyboard_arrow_down,
                                          size: 18),
                                      items: [
                                        '',
                                        ...{
                                          ...states,
                                          if (state.isNotEmpty) state
                                        }
                                      ]
                                          .map((value) => DropdownMenuItem(
                                              value: value,
                                              child: Text(
                                                  value.isEmpty
                                                      ? 'All states'
                                                      : value,
                                                  overflow:
                                                      TextOverflow.ellipsis)))
                                          .toList(),
                                      onChanged: (value) {
                                        setState(() => state = value ?? '');
                                        filter(immediate: true);
                                      }))),
                          SizedBox(
                              width: locationWidth,
                              child: OpportunityFocusRing(
                                  child: TextField(
                                      controller: city,
                                      onChanged: (_) => filter(),
                                      decoration: const InputDecoration(
                                          hintText: 'City')))),
                        ],
                      ]),
                      const SizedBox(height: 24),
                      Container(
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                              color: Colors.white,
                              border:
                                  Border.all(color: OpportunityTheme.outline),
                              borderRadius: BorderRadius.circular(14)),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (loading)
                                  skeleton()
                                else if (error != null)
                                  message('Unable to load opportunities.',
                                      'Try again', refresh)
                                else if (rows.isEmpty)
                                  (total == 0 &&
                                          (summary['total'] ?? 0) == 0 &&
                                          !widget.picker
                                      ? message('No opportunities yet',
                                          'Add new opportunity', add)
                                      : message('No results for these filters',
                                          'Clear filters', clearFilters))
                                else if (phone) ...[
                                  for (final row in rows) mobileCard(row)
                                ] else
                                  desktopTable(limits.maxWidth),
                                Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 20, vertical: 14),
                                    decoration: const BoxDecoration(
                                        border: Border(
                                            top: BorderSide(
                                                color:
                                                    OpportunityTheme.outline))),
                                    child: Row(children: [
                                      Expanded(
                                          child: Text(
                                              'Showing ${loading ? 0 : total} of ${widget.picker ? total : summary['total'] ?? total}',
                                              style: const TextStyle(
                                                  fontSize: 13,
                                                  color: OpportunityTheme
                                                      .secondary))),
                                      if (total > 20 || page > 1) ...[
                                        IconButton(
                                            tooltip: 'Previous page',
                                            onPressed: page > 1 && !loading
                                                ? () {
                                                    page--;
                                                    refresh();
                                                  }
                                                : null,
                                            icon:
                                                const Icon(Icons.chevron_left)),
                                        Text('Page $page'),
                                        IconButton(
                                            tooltip: 'Next page',
                                            onPressed:
                                                page * 20 < total && !loading
                                                    ? () {
                                                        page++;
                                                        refresh();
                                                      }
                                                    : null,
                                            icon: const Icon(
                                                Icons.chevron_right)),
                                      ],
                                    ])),
                              ])),
                    ]));
              })));
  Widget message(String text, String action, VoidCallback callback) => Padding(
      padding: const EdgeInsets.all(32),
      child: Column(children: [
        Text(text),
        const SizedBox(height: 16),
        if (action == 'Add new opportunity')
          FilledButton(onPressed: callback, child: Text(action))
        else
          TextButton(onPressed: callback, child: Text(action))
      ]));
  Widget skeleton() => Semantics(
      label: 'Loading opportunities',
      child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
              children: List.generate(
                  3,
                  (_) => Container(
                      height: 32,
                      margin: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                          color: OpportunityTheme.muted,
                          borderRadius: BorderRadius.circular(8)))))));
  Widget cell(Object? value, {bool bold = false, bool secondary = false}) =>
      Tooltip(
          message: '${value ?? '—'}',
          child: Text('${value ?? '—'}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
                  color: secondary
                      ? OpportunityTheme.secondary
                      : OpportunityTheme.ink)));
  Widget clinic(Map<String, dynamic> row) {
    final name = '${row['clinic_name'] ?? ''}';
    return Row(children: [
      Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
              color: OpportunityTheme.tint,
              borderRadius: BorderRadius.circular(10)),
          child: Text(name.isEmpty ? '?' : name.characters.first.toUpperCase(),
              style: const TextStyle(
                  color: OpportunityTheme.primary,
                  fontWeight: FontWeight.w600))),
      const SizedBox(width: 12),
      Expanded(child: Semantics(header: true, child: cell(name, bold: true))),
    ]);
  }

  Widget desktopTable(double width) => SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SizedBox(
          width: math.max(760, width - 2),
          child: Table(
              columnWidths: const {
                0: FlexColumnWidth(2.4),
                1: FlexColumnWidth(1.4),
                2: FlexColumnWidth(1.6),
                3: FlexColumnWidth(1.4),
                4: FlexColumnWidth(1.8),
                5: FixedColumnWidth(150),
                6: FixedColumnWidth(100)
              },
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              children: [
                TableRow(
                    decoration:
                        const BoxDecoration(color: OpportunityTheme.muted),
                    children: [
                      for (final title in [
                        'Clinic',
                        'Doctor',
                        'Contact',
                        'City',
                        'Created',
                        'Status',
                        'Action'
                      ])
                        Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 20, vertical: 12),
                            child: Text(title,
                                textAlign: title == 'Action'
                                    ? TextAlign.right
                                    : TextAlign.left,
                                style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: .24,
                                    color: OpportunityTheme.secondary))),
                    ]),
                for (final row in rows)
                  TableRow(
                      decoration: BoxDecoration(
                          color: hoveredRow == row['opportunity_id']
                              ? OpportunityTheme.muted
                              : Colors.white,
                          border: const Border(
                              top:
                                  BorderSide(color: OpportunityTheme.outline))),
                      children: [
                        tableCell(row, clinic(row)),
                        tableCell(row, cell(row['doctor_name'])),
                        tableCell(row, cell(row['contact_number'])),
                        tableCell(row, cell(row['city'])),
                        tableCell(
                            row,
                            cell(opportunityDate(row['created_at']),
                                secondary: true)),
                        tableCell(
                            row,
                            Align(
                                alignment: Alignment.centerLeft,
                                child: OpportunityStatus(
                                    row['status'] == 'client'))),
                        Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 16),
                            child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 14),
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(8))),
                                onPressed: () => open(row),
                                child: const Text('View'))),
                      ]),
              ])));
  Widget tableCell(Map<String, dynamic> row, Widget child) => MouseRegion(
      onEnter: (_) => setState(() => hoveredRow = row['opportunity_id'] as int),
      onExit: (_) => setState(() => hoveredRow = null),
      child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: child));
  Widget mobileCard(Map<String, dynamic> row) => Padding(
      padding: const EdgeInsets.all(6),
      child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
              onTap: () => open(row),
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Expanded(child: cell(row['clinic_name'], bold: true)),
                          const SizedBox(width: 8),
                          OpportunityStatus(row['status'] == 'client')
                        ]),
                        const SizedBox(height: 12),
                        cell('${row['doctor_name']} · ${row['city']}'),
                        const SizedBox(height: 4),
                        cell(row['contact_number']),
                        const SizedBox(height: 8),
                        cell(opportunityDate(row['created_at']),
                            secondary: true),
                      ])))));
}

class OpportunityStatus extends StatelessWidget {
  const OpportunityStatus(this.client, {super.key});
  final bool client;
  @override
  Widget build(BuildContext context) {
    final color =
        client ? OpportunityTheme.clientText : OpportunityTheme.opportunityText;
    return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
            color: client
                ? OpportunityTheme.clientBg
                : OpportunityTheme.opportunityBg,
            borderRadius: BorderRadius.circular(999)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Text(client ? 'Client' : 'Opportunity',
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w600, color: color)),
        ]));
  }
}

class OpportunityDetails extends StatefulWidget {
  const OpportunityDetails({super.key, required this.api, required this.id});
  final Api api;
  final int id;

  @override
  State<OpportunityDetails> createState() => _OpportunityDetailsState();
}

class _OpportunityDetailsState extends State<OpportunityDetails> {
  Map<String, dynamic>? detail;
  List<Map<String, dynamic>> notes = [];
  String? next, detailError, noteError;
  bool loadingNotes = false;
  String get path => '/api/opportunities/${widget.id}';

  @override
  void initState() {
    super.initState();
    load();
    loadNotes();
  }

  Future<void> load() async {
    try {
      final result = await widget.api.request('GET', path);
      if (mounted)
        setState(() {
          detail = result;
          detailError = null;
        });
    } catch (e) {
      if (mounted) setState(() => detailError = e.toString());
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

  @override
  Widget build(BuildContext context) {
    final row = detail?['opportunity'] as Map<String, dynamic>?;
    final photos = (detail?['photos'] as List?) ?? [];
    final client = row?['status'] == 'client';
    return Scaffold(
      appBar:
          AppBar(title: Text(row?['clinic_name'] as String? ?? 'Opportunity')),
      body: detailError != null
          ? Center(
              child: ListTile(
                  title: Text(detailError!),
                  trailing:
                      TextButton(onPressed: load, child: const Text('Retry'))))
          : row == null
              ? const Center(child: CircularProgressIndicator())
              : Center(
                  child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 900),
                  child: ListView(padding: const EdgeInsets.all(20), children: [
                    Wrap(
                        spacing: 10,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          OpportunityStatus(client),
                          if (!client) ...[
                            OutlinedButton(
                                onPressed: () async {
                                  if (await showDialog<bool>(
                                              context: context,
                                              barrierDismissible: false,
                                              builder: (_) =>
                                                  AddOpportunityDialog(
                                                      api: widget.api,
                                                      initial: row,
                                                      photos: [
                                                        for (final photo
                                                            in photos)
                                                          photo['photo_id']
                                                              as String
                                                      ])) ==
                                          true &&
                                      mounted) {
                                    load();
                                  }
                                },
                                child: const Text('Edit')),
                            FilledButton.tonal(
                                onPressed: () async {
                                  if (await showDialog<bool>(
                                              context: context,
                                              barrierDismissible: false,
                                              builder: (_) => AddClinicDialog(
                                                  api: widget.api,
                                                  initialOpportunity: row)) ==
                                          true &&
                                      mounted) {
                                    load();
                                  }
                                },
                                child: const Text('Convert to Clinic')),
                          ],
                        ]),
                    Text(
                        'Created ${opportunityDate(row['created_at'])}${row['creator_name'] == null ? '' : ' by ${row['creator_name']}'}'),
                    const SizedBox(height: 16),
                    for (final field in const {
                      'doctor_name': 'Doctor',
                      'contact_number': 'Contact',
                      'email': 'Email',
                      'address': 'Address',
                      'state': 'State',
                      'city': 'City',
                    }.entries)
                      ListTile(
                          dense: true,
                          title: Text(field.value),
                          subtitle: Text('${row[field.key] ?? '—'}')),
                    Text('Photos',
                        style: Theme.of(context).textTheme.titleLarge),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final photo in photos)
                        InkWell(
                          key: ValueKey(photo['photo_id']),
                          onTap: () => showDialog<void>(
                              context: context,
                              builder: (_) => Dialog(
                                    child: SizedBox(
                                        width: 720,
                                        height: 540,
                                        child: InteractiveViewer(
                                            child: OpportunityImage(
                                                api: widget.api,
                                                id: widget.id,
                                                photoId: photo['photo_id']
                                                    as String))),
                                  )),
                          child: SizedBox(
                              width: 116,
                              height: 96,
                              child: OpportunityImage(
                                  api: widget.api,
                                  id: widget.id,
                                  photoId: photo['photo_id'] as String)),
                        ),
                    ]),
                    const Divider(),
                    Row(children: [
                      Expanded(
                          child: Text('Follow-up history',
                              style: Theme.of(context).textTheme.titleLarge)),
                      TextButton.icon(
                          onPressed: loadingNotes
                              ? null
                              : () async {
                                  if (await showDialog<bool>(
                                              context: context,
                                              barrierDismissible: false,
                                              builder: (_) => _AddNoteDialog(
                                                  api: widget.api,
                                                  path: path)) ==
                                          true &&
                                      mounted) {
                                    loadNotes();
                                  }
                                },
                          icon: const Icon(Icons.add),
                          label: const Text('Add New Note')),
                    ]),
                    for (final note in notes)
                      Card(
                          child: ListTile(
                        title: Text('${note['content']}'),
                        subtitle: Text(
                            '${note['author']} · ${opportunityDate(note['created_at'])}'),
                      )),
                    if (loadingNotes) const LinearProgressIndicator(),
                    if (!loadingNotes && notes.isEmpty && noteError == null)
                      const Text('No follow-up notes yet.'),
                    if (noteError != null)
                      ListTile(
                          title: Text(noteError!),
                          trailing: TextButton(
                              onPressed: () => loadNotes(more: next != null),
                              child: const Text('Retry'))),
                    if (next != null && !loadingNotes && noteError == null)
                      TextButton(
                          onPressed: () => loadNotes(more: true),
                          child: const Text('Load older notes')),
                  ]),
                )),
    );
  }
}

class _AddNoteDialog extends StatefulWidget {
  const _AddNoteDialog({required this.api, required this.path});
  final Api api;
  final String path;
  @override
  State<_AddNoteDialog> createState() => _AddNoteDialogState();
}

class _AddNoteDialogState extends State<_AddNoteDialog> {
  final controller = TextEditingController();
  final form = GlobalKey<FormState>();
  String? error;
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
  Widget build(BuildContext context) => PopScope(
      canPop: !saving,
      child: AlertDialog(
        title: const Text('Add New Note'),
        content: Form(
            key: form,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              NoteField(
                  controller: controller, requiredNote: true, enabled: !saving),
              if (error != null) Text(error!),
            ])),
        actions: [
          TextButton(
              onPressed: saving ? null : () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: saving ? null : save,
              child: Text(saving ? 'Saving…' : 'Add Note')),
        ],
      ));
}
