import 'error_notifications.dart';
import 'opportunity_page.dart';
import 'branding.dart';
import 'role_shell.dart';
import 'package:flutter/material.dart';
import 'api.dart';
import 'admin_page.dart';
import 'lab_orders_page.dart';
import 'qc_orders_page.dart';
import 'demo_style.dart';
import 'orders_page.dart';
import 'clinic_approvals.dart';
import 'app_router.dart';
import 'sidebar_counts.dart';

class AdminWorkspace extends StatefulWidget {
  final Api api;
  final Map<String, dynamic> user;
  final VoidCallback onLogout;
  final String initialSection;
  const AdminWorkspace(
      {super.key,
      required this.api,
      required this.user,
      required this.onLogout,
      this.initialSection = 'All orders'});
  @override
  State<AdminWorkspace> createState() => _AdminWorkspaceState();
}

class _AdminWorkspaceState extends State<AdminWorkspace> {
  late String section = widget.initialSection;
  int? focusedClinicId;
  String? focusedClinicName;
  int? orderCount, userCount;

  @override
  void initState() {
    super.initState();
    orderCount = SidebarCounts.get(widget.api, 'admin_orders');
    userCount = SidebarCounts.get(widget.api, 'admin_users');
    refreshCounts();
  }

  final sections = const [
    'All orders',
    'Planning',
    'Production',
    'QC',
    'Users',
    'Clinics',
    'Performance',
    'Opportunity'
  ];
  final icons = const [
    Icons.receipt_long_outlined,
    Icons.assignment_ind_outlined,
    Icons.factory_outlined,
    Icons.fact_check_outlined,
    Icons.people_outline,
    Icons.verified_outlined,
    Icons.bar_chart_outlined,
    Icons.handshake_outlined
  ];

  Future<void> refreshCounts() async {
    try {
      final data = await widget.api.request('GET', '/api/admin/overview');
      SidebarCounts.set(
          widget.api, 'admin_orders', data['total_orders'] as int);
      SidebarCounts.set(widget.api, 'admin_users', data['users'] as int);
      if (mounted) {
        setState(() {
          orderCount = data['total_orders'] as int;
          userCount = data['users'] as int;
        });
      }
    } catch (_) {/* The page shows its own loading error. */}
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width <= 900;
    Widget rail() => Container(
        width: compact ? 248 : 190,
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(14, 20, 14, 20),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                  child: Material(
                      color: Colors.white,
                      child: ListView(
                          primary: false,
                          padding: EdgeInsets.zero,
                          children: [
                            const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 8),
                                child: BrandLogo()),
                            const SizedBox(height: 24),
                            Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                    color: DemoStyle.accentSoft,
                                    border: Border.all(color: DemoStyle.line),
                                    borderRadius: BorderRadius.circular(12)),
                                child: const Row(children: [
                                  CircleAvatar(
                                      radius: 16,
                                      backgroundColor: Color(0xFFBCE2DE),
                                      child: Text('A',
                                          style: TextStyle(
                                              color: DemoStyle.accent))),
                                  SizedBox(width: 8),
                                  Expanded(
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                        Text('Admin',
                                            style: TextStyle(
                                                fontWeight: FontWeight.w700)),
                                        Text('Administrator',
                                            style: TextStyle(
                                                fontSize: 11,
                                                color: DemoStyle.muted)),
                                      ]))
                                ])),
                            const SizedBox(height: 24),
                            for (var i = 0; i < sections.length; i++)
                              Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: ListTile(
                                      leading: Icon(icons[i],
                                          color: section == sections[i]
                                              ? DemoStyle.accent
                                              : DemoStyle.muted),
                                      title: Text(sections[i],
                                          style: const TextStyle(fontSize: 13)),
                                      selected: section == sections[i],
                                      trailing: sections[i] == 'All orders' ||
                                              sections[i] == 'Users'
                                          ? Container(
                                              padding: const EdgeInsets.symmetric(
                                                  horizontal: 7, vertical: 2),
                                              decoration: BoxDecoration(
                                                  color: section == sections[i]
                                                      ? const Color(0xFFBCE2DE)
                                                      : DemoStyle.surface2,
                                                  borderRadius: BorderRadius.circular(
                                                      20)),
                                              child: Text(
                                                  '${(i == 0 ? orderCount : userCount) ?? '—'}',
                                                  style: const TextStyle(
                                                      fontSize: 11)))
                                          : null,
                                      selectedTileColor: DemoStyle.accentSoft,
                                      shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(10),
                                          side: BorderSide(color: section == sections[i] ? DemoStyle.accent : Colors.transparent)),
                                      onTap: () {
                                        if (compact) {
                                          Navigator.pop(context);
                                        }
                                        AppRouter.of(context).go(const {
                                          'All orders': '/admin/orders',
                                          'Planning': '/admin/planning',
                                          'Production': '/admin/production',
                                          'QC': '/admin/qc',
                                          'Users': '/admin/users',
                                          'Clinics': '/admin/clinics',
                                          'Opportunity': '/admin/opportunities',
                                          'Performance': '/admin/performance'
                                        }[sections[i]]!);
                                      })),
                          ]))),
              const Divider(),
              OutlinedButton(
                  onPressed: () async {
                    await widget.api.logout();
                    widget.onLogout();
                  },
                  child: const Text('Log out')),
            ]));
    return RoleShell(
        sidebar: rail(),
        title: section,
        content: switch (section) {
          'Users' => AdminPage(
              api: widget.api,
              user: widget.user,
              onLogout: widget.onLogout,
              embedded: true,
              onUsersChanged: refreshCounts),
          'Opportunity' => Padding(
              padding: const EdgeInsets.all(16),
              child: OpportunityPage(api: widget.api)),
          'Performance' => AdminPerformanceView(
              api: widget.api, userId: widget.user['id'] as int),
          'Planning' => AdminPlanningView(api: widget.api, user: widget.user),
          'QC' => QcOrdersPage(
              api: widget.api,
              user: widget.user,
              onLogout: widget.onLogout,
              embedded: true),
          'Production' => LabOrdersPage(
              api: widget.api,
              user: widget.user,
              onLogout: widget.onLogout,
              embedded: true),
          'Clinics' => focusedClinicId == null
              ? ClinicApprovals(
                  api: widget.api,
                  onOrders: (id, name) {
                    setState(() {
                      focusedClinicId = id;
                      focusedClinicName = name;
                    });
                  })
              : Column(children: [
                  ListTile(
                    leading: BackButton(
                        onPressed: () => setState(() {
                              focusedClinicId = null;
                              focusedClinicName = null;
                            })),
                    title: Text('$focusedClinicName orders'),
                  ),
                  Expanded(
                      child: AdminOrdersView(
                    api: widget.api,
                    userId: widget.user['id'] as int,
                    initialClinicId: focusedClinicId,
                  )),
                ]),
          _ => AdminOrdersView(
              api: widget.api,
              userId: widget.user['id'] as int,
              onOverviewChanged: (data) {
                if (mounted) {
                  SidebarCounts.set(
                      widget.api, 'admin_orders', data['total_orders'] as int);
                  SidebarCounts.set(
                      widget.api, 'admin_users', data['users'] as int);
                  setState(() {
                    orderCount = data['total_orders'] as int;
                    userCount = data['users'] as int;
                  });
                }
              }),
        });
  }
}

