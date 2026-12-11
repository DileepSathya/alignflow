import 'error_notifications.dart';
import 'opportunity_theme.dart';
import 'branding.dart';
import 'opportunity_page.dart';
import 'add_clinic_dialog.dart';
import 'role_shell.dart';
import 'package:flutter/material.dart';
import 'api.dart';
import 'orders_page.dart';
import 'demo_style.dart';
import 'app_router.dart';
import 'sidebar_counts.dart';

class MarketingPage extends StatefulWidget {
  final Api api;
  final Map<String, dynamic> user;
  final VoidCallback onLogout;
  final String initialSection;
  const MarketingPage(
      {super.key,
      required this.api,
      required this.user,
      required this.onLogout,
      this.initialSection = 'Orders'});

  @override
  State<MarketingPage> createState() => _MarketingPageState();
}

class _MarketingPageState extends State<MarketingPage> {
  final search = TextEditingController();
  List<Map<String, dynamic>> clinics = [];
  final Set<int> expandedClinicIds = {};
  bool loading = true;
  String? _error;
  String? get error => _error;
  set error(String? value) {
    _error = value;
    if (value != null) ErrorNotifications.show(value);
  }

  int? opportunityCount;
  late String section = widget.initialSection;
  int? orderCount;

  @override
  void initState() {
    super.initState();
    opportunityCount = SidebarCounts.get(widget.api, 'marketing_opportunities');
    orderCount = SidebarCounts.get(widget.api, 'marketing_orders');
    refresh();
    refreshOrderCount();
    search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> refresh() async {
    try {
      final result = await widget.api.request('GET', '/api/clinics');
      if (mounted) {
        setState(() {
          clinics = (result['clinics'] as List).cast<Map<String, dynamic>>();
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> refreshOrderCount() async {
    try {
      final result =
          await widget.api.request('GET', '/api/orders?page=1&limit=1');
      final count = result['total'] as int;
      SidebarCounts.set(widget.api, 'marketing_orders', count);
      if (mounted) setState(() => orderCount = count);
    } catch (_) {}
  }

  Future<void> edit([Map<String, dynamic>? clinic]) async {
    final saved = await showDialog<bool>(
        context: context,
        barrierDismissible: clinic != null,
        builder: (_) => clinic == null
            ? AddClinicDialog(api: widget.api)
            : ClinicDialog(api: widget.api, clinic: clinic));
    if (saved == true) {
      await refresh();
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Clinic saved')));
      }
    }
  }

  Future<void> delete(Map<String, dynamic> clinic) async {
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
              title: const Text('Delete clinic?'),
              content: Text('Delete ${clinic['clinic_name']}?'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(dialogContext, false),
                    child: const Text('Cancel')),
                TextButton(
                    onPressed: () => Navigator.pop(dialogContext, true),
                    child: const Text('Delete'))
              ],
            ));
    if (confirmed != true) return;
    try {
      await widget.api.request('DELETE', '/api/clinics/${clinic['id']}');
      await refresh();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  Future<void> resetPassword(Map<String, dynamic> clinic) async {
    final password = TextEditingController();
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('Reset clinic admin password'),
                content: TextField(
                    controller: password,
                    obscureText: true,
                    decoration: const InputDecoration(
                        labelText: 'New password (8+ characters)')),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Reset'))
                ]));
    if (confirmed == true) {
      try {
        await widget.api.request(
            'POST',
            '/api/clinics/${clinic['id']}/admin-password',
            {'password': password.text});
      } catch (e) {
        if (mounted) setState(() => error = e.toString());
      }
    }
    password.dispose();
  }

  void showActions(Map<String, dynamic> clinic) {
    showModalBottomSheet<void>(
        context: context,
        builder: (sheetContext) => SafeArea(
                child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                    title: Text(clinic['clinic_name'] as String,
                        style: const TextStyle(fontWeight: FontWeight.bold))),
                ListTile(
                    leading: const Icon(Icons.edit_outlined),
                    title: const Text('Edit'),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      edit(clinic);
                    }),
                ListTile(
                    leading: const Icon(Icons.delete_outline),
                    title: const Text('Delete'),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      delete(clinic);
                    }),
                if (clinic['created_by'] == widget.user['id'])
                  ListTile(
                      leading: const Icon(Icons.lock_reset),
                      title: const Text('Reset clinic admin password'),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        resetPassword(clinic);
                      }),
              ],
            )));
  }

  Widget sidebar({bool compact = false}) => Container(
      decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(right: BorderSide(color: OpportunityTheme.outline))),
      child: SafeArea(
          child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                  child: ConstrainedBox(
                      constraints:
                          BoxConstraints(minHeight: constraints.maxHeight),
                      child: IntrinsicHeight(
                          child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 24),
                              child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    const Align(
                                        alignment: Alignment.centerLeft,
                                        child: BrandLogo(width: 168)),
                                    const SizedBox(height: 24),
                                    Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                            color: OpportunityTheme.background,
                                            borderRadius:
                                                BorderRadius.circular(12)),
                                        child: Row(children: [
                                          CircleAvatar(
                                              radius: 18,
                                              backgroundColor:
                                                  const Color(0xFFCFE6E8),
                                              child: Text(
                                                  (widget.user['username']
                                                                  ?.toString() ??
                                                              'M')
                                                          .characters
                                                          .firstOrNull
                                                          ?.toUpperCase() ??
                                                      'M',
                                                  style: const TextStyle(
                                                      color: OpportunityTheme
                                                          .primary))),
                                          const SizedBox(width: 12),
                                          Expanded(
                                              child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                Text(
                                                    widget.user['username']
                                                            ?.toString() ??
                                                        '',
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                        fontSize: 14,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        color: OpportunityTheme
                                                            .ink)),
                                                const Text('Marketing team',
                                                    style: TextStyle(
                                                        fontSize: 12,
                                                        color: OpportunityTheme
                                                            .secondary)),
                                              ])),
                                        ])),
                                    const SizedBox(height: 24),
                                    navItem(
                                        'Opportunity',
                                        Icons.handshake_outlined,
                                        opportunityCount),
                                    navItem(
                                        'Orders',
                                        Icons.receipt_long_outlined,
                                        orderCount),
                                    navItem('Clinics', Icons.home_work_outlined,
                                        clinics.length),
                                    const Spacer(),
                                    const SizedBox(height: 24),
                                    OutlinedButton(
                                        onPressed: () async {
                                          await widget.api.logout();
                                          widget.onLogout();
                                        },
                                        child: const Text('Log out',
                                            style: TextStyle(
                                                color: OpportunityTheme.nav))),
                                  ]))))))));

  Widget navItem(String name, IconData icon, int? count) {
    final selected = section == name;
    final color = selected ? OpportunityTheme.primary : OpportunityTheme.nav;
    return Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Semantics(
            selected: selected,
            child: Material(
                color: selected ? OpportunityTheme.tint : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
                child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    hoverColor: const Color(0xFFEEF3F4),
                    focusColor: OpportunityTheme.focus,
                    onTap: () {
                      if (MediaQuery.sizeOf(context).width <= 800) {
                        Navigator.pop(context);
                      }
                      AppRouter.of(context).go(switch (name) {
                        'Opportunity' => '/marketing/opportunities',
                        'Clinics' => '/marketing/clinics',
                        _ => '/marketing/orders',
                      });
                    },
                    child: Container(
                        height: 44,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Row(children: [
                          Icon(icon, size: 20, color: color),
                          const SizedBox(width: 12),
                          Expanded(
                              child: Text(name == 'Clinics' ? 'Clients' : name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w500,
                                      color: color))),
                          Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                  color: selected
                                      ? Colors.white
                                      : const Color(0xFFEEF3F4),
                                  borderRadius: BorderRadius.circular(999)),
                              child: Text('${count ?? '—'}',
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: color))),
                        ]))))));
  }

  Widget? phoneNavigation() {
    if (MediaQuery.sizeOf(context).width >= 600) return null;
    const sections = ['Opportunity', 'Orders', 'Clinics'];
    return NavigationBar(
        backgroundColor: Colors.white,
        indicatorColor: OpportunityTheme.tint,
        selectedIndex: sections.indexOf(section).clamp(0, 2),
        onDestinationSelected: (index) => AppRouter.of(context).go(const [
              '/marketing/opportunities',
              '/marketing/orders',
              '/marketing/clinics'
            ][index]),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.handshake_outlined), label: 'Opportunity'),
          NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined), label: 'Orders'),
          NavigationDestination(
              icon: Icon(Icons.home_work_outlined), label: 'Clients'),
        ]);
  }

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width <= 800;
    final query = search.text.trim().toLowerCase();
    final visible = clinics
        .where((c) => [
              c['clinic_name'],
              c['business_address'],
              ...((c['clinicians'] as List?) ?? [])
                  .map((person) => person['name'])
            ].any((v) => (v?.toString().toLowerCase() ?? '').contains(query)))
        .toList();
    if (section == 'Opportunity') {
      return Theme(
          data: OpportunityTheme.data,
          child: RoleShell(
            sidebar: sidebar(compact: narrow),
            title: section,
            sidebarWidth: 248,
            compactBreakpoint: 800,
            bottomNavigationBar: phoneNavigation(),
            content: Padding(
              padding: MediaQuery.sizeOf(context).width <= 800
                  ? const EdgeInsets.all(16)
                  : const EdgeInsets.symmetric(horizontal: 40, vertical: 32),
              child: OpportunityPage(
                api: widget.api,
                onDataChanged: () {
                  refresh();
                  refreshOrderCount();
                },
                onCountChanged: (value) {
                  if (mounted && value != opportunityCount) {
                    SidebarCounts.set(
                        widget.api, 'marketing_opportunities', value);
                    setState(() => opportunityCount = value);
                  }
                },
              ),
            ),
          ));
    }
    return RoleShell(
        sidebar: sidebar(compact: narrow),
        title: section,
        sidebarWidth: 248,
        compactBreakpoint: 800,
        bottomNavigationBar: phoneNavigation(),
        content: Padding(
            padding: EdgeInsets.all(narrow ? 16 : 24),
            child: section == 'Orders'
                ? OrdersPage(
                    api: widget.api,
                    clinics: clinics,
                    user: widget.user,
                    onTotalChanged: (value) {
                      if (mounted && orderCount != value) {
                        SidebarCounts.set(
                            widget.api, 'marketing_orders', value);
                        setState(() => orderCount = value);
                      }
                    })
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                        Row(children: [
                          Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                Text('Clinics',
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineLarge),
                                const Text(
                                    'Partner clinics you contact over WhatsApp.',
                                    style: TextStyle(color: DemoStyle.muted)),
                              ])),
                          FilledButton.icon(
                              onPressed: () => edit(),
                              icon: const Icon(Icons.add),
                              label: Text(narrow ? 'Add' : 'Add clinic'))
                        ]),
                        const SizedBox(height: 18),
                        TextField(
                            controller: search,
                            decoration: const InputDecoration(
                                prefixIcon: Icon(Icons.search),
                                hintText: 'Search clinic, doctor or address',
                                filled: true,
                                fillColor: Colors.white)),
                        const SizedBox(height: 18),
                        if (error != null)
                          Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: const SizedBox.shrink()),
                        Expanded(
                            child: loading
                                ? const Center(
                                    child: CircularProgressIndicator())
                                : visible.isEmpty
                                    ? Center(
                                        child: Text(query.isEmpty
                                            ? 'No clinics yet. Add your first clinic.'
                                            : 'No matching clinics.'))
                                    : narrow
                                        ? ListView.separated(
                                            itemCount: visible.length,
                                            separatorBuilder: (_, __) =>
                                                const SizedBox(height: 8),
                                            itemBuilder: (_, i) => Card(
                                                    child: ExpansionTile(
                                                        key: ValueKey(
                                                            visible[i]['id']),
                                                        leading: Icon(
                                                            expandedClinicIds.contains(
                                                                    visible[i]
                                                                        ['id'])
                                                                ? Icons.remove
                                                                : Icons.add),
                                                        onExpansionChanged:
                                                            (value) =>
                                                                setState(() {
                                                                  if (value) {
                                                                    expandedClinicIds.add(visible[i]
                                                                            [
                                                                            'id']
                                                                        as int);
                                                                  } else {
                                                                    expandedClinicIds.remove(
                                                                        visible[i]
                                                                            [
                                                                            'id']);
                                                                  }
                                                                }),
                                                        title: Text(visible[i]
                                                                ['clinic_name']
                                                            as String),
                                                        subtitle: Text('${visible[i]['contact_number'] ?? ''} • ${visible[i]['business_address']} • ${visible[i]['city'] ?? ''} • ${visible[i]['state'] ?? ''}'),
                                                        children: [
                                                      _clinicianDetails(visible[
                                                                      i]
                                                                  ['clinicians']
                                                              as List? ??
                                                          []),
                                                      TextButton(
                                                          onPressed: () =>
                                                              showActions(
                                                                  visible[i]),
                                                          child: const Text(
                                                              'Edit or delete clinic')),
                                                    ])))
                                        : Container(
                                            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFDFE8EB))),
                                            child: Column(children: [
                                              Container(
                                                  height: 40,
                                                  color:
                                                      const Color(0xFFE9F0F2),
                                                  child: const Row(children: [
                                                    Expanded(
                                                        flex: 3,
                                                        child: Padding(
                                                            padding:
                                                                EdgeInsets.only(
                                                                    left: 14),
                                                            child: Text(
                                                                'CLINIC'))),
                                                    Expanded(
                                                        flex: 2,
                                                        child: Text('DOCTORS')),
                                                    Expanded(
                                                        flex: 3,
                                                        child: Text('CONTACT')),
                                                    Expanded(
                                                        flex: 2,
                                                        child: Text('AREA')),
                                                    SizedBox(width: 92),
                                                  ])),
                                              Expanded(
                                                  child: ListView.separated(
                                                      itemCount: visible.length,
                                                      separatorBuilder:
                                                          (_, __) =>
                                                              const Divider(
                                                                  height: 1),
                                                      itemBuilder: (_, i) => ClinicRow(
                                                          key: ValueKey(
                                                              visible[i]['id']),
                                                          clinic: visible[i],
                                                          onEdit: () =>
                                                              edit(visible[i]),
                                                          onResetPassword:
                                                              visible[i]['created_by'] ==
                                                                      widget.user[
                                                                          'id']
                                                                  ? () =>
                                                                      resetPassword(visible[i])
                                                                  : null,
                                                          onDelete: () => delete(visible[i])))),
                                            ]))),
                      ])));
  }
}

