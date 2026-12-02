import 'branding.dart';
import 'package:flutter/material.dart';
import 'api.dart';
import 'demo_style.dart';
import 'app_router.dart';
import 'sidebar_counts.dart';

const _qcTabs = <(String, String)>[
  ('', 'All orders'),
  ('qc_approval_pending', 'QC approval pending'),
  ('qc_issue_raised', 'Issue raised'),
  ('qc_issue_resolved', 'Issue resolved'),
  ('qc_approval_completed', 'Approval completed'),
];

class QcOrdersPage extends StatefulWidget {
  final Api api;
  final Map<String, dynamic> user;
  final VoidCallback onLogout;
  final bool embedded;
  const QcOrdersPage(
      {super.key,
      required this.api,
      required this.user,
      required this.onLogout,
      this.embedded = false});

  @override
  State<QcOrdersPage> createState() => _QcOrdersPageState();
}

class _QcOrdersPageState extends State<QcOrdersPage> {
  final search = TextEditingController();
  List<Map<String, dynamic>> orders = [];
  Map<String, dynamic> overview = {};
  int? teamOrderCount;
  String group = 'qc_approval_pending', query = '';
  int? clinicId;
  int page = 1, total = 0;
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    if (!widget.embedded) {
      teamOrderCount = SidebarCounts.get(widget.api,
          widget.user['role'] == 'planning' ? 'planning_orders' : 'production_orders');
    }
    refreshOverview();
    if (!widget.embedded) refreshTeamOrderCount();
    refresh();
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> refreshOverview() async {
    try {
      final data = await widget.api.request('GET', '/api/qc/overview');
      if (mounted) setState(() => overview = data);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  Future<void> refreshTeamOrderCount() async {
    final planning = widget.user['role'] == 'planning';
    try {
      final data = await widget.api.request(
          'GET', planning ? '/api/cad/overview' : '/api/lab/overview');
      final count = data['all_orders'] as int;
      SidebarCounts.set(widget.api,
          planning ? 'planning_orders' : 'production_orders', count);
      if (mounted) setState(() => teamOrderCount = count);
    } catch (_) {}
  }

  Future<void> refresh() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await widget.api.request(
          'GET',
          Uri(path: '/api/orders', queryParameters: {
            'page': '$page',
            'limit': '25',
            'view': 'qc',
            if (group.isNotEmpty) 'status_group': group,
            if (query.isNotEmpty) 'q': query,
            if (clinicId != null) 'clinic_id': '$clinicId',
          }).toString());
      if (mounted) {
        setState(() {
          orders = (result['orders'] as List).cast<Map<String, dynamic>>();
          total = result['total'] as int;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> openOrder(Map<String, dynamic> order) async {
    await AppRouter.of(context)
        .openOrder(order['order_id'] as String, qcMode: true);
    refreshOverview();
    if (!widget.embedded) refreshTeamOrderCount();
    refresh();
  }

  Widget rail(bool compact) => Container(
      width: compact ? null : 190,
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 20, 12, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Padding(
            padding: EdgeInsets.symmetric(horizontal: 6),
            child: BrandLogo()),
        const SizedBox(height: 24),
        Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
                color: DemoStyle.accentSoft,
                border: Border.all(color: DemoStyle.line),
                borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              CircleAvatar(
                  radius: 16,
                  backgroundColor: const Color(0xFFBCE2DE),
                  child: Text(
                      (widget.user['username']?.toString() ?? 'Q')
                          .substring(0, 1)
                          .toUpperCase(),
                      style: const TextStyle(color: DemoStyle.accent))),
              const SizedBox(width: 8),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(widget.user['username']?.toString() ?? '',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w700)),
                    Text(widget.user['role'] == 'production' ? 'Production team' : 'Planning team',
                        style: TextStyle(fontSize: 11, color: DemoStyle.muted)),
                  ]))
            ])),
        const SizedBox(height: 24),
        ListTile(
            dense: true,
            selected: false,
            selectedTileColor: DemoStyle.accentSoft,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: const BorderSide(color: DemoStyle.accent)),
            leading: const Icon(Icons.receipt_long_outlined,
                size: 19, color: DemoStyle.accent),
            title: const Text('Orders',
                style: TextStyle(fontSize: 13, color: DemoStyle.accent)),
            onTap: () {
              if (compact) Navigator.of(context).pop();
              AppRouter.of(context).go('/${widget.user['role']}/orders');
            },
            trailing: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                    color: const Color(0xFFBCE2DE),
                    borderRadius: BorderRadius.circular(20)),
                child: Text('${teamOrderCount ?? '—'}',
                    style: const TextStyle(fontSize: 11)))),
        ListTile(
            dense: true,
            selected: true,
            selectedTileColor: DemoStyle.accentSoft,
            leading: const Icon(Icons.fact_check_outlined, size: 19),
            title: const Text('QC', style: TextStyle(fontSize: 13))),
        const Spacer(),
        const Divider(),
        OutlinedButton(
            onPressed: () async {
              await widget.api.logout();
              widget.onLogout();
            },
            child: const Text('Log out')),
      ]));

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width <= 900;
    final clinics = (overview['clinics'] as List?) ?? [];
    if (widget.embedded) return queue(clinics, compact);
    return Scaffold(
        drawer: compact ? Drawer(child: rail(true)) : null,
        body: Row(children: [
          if (!compact) rail(false),
          Expanded(
              child: Column(children: [
            if (compact)
              Builder(
                  builder: (context) => AppBar(
                      title: const Text('QC'),
                      leading: IconButton(
                          icon: const Icon(Icons.menu),
                          onPressed: () => Scaffold.of(context).openDrawer()))),
            Expanded(child: queue(clinics, compact)),
          ]))
        ]));
  }

  Widget queue(List clinics, bool compact) => Center(
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1180),
                        child: Padding(
                            padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const DemoPageHeading(
                                      title: 'QC',
                                      subtitle:
                                          'Orders sent to you by the manufacturing team. Open an order to review it, then approve it or raise an issue.'),
                                  const SizedBox(height: 20),
                                  SingleChildScrollView(
                                      scrollDirection: Axis.horizontal,
                                      child: Row(children: [
                                        for (final tab in _qcTabs)
                                          Padding(
                                              padding: const EdgeInsets.only(
                                                  right: 8),
                                              child: ChoiceChip(
                                                  label: Row(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: [
                                                        Text(tab.$2),
                                                        const SizedBox(
                                                            width: 6),
                                                        Text(
                                                            '${overview[tab.$1.isEmpty ? 'all_orders' : tab.$1] ?? '—'}',
                                                            style: const TextStyle(
                                                                fontFamily:
                                                                    'monospace',
                                                                fontSize: 11)),
                                                      ]),
                                                  selected: group == tab.$1,
                                                  selectedColor:
                                                      DemoStyle.accent,
                                                  backgroundColor: Colors.white,
                                                  labelStyle: TextStyle(
                                                      color: group == tab.$1
                                                          ? Colors.white
                                                          : DemoStyle.ink),
                                                  side: BorderSide(
                                                      color: group == tab.$1
                                                          ? DemoStyle.accent
                                                          : DemoStyle.line),
                                                  showCheckmark: false,
                                                  onSelected: (_) {
                                                    setState(
                                                        () => group = tab.$1);
                                                    page = 1;
                                                    refresh();
                                                  })),
                                      ])),
                                  const SizedBox(height: 16),
                                  Row(children: [
                                    Expanded(
                                        child: TextField(
                                            controller: search,
                                            decoration: InputDecoration(
                                                prefixIcon:
                                                    const Icon(Icons.search),
                                                hintText:
                                                    'Search patient, clinic or order ID',
                                                suffixIcon: IconButton(
                                                    tooltip: 'Search',
                                                    icon: const Icon(
                                                        Icons.arrow_forward),
                                                    onPressed: () {
                                                      query =
                                                          search.text.trim();
                                                      page = 1;
                                                      refresh();
                                                    })),
                                            onSubmitted: (value) {
                                              query = value.trim();
                                              page = 1;
                                              refresh();
                                            })),
                                    const SizedBox(width: 10),
                                    SizedBox(
                                        width: compact ? 140 : 180,
                                        child: DropdownButtonFormField<int?>(
                                            initialValue: clinicId,
                                            isExpanded: true,
                                            decoration: const InputDecoration(),
                                            items: [
                                              const DropdownMenuItem<int?>(
                                                  value: null,
                                                  child: Text('All clinics')),
                                              for (final clinic in clinics)
                                                DropdownMenuItem<int?>(
                                                    value: clinic['id'] as int,
                                                    child: Text(
                                                        '${clinic['name']}',
                                                        overflow: TextOverflow
                                                            .ellipsis))
                                            ],
                                            onChanged: (value) {
                                              setState(() => clinicId = value);
                                              page = 1;
                                              refresh();
                                            })),
                                  ]),
                                  const SizedBox(height: 16),
                                  if (error != null)
                                    Text(error!,
                                        style: const TextStyle(
                                            color: DemoStyle.danger)),
                                  Expanded(
                                      child: loading
                                          ? const Center(
                                              child:
                                                  CircularProgressIndicator())
                                          : orders.isEmpty
                                              ? const Center(
                                                  child: Text(
                                                      'No matching orders.'))
                                              : compact
                                                  ? ListView.separated(
                                                      itemCount: orders.length,
                                                      separatorBuilder: (_, __) =>
                                                          const SizedBox(
                                                              height: 8),
                                                      itemBuilder: (_, i) => DemoPanel(
                                                          child: ListTile(
                                                              onTap: () => openOrder(
                                                                  orders[i]),
                                                              title: Text(
                                                                  '${_qcOrderLabel(orders[i])}  •  ${orders[i]['patient_name']}',
                                                                  style: const TextStyle(
                                                                      fontWeight:
                                                                          FontWeight
                                                                              .w700)),
                                                              subtitle:
                                                                  Text('${(orders[i]['clinic'] as Map?)?['name'] ?? ''}  •  ${_qcStatus(orders[i])}'),
                                                              trailing: const Icon(Icons.chevron_right))))
                                                  : Align(
                                                      alignment: Alignment.topCenter,
                                                      child: SingleChildScrollView(
                                                          child: SingleChildScrollView(
                                                              scrollDirection: Axis.horizontal,
                                                              child: SizedBox(
                                                                  width: 940,
                                                                  child: DemoPanel(
                                                                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                                                                    Container(
                                                                        color: DemoStyle
                                                                            .surface2,
                                                                        padding: const EdgeInsets
                                                                            .all(
                                                                            12),
                                                                        child: const _QcRow(
                                                                            header:
                                                                                true)),
                                                                    for (final order
                                                                        in orders) ...[
                                                                      const Divider(
                                                                          height:
                                                                              1,
                                                                          color:
                                                                              DemoStyle.line),
                                                                      InkWell(
                                                                          onTap: () => openOrder(
                                                                              order),
                                                                          child: Padding(
                                                                              padding: const EdgeInsets.all(12),
                                                                              child: _QcRow(order: order))),
                                                                    ],
                                                                  ]))))))),
                                  if (total > 25)
                                    Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.end,
                                        children: [
                                          Text('$total orders  •  page $page'),
                                          IconButton(
                                              onPressed: page > 1
                                                  ? () {
                                                      page--;
                                                      refresh();
                                                    }
                                                  : null,
                                              icon: const Icon(
                                                  Icons.chevron_left)),
                                          IconButton(
                                              onPressed: page * 25 < total
                                                  ? () {
                                                      page++;
                                                      refresh();
                                                    }
                                                  : null,
                                              icon: const Icon(
                                                  Icons.chevron_right)),
                                        ]),
                                ]))));
}