class AdminPlanningView extends StatefulWidget {
  final Api api;
  final Map<String, dynamic> user;
  const AdminPlanningView({super.key, required this.api, required this.user});

  @override
  State<AdminPlanningView> createState() => _AdminPlanningViewState();
}

class _AdminPlanningViewState extends State<AdminPlanningView> {
  String filter = 'document_review';
  List<dynamic> orders = [];
  List<dynamic> planners = [];
  String? _error;
  String? get error => _error;
  set error(String? value) {
    _error = value;
    if (value != null) ErrorNotifications.show(value);
  }

  bool loading = true;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final results = await Future.wait([
        widget.api.request('GET', '/api/orders?status_group=$filter&limit=100'),
        widget.api.request('GET', '/api/users'),
      ]);
      if (mounted) {
        setState(() {
          orders = results[0]['orders'] as List<dynamic>? ?? [];
          planners = (results[1]['users'] as List<dynamic>? ?? [])
              .where((person) => person['role'] == 'planning')
              .toList();
          loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e.toString();
          loading = false;
        });
      }
    }
  }

  Future<void> assign(String orderId, int userId) async {
    try {
      await widget.api.request(
          'POST', '/api/admin/orders/$orderId/assign', {'user_id': userId});
      await refresh();
    } catch (e) {
      if (mounted) ErrorNotifications.show('$e');
      await refresh();
    }
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(spacing: 8, children: [
              for (final item in const [
                ('document_review', 'Document review'),
                ('plan_pending', 'Unassigned'),
                ('planning_in_progress', 'Planning in progress'),
                ('clinical_approval_pending', 'Doctor review pending'),
                ('issue_raised', 'Issue raised'),
              ])
                ChoiceChip(
                    label: Text(item.$2),
                    selected: filter == item.$1,
                    onSelected: (_) {
                      setState(() => filter = item.$1);
                      refresh();
                    }),
            ])),
        Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : error != null
                    ? Center(child: const SizedBox.shrink())
                    : RefreshIndicator(
                        onRefresh: refresh,
                        child: ListView.builder(
                            itemCount: orders.length,
                            itemBuilder: (context, index) {
                              final order =
                                  orders[index] as Map<String, dynamic>;
                              final id = order['order_id'].toString();
                              final assignee = (order['assigned_planner']
                                      as Map?)?['name'] ??
                                  'Unassigned';
                              return Card(
                                  child: ListTile(
                                title: Text(id),
                                subtitle: Text(
                                    'Status: ${order['status']} • Assignee: $assignee'),
                                onTap: () async {
                                  await AppRouter.of(context).openOrder(id);
                                  if (mounted) refresh();
                                },
                                trailing: filter == 'plan_pending'
                                    ? PopupMenuButton<int>(
                                        tooltip: 'Assign planner',
                                        onSelected: (userId) =>
                                            assign(id, userId),
                                        itemBuilder: (_) => [
                                          PopupMenuItem(
                                              value: widget.user['id'] as int,
                                              child:
                                                  const Text('Assign to me')),
                                          for (final person in planners)
                                            PopupMenuItem(
                                                value: person['id'] as int,
                                                child: Text(
                                                    person['name'].toString())),
                                        ],
                                      )
                                    : null,
                              ));
                            })))
      ]);
}