class ClinicRow extends StatefulWidget {
  final Map<String, dynamic> clinic;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback? onResetPassword;
  const ClinicRow(
      {super.key,
      required this.clinic,
      required this.onEdit,
      this.onResetPassword,
      required this.onDelete});
  @override
  State<ClinicRow> createState() => _ClinicRowState();
}

class _ClinicRowState extends State<ClinicRow> {
  bool hovered = false;
  bool expanded = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
      onEnter: (_) => setState(() => hovered = true),
      onExit: (_) => setState(() => hovered = false),
      child: Column(children: [
        InkWell(
            onTap: () => setState(() => expanded = !expanded),
            child: Container(
                height: 62,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                color: hovered ? const Color(0xFFF7FAFA) : Colors.white,
                child: Row(children: [
                  Expanded(
                      flex: 3,
                      child: Row(children: [
                        IconButton(
                            tooltip: expanded
                                ? 'Collapse doctors'
                                : 'Expand doctors',
                            icon: Icon(expanded ? Icons.remove : Icons.add),
                            onPressed: () =>
                                setState(() => expanded = !expanded)),
                        Expanded(
                            child: Text(widget.clinic['clinic_name'] as String,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600))),
                      ])),
                  Expanded(
                      flex: 2,
                      child: Text(
                          '${((widget.clinic['clinicians'] as List?) ?? []).length} doctors')),
                  Expanded(
                      flex: 3,
                      child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(widget.clinic['contact_number'] as String? ??
                                ''),
                            if (widget.clinic['email'] != null)
                              Text(widget.clinic['email'] as String,
                                  style: const TextStyle(
                                      fontSize: 11, color: Colors.grey)),
                          ])),
                  Expanded(
                      flex: 2,
                      child: Text([
                        widget.clinic['business_address'],
                        widget.clinic['city'],
                        widget.clinic['state']
                      ]
                          .whereType<String>()
                          .where((value) => value.isNotEmpty)
                          .join(', '))),
                  SizedBox(
                      width: 140,
                      child: hovered
                          ? Row(children: [
                              IconButton(
                                  tooltip: 'Edit clinic',
                                  icon:
                                      const Icon(Icons.edit_outlined, size: 19),
                                  onPressed: widget.onEdit),
                              IconButton(
                                  tooltip: 'Delete clinic',
                                  icon: const Icon(Icons.delete_outline,
                                      size: 19),
                                  onPressed: widget.onDelete),
                              if (widget.onResetPassword != null)
                                IconButton(
                                    tooltip: 'Reset clinic admin password',
                                    icon:
                                        const Icon(Icons.lock_reset, size: 19),
                                    onPressed: widget.onResetPassword),
                            ])
                          : null),
                ]))),
        if (expanded)
          _clinicianDetails(widget.clinic['clinicians'] as List? ?? []),
      ]));
}