String _qcOrderLabel(Map order) {
  final number = order['current_batch'];
  final batches = order['batches'] as List?;
  final id = order['order_id'] ?? '';
  if (number is! int || batches == null) return '$id';
  return '$id · Batch $number/${batches.length} · ${batches[number - 1]['quantity']} aligners';
}

String _qcStatus(Map<String, dynamic> order) {
  final status = order['status'];
  if (status == 'qc_issues' || status == 'issue_raised') return 'Issue raised';
  if (status == 'manufactured') {
    final issues = (order['issues'] as List?) ?? [];
    return issues.any((issue) =>
            issue is Map &&
            issue['batch_number'] == order['current_batch'] &&
            (issue['resume_status'] == 'manufactured' || (issue['resume_status'] == null &&
                ['lab', 'production'].contains(issue['raised_to']))) &&
            issue['resolved_at'] != null)
        ? 'Issue resolved'
        : 'QC approval pending';
  }
  return 'Approval completed';
}

class _QcRow extends StatelessWidget {
  final bool header;
  final Map<String, dynamic>? order;
  const _QcRow({this.header = false, this.order});
  @override
  Widget build(BuildContext context) {
    final data = order ?? {};
    final clinic = (data['clinic'] as Map?) ?? {};
    final history = (data['history'] as List?) ?? [];
    final assignment = history
        .where((entry) => entry is Map && entry['status'] == 'manufactured')
        .lastOrNull;
    final assignedBy =
        assignment is Map ? assignment['by']?.toString() ?? '' : '';
    final label = _qcStatus(data);
    Widget cell(String heading, String value, int flex,
            {String? sub, bool bold = false, bool mono = false}) =>
        Expanded(
            flex: flex,
            child: header
                ? _heading(heading)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                        Text(value,
                            maxLines: heading == 'ORDER ID' ? 3 : 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontFamily: mono ? 'monospace' : null,
                                fontSize: 12,
                                fontWeight: bold
                                    ? FontWeight.w700
                                    : FontWeight.normal)),
                        if (sub != null)
                          Text(sub,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 11, color: DemoStyle.muted)),
                      ]));
    return Row(children: [
      cell('SENT BY', assignedBy.isEmpty ? 'Lab team' : assignedBy, 24,
          sub: 'Lab team', bold: true),
      cell('ORDER ID', _qcOrderLabel(data), 22,
          sub: data['patient_name']?.toString(), mono: true),
      cell('CLINIC', '${clinic['name'] ?? ''}', 22),
      Expanded(
          flex: 20,
          child: header
              ? _heading('STATUS')
              : Align(alignment: Alignment.centerLeft, child: _QcPill(label))),
      Expanded(
          flex: 12,
          child: header
              ? Align(
                  alignment: Alignment.centerRight, child: _heading('ACTION'))
              : Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                      label == 'Approval completed'
                          ? 'No action needed'
                          : 'Review order',
                      style: const TextStyle(
                          fontSize: 11, color: DemoStyle.muted)))),
    ]);
  }

  static Widget _heading(String text) => Text(text,
      style: const TextStyle(
          fontSize: 10,
          letterSpacing: .7,
          fontWeight: FontWeight.w700,
          color: DemoStyle.muted));
}

class _QcPill extends StatelessWidget {
  final String label;
  const _QcPill(this.label);
  @override
  Widget build(BuildContext context) {
    final color = label == 'Approval completed'
        ? const Color(0xFF1B7F4B)
        : label == 'Issue raised'
            ? const Color(0xFFB3261E)
            : label == 'Issue resolved'
                ? const Color(0xFF235D9E)
                : DemoStyle.muted;
    final background = label == 'Approval completed'
        ? const Color(0xFFDCF2E5)
        : label == 'Issue raised'
            ? const Color(0xFFFCE4E2)
            : label == 'Issue resolved'
                ? const Color(0xFFDCE9F8)
                : DemoStyle.surface2;
    return Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
            color: background, borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Flexible(
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: color,
                      fontSize: 11,
                      fontWeight: FontWeight.w600))),
        ]));
  }
}