class AdminOrdersView extends StatefulWidget {
  final Api api;
  final int userId;
  final ValueChanged<Map<String, dynamic>>? onOverviewChanged;
  final int? marketerId;
  final String? period;
  final int? initialClinicId;
  const AdminOrdersView(
      {super.key,
      required this.api,
      required this.userId,
      this.onOverviewChanged,
      this.marketerId,
      this.period,
      this.initialClinicId});
  @override
  State<AdminOrdersView> createState() => _AdminOrdersViewState();
}

class _AdminOrdersViewState extends State<AdminOrdersView> {
  bool openingOrderForm = false;
  List<Map<String, dynamic>> orders = [];
  Map<String, dynamic> overview = {};
  bool loading = true;
  String? _error;
  String? get error => _error;
  set error(String? value) {
    _error = value;
    if (value != null) ErrorNotifications.show(value);
  }

  final search = TextEditingController();
  String status = '';
  String bucket = '';
  late int? clinicId = widget.initialClinicId;
  int requestId = 0;
  List<Map<String, dynamic>> clinics = [];
  String? _clinicError;
  String? get clinicError => _clinicError;
  set clinicError(String? value) {
    _clinicError = value;
    if (value != null) ErrorNotifications.show(value);
  }

  bool get isOverview =>
      widget.marketerId == null && widget.initialClinicId == null;
  static const metrics = {
    '': ('total_orders', 'Total orders'),
    'review_pending': ('review_pending', 'Doctor reviews pending'),
    'open_issues': ('open_issue_orders', 'Orders with open issues'),
    'scanner': ('scanner', 'Scanner review'),
    'document_review': ('document_review', 'Document review'),
    'in_plan': ('in_plan', 'In planning'),
    'in_manufacturing': ('in_manufacturing', 'In manufacturing'),
    'in_qc': ('in_qc', 'In QC'),
    'completed': ('completed', 'Completed'),
    'cancelled': ('cancelled', 'Cancelled'),
  };