Widget _clinicianDetails(List clinicians) => Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
      child: clinicians.isEmpty
          ? const Align(
              alignment: Alignment.centerLeft,
              child: Text('No doctors added yet.'))
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final person in clinicians)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Wrap(spacing: 16, runSpacing: 4, children: [
                    Text(person['name']?.toString() ?? '—',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text(person['mobile_number']?.toString() ?? '—'),
                    Text(person['clinical_role']?.toString() ?? 'doctor'),
                    if (person['email'] != null)
                      Text(person['email'].toString()),
                  ]),
                ),
            ]),
    );

class ClinicDialog extends StatefulWidget {
  final Api api;
  final Map<String, dynamic>? clinic;
  const ClinicDialog({super.key, required this.api, this.clinic});
  @override
  State<ClinicDialog> createState() => _ClinicDialogState();
}

class _ClinicianFields {
  final int? id;
  final bool hasLogin;
  final username = TextEditingController();
  final password = TextEditingController();
  final name = TextEditingController();
  final mobile = TextEditingController();
  final email = TextEditingController();
  final role = TextEditingController();

  _ClinicianFields([Map<String, dynamic>? value])
      : hasLogin = value?['account_id'] != null,
        id = value?['clinician_id'] as int? {
    name.text = value?['name'] as String? ?? '';
    mobile.text = value?['mobile_number'] as String? ?? '';
    email.text = value?['email'] as String? ?? '';
    role.text =
        value == null ? '' : value['clinical_role'] as String? ?? 'doctor';
  }

