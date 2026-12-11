import 'error_notifications.dart';
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'app_router.dart';
import 'opportunity_detail_page.dart';
import 'opportunity_components.dart';
export 'opportunity_detail_page.dart';
export 'opportunity_components.dart' show OpportunityStatus;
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
  String? _error;
  String? get error => _error;
  set error(String? value) {
    _error = value;
    if (value != null) ErrorNotifications.show(value);
  }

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
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Opportunity added')));
      filter(immediate: true);
    }
  }

  Future<void> open(Map<String, dynamic> row) async {
    if (widget.picker) {
      Navigator.pop(context, row);
      return;
    }
    final router = Router.maybeOf(context)?.routerDelegate;
    if (router is AppRouter) {
      await router.openOpportunity(row['opportunity_id'] as int);
    } else {
      await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => OpportunityDetails(
              api: widget.api, id: row['opportunity_id'] as int)));
    }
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
                          style: TextStyle(
                              fontSize: width < 140 ? 20 : 22,
                              fontWeight: FontWeight.w600)),
                    ]))));
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: OpportunityTheme.data,
      child: Builder(
          builder: (context) => LayoutBuilder(builder: (context, limits) {
                final phone =
                    MediaQuery.sizeOf(context).width < 600 || widget.picker;
                final gap = phone ? 8.0 : 12.0;
                final tileWidth = phone
                    ? math.max(0.0, (limits.maxWidth - gap * 2) / 3)
                    : 140.0;
                final states =
                    (summary['states'] as List? ?? []).cast<String>();
                final inline = limits.maxWidth >= 664;
                final locationWidth = inline
                    ? math.max(180.0, (limits.maxWidth - 24) * .26)
                    : (limits.maxWidth - gap) / 2;
                final header = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                          header: true,
                          child: Text('Opportunity',
                              style:
                                  Theme.of(context).textTheme.headlineSmall)),
                      const SizedBox(height: 4),
                      const Text('Track clinics from first contact to client.',
                          style: TextStyle(color: OpportunityTheme.secondary)),
                    ]);
                final body = loading
                    ? skeleton()
                    : error != null
                        ? message("Couldn't load opportunities. Try again.",
                            'Try again', refresh)
                        : rows.isEmpty
                            ? ((summary['total'] ?? total) == 0 &&
                                    !widget.picker
                                ? message('No opportunities yet',
                                    'Add new opportunity', add)
                                : message('No results for these filters',
                                    'Clear filters', clearFilters))
                            : phone
                                ? Column(children: [
                                    for (final row in rows)
                                      Padding(
                                          padding:
                                              const EdgeInsets.only(bottom: 12),
                                          child: mobileCard(row))
                                  ])
                                : desktopTable(limits.maxWidth);
                final footer = Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 14),
                    child: Row(children: [
                      Expanded(
                          child: Text(
                              'Showing ${loading ? 0 : total} of ${widget.picker ? total : summary['total'] ?? total}',
                              textAlign:
                                  phone ? TextAlign.center : TextAlign.left,
                              style: const TextStyle(
                                  fontSize: 13,
                                  color: OpportunityTheme.secondary))),
                      if (total > 20 || page > 1) ...[
                        IconButton(
                            tooltip: 'Previous page',
                            onPressed: page > 1 && !loading
                                ? () {
                                    page--;
                                    refresh();
                                  }
                                : null,
                            icon: const Icon(Icons.chevron_left)),
                        Text('Page $page'),
                        IconButton(
                            tooltip: 'Next page',
                            onPressed: page * 20 < total && !loading
                                ? () {
                                    page++;
                                    refresh();
                                  }
                                : null,
                            icon: const Icon(Icons.chevron_right)),
                      ],
                    ]));
                return SingleChildScrollView(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                      if (!widget.picker) ...[
                        if (phone)
                          addButton()
                        else if (limits.maxWidth < 620) ...[
                          header,
                          const SizedBox(height: 16),
                          Align(
                              alignment: Alignment.centerLeft,
                              child: addButton())
                        ] else
                          Row(children: [
                            Expanded(child: header),
                            const SizedBox(width: 16),
                            addButton()
                          ]),
                        SizedBox(height: phone ? 12 : 24),
                        Wrap(spacing: gap, runSpacing: gap, children: [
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
                        SizedBox(height: phone ? 12 : 24),
                      ],
                      Wrap(
                          spacing: gap,
                          runSpacing: phone ? 12 : 12,
                          children: [
                            SizedBox(
                                width: inline && !widget.picker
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
                                                      overflow: TextOverflow
                                                          .ellipsis)))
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
                      SizedBox(height: phone ? 16 : 24),
                      if (phone) ...[body, footer] else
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
                                  body,
                                  const Divider(
                                      height: 1,
                                      color: OpportunityTheme.outline),
                                  footer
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
                        tableCell(
                            row,
                            OutlinedButton(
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
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => hoveredRow = row['opportunity_id'] as int),
      onExit: (_) => setState(() => hoveredRow = null),
      child: InkWell(
          onTap: () => open(row),
          child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              child: child)));
  Widget mobileCard(Map<String, dynamic> row) => Material(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: OpportunityTheme.outline)),
      child: InkWell(
          onTap: () => open(row),
          child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(children: [
                      Expanded(child: clinic(row)),
                      const SizedBox(width: 8),
                      OpportunityStatus(row['status'] == 'client')
                    ]),
                    const SizedBox(height: 16),
                    LayoutBuilder(
                        builder: (context, bounds) =>
                            Wrap(spacing: 16, runSpacing: 12, children: [
                              for (final field in {
                                'doctor_name': 'Doctor',
                                'city': 'City',
                                'contact_number': 'Contact',
                                'created_at': 'Created'
                              }.entries)
                                SizedBox(
                                    width: (bounds.maxWidth - 16) / 2,
                                    child: LabelValue(
                                        label: field.value,
                                        value: field.key == 'created_at'
                                            ? opportunityDate(row[field.key])
                                            : '${row[field.key] ?? '—'}')),
                            ])),
                  ]))));
}