  Future<void> loadClinics() async {
    try {
      final result = await widget.api.request('GET', '/api/clinics');
      if (mounted) {
        setState(() {
          clinics = (result['clinics'] as List).cast<Map<String, dynamic>>();
          clinicError = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => clinicError = e.toString());
    }
  }

  void selectBucket(String value) {
    search.clear();
    bucket = value;
    status = '';
    clinicId = null;
    page = 1;
    refresh();
  }

  int page = 1, total = 0;
  @override
  void initState() {
    super.initState();
    if (isOverview) refreshOverview();
    if (widget.initialClinicId == null) loadClinics();
    refresh();
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> refreshOverview() async {
    try {
      final data =
          await widget.api.request('GET', '/api/admin/overview?detailed=true');
      if (mounted) {
        setState(() => overview = data);
        widget.onOverviewChanged?.call(data);
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  Future<void> refresh() async {
    final request = ++requestId;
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
            if (bucket.isNotEmpty) 'admin_bucket': bucket,
            if (clinicId != null) 'clinic_id': '$clinicId',
            if (widget.marketerId != null)
              'marketer_id': '${widget.marketerId}',
            if (widget.period != null) 'period': widget.period!,
            if (search.text.trim().isNotEmpty) 'q': search.text.trim(),
            if (status.isNotEmpty) 'status_filter': status,
          }).toString());
      if (mounted && request == requestId) {
        setState(() {
          orders = (result['orders'] as List).cast<Map<String, dynamic>>();
          total = result['total'] as int;
        });
      }
    } catch (e) {
      if (mounted && request == requestId) setState(() => error = e.toString());
    } finally {
      if (mounted && request == requestId) setState(() => loading = false);
    }
  }

  Future<void> createOrder() async {
    if (openingOrderForm) return;
    setState(() => openingOrderForm = true);
    try {
      final data = await widget.api.request('GET', '/api/clinics');
      if (!mounted) return;
      final clinics = (data['clinics'] as List).cast<Map<String, dynamic>>();
      if (clinics.isEmpty) {
        ErrorNotifications.show('A clinic is required to create an order.');
        return;
      }
      final created = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (_) => CreateOrderDialog(api: widget.api, clinics: clinics));
      if (created == true && mounted) {
        page = 1;
        await Future.wait([refresh(), refreshOverview()]);
      }
    } catch (e) {
      if (mounted) {
        ErrorNotifications.show(e.toString());
      }
    } finally {
      if (mounted) setState(() => openingOrderForm = false);
    }
  }

  Future<void> openOrder(Map<String, dynamic> order) async {
    await AppRouter.of(context).openOrder(order['order_id'] as String);
    if (!mounted) return;
    refresh();
    if (isOverview) refreshOverview();
  }

  String queueDetail(Map<String, dynamic> order) {
    final events = ((order['history'] as List?) ?? [])
        .where((event) => event['status'] == order['status']);
    final entered =
        events.isEmpty ? null : DateTime.tryParse('${events.last['at']}');
    final age = entered == null
        ? 'Stage entry time unavailable'
        : '${DateTime.now().difference(entered).inDays} days in stage';
    final openIssues = ((order['issues'] as List?) ?? [])
        .where((issue) => issue['resolved_at'] == null)
        .length;
    return switch (bucket) {
      'review_pending' => 'Awaiting doctor review · $age',
      'open_issues' => '$openIssues open issues · $age',
      _ => age,
    };
  }

  Widget metricStrip(Iterable<String> keys) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final key in keys)
            TextButton(
              onPressed: () => selectBucket(key),
              child: _AdminStat(
                  '${overview[metrics[key]!.$1] ?? '—'}', metrics[key]!.$2),
            ),
        ]),
      );

  @override
  Widget build(BuildContext context) => Center(
      child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1400),
          child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 28, 20, 32),
              child: ListView(primary: false, children: [
                DemoPageHeading(
                    title: 'All orders',
                    action: isOverview
                        ? FilledButton.icon(
                            onPressed: openingOrderForm ? null : createOrder,
                            icon: const Icon(Icons.add),
                            label: const Text('Create order'))
                        : null,
                    subtitle:
                        'Every order across Marketing, Planning and Production, including QC work, with its full details and current status.'),
                const SizedBox(height: 20),
                if (isOverview) ...[
                  const Text('Needs attention'),
                  metricStrip(['review_pending', 'open_issues']),
                  const Text('Order pipeline'),
                  metricStrip(metrics.keys.where((key) =>
                      key != 'review_pending' && key != 'open_issues')),
                ],
                Wrap(
                    spacing: 12,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (widget.initialClinicId == null)
                        DropdownButton<int>(
                          value:
                              clinics.any((clinic) => clinic['id'] == clinicId)
                                  ? clinicId
                                  : null,
                          hint: const Text('All clinics'),
                          items: [
                            const DropdownMenuItem<int>(
                                child: Text('All clinics')),
                            for (final clinic in clinics)
                              DropdownMenuItem<int>(
                                value: clinic['id'] as int,
                                child: Text('${clinic['clinic_name']}'),
                              ),
                          ],
                          onChanged: (value) {
                            clinicId = value;
                            page = 1;
                            refresh();
                          },
                        ),
                      if (!isOverview)
                        FilterChip(
                          label: const Text('Open issues'),
                          selected: bucket == 'open_issues',
                          onSelected: (value) {
                            bucket = value ? 'open_issues' : '';
                            page = 1;
                            refresh();
                          },
                        ),
                      if (clinicError != null)
                        TextButton(
                            onPressed: loadClinics,
                            child: const Text('Retry loading clinics')),
                    ]),
                if (!loading && error == null)
                  Text(bucket.isEmpty
                      ? '$total orders'
                      : '${metrics[bucket]!.$2} · $total orders'),
                Row(children: [
                  Expanded(
                      child: TextField(
                          controller: search,
                          decoration: InputDecoration(
                              prefixIcon: const Icon(Icons.search),
                              hintText:
                                  'Search order ID, patient, clinic or dentist',
                              suffixIcon: IconButton(
                                  tooltip: 'Search',
                                  icon: const Icon(Icons.arrow_forward),
                                  onPressed: () {
                                    page = 1;
                                    refresh();
                                  })),
                          onSubmitted: (_) {
                            page = 1;
                            refresh();
                          })),
                  const SizedBox(width: 12),
                  SizedBox(
                      width: 170,
                      child: DropdownButtonFormField<String>(
                          key: ValueKey(status),
                          initialValue: status,
                          isExpanded: true,
                          decoration: const InputDecoration(),
                          items: const [
                            DropdownMenuItem(
                                value: '', child: Text('All statuses')),
                            DropdownMenuItem(
                                value: 'scanner_review',
                                child: Text('Scanner review')),
                            DropdownMenuItem(
                                value: 'scanner_missing',
                                child: Text('Scanner missing items')),
                            DropdownMenuItem(
                                value: 'planner_document_review',
                                child: Text('Document review')),
                            DropdownMenuItem(
                                value: 'submitted', child: Text('Submitted')),
                            DropdownMenuItem(
                                value: 'planning_in_progress',
                                child: Text('Planning in progress')),
                            DropdownMenuItem(
                                value: 'plan_completed',
                                child: Text('Doctor review pending')),
                            DropdownMenuItem(
                                value: 'issue_raised',
                                child: Text('Issue Raised')),
                            DropdownMenuItem(
                                value: 'clinician_issues',
                                child: Text('Clinical issues')),
                            DropdownMenuItem(
                                value: 'clinician_approved',
                                child: Text('Doctor approved')),
                            DropdownMenuItem(
                                value: 'manufactured',
                                child: Text('Manufactured')),
                            DropdownMenuItem(
                                value: 'manufacturing_in_process',
                                child: Text('Manufacturing in process')),
                            DropdownMenuItem(
                                value: 'qc_issues', child: Text('QC issues')),
                            DropdownMenuItem(
                                value: 'qc_approved', child: Text('Completed')),
                            DropdownMenuItem(
                                value: 'cancelled', child: Text('Cancelled')),
                          ],
                          onChanged: (value) {
                            status = value ?? '';
                            page = 1;
                            refresh();
                          }))
                ]),
                const SizedBox(height: 16),
                if (error != null) const SizedBox.shrink(),
                if (loading || error == null)
                  loading
                      ? const Center(child: CircularProgressIndicator())
                      : orders.isEmpty
                          ? const Center(child: Text('No orders yet.'))
                          : Align(
                              alignment: Alignment.topCenter,
                              child: SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: SizedBox(
                                      width: 1190,
                                      child: DemoPanel(
                                          child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                            Container(
                                                color: DemoStyle.surface2,
                                                padding:
                                                    const EdgeInsets.all(12),
                                                child: const _AdminOrderRow(
                                                    header: true)),
                                            for (final order in orders) ...[
                                              const Divider(
                                                  height: 1,
                                                  color: DemoStyle.line),
                                              InkWell(
                                                onTap: () => openOrder(order),
                                                child: Padding(
                                                  padding:
                                                      const EdgeInsets.all(12),
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      if (bucket ==
                                                              'review_pending' ||
                                                          bucket ==
                                                              'open_issues')
                                                        Text(
                                                            queueDetail(order)),
                                                      _AdminOrderRow(
                                                        order: order,
                                                        onView: () =>
                                                            openOrder(order),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ]))))),
                if (total > 25)
                  Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                    Text('$total orders  •  page $page'),
                    IconButton(
                        onPressed: page > 1
                            ? () {
                                page--;
                                refresh();
                              }
                            : null,
                        icon: const Icon(Icons.chevron_left)),
                    IconButton(
                        onPressed: page * 25 < total
                            ? () {
                                page++;
                                refresh();
                              }
                            : null,
                        icon: const Icon(Icons.chevron_right)),
                  ]),
              ]))));
}