  Map<String, dynamic> toJson() => {
        if (id != null) 'clinician_id': id,
        if (username.text.trim().isNotEmpty) 'username': username.text.trim(),
        if (password.text.isNotEmpty) 'password': password.text,
        'name': name.text.trim(),
        'mobile_number': mobile.text.trim(),
        'email': email.text.trim(),
        'clinical_role': role.text.trim(),
      };

  void dispose() {
    name.dispose();
    mobile.dispose();
    email.dispose();
    role.dispose();
    username.dispose();
    password.dispose();
  }
}

class _ClinicDialogState extends State<ClinicDialog> {
  bool get needsAdmin =>
      widget.clinic == null || widget.clinic?['admin_id'] == null;
  late final List<_ClinicianFields> clinicians =
      ((widget.clinic?['clinicians'] as List?) ?? [])
          .map((value) => _ClinicianFields(value as Map<String, dynamic>))
          .toList()
        ..addAll((needsAdmin &&
                ((widget.clinic?['clinicians'] as List?) ?? []).isEmpty)
            ? [_ClinicianFields()]
            : []);
  late final name = TextEditingController(
      text: widget.clinic?['clinic_name'] as String? ?? '');
  late final contact = TextEditingController(
      text: widget.clinic?['contact_number'] as String? ?? '');
  late final email =
      TextEditingController(text: widget.clinic?['email'] as String? ?? '');
  late final businessAddress = TextEditingController(
      text: widget.clinic?['business_address'] as String? ?? '');
  late final state =
      TextEditingController(text: widget.clinic?['state'] as String? ?? '');
  late final city =
      TextEditingController(text: widget.clinic?['city'] as String? ?? '');
  final adminUsername = TextEditingController();
  final adminPassword = TextEditingController();
  bool saving = false;
  String? _error;
  String? get error => _error;
  set error(String? value) {
    _error = value;
    if (value != null) ErrorNotifications.show(value);
  }

  @override
  void dispose() {
    name.dispose();
    contact.dispose();
    email.dispose();
    businessAddress.dispose();
    state.dispose();
    city.dispose();
    adminUsername.dispose();
    adminPassword.dispose();
    for (final clinician in clinicians) {
      clinician.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (needsAdmin && clinicians.isEmpty) {
      setState(() => error = 'Add a clinic admin doctor.');
      return;
    }
    if (needsAdmin &&
        !RegExp(r'^[A-Za-z0-9._-]{2,30}$')
            .hasMatch(adminUsername.text.trim())) {
      setState(() => error =
          'Use 2-30 letters, digits, dots, underscores or hyphens for the admin username.');
      return;
    }
    if (needsAdmin &&
        (adminPassword.text.trim().isEmpty || adminPassword.text.length < 8)) {
      setState(() =>
          error = 'Clinic admin password must have at least 8 characters.');
      return;
    }
    if ([name, businessAddress].any((c) => c.text.trim().isEmpty)) {
      setState(() => error = 'Complete all required fields.');
      return;
    }
    if (widget.clinic == null &&
        [state, city].any((c) => c.text.trim().isEmpty)) {
      setState(() => error = 'Enter the state and city.');
      return;
    }
    if (email.text.trim().isNotEmpty &&
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email.text.trim())) {
      setState(() => error = 'Enter a valid email address.');
      return;
    }
    for (final clinician in clinicians) {
      if (clinician.name.text.trim().isEmpty ||
          clinician.role.text.trim().isEmpty) {
        setState(() => error = 'Complete each doctor name and designation.');
        return;
      }
      if (!clinician.hasLogin &&
          !(needsAdmin && clinician == clinicians.first) &&
          (clinician.username.text.isNotEmpty ||
              clinician.password.text.isNotEmpty) &&
          (clinician.username.text.trim().isEmpty ||
              clinician.password.text.length < 8)) {
        setState(() => error =
            'Enter a username and a password of at least 8 characters for ${clinician.name.text}.');
        return;
      }
      final address = clinician.email.text.trim();
      if (address.isNotEmpty &&
          !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(address)) {
        setState(() => error = 'Enter a valid doctor email address.');
        return;
      }
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.api.request(
          widget.clinic == null ? 'POST' : 'PUT',
          widget.clinic == null
              ? '/api/clinics'
              : '/api/clinics/${widget.clinic!['id']}',
          {
            'clinic_name': name.text.trim(),
            'contact_number': contact.text.trim(),
            'email': email.text.trim(),
            'business_address': businessAddress.text.trim(),
            'state': state.text.trim(),
            'city': city.text.trim(),
            'clinicians':
                clinicians.map((clinician) => clinician.toJson()).toList(),
            if (needsAdmin) 'admin_username': adminUsername.text.trim(),
            if (needsAdmin) 'admin_password': adminPassword.text,
          });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.clinic == null ? 'Add clinic' : 'Edit clinic'),
        content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  TextField(
                      controller: name,
                      decoration:
                          const InputDecoration(labelText: 'Clinic name')),
                  const SizedBox(height: 12),
                  TextField(
                      controller: contact,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                          labelText: 'Clinic contact number (optional)')),
                  const SizedBox(height: 12),
                  TextField(
                      controller: email,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                          labelText: 'Clinic email (optional)')),
                  const SizedBox(height: 12),
                  TextField(
                      controller: businessAddress,
                      decoration:
                          const InputDecoration(labelText: 'Clinic address')),
                  const SizedBox(height: 18),
                  TextField(
                      controller: state,
                      decoration: const InputDecoration(labelText: 'State')),
                  const SizedBox(height: 12),
                  TextField(
                      controller: city,
                      decoration: const InputDecoration(labelText: 'City')),
                  const SizedBox(height: 12),
                  if (needsAdmin) ...[
                    TextField(
                        controller: adminUsername,
                        decoration: const InputDecoration(
                            labelText: 'Clinic admin username')),
                    TextField(
                        controller: adminPassword,
                        obscureText: true,
                        decoration: const InputDecoration(
                            labelText: 'Clinic admin password')),
                  ],
                  for (final clinician in clinicians) ...[
                    const SizedBox(height: 12),
                    Row(children: [
                      Expanded(
                          child: TextField(
                              controller: clinician.name,
                              decoration: const InputDecoration(
                                  labelText: 'Doctor name'))),
                      if (!(needsAdmin && clinician == clinicians.first))
                        IconButton(
                            tooltip: 'Remove doctor',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: saving ||
                                    clinician.hasLogin ||
                                    (needsAdmin &&
                                        clinician == clinicians.first)
                                ? null
                                : () => setState(() {
                                      clinicians.remove(clinician);
                                      clinician.dispose();
                                    }))
                    ]),
                    const SizedBox(height: 8),
                    TextField(
                        controller: clinician.mobile,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                            labelText: 'Doctor contact number (optional)')),
                    const SizedBox(height: 8),
                    TextField(
                        controller: clinician.email,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                            labelText: 'Doctor email (optional)')),
                    if (widget.clinic != null &&
                        !clinician.hasLogin &&
                        !(needsAdmin && clinician == clinicians.first)) ...[
                      TextField(
                          controller: clinician.username,
                          decoration: InputDecoration(
                              labelText: clinician.id == null
                                  ? 'Username (optional login)'
                                  : 'Username (to enable login)')),
                      TextField(
                          controller: clinician.password,
                          obscureText: true,
                          decoration: const InputDecoration(
                              labelText: 'Password (at least 8 characters)')),
                    ],
                    TextField(
                        controller: clinician.role,
                        decoration: const InputDecoration(
                            labelText: 'Doctor designation')),
                  ],
                  TextButton.icon(
                      onPressed: saving
                          ? null
                          : () => setState(
                              () => clinicians.add(_ClinicianFields())),
                      icon: const Icon(Icons.add),
                      label: const Text('Add doctor')),
                  if (error != null)
                    Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: const SizedBox.shrink()),
                ]))),
        actions: [
          TextButton(
              onPressed: saving ? null : () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: saving ? null : save,
              child: Text(saving
                  ? 'Saving...'
                  : widget.clinic == null
                      ? 'Add clinic'
                      : 'Save changes'))
        ],
      );
}