class _AdminStat extends StatelessWidget {
  final String value, label;
  const _AdminStat(this.value, this.label);
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(right: 8),
      child: SizedBox(
          width: 151,
          child: DemoPanel(
              child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(value,
                            style: const TextStyle(
                                fontSize: 23, fontWeight: FontWeight.w700)),
                        Text(label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 11, color: DemoStyle.muted)),
                      ])))));
}

class _AdminOrderRow extends StatelessWidget {
  final bool header;
  final Map<String, dynamic>? order;
  final VoidCallback? onView;
  const _AdminOrderRow({this.header = false, this.order, this.onView});
  @override
  Widget build(BuildContext context) {
    Widget cell(String heading, String value, int flex,
            {String? sub, bool bold = false, bool mono = false}) =>
        Expanded(
            flex: flex,
            child: header
                ? _label(heading)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                        Text(value,
                            maxLines: 1,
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
    final data = order ?? {};
    final clinic = (data['clinic'] as Map?) ?? {};
    final status = data['status']?.toString() ?? '';
    final date =
        DateTime.tryParse(data['created_at']?.toString() ?? '')?.toLocal();
    final dateText = date == null
        ? ''
        : '${date.day} ${_months[date.month - 1]} ${date.year}';
    final age = data['age'];
    final issues = (data['issues'] as List?)?.length ?? 0;
    return Row(children: [
      cell('ORDER ID', '${data['order_id'] ?? ''}', 13,
          sub: dateText, mono: true),
      cell('PATIENT', '${data['patient_name'] ?? ''}', 14,
          sub: age == null ? null : '$age yrs', bold: true),
      cell('CLINIC', '${clinic['name'] ?? ''}', 14,
          sub: header ? null : assignedClinicianName(data)),
      _stage('CURRENT STATUS', header ? '' : _currentStatusLabel(status), 17,
          tone: _statusTone(status)),
      _stage('PLAN', header ? '' : _planLabel(data), 11, tone: _planTone(data)),
      _stage('MANUFACTURING', header ? '' : _manufacturingLabel(data), 13,
          tone: _manufacturingTone(data)),
      _stage('QC', header ? '' : _qcLabel(data), 11, tone: _qcTone(data)),
      cell('ISSUES', issues == 0 ? 'None' : '$issues raised', 9),
      SizedBox(
          width: 70,
          child: header
              ? Align(
                  alignment: Alignment.centerRight, child: _label('DETAILS'))
              : Align(
                  alignment: Alignment.centerRight,
                  child: OutlinedButton(
                      onPressed: onView,
                      style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 10)),
                      child: const Text('View')))),
    ]);
  }

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec'
  ];
  static Widget _label(String value) => Text(value,
      style: const TextStyle(
          fontSize: 10,
          letterSpacing: .7,
          fontWeight: FontWeight.w700,
          color: DemoStyle.muted));
  Widget _stage(String heading, String value, int flex,
          {required String tone}) =>
      Expanded(
          flex: flex,
          child: header
              ? _label(heading)
              : Align(
                  alignment: Alignment.centerLeft,
                  child: _StagePill(value, tone)));
  static bool _reached(Map<String, dynamic> order, String step) =>
      ((order['history'] as List?) ?? [])
          .any((entry) => entry is Map && entry['status'] == step);
  static String _statusTone(String status) => status == 'cancelled'
      ? 'red'
      : {'qc_approved', 'manufacture_completed', 'dispatch_completed'}
              .contains(status)
          ? 'green'
          : 'blue';
  static String _currentStatusLabel(String status) => switch (status) {
        'plan_completed' => 'Doctor review pending',
        'qc_approved' || 'manufacture_completed' => 'Manufacture completed',
        'dispatch_completed' => 'Dispatch completed',
        _ => orderStatusLabel(status),
      };
  static String _planLabel(Map<String, dynamic> order) {
    if (order['status'] == 'cancelled') return 'Cancelled';
    if (_planApproved(order)) return 'Approved';
    return 'Pending';
  }

  static bool _planApproved(Map<String, dynamic> order) =>
      _reached(order, 'clinician_approved') ||
      {
        'clinician_approved',
        'manufacturing_in_process',
        'manufactured',
        'qc_issues',
        'qc_approved',
        'manufacture_completed',
        'dispatch_completed'
      }.contains(order['status']);

  static String _planTone(Map<String, dynamic> order) =>
      order['status'] == 'cancelled'
          ? 'red'
          : _planApproved(order)
              ? 'green'
              : 'grey';
  static String _manufacturingLabel(Map<String, dynamic> order) =>
      _reached(order, 'manufactured') ||
              {'qc_approved', 'manufacture_completed', 'dispatch_completed'}
                  .contains(order['status'])
          ? 'Completed'
          : {'clinician_approved', 'manufacturing_in_process'}
                  .contains(order['status'])
              ? 'Pending'
              : 'Not started';
  static String _manufacturingTone(Map<String, dynamic> order) =>
      _manufacturingLabel(order) == 'Completed' ? 'green' : 'grey';
  static String _qcLabel(Map<String, dynamic> order) => {
        'qc_approved',
        'manufacture_completed',
        'dispatch_completed'
      }.contains(order['status'])
          ? 'Approved'
          : {'manufactured', 'qc_issues'}.contains(order['status'])
              ? 'Pending'
              : 'Not started';
  static String _qcTone(Map<String, dynamic> order) =>
      _qcLabel(order) == 'Approved' ? 'green' : 'grey';
}

class _StagePill extends StatelessWidget {
  final String label, tone;
  const _StagePill(this.label, this.tone);
  @override
  Widget build(BuildContext context) {
    final color = switch (tone) {
      'green' => const Color(0xFF1B7F4B),
      'red' => const Color(0xFFB3261E),
      'blue' => const Color(0xFF235D9E),
      _ => DemoStyle.muted,
    };
    final background = switch (tone) {
      'green' => const Color(0xFFDCF2E5),
      'red' => const Color(0xFFFCE4E2),
      'blue' => const Color(0xFFDCE9F8),
      _ => DemoStyle.surface2,
    };
    return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
            color: background, borderRadius: BorderRadius.circular(20)),
        child: Text(label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                color: color, fontSize: 11, fontWeight: FontWeight.w600)));
  }
}

class AdminPerformanceView extends StatefulWidget {
  final Api api;
  final int userId;
  const AdminPerformanceView(
      {super.key, required this.api, required this.userId});
  @override
  State<AdminPerformanceView> createState() => _AdminPerformanceViewState();
}

class _AdminPerformanceViewState extends State<AdminPerformanceView> {
  Map<String, dynamic>? data;
  String? _error;
  String? get error => _error;
  set error(String? value) {
    _error = value;
    if (value != null) ErrorNotifications.show(value);
  }

  int year = DateTime.now().year;
  int month = DateTime.now().month;
  int top = 5;
  String rankBy = 'Orders';
  int? selectedMarketer;
  int? selectedClinic;
  String? detailTitle;
  String? detailPeriod;

  String get displayedPeriod =>
      "${data!['year']}-${data!['month'].toString().padLeft(2, '0')}";

  Future<void> showClinics(Map row) async {
    final result = widget.api.request('GET',
        "/api/performance/clinics?marketer_id=${row['id']}&period=$displayedPeriod");
    final clinic = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text("Clinics added by ${row['name']}"),
        content: SizedBox(
          width: 400,
          child: FutureBuilder(
            future: result,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return ErrorNotificationFailure(error: snapshot.error!);
              }
              if (!snapshot.hasData) return const LinearProgressIndicator();
              final clinics = (snapshot.data!['clinics'] as List)
                  .cast<Map<String, dynamic>>();
              if (clinics.isEmpty) {
                return const Text('No clinics added this month.');
              }
              return ListView(shrinkWrap: true, children: [
                for (final clinic in clinics)
                  ListTile(
                    title: Text('${clinic['clinic_name']}'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.pop(context, clinic),
                  ),
              ]);
            },
          ),
        ),
      ),
    );
    if (!mounted || clinic == null) return;
    setState(() {
      selectedClinic = clinic['id'] as int;
      detailTitle = "${clinic['clinic_name']} orders";
    });
  }

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    try {
      final result = await widget.api
          .request('GET', '/api/performance?year=$year&month=$month');
      if (mounted) {
        setState(() {
          data = result;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) => detailTitle != null
      ? Column(children: [
          ListTile(
            leading: IconButton(
              icon: const Icon(Icons.arrow_back),
              tooltip: 'Back to performance',
              onPressed: () => setState(() {
                detailTitle = null;
                selectedMarketer = null;
                selectedClinic = null;
                detailPeriod = null;
              }),
            ),
            title: Text(detailTitle!),
          ),
          Expanded(
              child: AdminOrdersView(
            api: widget.api,
            userId: widget.userId,
            marketerId: selectedMarketer,
            period: detailPeriod,
            initialClinicId: selectedClinic,
          )),
        ])
      : Center(
          child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1180),
              child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 28, 16, 48),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const DemoPageHeading(
                            title: 'Marketing team performance',
                            subtitle:
                                'Orders submitted and clinics added by each Marketing team member.'),
                        const SizedBox(height: 20),
                        Wrap(spacing: 12, children: [
                          SizedBox(
                              width: 120,
                              child: DropdownButtonFormField<int>(
                                  initialValue: year,
                                  decoration:
                                      const InputDecoration(labelText: 'Year'),
                                  items: List.generate(
                                          6, (i) => DateTime.now().year - i)
                                      .map((y) => DropdownMenuItem(
                                          value: y, child: Text('$y')))
                                      .toList(),
                                  onChanged: (v) {
                                    if (v != null) {
                                      year = v;
                                      refresh();
                                    }
                                  })),
                          SizedBox(
                              width: 140,
                              child: DropdownButtonFormField<int>(
                                  initialValue: month,
                                  decoration:
                                      const InputDecoration(labelText: 'Month'),
                                  items: List.generate(12, (i) => i + 1)
                                      .map((m) => DropdownMenuItem(
                                          value: m, child: Text('$m')))
                                      .toList(),
                                  onChanged: (v) {
                                    if (v != null) {
                                      month = v;
                                      refresh();
                                    }
                                  })),
                          SizedBox(
                              width: 120,
                              child: DropdownButtonFormField<int>(
                                  initialValue: top,
                                  decoration:
                                      const InputDecoration(labelText: 'Show'),
                                  items: const [3, 5, 10, 1000]
                                      .map((n) => DropdownMenuItem(
                                          value: n,
                                          child: Text(n == 1000
                                              ? 'Everyone'
                                              : 'Top $n')))
                                      .toList(),
                                  onChanged: (v) {
                                    if (v != null) setState(() => top = v);
                                  })),
                          SizedBox(
                              width: 160,
                              child: DropdownButtonFormField<String>(
                                  initialValue: rankBy,
                                  decoration: const InputDecoration(
                                      labelText: 'Rank by'),
                                  items: const ['Orders', 'Clinics']
                                      .map((s) => DropdownMenuItem(
                                          value: s, child: Text(s)))
                                      .toList(),
                                  onChanged: (v) {
                                    if (v != null) setState(() => rankBy = v);
                                  })),
                        ]),
                        const SizedBox(height: 20),
                        if (error != null) const SizedBox.shrink(),
                        Expanded(
                            child: data == null
                                ? const Center(
                                    child: CircularProgressIndicator())
                                : ListView(children: [
                                    Wrap(
                                        spacing: 12,
                                        runSpacing: 12,
                                        children: [
                                          _stat('Orders submitted',
                                              '${data!['orders']}'),
                                          _stat('Clinics added',
                                              '${data!['clinics']}'),
                                          _stat('Cancelled orders',
                                              '${data!['cancelled']}'),
                                        ]),
                                    const SizedBox(height: 20),
                                    DemoPanel(
                                        child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                          const Padding(
                                              padding: EdgeInsets.all(16),
                                              child: Text('Top performers',
                                                  style: TextStyle(
                                                      fontFamily: 'Bricolage',
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      fontSize: 16))),
                                          const Divider(height: 1),
                                          for (final row in _ranking())
                                            ListTile(
                                                title: Text(
                                                    row['name']?.toString() ??
                                                        ''),
                                                subtitle: Align(
                                                  alignment:
                                                      Alignment.centerLeft,
                                                  child: TextButton(
                                                    onPressed: () =>
                                                        showClinics(row),
                                                    child: Text(
                                                        "${row['clinics']} clinics added"),
                                                  ),
                                                ),
                                                trailing: TextButton(
                                                  onPressed: () => setState(() {
                                                    selectedMarketer =
                                                        row['id'] as int;
                                                    detailPeriod =
                                                        displayedPeriod;
                                                    detailTitle =
                                                        "${row['name']} · $detailPeriod";
                                                  }),
                                                  child: Text(
                                                      "${row['orders']} orders"),
                                                )),
                                        ])),
                                    const SizedBox(height: 20),
                                    DemoPanel(
                                        child: Padding(
                                            padding: const EdgeInsets.all(16),
                                            child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.stretch,
                                                children: [
                                                  const Text(
                                                      'Month-wise dashboard',
                                                      style: TextStyle(
                                                          fontFamily:
                                                              'Bricolage',
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          fontSize: 16)),
                                                  const SizedBox(height: 20),
                                                  for (final row
                                                      in (data!['months']
                                                          as List))
                                                    Padding(
                                                        padding:
                                                            const EdgeInsets
                                                                .only(
                                                                bottom: 8),
                                                        child: Row(children: [
                                                          SizedBox(
                                                              width: 30,
                                                              child: Text(
                                                                  '${row['month']}')),
                                                          Expanded(
                                                              child: LinearProgressIndicator(
                                                                  value: (row['orders']
                                                                              as num)
                                                                          .toDouble() /
                                                                      _maxMonth(),
                                                                  minHeight: 12,
                                                                  borderRadius:
                                                                      BorderRadius
                                                                          .circular(
                                                                              3),
                                                                  backgroundColor:
                                                                      DemoStyle
                                                                          .surface2,
                                                                  color: DemoStyle
                                                                      .accent)),
                                                          const SizedBox(
                                                              width: 10),
                                                          SizedBox(
                                                              width: 35,
                                                              child: Text(
                                                                  '${row['orders']}')),
                                                        ])),
                                                ]))),
                                  ])),
                      ]))));

  List<dynamic> _ranking() {
    final rows = List<dynamic>.from(data!['ranking'] as List);
    if (rankBy == 'Clinics') {
      rows.sort((a, b) => (b['clinics'] as num).compareTo(a['clinics'] as num));
    }
    return rows.take(top).toList();
  }

  double _maxMonth() {
    final counts = (data!['months'] as List)
        .map((row) => (row['orders'] as num).toDouble());
    final max = counts.fold<double>(0, (a, b) => b > a ? b : a);
    return max == 0 ? 1 : max;
  }

  Widget _stat(String label, String value) => SizedBox(
      width: 190,
      child: DemoPanel(
          child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(value,
                        style: const TextStyle(
                            fontFamily: 'Bricolage',
                            fontSize: 26,
                            fontWeight: FontWeight.w700)),
                    Text(label, style: const TextStyle(color: DemoStyle.muted)),
                  ]))));
}
