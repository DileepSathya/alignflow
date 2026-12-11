import 'error_notifications.dart';
import 'dropped_document.dart';
import 'document_preview.dart';
import 'document_section_widgets.dart';
import 'batch_counts_dialog.dart';
import 'batch_allocation.dart';
import 'plan_counts.dart';
import 'plan_notes.dart';
import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'api.dart';
import 'demo_style.dart';
import 'app_router.dart';

const _statuses = <String, String>{
  'upcoming': 'Upcoming',
  'awaiting_batch_request': 'Awaiting batch request',
  'manufacturing_yet_to_start': 'Manufacturing yet to start',
  'scanner_review': 'Preparing documents',
  'scanner_missing': 'Document corrections requested',
  'planner_document_review': 'Planner document review',
  'submitted': 'Ready for Planning',
  'planning_in_progress': 'Planning in progress',
  'plan_completed': 'Doctor review pending',
  'issue_raised': 'Issue Raised',
  'clinician_issues': 'Doctor raised issues',
  'clinician_approved': 'Doctor approved',
  'manufacturing_in_process': 'Manufacturing in process',
  'manufactured': 'QC approval pending',
  'qc_issues': 'QC raised issue',
  'qc_approved': 'QC approved',
  'dispatch_completed': 'Dispatch completed',
  'manufacture_completed': 'QC approved', // Legacy completed orders.
  'cancelled': 'Cancelled',
};

String orderStatusLabel(Object? status) =>
    _statuses[status] ?? status?.toString() ?? '';

String batchLabel(Map order, int number) {
  final batches = order['batches'] as List;
  final batch = batches[number - 1];
  return 'Batch $number/${batches.length} ·${batch['quantity']} aligners ·${orderStatusLabel(batch['status'])}';
}

String assignedClinicianName(Map order) {
  final clinicianId = order['clinician_id'];
  final clinicians = (order['clinic'] as Map?)?['clinicians'] as List?;
  if (clinicianId == null || clinicians == null) return '—';
  for (final clinician in clinicians) {
    if (clinician is Map && clinician['clinician_id'] == clinicianId) {
      return clinician['name']?.toString() ?? '—';
    }
  }
  return '—';
}

const issueRecipients = {
  'marketing': 'Marketing',
  'scanner': 'Scanner',
  'planning': 'Planning',
  'production': 'Production',
  'clinician': 'Case doctor',
};

const _progressSteps = <(String, String)>[
  ('scanner_review', 'Preparing documents'),
  ('planner_document_review', 'Planner document review'),
  ('scanner_missing', 'Document corrections requested'),
  ('submitted', 'Documents approved'),
  ('planning_in_progress', 'Planning in progress'),
  ('plan_completed', 'Plan completed'),
  ('plan_completed', 'Doctor review pending'),
  ('clinician_issues', 'Doctor raised issues'),
  ('clinician_approved', 'Doctor approved'),
  ('manufacturing_yet_to_start', 'Manufacturing yet to start'),
  ('manufacturing_in_process', 'Manufacturing in process'),
  ('manufactured', 'Manufactured'),
  ('manufactured', 'QC approval pending'),
  ('qc_issues', 'QC raised issue'),
  ('qc_approved', 'QC approved'),
  ('dispatch_completed', 'Dispatch completed'),
];

class OrdersPage extends StatefulWidget {
  final Api api;
  final List<Map<String, dynamic>> clinics;
  final Map<String, dynamic> user;
  final Map<String, String> dashboardFilters;
  final ValueChanged<int>? onTotalChanged;
  const OrdersPage(
      {super.key,
      required this.api,
      required this.clinics,
      required this.user,
      this.dashboardFilters = const {},
      this.onTotalChanged});
  @override
  State<OrdersPage> createState() => _OrdersPageState();
}

class _OrdersPageState extends State<OrdersPage> {
  final search = TextEditingController();
  List<Map<String, dynamic>> orders = [];
  String filter = '';
  DateTime? fromDate, toDate;
  int? clinicFilter, doctorFilter;
  bool oldestFirst = false;
  String? _error;
  String? get error => _error;
  set error(String? value) {
    _error = value;
    if (value != null) ErrorNotifications.show(value);
  }

  bool loading = true;
  int page = 1, total = 0;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> refresh({int? newPage}) async {
    if (newPage != null) page = newPage;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final path = Uri(path: '/api/orders', queryParameters: {
        ...widget.dashboardFilters,
        if (filter.isNotEmpty) 'status_group': '',
        'page': '$page',
        'limit': '25',
        if (search.text.trim().isNotEmpty) 'q': search.text.trim(),
        if (filter.isNotEmpty) 'status_filter': filter,
        if (widget.user['role'] == 'marketing') ...{
          if (fromDate != null) 'from_date': _dateValue(fromDate!),
          if (toDate != null) 'to_date': _dateValue(toDate!),
          if (clinicFilter != null) 'order_clinic_id': '$clinicFilter',
          if (doctorFilter != null) 'order_clinician_id': '$doctorFilter',
          'sort_order': oldestFirst ? 'oldest' : 'newest',
        },
      }).toString();
      final result = await widget.api.request('GET', path);
      if (mounted) {
        setState(() {
          orders = (result['orders'] as List).cast<Map<String, dynamic>>();
          total = result['total'] as int;
        });
        if (search.text.trim().isEmpty &&
            filter.isEmpty &&
            fromDate == null &&
            toDate == null &&
            clinicFilter == null &&
            doctorFilter == null) {
          widget.onTotalChanged?.call(total);
        }
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> create() async {
    final saved = await showDialog<bool>(
        context: context,
        builder: (_) =>
            CreateOrderDialog(api: widget.api, clinics: widget.clinics));
    if (saved == true) refresh(newPage: 1);
  }

  String _dateValue(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  Future<void> showMarketingFilters() async {
    DateTime? selectedFrom = fromDate, selectedTo = toDate;
    int? selectedClinic = clinicFilter, selectedDoctor = doctorFilter;
    final applied = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(builder: (context, update) {
              final clinics = widget.clinics;
              final doctors = clinics
                  .where((clinic) =>
                      selectedClinic == null || clinic['id'] == selectedClinic)
                  .expand((clinic) => (clinic['clinicians'] as List? ?? []))
                  .whereType<Map>()
                  .toList();
              return AlertDialog(
                  title: const Text('Filter orders'),
                  content: SizedBox(
                      width: 420,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        ListTile(
                            title: Text(selectedFrom == null
                                ? 'From date'
                                : 'From: ${_dateValue(selectedFrom!)}'),
                            trailing: const Icon(Icons.calendar_today_outlined),
                            onTap: () async {
                              final date = await showDatePicker(
                                  context: context,
                                  initialDate: selectedFrom ?? DateTime.now(),
                                  firstDate: DateTime(2000),
                                  lastDate: DateTime(2100));
                              if (date != null) {
                                update(() => selectedFrom = date);
                              }
                            }),
                        ListTile(
                            title: Text(selectedTo == null
                                ? 'To date'
                                : 'To: ${_dateValue(selectedTo!)}'),
                            trailing: const Icon(Icons.calendar_today_outlined),
                            onTap: () async {
                              final date = await showDatePicker(
                                  context: context,
                                  initialDate: selectedTo ?? DateTime.now(),
                                  firstDate: DateTime(2000),
                                  lastDate: DateTime(2100));
                              if (date != null) update(() => selectedTo = date);
                            }),
                        DropdownButtonFormField<int>(
                            key: ValueKey('clinic-$selectedClinic'),
                            initialValue: selectedClinic,
                            decoration:
                                const InputDecoration(labelText: 'Clinic'),
                            items: [
                              const DropdownMenuItem<int>(
                                  value: null, child: Text('All clinics')),
                              ...clinics.map((clinic) => DropdownMenuItem<int>(
                                  value: clinic['id'] as int,
                                  child: Text(
                                      '${clinic['clinic_name'] ?? clinic['name']}',
                                      overflow: TextOverflow.ellipsis)))
                            ],
                            onChanged: (value) => update(() {
                                  selectedClinic = value;
                                  selectedDoctor = null;
                                })),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<int>(
                            key: ValueKey(
                                'doctor-$selectedClinic-$selectedDoctor'),
                            initialValue: selectedDoctor,
                            decoration:
                                const InputDecoration(labelText: 'Doctor'),
                            items: [
                              const DropdownMenuItem<int>(
                                  value: null, child: Text('All doctors')),
                              ...doctors.map((doctor) => DropdownMenuItem<int>(
                                  value: doctor['clinician_id'] as int,
                                  child: Text('${doctor['name']}',
                                      overflow: TextOverflow.ellipsis)))
                            ],
                            onChanged: (value) =>
                                update(() => selectedDoctor = value)),
                        if (selectedFrom != null &&
                            selectedTo != null &&
                            selectedFrom!.isAfter(selectedTo!))
                          const Text('From date must be before To date.',
                              style: TextStyle(color: Colors.red)),
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () {
                          update(() {
                            selectedFrom = null;
                            selectedTo = null;
                            selectedClinic = null;
                            selectedDoctor = null;
                          });
                        },
                        child: const Text('Clear')),
                    TextButton(
                        onPressed: () => Navigator.pop(dialogContext),
                        child: const Text('Cancel')),
                    FilledButton(
                        onPressed: selectedFrom != null &&
                                selectedTo != null &&
                                selectedFrom!.isAfter(selectedTo!)
                            ? null
                            : () => Navigator.pop(dialogContext, true),
                        child: const Text('Apply')),
                  ]);
            }));
    if (applied == true) {
      setState(() {
        fromDate = selectedFrom;
        toDate = selectedTo;
        clinicFilter = selectedClinic;
        doctorFilter = selectedDoctor;
      });
      refresh(newPage: 1);
    }
  }

  Future<void> openOrder(Map<String, dynamic> order) async {
    await AppRouter.of(context).openOrder(order['order_id'] as String);
    refresh();
  }

  @override
  Widget build(BuildContext context) {
    final issueQueue = widget.dashboardFilters.containsKey('issue_queue');
    final narrow = MediaQuery.sizeOf(context).width < 700;
    final desktop = MediaQuery.sizeOf(context).width >= 1050;
    final clinicAdmin = widget.user['role'] == 'clinic_admin';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 12,
          children: [
            DemoPageHeading(
                title: issueQueue ? 'Issue queue' : 'Orders',
                subtitle: issueQueue
                    ? 'Open an order to review its assigned issues.'
                    : 'Track every patient case from submission to delivery.'),
            if (!issueQueue &&
                ['marketing', 'clinic_admin', 'clinician']
                    .contains(widget.user['role']))
              FilledButton.icon(
                  onPressed: create,
                  icon: const Icon(Icons.upload_outlined),
                  label: const Text('Create order')),
          ]),
      const SizedBox(height: 18),
      Row(children: [
        Expanded(
            child: TextField(
                controller: search,
                onSubmitted: (_) => refresh(newPage: 1),
                decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: 'Search order ID, patient or clinic name',
                    suffixIcon: IconButton(
                        tooltip: 'Search',
                        onPressed: () => refresh(newPage: 1),
                        icon: const Icon(Icons.arrow_forward))))),
        const SizedBox(width: 10),
        SizedBox(
            width: narrow ? 138 : 170,
            child: DropdownButtonFormField<String>(
                initialValue: filter,
                isExpanded: true,
                decoration: const InputDecoration(),
                items: [
                  const DropdownMenuItem(
                      value: '', child: Text('All statuses')),
                  ..._statuses.entries
                      .where((entry) => entry.key != 'manufacture_completed')
                      .map((entry) => DropdownMenuItem(
                          value: entry.key,
                          child: Text(entry.value,
                              overflow: TextOverflow.ellipsis)))
                ],
                onChanged: (value) {
                  filter = value ?? '';
                  refresh(newPage: 1);
                })),
      ]),
      const SizedBox(height: 16),
      if (widget.user['role'] == 'marketing') ...[
        Row(children: [
          OutlinedButton.icon(
              onPressed: showMarketingFilters,
              icon: const Icon(Icons.filter_list),
              label: const Text('Filter')),
          const SizedBox(width: 10),
          OutlinedButton.icon(
              onPressed: () {
                setState(() => oldestFirst = !oldestFirst);
                refresh(newPage: 1);
              },
              icon: const Icon(Icons.sort),
              label: Text(oldestFirst ? 'Oldest first' : 'Newest first')),
          if (fromDate != null ||
              toDate != null ||
              clinicFilter != null ||
              doctorFilter != null) ...[
            const SizedBox(width: 10),
            TextButton.icon(
                onPressed: () {
                  setState(() {
                    fromDate = null;
                    toDate = null;
                    clinicFilter = null;
                    doctorFilter = null;
                  });
                  refresh(newPage: 1);
                },
                icon: const Icon(Icons.clear),
                label: const Text('Clear')),
          ],
        ]),
        const SizedBox(height: 12),
      ],
      if (error != null) const SizedBox.shrink(),
      Expanded(
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : orders.isEmpty
                  ? Center(
                      child: Text(error == null
                          ? 'No matching orders.'
                          : 'Orders could not be loaded.'))
                  : Align(
                      alignment: Alignment.topCenter,
                      child: SingleChildScrollView(
                          child: DemoPanel(
                              child: desktop
                                  ? Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                          Container(
                                              color: DemoStyle.surface2,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 16,
                                                      vertical: 12),
                                              child: Row(children: [
                                                Expanded(
                                                    flex: 2,
                                                    child: _OrderHeading(
                                                        'ORDER ID')),
                                                Expanded(
                                                    flex: 3,
                                                    child: _OrderHeading(
                                                        'PATIENT NAME')),
                                                Expanded(
                                                    flex: 3,
                                                    child: _OrderHeading(
                                                        clinicAdmin
                                                            ? 'DOCTOR'
                                                            : 'CLINIC NAME')),
                                                if (widget.user['role'] ==
                                                    'marketing')
                                                  const Expanded(
                                                      flex: 3,
                                                      child: _OrderHeading(
                                                          'DOCTOR NAME')),
                                                Expanded(
                                                    flex: 3,
                                                    child: _OrderHeading(
                                                        'STATUS')),
                                                if (widget.user['role'] !=
                                                    'marketing')
                                                  SizedBox(
                                                      width: 76,
                                                      child: Align(
                                                          alignment: Alignment
                                                              .centerRight,
                                                          child: _OrderHeading(
                                                              'DETAILS'))),
                                              ])),
                                          for (final order in orders) ...[
                                            const Divider(
                                                height: 1,
                                                color: DemoStyle.line),
                                            InkWell(
                                                onTap: () => openOrder(order),
                                                child: Padding(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                        horizontal: 16,
                                                        vertical: 13),
                                                    child: Row(children: [
                                                      Expanded(
                                                          flex: 2,
                                                          child: Text(
                                                              '${order['order_id']}',
                                                              style: const TextStyle(
                                                                  fontFamily:
                                                                      'monospace',
                                                                  fontSize: 12,
                                                                  color: DemoStyle
                                                                      .muted))),
                                                      Expanded(
                                                          flex: 3,
                                                          child: Text(
                                                              '${order['patient_name']}',
                                                              style: const TextStyle(
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w700))),
                                                      Expanded(
                                                          flex: 3,
                                                          child: clinicAdmin
                                                              ? Text(
                                                                  assignedClinicianName(
                                                                      order),
                                                                  style: const TextStyle(
                                                                      color: DemoStyle
                                                                          .muted))
                                                              : Column(
                                                                  crossAxisAlignment:
                                                                      CrossAxisAlignment
                                                                          .start,
                                                                  children: [
                                                                      Text(
                                                                          '${(order['clinic'] as Map)['name']}',
                                                                          style:
                                                                              const TextStyle(color: DemoStyle.muted)),
                                                                      if (widget.user[
                                                                              'role'] !=
                                                                          'marketing')
                                                                        Text(
                                                                            assignedClinicianName(
                                                                                order),
                                                                            style:
                                                                                const TextStyle(fontSize: 11, color: DemoStyle.muted)),
                                                                    ])),
                                                      if (widget.user['role'] ==
                                                          'marketing')
                                                        Expanded(
                                                            flex: 3,
                                                            child: Text(
                                                                assignedClinicianName(
                                                                    order),
                                                                style: const TextStyle(
                                                                    color: DemoStyle
                                                                        .muted))),
                                                      Expanded(
                                                          flex: 3,
                                                          child: Align(
                                                              alignment: Alignment
                                                                  .centerLeft,
                                                              child: _OrderStatus(
                                                                  status:
                                                                      '${order['status']}'))),
                                                      if (widget.user['role'] !=
                                                          'marketing')
                                                        SizedBox(
                                                            width: 76,
                                                            child: Align(
                                                                alignment: Alignment
                                                                    .centerRight,
                                                                child: OutlinedButton(
                                                                    onPressed: () =>
                                                                        openOrder(
                                                                            order),
                                                                    style: OutlinedButton.styleFrom(
                                                                        padding: const EdgeInsets
                                                                            .symmetric(
                                                                            horizontal:
                                                                                11)),
                                                                    child: const Text(
                                                                        'View')))),
                                                    ]))),
                                          ],
                                        ])
                                  : ListView.separated(
                                      shrinkWrap: true,
                                      physics:
                                          const NeverScrollableScrollPhysics(),
                                      itemCount: orders.length,
                                      separatorBuilder: (_, __) =>
                                          const Divider(
                                              height: 1, color: DemoStyle.line),
                                      itemBuilder: (_, index) {
                                        final order = orders[index];
                                        return ListTile(
                                            onTap: () => openOrder(order),
                                            title: Text(
                                                '${order['order_id']}  •  ${order['patient_name']}',
                                                style: const TextStyle(
                                                    fontWeight:
                                                        FontWeight.w600)),
                                            subtitle: Text(clinicAdmin
                                                ? assignedClinicianName(order)
                                                : '${(order['clinic'] as Map)['name']}\n${assignedClinicianName(order)}'),
                                            trailing: _OrderStatus(
                                                status: '${order['status']}'));
                                      }))))),
      if (total > 25)
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          Text('$total orders  •  page $page'),
          IconButton(
              onPressed: page > 1 ? () => refresh(newPage: page - 1) : null,
              icon: const Icon(Icons.chevron_left)),
          IconButton(
              onPressed:
                  page * 25 < total ? () => refresh(newPage: page + 1) : null,
              icon: const Icon(Icons.chevron_right)),
        ]),
    ]);
  }
}

class _OrderHeading extends StatelessWidget {
  final String text;
  const _OrderHeading(this.text);
  @override
  Widget build(BuildContext context) => Text(text,
      style: const TextStyle(
          fontSize: 10,
          letterSpacing: 1,
          fontWeight: FontWeight.w700,
          color: DemoStyle.muted));
}

class _OrderStatus extends StatelessWidget {
  final String status;
  const _OrderStatus({required this.status});
  @override
  Widget build(BuildContext context) {
    final completed = {
      'qc_approved',
      'manufacture_completed',
      'dispatch_completed'
    };
    final issues = {
      'issue_raised',
      'cancelled',
      'clinician_issues',
      'qc_issues'
    };
    final color = completed.contains(status)
        ? const Color(0xFF1B7F4B)
        : issues.contains(status)
            ? const Color(0xFFB3261E)
            : const Color(0xFF235D9E);
    final background = completed.contains(status)
        ? const Color(0xFFDCF2E5)
        : issues.contains(status)
            ? const Color(0xFFFCE4E2)
            : const Color(0xFFDCE9F8);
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
              child: Text(orderStatusLabel(status),
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: color,
                      fontSize: 11,
                      fontWeight: FontWeight.w600))),
        ]));
  }
}

class CreateOrderDialog extends StatefulWidget {
  final Api api;
  final List<Map<String, dynamic>> clinics;
  const CreateOrderDialog(
      {super.key, required this.api, required this.clinics});
  @override
  State<CreateOrderDialog> createState() => _CreateOrderDialogState();
}

class _CreateOrderDialogState extends State<CreateOrderDialog> {
  final name = TextEditingController(),
      mobile = TextEditingController(),
      email = TextEditingController(),
      clinicPatientId = TextEditingController(),
      caseId = TextEditingController(),
      age = TextEditingController(),
      notes = TextEditingController();
  int? get clinicId => widget.clinics.length == 1
      ? widget.clinics.first['id'] as int
      : selectedClinicId;
  int? selectedClinicId;
  late int? clinicianId = widget.clinics.length == 1 &&
          (widget.clinics.first['clinicians'] as List?)?.length == 1
      ? widget.clinics.first['clinicians'][0]['clinician_id'] as int
      : null;
  bool saving = false;
  String? _error;
  String? get error => _error;
  set error(String? value) {
    _error = value;
    if (value != null) ErrorNotifications.show(value);
  }

  late final requestId =
      '${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(0x7fffffff)}-${Random.secure().nextInt(0x7fffffff)}';
  final Map<String, List<PlatformFile>> files = {
    'scan': [],
    'xray': [],
    'photograph': []
  };
  bool get readyForReview => files.values.every((items) => items.isNotEmpty);
  String? createdOrderId;
  int uploadedCount = 0;
  bool reviewIntent = false;
  String? activeCategory;
  String? failedCategory;
  final completedFiles = <String, int>{};
  final previews = <PlatformFile, Future<Uint8List>>{};
  @override
  void dispose() {
    name.dispose();
    mobile.dispose();
    email.dispose();
    clinicPatientId.dispose();
    caseId.dispose();
    age.dispose();
    notes.dispose();
    super.dispose();
  }

  Future<void> pickFiles(String category) async {
    final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: category == 'scan'
            ? ['stl', 'pdf', 'jpg', 'jpeg', 'png']
            : ['pdf', 'jpg', 'jpeg', 'png']);
    if (result.isNotEmpty && mounted) {
      setState(() => files[category]!.addAll(result));
    }
  }

  Future<void> save({bool sendForReview = false}) async {
    if (saving || (sendForReview && !readyForReview)) return;
    if (name.text.trim().isEmpty || clinicId == null || clinicianId == null) {
      setState(
          () => error = 'Enter patient name, then select a clinic and doctor.');
      return;
    }
    if (notes.text.trim().isEmpty) {
      setState(() => error = 'Enter case notes.');
      return;
    }
    final parsedAge =
        age.text.trim().isEmpty ? null : int.tryParse(age.text.trim());
    if (age.text.trim().isNotEmpty &&
        (parsedAge == null || parsedAge < 0 || parsedAge > 120)) {
      setState(() => error = 'Enter an age from 0 to 120.');
      return;
    }
    setState(() {
      saving = true;
      reviewIntent = sendForReview;
      failedCategory = null;
      error = null;
    });
    try {
      final result = createdOrderId == null
          ? await widget.api.request('POST', '/api/orders', {
              'request_id': requestId,
              if (caseId.text.trim().isNotEmpty) 'case_id': caseId.text.trim(),
              'patient_name': name.text.trim(),
              'patient_mobile_number': mobile.text.trim(),
              'patient_email':
                  email.text.trim().isEmpty ? null : email.text.trim(),
              'clinic_patient_id': clinicPatientId.text.trim().isEmpty
                  ? null
                  : clinicPatientId.text.trim(),
              'clinician_id': clinicianId,
              'age': parsedAge,
              'clinic_id': clinicId,
              'notes': notes.text.trim(),
            })
          : null;
      createdOrderId ??= (result!['order'] as Map)['order_id'] as String;
      final uploads = [
        for (final entry in files.entries)
          for (final file in entry.value) (category: entry.key, file: file)
      ];
      while (uploadedCount < uploads.length) {
        if (mounted) {
          setState(() => activeCategory = uploads[uploadedCount].category);
        }
        await widget.api.uploadOrderFile(
            createdOrderId!, uploads[uploadedCount].file,
            category: uploads[uploadedCount].category);
        if (mounted) {
          setState(() {
            completedFiles.update(uploads[uploadedCount].category, (n) => n + 1,
                ifAbsent: () => 1);
            uploadedCount++;
          });
        }
      }
      activeCategory = null;
      if (sendForReview) {
        await widget.api.request(
            'POST', '/api/orders/$createdOrderId/document-review/submit');
      }
      if (mounted) {
        setState(() => allowClose = true);
        Navigator.pop(context, true);
      }
    } catch (e) {
      failedCategory = activeCategory;
      activeCategory = null;
      if (mounted) {
        setState(() => error = createdOrderId == null
            ? e.toString()
            : 'Order $createdOrderId was created. Retry to finish uploading files. $e');
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  int step = 0;
  bool validated = false;
  bool allowClose = false;
  final fieldKeys = List.generate(7, (_) => GlobalKey());
  String? problem(int i) {
    if (!validated) return null;
    return switch (i) {
      0 => clinicId == null ? 'Select a clinic' : null,
      1 => clinicianId == null ? 'Select a doctor' : null,
      2 => name.text.trim().isEmpty ? 'Enter the patient name' : null,
      3 => mobile.text.isNotEmpty &&
              !RegExp(r'^\d{10}$').hasMatch(mobile.text.trim())
          ? 'Enter a 10-digit mobile number'
          : null,
      4 => email.text.isNotEmpty &&
              !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email.text.trim())
          ? 'Enter a valid email'
          : null,
      5 => age.text.isNotEmpty &&
              (int.tryParse(age.text) == null ||
                  int.parse(age.text) < 0 ||
                  int.parse(age.text) > 120)
          ? 'Enter an age from 0 to 120'
          : null,
      _ => notes.text.trim().isEmpty ? 'Add case notes' : null,
    };
  }

  bool validate({bool patientOnly = false}) {
    setState(() => validated = true);
    final bad = List.generate(patientOnly ? 6 : 7, (i) => i)
        .where((i) => problem(i) != null)
        .firstOrNull;
    if (bad == null) return true;
    if (bad < 6) setState(() => step = 0);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = fieldKeys[bad].currentContext;
      if (c != null) {
        Scrollable.ensureVisible(c,
            duration: const Duration(milliseconds: 200));
      }
    });
    return false;
  }

  Future<void> close() async {
    if (saving) return;
    final dirty = [name, mobile, email, age, caseId, clinicPatientId, notes]
            .any((c) => c.text.isNotEmpty) ||
        files.values.any((f) => f.isNotEmpty) ||
        selectedClinicId != null;
    final discard = !dirty ||
        await showDialog<bool>(
                context: context,
                builder: (c) => AlertDialog(
                        title: const Text('Discard entered data?'),
                        content: Text(createdOrderId == null
                            ? 'Your entries will be lost.'
                            : 'The order already exists. Remaining uploads will not finish here.'),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(c, false),
                              child: const Text('Keep editing')),
                          FilledButton(
                              onPressed: () => Navigator.pop(c, true),
                              child: const Text('Discard'))
                        ])) ==
            true;
    if (discard && mounted) {
      setState(() => allowClose = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.pop(context);
      });
    }
  }

  Future<void> manage(String category, bool phone) async {
    Widget body(BuildContext c, StateSetter update) => SafeArea(
        child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(documentLabel(category)),
              Flexible(
                  child: ListView(shrinkWrap: true, children: [
                for (final f in files[category]!)
                  ListTile(
                      leading: ['jpg', 'jpeg', 'png']
                              .contains(f.extension?.toLowerCase())
                          ? FutureBuilder<Uint8List>(
                              future: previews.putIfAbsent(f, f.readAsBytes),
                              builder: (_, snap) => snap.hasData
                                  ? Image.memory(snap.data!,
                                      width: 48,
                                      height: 48,
                                      fit: BoxFit.cover,
                                      cacheWidth: 96,
                                      errorBuilder: (_, __, ___) =>
                                          const Icon(Icons.broken_image))
                                  : const SizedBox(
                                      width: 48,
                                      height: 48,
                                      child: Icon(Icons.image)))
                          : const Icon(Icons.insert_drive_file),
                      title: Text(f.name),
                      subtitle: FutureBuilder<int?>(
                          future: f.length(),
                          builder: (_, snap) => snap.hasError
                              ? ErrorNotificationFailure(
                                  error: snap.error!,
                                  child: const Text('Size unavailable'))
                              : Text(snap.data == null
                                  ? 'Reading size…'
                                  : '${(snap.data! / 1024).toStringAsFixed(1)} KB')),
                      trailing: IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: saving || createdOrderId != null
                              ? null
                              : () {
                                  setState(() => files[category]!.remove(f));
                                  update(() {});
                                }))
              ])),
              TextButton(
                  onPressed: saving || createdOrderId != null
                      ? null
                      : () async {
                          await pickFiles(category);
                          update(() {});
                        },
                  child: const Text('Add more files')),
              TextButton(
                  onPressed: () => Navigator.pop(c), child: const Text('Done'))
            ])));
    if (phone) {
      await showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          builder: (c) => StatefulBuilder(
              builder: (c, u) => SizedBox(
                  height: MediaQuery.sizeOf(c).height * .7,
                  child: body(c, u))));
    } else {
      await showDialog(
          context: context,
          builder: (c) => Dialog(
              child: SizedBox(
                  width: 500,
                  height: 450,
                  child: StatefulBuilder(builder: (c, u) => body(c, u)))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final phone = width < 600;
    final wide = width >= 960;
    final clinic = widget.clinics.where((c) => c['id'] == clinicId).firstOrNull;
    final locked = saving || createdOrderId != null;
    Widget section(String title) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Text(title,
            style: const TextStyle(
                color: Color(0xff00707c),
                fontSize: 14,
                fontWeight: FontWeight.w600)));
    Widget field(TextEditingController c, String label,
            {int? index, int lines = 1, TextInputType? keyboard}) =>
        Padding(
            key: index == null ? null : fieldKeys[index],
            padding: const EdgeInsets.only(bottom: 12),
            child: TextField(
                controller: c,
                enabled: !locked,
                keyboardType: keyboard,
                maxLines: lines,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                    labelText: label,
                    errorText: index == null ? null : problem(index))));
    Widget pair(Widget a, Widget b) =>
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: a),
          const SizedBox(width: 12),
          Expanded(child: b)
        ]);
    final order =
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      section('Order'),
      DropdownButtonFormField<int>(
          key: fieldKeys[0],
          initialValue: clinicId,
          decoration:
              InputDecoration(labelText: 'Clinic', errorText: problem(0)),
          items: widget.clinics
              .map((c) => DropdownMenuItem(
                  value: c['id'] as int,
                  child: Text(c['clinic_name'] as String)))
              .toList(),
          onChanged: locked
              ? null
              : (v) => setState(() {
                    selectedClinicId = v;
                    clinicianId = null;
                  })),
      if (clinic != null)
        Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text([clinic['contact_number'], clinic['email']]
                .where((v) => v != null && v.toString().isNotEmpty)
                .join(' · '))),
      const SizedBox(height: 12),
      DropdownButtonFormField<int>(
          key: fieldKeys[1],
          initialValue: clinicianId,
          decoration:
              InputDecoration(labelText: 'Doctor', errorText: problem(1)),
          items: ((clinic?['clinicians'] as List?) ?? [])
              .map((d) => DropdownMenuItem(
                  value: d['clinician_id'] as int,
                  child: Text(d['name'] as String)))
              .toList(),
          onChanged: locked ? null : (v) => setState(() => clinicianId = v)),
      section('Patient'),
      field(name, 'Patient name', index: 2),
      if (phone) ...[
        field(mobile, 'Mobile (optional)',
            index: 3, keyboard: TextInputType.phone),
        field(email, 'Email (optional)',
            index: 4, keyboard: TextInputType.emailAddress),
        pair(
            field(age, 'Age (optional)',
                index: 5, keyboard: TextInputType.number),
            field(caseId, 'Case ID (optional)')),
        field(clinicPatientId, 'Clinic patient ID (optional)')
      ] else ...[
        pair(
            field(mobile, 'Mobile (optional)',
                index: 3, keyboard: TextInputType.phone),
            field(age, 'Age (optional)',
                index: 5, keyboard: TextInputType.number)),
        field(email, 'Email (optional)',
            index: 4, keyboard: TextInputType.emailAddress),
        pair(field(caseId, 'Case ID (optional)'),
            field(clinicPatientId, 'Clinic patient ID (optional)'))
      ]
    ]);
    final caseSection =
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      section('Case'),
      field(notes, 'Case notes', index: 6, lines: 5),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        section('Case files'),
        Text('${files.values.where((v) => v.isNotEmpty).length} of 3 added')
      ]),
      for (final entry in files.entries)
        Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: CustomPaint(
                foregroundPainter:
                    entry.value.isEmpty ? const _DashedFileBorder() : null,
                child: Container(
                    constraints: const BoxConstraints(minHeight: 64),
                    decoration: BoxDecoration(
                        color: Colors.white,
                        border: entry.value.isEmpty
                            ? null
                            : Border.all(color: const Color(0xff8a9ca1)),
                        borderRadius: BorderRadius.circular(10)),
                    child: ListTile(
                        title: Text(documentLabel(entry.key)),
                        subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(entry.value.isEmpty
                                  ? 'No files yet'
                                  : entry.key == 'photograph'
                                      ? '✓ ${entry.value.length} photos'
                                      : '✓ ${entry.value.length} ${entry.value.length == 1 ? 'file' : 'files'}'),
                              if (activeCategory == entry.key) ...[
                                const LinearProgressIndicator(),
                                Text(
                                    '${completedFiles[entry.key] ?? 0} of ${entry.value.length} uploaded')
                              ],
                              if (failedCategory == entry.key)
                                const Text('Upload failed. Retry to continue.',
                                    style: TextStyle(color: Color(0xffb3261e))),
                              if (completedFiles[entry.key] ==
                                      entry.value.length &&
                                  entry.value.isNotEmpty)
                                const Text('Uploaded'),
                            ]),
                        trailing: OutlinedButton(
                            onPressed: locked
                                ? null
                                : () => entry.value.isEmpty
                                    ? pickFiles(entry.key)
                                    : manage(entry.key, phone),
                            child:
                                Text(entry.value.isEmpty ? 'Add' : 'Edit')))))),
      const Text('Planner review needs at least one file in each.'),
      if (saving) ...[
        const LinearProgressIndicator(),
        Text('$uploadedCount files uploaded')
      ],
      if (error != null) ...[
        const SizedBox.shrink(),
        TextButton(
            onPressed: saving ? null : () => save(sendForReview: reviewIntent),
            child: const Text('Retry'))
      ]
    ]);
    final submit = OutlinedButton(
        onPressed: saving
            ? null
            : () {
                if (validate()) save();
              },
        child: const Text('Submit'));
    final review = FilledButton(
        onPressed: saving || !readyForReview
            ? null
            : () {
                if (validate()) save(sendForReview: true);
              },
        child: const Text('Submit for planner review'));
    final content = SafeArea(
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
          Padding(
              padding:
                  EdgeInsets.fromLTRB(phone ? 16 : 28, 16, phone ? 16 : 28, 4),
              child: Row(children: [
                if (phone)
                  IconButton(
                      onPressed: saving
                          ? null
                          : () {
                              if (step == 1) {
                                setState(() => step = 0);
                              } else {
                                close();
                              }
                            },
                      icon: Icon(step == 0 ? Icons.close : Icons.arrow_back)),
                Text('Create order',
                    style: TextStyle(fontSize: phone ? 20 : 24))
              ])),
          if (phone)
            Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(children: [
                  Expanded(
                      child: Text('1. Patient',
                          style: TextStyle(
                              fontWeight: step == 0
                                  ? FontWeight.bold
                                  : FontWeight.normal))),
                  Expanded(
                      child: Text('2. Case and files',
                          style: TextStyle(
                              fontWeight: step == 1
                                  ? FontWeight.bold
                                  : FontWeight.normal)))
                ])),
          Flexible(
              child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                      phone ? 16 : 28, 4, phone ? 16 : 28, 16),
                  child: wide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                              Expanded(child: order),
                              const SizedBox(width: 28),
                              Expanded(child: caseSection)
                            ])
                      : Column(children: [
                          if (!phone || step == 0) order,
                          if (!phone || step == 1) caseSection
                        ]))),
          const Divider(height: 1),
          Padding(
              padding: EdgeInsets.all(phone ? 16 : 20),
              child: phone
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: step == 0
                          ? [
                              FilledButton(
                                  onPressed: saving
                                      ? null
                                      : () {
                                          if (validate(patientOnly: true)) {
                                            setState(() => step = 1);
                                          }
                                        },
                                  child: const Text('Next'))
                            ]
                          : [review, const SizedBox(height: 12), submit])
                  : Row(children: [
                      TextButton(
                          onPressed: saving ? null : close,
                          child: const Text('Cancel')),
                      const Spacer(),
                      Expanded(child: submit),
                      const SizedBox(width: 12),
                      Expanded(flex: 2, child: review)
                    ]))
        ]));
    return PopScope(
        canPop: allowClose,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) close();
        },
        child: Theme(
            data: Theme.of(context).copyWith(
                inputDecorationTheme: Theme.of(context)
                    .inputDecorationTheme
                    .copyWith(contentPadding: const EdgeInsets.all(16))),
            child: Dialog(
                insetPadding:
                    phone ? EdgeInsets.zero : const EdgeInsets.all(20),
                backgroundColor: const Color(0xffe3eaec),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(phone ? 0 : 24)),
                child: SizedBox(
                    width: wide ? 920 : width - 40,
                    height: phone ? MediaQuery.sizeOf(context).height : null,
                    child: content))));
  }
}

class _DashedFileBorder extends CustomPainter {
  const _DashedFileBorder();
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
          Offset.zero & size, const Radius.circular(10)));
    final paint = Paint()
      ..color = const Color(0xff8a9ca1)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final metric in path.computeMetrics()) {
      for (double distance = 0; distance < metric.length; distance += 8) {
        canvas.drawPath(
            metric.extractPath(distance, min(distance + 4, metric.length)),
            paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class OrderDetailPage extends StatefulWidget {
  final Api api;
  final String orderId;
  final String role;
  final int? userId;
  final bool qcMode;
  final bool openIssues;
  const OrderDetailPage(
      {super.key,
      required this.api,
      required this.orderId,
      this.role = 'marketing',
      this.userId,
      this.openIssues = false,
      this.qcMode = false});
  @override
  State<OrderDetailPage> createState() => _OrderDetailPageState();
}

class _OrderDetailPageState extends State<OrderDetailPage>
    with WidgetsBindingObserver {
  int? selectedScanVersion;
  final Map<String, int> selectedImageVersions = {};
  int? selectedPlanVersion;
  int? draftPlanVersion;
  Map<String, String>? planDraft;
  Timer? planSaveTimer;
  Future<void> planSave = Future.value();
  final issueText = TextEditingController();
  final issueExpansion = <String, bool>{};
  final openConversations = <String>{};
  final pendingReceipts = <String>{};
  final readThrough = <String, int>{};
  final issueScroll = ScrollController();
  Timer? issuePoll;
  bool polling = false;
  final replyDrafts = <String, TextEditingController>{};
  final issueFiles = <PlatformFile>[];
  String? savedIssueId;
  String? issueRecipient;
  bool get clinicUser =>
      const {'clinician', 'clinic_admin'}.contains(widget.role);

  List<DropdownMenuItem<String>> recipientItems({bool raising = false}) => [
        for (final recipient in issueRecipients.entries)
          if ((!raising || recipient.key != widget.role) &&
              (recipient.key != 'clinician' || order?['clinician_id'] != null))
            DropdownMenuItem(
                value: recipient.key, child: Text(recipient.value)),
      ];
  int? issueBatch;
  String? _issueError;
  String? get issueError => _issueError;
  set issueError(String? value) {
    _issueError = value;
    if (value != null) ErrorNotifications.show(value);
  }

  int? selectedBatch;
  int? get batchNumber => selectedBatch ?? order?['current_batch'] as int?;
  Map<String, dynamic>? order;
  int? selectedAlignerVersion;
  List<dynamic> planners = [];
  String? _error;
  String? get error => _error;
  set error(String? value) {
    _error = value;
    if (value != null) ErrorNotifications.show(value);
  }

  final comment = TextEditingController();
  bool busy = false;
  bool showAllSteps = false;
  Timer? requestTimer;
  int? pendingRequestNumber;
  int? pendingRequestQuantity;
  bool get workflowReadOnly => order?['workflow_read_only'] == true;
  bool get canManufacture =>
      widget.role == 'production' || widget.role == 'admin';
  bool get canReviewQc =>
      const {'admin', 'production', 'planning'}.contains(widget.role);
  bool get canReviewPlan => const {
        'admin',
        'marketing',
        'clinic_admin',
        'clinician'
      }.contains(widget.role);
  final Set<String> collapsedSections = {
    'patient',
    'clinic',
    'required_items',
    'scan_documents',
    'plan_documents',
    'xray_documents',
    'photograph_documents',
    'comments',
    'issues',
  };
  String? selectedCaseDocument;
  String? mobileSection;

  // Keep mobile sections in the order's state tree so state changes are visible
  // immediately. Local history preserves app-bar and system Back navigation.
  void openMobileSection(String section) {
    setState(() => mobileSection = section);
    ModalRoute.of(context)!
        .addLocalHistoryEntry(LocalHistoryEntry(onRemove: () {
      if (!mounted) return;
      setState(() => mobileSection = null);
      if (collapsedSections.contains('issues')) issuePoll?.cancel();
    }));
    if (section == 'issues') {
      issuePoll?.cancel();
      issuePoll =
          Timer.periodic(const Duration(seconds: 10), (_) => pollIssues());
      unawaited(pollIssues());
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.openIssues) {
      collapsedSections.remove('issues');
      issuePoll =
          Timer.periodic(const Duration(seconds: 10), (_) => pollIssues());
    }
    issueScroll.addListener(() {
      if (openConversations.isNotEmpty && issuesVisible) setState(() {});
    });
    refresh();
    if (widget.role == 'admin' || widget.role == 'planning') loadPlanners();
  }

  Future<void> loadPlanners() async {
    try {
      final result = await widget.api.request('GET', '/api/planners');
      if (mounted) setState(() => planners = result['users'] as List<dynamic>);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (planSaveTimer?.isActive == true) unawaited(autosavePlan());
    requestTimer?.cancel();
    if (pendingRequestNumber != null) {
      unawaited(widget.api
          .request('POST', '/api/orders/${widget.orderId}/request-batch', {
        'batch_number': pendingRequestNumber,
        if (order?['dispatch_mode'] == 'first_batch_only')
          'quantity': pendingRequestQuantity
      }).then((_) {}, onError: (_) {}));
    }
    issuePoll?.cancel();
    issueScroll.dispose();
    comment.dispose();
    issueText.dispose();
    for (final draft in replyDrafts.values) {
      draft.dispose();
    }
    super.dispose();
  }

  Future<void> refresh() async {
    try {
      final result =
          await widget.api.request('GET', '/api/orders/${widget.orderId}');
      if (mounted) {
        setState(() {
          final firstLoad = order == null;
          order = result['order'] as Map<String, dynamic>;
          selectedAlignerVersion = null;
          if (firstLoad && widget.openIssues) {
            for (final issue in order!['issues'] as List) {
              if (issue['resolved_at'] == null &&
                  (issue['can_resolve'] == true ||
                      (issue['raised_to'] == null &&
                          const {'marketing', 'admin'}
                              .contains(widget.role)))) {
                selectedBatch = issue['batch_number'] as int?;
                break;
              }
            }
          }
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  void editPlanCounts(int version, Map<String, String> values) {
    draftPlanVersion = version;
    planDraft = values;
    planSaveTimer?.cancel();
    planSaveTimer = Timer(const Duration(milliseconds: 400), autosavePlan);
  }

  Future<void> autosavePlan() async {
    try {
      await flushPlanCounts();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  Future<void> flushPlanCounts({bool submitting = false}) {
    planSaveTimer?.cancel();
    final api = widget.api;
    final orderId = widget.orderId;
    // Read the draft after earlier writes finish so a slow response cannot
    // overwrite a newer edit or send the same draft twice.
    final save = planSave.then((_) async {
      final draft = planDraft;
      if (draft == null) return;
      final values = <String, int>{};
      for (final entry in draft.entries) {
        final count = int.tryParse(entry.value);
        if (count == null || count < 0) {
          if (submitting) {
            throw ApiException(
                'Enter a whole number of zero or more for each plan count.');
          }
          return;
        }
        values[entry.key] = count;
      }
      final result = await api.request(
          'PUT',
          '/api/orders/$orderId/plan-versions/$draftPlanVersion/quantities',
          values);
      if (identical(planDraft, draft)) planDraft = null;
      if (mounted) {
        setState(() {
          order = result['order'] as Map<String, dynamic>;
          error = null;
        });
      }
    });
    // Keep the queue usable after a failed request. The caller sees the error
    // and the draft stays available for another attempt.
    planSave = save.catchError((Object _) {});
    return save;
  }

  Future<void> action(String method, String path,
      [Map<String, dynamic>? body]) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (planDraft != null) {
        await flushPlanCounts(submitting: true);
      }
      if (path.endsWith('/status') && batchNumber != null) {
        body = {...?body, 'batch_number': batchNumber};
      }
      final result = await widget.api.request(method, path, body);
      if (mounted) {
        setState(() {
          final previousCurrent = order?['current_batch'];
          order = result['order'] as Map<String, dynamic>;
          if (draftPlanVersion != order?['plan_version']) planDraft = null;
          if (selectedBatch == previousCurrent) selectedBatch = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void queueBatchRequest(int number, int quantity) {
    if (busy || pendingRequestNumber != null) return;
    setState(() {
      pendingRequestNumber = number;
      pendingRequestQuantity = quantity;
    });
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      duration: const Duration(seconds: 5),
      content: Text(
          'Requesting batch $number ·$quantity ${quantity == 1 ? 'aligner' : 'aligners'}'),
      action: SnackBarAction(
          label: 'Undo',
          onPressed: () {
            requestTimer?.cancel();
            setState(() {
              pendingRequestNumber = null;
              pendingRequestQuantity = null;
            });
          }),
    ));
    requestTimer = Timer(const Duration(seconds: 5), () {
      if (mounted) ScaffoldMessenger.of(context).removeCurrentSnackBar();
      pendingRequestNumber = null;
      pendingRequestQuantity = null;
      sendBatchRequest(number, quantity);
    });
  }

  Future<void> chooseNextBatch(int number, int remaining) async {
    int? quantity;
    final selected = await showDialog<int>(
        context: context,
        builder: (context) => StatefulBuilder(
            builder: (context, update) => AlertDialog(
                  title: Text('Request batch $number'),
                  content: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('$remaining aligners remaining'),
                    TextField(
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                            labelText: 'Batch $number aligner count'),
                        onChanged: (value) =>
                            update(() => quantity = int.tryParse(value)))
                  ]),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Cancel')),
                    FilledButton(
                        onPressed: quantity != null &&
                                quantity! > 0 &&
                                quantity! <= remaining
                            ? () => Navigator.pop(context, quantity)
                            : null,
                        child: const Text('Request batch'))
                  ],
                )));
    if (selected != null && mounted) queueBatchRequest(number, selected);
  }

  Future<void> sendBatchRequest(int number, int quantity) async {
    if (!mounted) return;
    setState(() => busy = true);
    try {
      final result = await widget.api
          .request('POST', '/api/orders/${widget.orderId}/request-batch', {
        'batch_number': number,
        if (order?['dispatch_mode'] == 'first_batch_only') 'quantity': quantity
      });
      if (!mounted) return;
      setState(() {
        order = result['order'] as Map<String, dynamic>;
        selectedBatch = null;
        error = null;
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Batch $number requested')));
    } catch (_) {
      if (!mounted) return;
      ErrorNotifications.show(
          "Couldn't request batch $number. Please try again.", onRetry: () {
        if (mounted) sendBatchRequest(number, quantity);
      });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> submitPlan() async {
    await action('POST', '/api/orders/${widget.orderId}/status', {
      'status': 'plan_completed',
    });
  }

  Map<String, int> availablePlanCounts() {
    final planned = ((order?['plan_versions'] as List?)?.lastOrNull
            as Map?)?['quantities'] as Map? ??
        {};
    final available = {
      for (final key in batchCountKeys.where(planned.containsKey))
        key: (planned[key] as int?) ?? 0
    };
    for (final batch in (order?['batches'] as List? ?? [])) {
      final counts = (batch as Map)['quantities'] as Map?;
      if (counts != null) {
        for (final key in available.keys) {
          available[key] = available[key]! - ((counts[key] as int?) ?? 0);
        }
      }
    }
    return available;
  }

  Future<void> saveCountedBatch(String path, Map<String, dynamic> body) async {
    if (planDraft != null) await flushPlanCounts(submitting: true);
    final result = await widget.api.request('POST', path, body);
    if (!mounted) return;
    setState(() {
      order = result['order'] as Map<String, dynamic>;
      selectedBatch = null;
      error = null;
    });
  }

  Future<void> approveCountedPlan() async {
    await showBatchCountsDialog(context,
        batchNumber: 1,
        available: availablePlanCounts(),
        allocated: batchOffsets([]).first,
        onSubmit: (counts) =>
            saveCountedBatch('/api/orders/${widget.orderId}/status', {
              'status': 'clinician_approved',
              'quantities': counts,
              if (batchNumber != null) 'batch_number': batchNumber,
            }));
  }

  Future<void> requestCountedBatch(int number) async {
    final available = availablePlanCounts();
    if (available.values.any((value) => value < 0)) {
      setState(() =>
          error = 'Plan quantities are below quantities already allocated.');
      return;
    }
    await showBatchCountsDialog(context,
        batchNumber: number,
        available: available,
        allocated: batchOffsets(order?['batches'] as List? ?? []).last,
        onSubmit: (counts) =>
            saveCountedBatch('/api/orders/${widget.orderId}/request-batch', {
              'batch_number': number,
              'quantities': counts,
            }));
  }

  Future<void> approvePlan() async {
    final total = (order?['pending_aligner_quantity'] ??
        order?['aligner_quantity']) as int?;
    final revisedBatches = (order?['batches'] as List?) ?? [];
    String mode = 'together';
    int? count;
    final quantities = <int?>[];
    if (order?['pending_aligner_quantity'] != null) {
      quantities.addAll(List<int?>.filled(revisedBatches.length, null));
      count = revisedBatches.length;
    }
    if (total != null &&
        revisedBatches.isNotEmpty &&
        order?['pending_aligner_quantity'] != null) {
      final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => StatefulBuilder(builder: (context, update) {
                final allocated = quantities
                    .whereType<int>()
                    .fold<int>(0, (sum, value) => sum + value);
                final valid = (count ?? 0) > 0 &&
                    quantities.length == count &&
                    quantities.every((value) => value != null && value > 0) &&
                    allocated == total;
                return AlertDialog(
                    title: const Text('Allocate revised aligners'),
                    content: SizedBox(
                        width: 360,
                        child: ListView(shrinkWrap: true, children: [
                          Text('Planner total: $total aligners'),
                          TextFormField(
                              initialValue: count?.toString(),
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                  labelText: 'Number of batches'),
                              onChanged: (value) => update(() {
                                    count = int.tryParse(value);
                                    final length = count != null &&
                                            count! > 0 &&
                                            count! <= total
                                        ? count!
                                        : 0;
                                    if (quantities.length > length) {
                                      quantities.removeRange(
                                          length, quantities.length);
                                    }
                                    while (quantities.length < length) {
                                      quantities.add(null);
                                    }
                                  })),
                          for (var i = 0; i < quantities.length; i++)
                            TextField(
                                key: ValueKey('revised-batch-${i + 1}'),
                                keyboardType: TextInputType.number,
                                decoration: InputDecoration(
                                    labelText: 'Batch ${i + 1} aligners'),
                                onChanged: (value) => update(
                                    () => quantities[i] = int.tryParse(value)))
                        ])),
                    actions: [
                      Text('Allocated: $allocated / $total'),
                      TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Cancel')),
                      FilledButton(
                          onPressed:
                              valid ? () => Navigator.pop(context, true) : null,
                          child: const Text('Submit'))
                    ]);
              }));
      if (confirmed != true || !mounted) return;
    } else if (batchNumber == null && total != null) {
      final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => StatefulBuilder(builder: (context, update) {
                final n = count ?? 0;
                final validCount = n > 0 && n <= total;
                final allocated = quantities
                    .whereType<int>()
                    .fold<int>(0, (sum, value) => sum + value);
                final valid = validCount &&
                    quantities.length == n &&
                    quantities.every((value) => value != null && value > 0) &&
                    allocated == total;
                final firstQuantity =
                    quantities.isEmpty ? null : quantities.first;
                final validFirst = firstQuantity != null &&
                    firstQuantity > 0 &&
                    firstQuantity <= total;
                return AlertDialog(
                    title: const Text('Approve dispatch plan'),
                    content: SizedBox(
                        width: 360,
                        child: ListView(shrinkWrap: true, children: [
                          Text('Planner total: $total aligners'),
                          DropdownButton<String>(
                              value: mode,
                              items: const [
                                DropdownMenuItem(
                                    value: 'together',
                                    child: Text('Dispatch all together')),
                                DropdownMenuItem(
                                    value: 'batches',
                                    child: Text('Dispatch in batches')),
                                DropdownMenuItem(
                                    value: 'first_batch_only',
                                    child: Text('Dispatch first batch only'))
                              ],
                              onChanged: (value) => update(() {
                                    mode = value!;
                                  })),
                          if (mode == 'batches') ...[
                            TextField(
                                keyboardType: TextInputType.number,
                                decoration: InputDecoration(
                                    labelText: 'Number of batches (1–$total)'),
                                onChanged: (value) => update(() {
                                      count = int.tryParse(value);
                                      final length = count != null &&
                                              count! > 0 &&
                                              count! <= total
                                          ? count!
                                          : 0;
                                      if (quantities.length > length) {
                                        quantities.removeRange(
                                            length, quantities.length);
                                      }
                                      while (quantities.length < length) {
                                        quantities.add(null);
                                      }
                                    })),
                            if (validCount)
                              for (var i = 0; i < n; i++)
                                TextField(
                                    key: ValueKey('batch-${i + 1}'),
                                    keyboardType: TextInputType.number,
                                    decoration: InputDecoration(
                                        labelText: 'Batch ${i + 1} aligners'),
                                    onChanged: (value) => update(() =>
                                        quantities[i] = int.tryParse(value)))
                          ],
                          if (mode == 'first_batch_only')
                            TextField(
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                    labelText: 'Batch 1 aligner count'),
                                onChanged: (value) => update(() {
                                      count = 1;
                                      quantities
                                        ..clear()
                                        ..add(int.tryParse(value));
                                    }))
                        ])),
                    actions: [
                      if (mode == 'batches')
                        Text(
                            'Allocated: $allocated / $total ·${allocated <= total ? 'Remaining: ${total - allocated}' : 'Exceeds by: ${allocated - total}'}'),
                      TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Cancel')),
                      FilledButton(
                          onPressed: mode == 'together' ||
                                  (mode == 'batches' && valid) ||
                                  (mode == 'first_batch_only' && validFirst)
                              ? () => Navigator.pop(context, true)
                              : null,
                          child: const Text('Submit'))
                    ]);
              }));
      if (confirmed != true || !mounted) return;
    }
    await action('POST', '/api/orders/${widget.orderId}/status', {
      'status': 'clinician_approved',
      if (batchNumber == null) 'dispatch_mode': mode,
      if (mode == 'batches' ||
          mode == 'first_batch_only' ||
          order?['pending_aligner_quantity'] != null)
        'batch_count': count,
      if (mode == 'batches' ||
          mode == 'first_batch_only' ||
          order?['pending_aligner_quantity'] != null)
        'batch_quantities': quantities
    });
  }

  Future<void> changeAssignment(int? userId,
      {bool requireReason = false}) async {
    String? reason;
    if (requireReason) {
      final controller = TextEditingController();
      reason = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Reason for assignment change'),
          content: TextField(
            controller: controller,
            autofocus: true,
            maxLines: 3,
            decoration: const InputDecoration(hintText: 'Enter a reason'),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                if (controller.text.trim().isNotEmpty) {
                  Navigator.pop(context, controller.text.trim());
                }
              },
              child: const Text('Confirm'),
            ),
          ],
        ),
      );
      controller.dispose();
      if (reason == null) return;
    }
    await action('POST', '/api/orders/${widget.orderId}/assignment', {
      'user_id': userId,
      if (reason != null) 'reason': reason,
    });
  }

  List<PlatformFile> retryFiles = [];
  String? uploadCategory, uploadingName;
  int? uploadVersion;

  Future<void> addFiles(String category,
      {bool video = false,
      List<PlatformFile>? files,
      int? targetVersion}) async {
    if (busy) return;
    final int? version = targetVersion ??
        (category == 'scan'
            ? (selectedScanVersion ?? order?['scan_version'])
            : category == 'plan'
                ? (selectedPlanVersion ?? order?['plan_version'])
                : (selectedImageVersions[category] ??
                    order?['${category}_version'] ??
                    1));
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await flushPlanCounts(submitting: true);
      final selection = files ??
          await FilePicker.pickFiles(
              type: FileType.custom,
              allowedExtensions: video
                  ? ['mp4', 'mov', 'webm']
                  : ['pdf', 'jpg', 'jpeg', 'png', 'stl']);
      retryFiles = List.of(selection);
      uploadCategory = category;
      uploadVersion = version;
      while (retryFiles.isNotEmpty) {
        final file = retryFiles.first;
        final extension = file.name.split('.').last.toLowerCase();
        if (!(category == 'plan'
                ? ['pdf', 'jpg', 'jpeg', 'png', 'stl', 'mp4', 'mov', 'webm']
                : ['pdf', 'jpg', 'jpeg', 'png', 'stl'])
            .contains(extension)) {
          throw ApiException('Unsupported file: ${file.name}');
        }
        if (!mounted) return;
        setState(() => uploadingName = file.name);
        final result = await widget.api.uploadOrderFile(widget.orderId, file,
            category: category,
            scanVersion: category == 'scan' ? version : null,
            planVersion: category == 'plan' ? version : null,
            imageVersion:
                {'xray', 'photograph'}.contains(category) ? version : null);
        retryFiles.removeAt(0);
        if (mounted) {
          setState(() => order = result['order'] as Map<String, dynamic>);
        }
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          uploadingName = null;
        });
      }
    }
  }

  Future<void> previewFile(Map document) async {
    await showDialog<void>(
        context: context,
        builder: (_) => DocumentPreview(
            name: document['name'] as String,
            load: () async => Uint8List.fromList(await widget.api
                .downloadOrderFile(widget.orderId, document['id'] as String)),
            onDownload: () => downloadFile(document)));
  }

  Future<void> pickIssueFiles() async {
    setState(() => busy = true);
    try {
      final files = await FilePicker.pickFiles(
          type: FileType.custom,
          allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'stl']);
      if (mounted) setState(() => issueFiles.addAll(files));
    } catch (e) {
      if (mounted) setState(() => issueError = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> raiseIssue() async {
    if (busy) return;
    final description = issueText.text.trim();
    if (description.isEmpty) {
      setState(() => issueError = 'Describe the issue before submitting.');
      return;
    }
    setState(() {
      busy = true;
      issueError = null;
    });
    try {
      if (savedIssueId == null) {
        final result = await widget.api
            .request('POST', '/api/orders/${widget.orderId}/issues', {
          if (batchNumber != null) 'batch_number': batchNumber,
          'text': description,
          if (!clinicUser) 'raised_to': issueRecipient,
        });
        if (!mounted) return;
        setState(() {
          issueBatch = batchNumber;
          selectedBatch = issueBatch;
          savedIssueId = result['issue_id'] as String;
          order = result['order'] as Map<String, dynamic>;
        });
      }
      while (issueFiles.isNotEmpty) {
        final result = await widget.api.uploadOrderFile(
            widget.orderId, issueFiles.first,
            issueId: savedIssueId);
        if (!mounted) return;
        setState(() {
          issueFiles.removeAt(0);
          order = result['order'] as Map<String, dynamic>;
        });
      }
      issueText.clear();
      setState(() {
        savedIssueId = null;
        issueRecipient = null;
      });
    } catch (e) {
      if (mounted) {
        setState(() => issueError = savedIssueId == null
            ? e.toString()
            : 'Issue saved. Upload failed for ${issueFiles.first.name}. $e');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget issueForm() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (savedIssueId == null && !clinicUser)
            DropdownButton<String>(
                value: issueRecipient,
                hint: const Text('Assign issue to'),
                items: recipientItems(raising: true),
                onChanged: busy
                    ? null
                    : (team) => setState(() => issueRecipient = team)),
          if (savedIssueId == null && clinicUser)
            const Text('Marketing or Admin will assign your issue.'),
          if (savedIssueId == null)
            TextField(
                controller: issueText,
                enabled: !busy,
                minLines: 2,
                maxLines: 4,
                maxLength: 5000,
                decoration:
                    const InputDecoration(hintText: 'Describe the issue')),
          if (savedIssueId == null)
            Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                    onPressed: busy ? null : pickIssueFiles,
                    icon: const Icon(Icons.upload_file),
                    label: const Text('Upload documents'))),
          for (final file in issueFiles)
            ListTile(
                dense: true,
                title: Text(file.name),
                trailing: IconButton(
                    tooltip: 'Remove file',
                    icon: const Icon(Icons.close),
                    onPressed: busy
                        ? null
                        : () => setState(() {
                              issueFiles.remove(file);
                              issueError = null;
                              if (savedIssueId != null && issueFiles.isEmpty) {
                                savedIssueId = null;
                                issueText.clear();
                              }
                            }))),
          if (issueError != null)
            Text(issueError!, style: const TextStyle(color: Color(0xFFB3261E))),
          Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                  onPressed: busy ||
                          (!clinicUser &&
                              issueRecipient == null &&
                              savedIssueId == null)
                      ? null
                      : raiseIssue,
                  child: Text(busy
                      ? 'Please wait…'
                      : savedIssueId == null
                          ? 'Raise issue'
                          : 'Retry upload'))),
        ],
      );

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) pollIssues();
  }

  bool get issuesVisible =>
      (mobileSection == 'issues' ||
          (mobileSection == null && !collapsedSections.contains('issues'))) &&
      ModalRoute.of(context)?.isCurrent == true &&
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  Future<void> pollIssues() async {
    if (!mounted ||
        !issuesVisible ||
        busy ||
        polling ||
        pendingReceipts.isNotEmpty) {
      return;
    }
    polling = true;
    final previous = order;
    try {
      final result =
          await widget.api.request('GET', '/api/orders/${widget.orderId}');
      if (mounted && !busy && issuesVisible && identical(previous, order)) {
        setState(() => order = result['order'] as Map<String, dynamic>);
      }
    } catch (_) {
      // Keep the displayed order and retry on the next poll.
    } finally {
      polling = false;
    }
  }

  Future<void> markDisplayedReplies(Map issue, int index) async {
    final id = issue['id'] as String;
    if (!mounted ||
        !issuesVisible ||
        !openConversations.contains(id) ||
        (issue['unread'] ?? 0) == 0 ||
        index < (readThrough[id] ?? 0) ||
        !pendingReceipts.add(id)) {
      return;
    }
    try {
      await widget.api.request(
          'POST',
          '/api/orders/${widget.orderId}/issues/$id/read',
          {'through_reply_id': issue['replies'][index]['id']});
      readThrough[id] = index + 1;
    } catch (_) {
      // Retain the badge until the server confirms the receipt.
    } finally {
      pendingReceipts.remove(id);
    }
    if (readThrough[id] == index + 1) await pollIssues();
  }

  Widget unreadBadge(Map issue) => Text('${issue['unread']} unread',
      style: const TextStyle(
          color: Color(0xff187341), fontWeight: FontWeight.bold));

  Future<void> postIssueReply(String id, TextEditingController draft) async {
    final text = draft.text.trim();
    if (text.isEmpty || busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.api.request('POST',
          '/api/orders/${widget.orderId}/issues/$id/replies', {'text': text});
      if (!mounted) return;
      setState(() => order = result['order'] as Map<String, dynamic>);
      draft.clear();
    } catch (e) {
      if (mounted) ErrorNotifications.show(e.toString());
      await refresh();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget issueRow(Map item, Map data, int openCount) {
    final id = item['id'] as String;
    final isOpen = item['resolved_at'] == null;
    final expanded = issueExpansion[id] ?? (isOpen && openCount == 1);
    final target = item['raised_to'];
    final recipient = issueRecipients[target] ??
        const {'cad': 'Planning', 'lab': 'Production'}[target] ??
        'Awaiting assignment';
    final canAssign = isOpen &&
        target == null &&
        const {'marketing', 'admin'}.contains(widget.role);
    return Column(
        key: ValueKey(id),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            leading: Icon(expanded ? Icons.expand_more : Icons.chevron_right),
            title: Text(
                'Issue #${item['number']} ·${isOpen ? 'Open' : 'Resolved'}'),
            trailing: (item['unread'] ?? 0) > 0 ? unreadBadge(item) : null,
            onTap: () => setState(() => issueExpansion[id] = !expanded),
          ),
          if (expanded)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 52),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(item['text'] as String),
                      subtitle: Text('${item['by']} → $recipient'),
                      trailing: !workflowReadOnly &&
                              isOpen &&
                              item['can_resolve'] == true
                          ? PopupMenuButton<bool>(
                              enabled: !busy,
                              tooltip: 'Resolve issue',
                              onSelected: (revision) => action(
                                  'POST',
                                  '/api/orders/${widget.orderId}/issues/$id/resolve',
                                  {'requires_plan_revision': revision}),
                              itemBuilder: (_) => const [
                                    PopupMenuItem(
                                        value: false,
                                        child: Text(
                                            'Clarification only ·resume interrupted stage')),
                                    PopupMenuItem(
                                        value: true,
                                        child: Text('Plan revision required')),
                                  ],
                              child: const Chip(label: Text('Resolve issue')))
                          : null,
                    ),
                    if (canAssign)
                      DropdownButton<String>(
                          hint: const Text('Assign issue to'),
                          items: recipientItems(),
                          onChanged: busy
                              ? null
                              : (team) => action(
                                  'POST',
                                  '/api/orders/${widget.orderId}/issues/$id/assign',
                                  {'raised_to': team})),
                    if (item['resolved_by'] != null)
                      Text(
                          'Resolved by ${item['resolved_by']} ·${item['requires_plan_revision'] == true ? 'Plan revision required' : 'Clarification only'}'),
                    issueDiscussion(item, data),
                  ]),
            ),
        ]);
  }

  Widget issueDiscussion(Map issue, Map data) {
    final id = issue['id'] as String;
    final documents = (data['documents'] as List).cast<Map>();
    final attachments =
        documents.where((doc) => doc['issue_id'] == id).toList();
    final replies = issue['replies'] as List? ?? const [];
    final draft = replyDrafts.putIfAbsent(id, () => TextEditingController());
    final label = Theme.of(context).textTheme.titleSmall;
    final conversationOpen = openConversations.contains(id);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (attachments.isNotEmpty) ...[
        Text('Attachments (${attachments.length})', style: label),
        for (final file in attachments)
          ListTile(
            leading: const Icon(Icons.attach_file),
            title: Text(file['name'] as String),
            trailing: documentDeleteButton(data, file) ??
                const Icon(Icons.download_outlined),
            onTap: () => downloadFile(file),
          ),
        const SizedBox(height: 8),
      ],
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading:
            Icon(conversationOpen ? Icons.expand_more : Icons.chevron_right),
        title: Text('Conversations', style: label),
        trailing: (issue['unread'] ?? 0) > 0 ? unreadBadge(issue) : null,
        onTap: () => setState(() {
          if (!openConversations.remove(id)) openConversations.add(id);
        }),
      ),
      if (conversationOpen) ...[
        for (final (index, reply) in replies.indexed)
          Builder(builder: (replyContext) {
            if ((issue['unread'] ?? 0) > 0) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!replyContext.mounted) return;
                final box = replyContext.findRenderObject() as RenderBox?;
                final viewport = Scrollable.of(replyContext)
                    .context
                    .findRenderObject() as RenderBox?;
                if (box == null ||
                    viewport == null ||
                    !box.hasSize ||
                    !viewport.hasSize) {
                  return;
                }
                final bounds =
                    box.localToGlobal(Offset.zero, ancestor: viewport) &
                        box.size;
                if (bounds.top >= 0 &&
                    bounds.top < viewport.size.height &&
                    (bounds.bottom <= viewport.size.height ||
                        bounds.height > viewport.size.height)) {
                  markDisplayedReplies(issue, index);
                }
              });
            }
            return ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(reply['text'] as String),
              subtitle:
                  Text('${reply['by']} ·${activityTimestamp(reply['at'])}'),
            );
          }),
        if (!workflowReadOnly && issue['resolved_at'] == null) ...[
          TextField(
            key: PageStorageKey('issue-reply-$id'),
            controller: draft,
            enabled: !busy,
            minLines: 1,
            maxLines: 4,
            maxLength: 5000,
            decoration: const InputDecoration(hintText: 'Reply to this issue'),
          ),
          Align(
              alignment: Alignment.centerRight,
              child: ValueListenableBuilder<TextEditingValue>(
                valueListenable: draft,
                builder: (_, value, __) => FilledButton(
                  onPressed: busy || value.text.trim().isEmpty
                      ? null
                      : () => postIssueReply(id, draft),
                  child: const Text('Post reply'),
                ),
              )),
        ],
      ],
      const Divider(),
    ]);
  }

  Future<void> downloadFile(Map document) async {
    try {
      final bytes = await widget.api
          .downloadOrderFile(widget.orderId, document['id'] as String);
      await FilePicker.saveFile(
          fileName: document['name'] as String,
          bytes: Uint8List.fromList(bytes));
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  Future<void> editPatient() async {
    final current = order!;
    final name = TextEditingController(text: current['patient_name'] as String);
    final mobile = TextEditingController(
        text: current['patient_mobile_number'] as String? ?? '');
    final email =
        TextEditingController(text: current['patient_email'] as String? ?? '');
    final clinicPatientId = TextEditingController(
        text: current['clinic_patient_id'] as String? ?? '');
    final caseId = TextEditingController(text: current['case_id'] as String?);
    final age = TextEditingController(text: current['age']?.toString() ?? '');
    final notes =
        TextEditingController(text: current['notes'] as String? ?? '');
    final saved = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
                title: const Text('Edit patient'),
                scrollable: true,
                content: SizedBox(
                    width: 500,
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      TextField(
                          controller: name,
                          decoration:
                              const InputDecoration(labelText: 'Patient name')),
                      TextField(
                          controller: mobile,
                          decoration: const InputDecoration(
                              labelText: 'Patient mobile (optional)')),
                      TextField(
                          controller: email,
                          decoration: const InputDecoration(
                              labelText: 'Patient email')),
                      TextField(
                          controller: clinicPatientId,
                          decoration: const InputDecoration(
                              labelText: 'Clinic patient ID')),
                      TextField(
                          controller: caseId,
                          decoration: const InputDecoration(
                              labelText: 'Case ID (optional)')),
                      TextField(
                          controller: age,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Age')),
                      TextField(
                          controller: notes,
                          maxLines: 3,
                          decoration:
                              const InputDecoration(labelText: 'Case notes')),
                    ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialogContext, false),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(dialogContext, true),
                      child: const Text('Save'))
                ]));
    if (saved == true) {
      await action('PUT', '/api/orders/${widget.orderId}/patient', {
        'patient_name': name.text.trim(),
        'patient_mobile_number': mobile.text.trim(),
        'patient_email': email.text.trim().isEmpty ? null : email.text.trim(),
        'case_id': caseId.text.trim().isEmpty ? null : caseId.text.trim(),
        'clinic_patient_id': clinicPatientId.text.trim().isEmpty
            ? null
            : clinicPatientId.text.trim(),
        'age': age.text.trim().isEmpty ? null : int.tryParse(age.text.trim()),
        'notes': notes.text.trim(),
      });
    }
    name.dispose();
    mobile.dispose();
    email.dispose();
    clinicPatientId.dispose();
    caseId.dispose();
    age.dispose();
    notes.dispose();
  }

  String stageEntryLabel(Map<String, dynamic> data) {
    final history = (data['history'] as List?) ?? [];
    for (final event in history.reversed) {
      if (event['status'] == data['status']) {
        final at = event['at'];
        if (DateTime.tryParse(at?.toString() ?? '') != null) {
          return 'Entered stage ${activityTimestamp(at)}';
        }
        break;
      }
    }
    return 'Stage entry time unavailable';
  }

  String activityTimestamp(Object? value) {
    final time = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (time == null) return 'Unknown time';
    final date = MaterialLocalizations.of(context).formatMediumDate(time);
    final clock = [time.hour, time.minute, time.second]
        .map((part) => part.toString().padLeft(2, '0'))
        .join(':');
    return '$date ·$clock';
  }

  String activityStatus(Object value) =>
      _statuses[value] ?? value.toString().replaceAll('_', ' ');

  Future<void> showActivity() async {
    final path = '/api/orders/${widget.orderId}/activity';
    Future<Map<String, dynamic>>? request;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Order activity'),
        content: SizedBox(
          width: 560,
          height: MediaQuery.sizeOf(context).height * .55,
          child: FutureBuilder(
            future: request ??= widget.api.request('GET', path),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return ErrorNotificationFailure(error: snapshot.error!);
              }
              final result = snapshot.data;
              if (result == null) {
                return const Center(child: CircularProgressIndicator());
              }
              final entries = result['activity'] as List;
              if (entries.isEmpty) {
                return const Center(child: Text('No activity recorded.'));
              }
              return ListView.separated(
                itemCount: entries.length,
                separatorBuilder: (context, index) => const Divider(),
                itemBuilder: (context, index) {
                  final entry = entries[index] as Map;
                  final actor = entry['actor'] as Map;
                  final details = entry['details'] as Map;
                  final previous = details['from_status'];
                  final next = details['to_status'];
                  final fields = details['fields'] as List?;
                  final items = details['items'] as List?;
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(entry['action'].toString()),
                    subtitle: Text([
                      '${actor['name'] ?? 'Unknown user'} ·'
                          '${activityTimestamp(entry['at'])}',
                      if (next != null)
                        previous == null
                            ? activityStatus(next)
                            : '${activityStatus(previous)} → '
                                '${activityStatus(next)}',
                      if (details['assignee'] != null)
                        'Assigned to ${details['assignee']}',
                      if (details['document'] != null)
                        details['document'].toString(),
                      if (details['item'] != null) details['item'].toString(),
                      if (items != null) items.join(', '),
                      if (fields != null)
                        fields
                            .map((field) =>
                                field.toString().replaceAll('_', ' '))
                            .join(', '),
                    ].join('\n')),
                  );
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close')),
        ],
      ),
    );
  }

  Widget deleteVersionButton(Map<String, dynamic> data, String category,
      int selected, int latest, bool empty, VoidCallback? rebuildMobilePage) {
    final status = data['status'];
    final issues = (data['issues'] as List? ?? []);
    final issueAllowed = issues.any((issue) => issue['resolved_at'] == null &&
        (category == 'plan'
            ? issue['raised_to'] == 'planning'
            : widget.role == 'admin'
                ? ['scanner', 'marketing'].contains(issue['raised_to'])
                : issue['raised_to'] == widget.role));
    final editableStatus = ['scanner_review', 'scanner_missing',
      'planner_document_review', 'submitted', 'planning_in_progress',
      'issue_raised'].contains(status);
    final allowed = !workflowReadOnly && editableStatus &&
        (status != 'issue_raised' || issueAllowed) &&
        (category == 'scan'
            ? widget.role != 'planning'
            : category == 'plan'
                ? ['planning', 'admin'].contains(widget.role)
                : (widget.role == 'admin' || data['can_prepare_documents'] == true) &&
                    (['scanner_review', 'scanner_missing'].contains(status) ||
                        status == 'issue_raised' && issueAllowed));
    return FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: Colors.red,
        disabledBackgroundColor: Colors.grey.shade300,
        disabledForegroundColor: Colors.grey.shade600,
      ),
      onPressed: busy || !allowed || selected == 0 || selected != latest || !empty
          ? null
          : () async {
              await action('DELETE',
                  '/api/orders/${widget.orderId}/$category-versions/$selected');
              rebuildMobilePage?.call();
            },
      icon: const Icon(Icons.delete_outline),
      label: const Text('Delete version'),
    );
  }

  Widget legacyDocumentPanel(Map<String, dynamic> data, String category,
      {bool mobilePage = false, VoidCallback? rebuildMobilePage}) {
    final isScan = category == 'scan';
    final title = documentLabel(category);
    final versioned = true;
    final versions = (data['${category}_versions'] as List? ?? []).cast<Map>();
    final latest = data['${category}_version'] as int? ?? 0;
    final requested = isScan
        ? selectedScanVersion
        : category == 'plan'
            ? selectedPlanVersion
            : selectedImageVersions[category];
    final selected =
        versions.any((v) => v['version'] == requested) ? requested! : latest;
    final planningIssueOpen = data['status'] == 'issue_raised' &&
        (data['issues'] as List? ?? []).any((issue) =>
            issue['raised_to'] == 'planning' && issue['resolved_at'] == null);
    final selectedVersion = versions.firstWhere(
        (version) => version['version'] == selected,
        orElse: () => <String, dynamic>{});
    final versionCreatedAt =
        DateTime.tryParse(selectedVersion['created_at']?.toString() ?? '');
    final versionForPlanningIssue = planningIssueOpen &&
        versionCreatedAt != null &&
        (data['issues'] as List? ?? []).any((issue) {
          final raisedAt = DateTime.tryParse(issue['at']?.toString() ?? '');
          return issue['raised_to'] == 'planning' &&
              issue['resolved_at'] == null &&
              raisedAt != null &&
              !versionCreatedAt.isBefore(raisedAt);
        });
    final documentTeamIssueOpen = data['status'] == 'issue_raised' &&
        (data['issues'] as List? ?? []).any((issue) =>
            (widget.role == 'admin' ? ['scanner', 'marketing'].contains(issue['raised_to']) : issue['raised_to'] == widget.role) && issue['resolved_at'] == null);
    final canEditVersioned = !workflowReadOnly &&
        (data['status'] != 'issue_raised' ||
            planningIssueOpen && ['planning', 'admin'].contains(widget.role) ||
            documentTeamIssueOpen && ['scanner', 'marketing', 'admin'].contains(widget.role));
    final canEditVersionedDocuments = const {
      'scanner_review',
      'scanner_missing',
      'planner_document_review',
      'submitted',
      'planning_in_progress',
      'issue_raised'
    }.contains(data['status']);
    final documents = (data['documents'] as List).cast<Map>().where((document) {
      final assignedCategory = document['category'];
      return (document['issue_id'] as String? ?? '').isEmpty &&
          (assignedCategory == category ||
              (isScan && assignedCategory == null)) &&
          ((isScan && assignedCategory == null) ||
              (!versioned ||
                  (document['${category}_version'] ?? 1) == selected));
    }).toList();
    final heading = '$title (${documents.length})';
    if (!mobilePage && MediaQuery.sizeOf(context).width < 600) {
      return ListTile(
        minTileHeight: 52,
        leading: Icon(
            isScan
                ? Icons.document_scanner_outlined
                : Icons.description_outlined,
            size: 20,
            color: const Color(0xFF1B3A6B)),
        title: Text(heading,
            style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Color(0xFF1B3A6B))),
        trailing: const Icon(Icons.chevron_right, size: 18),
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (routeContext) => StatefulBuilder(
            builder: (routeContext, setPageState) => Scaffold(
              appBar: AppBar(title: Text(title)),
              body: SafeArea(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (order != null)
                      legacyDocumentPanel(order!, category, mobilePage: true,
                          rebuildMobilePage: () {
                        if (routeContext.mounted) setPageState(() {});
                      }),
                  ],
                ),
              ),
            ),
          ),
        )),
      );
    }
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ...[
          if (versions.isNotEmpty)
            DropdownButton<int>(
              value: selected,
              items: versions.reversed
                  .map((v) => DropdownMenuItem<int>(
                      value: v['version'] as int,
                      child: Text(
                          'V${v['version']}${v['version'] == latest ? ' (Latest)' : ''}')))
                  .toList(),
              onChanged: busy
                  ? null
                  : (value) {
                      setState(() {
                        if (isScan) {
                          selectedScanVersion = value;
                        } else {
                          selectedPlanVersion = value;
                        }
                      });
                      rebuildMobilePage?.call();
                    },
            ),
          if (versioned &&
              canEditVersioned &&
              data['status'] != 'cancelled' &&
              canEditVersionedDocuments &&
              ((isScan && widget.role != 'planning') ||
                  (category == 'plan'
                      ? ['planning', 'admin'].contains(widget.role)
                      : (widget.role == 'admin' ||
                              data['can_prepare_documents'] == true) &&
                          (['scanner_review', 'scanner_missing']
                              .contains(data['status']) || documentTeamIssueOpen && ['scanner', 'marketing', 'admin'].contains(widget.role)))))
            OutlinedButton.icon(
              onPressed: busy
                  ? null
                  : () async {
                      if (isScan) {
                        selectedScanVersion = null;
                      } else {
                        selectedPlanVersion = null;
                      }
                      final operation = action(
                          'POST',
                          '/api/orders/${widget.orderId}/$category-versions',
                          {});
                      rebuildMobilePage?.call();
                      await operation;
                      rebuildMobilePage?.call();
                    },
              icon: const Icon(Icons.add),
              label: const Text('Create new version'),
            ),
          deleteVersionButton(data, category, selected, latest,
              documents.isEmpty, rebuildMobilePage),
          if (category == 'plan' && widget.role != 'clinician')
            OutlinedButton.icon(
              icon: const Icon(Icons.edit_note),
              label: const Text('Reports'),
              onPressed: () {
                final doctor = assignedClinicianName(data);
                showDialog<void>(
                  context: context,
                  builder: (_) => PlanNotesDialog(
                    download: widget.role == 'clinic_admin',
                    editable: canEditPlanReport(widget.role, widget.userId,
                        data['assigned_planner'] as Map?),
                    version: selectedVersion['version'] as int?,
                    initialText: treatmentPlanNote(
                      patient: data['patient_name'] as String? ?? '',
                      doctor: doctor == '—' ? '' : doctor,
                      clinic:
                          (data['clinic'] as Map?)?['name'] as String? ?? '',
                      quantities:
                          selected == draftPlanVersion && planDraft != null
                              ? planDraft
                              : selectedVersion['quantities'] as Map?,
                    ),
                  ),
                );
              },
            ),
          if (category == 'plan' && versions.isNotEmpty)
            PlanCounts(
              key: ValueKey('plan-$selected'),
              quantities: selected == draftPlanVersion && planDraft != null
                  ? planDraft
                  : versions.firstWhere(
                      (v) => v['version'] == selected)['quantities'] as Map?,
              editable: !workflowReadOnly &&
                  (data['status'] == 'planning_in_progress' ||
                      versionForPlanningIssue) &&
                  selected == latest &&
                  ['planning', 'admin'].contains(widget.role),
              busy: busy,
              onChanged: (values) => editPlanCounts(selected, values),
            ),
          if (versions.isNotEmpty && documents.isEmpty)
            Text('No documents in V$selected.'),
          if (selected != latest) const Text('Historical version ·read-only'),
        ],
        for (final document in documents) documentTile(data, document),
        if (documents.isEmpty && versions.isEmpty) const Text('No files yet'),
        if (canEditVersioned &&
            data['status'] != 'cancelled' &&
            (!versioned || canEditVersionedDocuments) &&
            (!versioned || versions.isNotEmpty && selected == latest) &&
            ((isScan && widget.role != 'planning') ||
                (category == 'plan'
                    ? ['planning', 'admin'].contains(widget.role)
                    : (widget.role == 'admin' ||
                            data['can_prepare_documents'] == true) &&
                        (['scanner_review', 'scanner_missing']
                            .contains(data['status']) || documentTeamIssueOpen && ['scanner', 'marketing', 'admin'].contains(widget.role)))))
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final video in [false, if (category == 'plan') true])
                OutlinedButton.icon(
                  onPressed: busy
                      ? null
                      : () async {
                          final upload = addFiles(category, video: video);
                          rebuildMobilePage?.call();
                          await upload;
                          rebuildMobilePage?.call();
                        },
                  icon: Icon(
                      video ? Icons.video_file_outlined : Icons.upload_file),
                  label: Text(video ? 'Upload video' : 'Upload documents'),
                ),
            ],
          ),
      ],
    );
    if (mobilePage) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(heading),
          const Divider(),
          if (error != null) const SizedBox.shrink(),
          content,
        ],
      );
    }
    return panel(heading, content, section: '${category}_documents');
  }

  Widget documentPanel(Map<String, dynamic> data, String category,
      {bool mobilePage = false, VoidCallback? rebuildMobilePage}) {
    final isScan = category == 'scan';
    final title = documentLabel(category);
    final versioned = true;
    final versions = (data['${category}_versions'] as List? ?? []).cast<Map>();
    final latest = data['${category}_version'] as int? ?? 0;
    final requested = isScan
        ? selectedScanVersion
        : category == 'plan'
            ? selectedPlanVersion
            : selectedImageVersions[category];
    final selected =
        versions.any((v) => v['version'] == requested) ? requested! : latest;
    final planningIssueOpen = data['status'] == 'issue_raised' &&
        (data['issues'] as List? ?? []).any((issue) =>
            issue['raised_to'] == 'planning' && issue['resolved_at'] == null);
    final selectedVersion = versions.firstWhere(
        (version) => version['version'] == selected,
        orElse: () => <String, dynamic>{});
    final versionCreatedAt =
        DateTime.tryParse(selectedVersion['created_at']?.toString() ?? '');
    final versionForPlanningIssue = planningIssueOpen &&
        versionCreatedAt != null &&
        (data['issues'] as List? ?? []).any((issue) {
          final raisedAt = DateTime.tryParse(issue['at']?.toString() ?? '');
          return issue['raised_to'] == 'planning' &&
              issue['resolved_at'] == null &&
              raisedAt != null &&
              !versionCreatedAt.isBefore(raisedAt);
        });
    final documentTeamIssueOpen = data['status'] == 'issue_raised' &&
        (data['issues'] as List? ?? []).any((issue) =>
            (widget.role == 'admin' ? ['scanner', 'marketing'].contains(issue['raised_to']) : issue['raised_to'] == widget.role) && issue['resolved_at'] == null);
    final canEditVersioned = !workflowReadOnly &&
        (data['status'] != 'issue_raised' ||
            planningIssueOpen && ['planning', 'admin'].contains(widget.role) ||
            documentTeamIssueOpen && ['scanner', 'marketing', 'admin'].contains(widget.role));
    final canEditVersionedDocuments = const {
      'scanner_review',
      'scanner_missing',
      'planner_document_review',
      'submitted',
      'planning_in_progress',
      'issue_raised'
    }.contains(data['status']);
    final documents = (data['documents'] as List).cast<Map>().where((document) {
      final assignedCategory = document['category'];
      return (document['issue_id'] as String? ?? '').isEmpty &&
          (assignedCategory == category ||
              (isScan && assignedCategory == null)) &&
          ((isScan && assignedCategory == null) ||
              (!versioned ||
                  (document['${category}_version'] ?? 1) == selected));
    }).toList();
    final heading = '$title (${documents.length})';
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(builder: (context, constraints) {
          final phone =
              SectionLayout.phoneOf(context) ?? constraints.maxWidth < 720;
          final versionControl = <Widget>[
            if (versions.isNotEmpty)
              VersionChip(
                versions: versions.map((v) => v['version'] as int).toList(),
                selected: selected,
                latest: latest,
                onChanged: busy
                    ? null
                    : (value) async {
                        setState(() => busy = true);
                        try {
                          await flushPlanCounts(submitting: true);
                        } catch (e) {
                          if (mounted) {
                            setState(() {
                              error = e.toString();
                              busy = false;
                            });
                          }
                          return;
                        }
                        if (!mounted) return;
                        setState(() {
                          busy = false;
                          if (isScan) {
                            selectedScanVersion = value;
                          } else {
                            if (category == 'plan') {
                              selectedPlanVersion = value;
                            } else {
                              selectedImageVersions[category] = value;
                            }
                          }
                        });
                        rebuildMobilePage?.call();
                      },
              ),
          ];
          final createControl = <Widget>[
            if (versioned &&
                canEditVersioned &&
                data['status'] != 'cancelled' &&
                canEditVersionedDocuments &&
                ((isScan && widget.role != 'planning') ||
                    (category == 'plan'
                        ? ['planning', 'admin'].contains(widget.role)
                        : (widget.role == 'admin' ||
                                data['can_prepare_documents'] == true) &&
                            (['scanner_review', 'scanner_missing']
                                .contains(data['status']) || documentTeamIssueOpen && ['scanner', 'marketing', 'admin'].contains(widget.role)))))
              OutlinedButton.icon(
                onPressed: busy
                    ? null
                    : () async {
                        if (isScan) {
                          selectedScanVersion = null;
                        } else {
                          if (category == 'plan') {
                            selectedPlanVersion = null;
                          } else {
                            selectedImageVersions.remove(category);
                          }
                        }
                        final operation = action(
                            'POST',
                            '/api/orders/${widget.orderId}/$category-versions',
                            {});
                        rebuildMobilePage?.call();
                        await operation;
                        rebuildMobilePage?.call();
                      },
                icon: const Icon(Icons.add),
                label: Text(phone ? 'New version' : 'Create new version'),
              ),
          ];
          createControl.add(deleteVersionButton(data, category, selected, latest,
              documents.isEmpty, rebuildMobilePage));
          final notesControl = <Widget>[
            if (category == 'plan' && widget.role != 'clinician')
              OutlinedButton.icon(
                icon: const Icon(Icons.edit_note),
                label: const Text('Reports'),
                onPressed: () {
                  final doctor = assignedClinicianName(data);
                  showDialog<void>(
                    context: context,
                    builder: (_) => PlanNotesDialog(
                      download: widget.role == 'clinic_admin',
                      editable: canEditPlanReport(widget.role, widget.userId,
                          data['assigned_planner'] as Map?),
                      version: selectedVersion['version'] as int?,
                      initialText: treatmentPlanNote(
                        patient: data['patient_name'] as String? ?? '',
                        doctor: doctor == '—' ? '' : doctor,
                        clinic:
                            (data['clinic'] as Map?)?['name'] as String? ?? '',
                        quantities:
                            selected == draftPlanVersion && planDraft != null
                                ? planDraft
                                : selectedVersion['quantities'] as Map?,
                      ),
                    ),
                  );
                },
              ),
          ];
          return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  ...versionControl,
                  if (!phone) ...notesControl,
                  ...createControl
                ]),
                if (phone && notesControl.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  ...notesControl
                ],
              ]);
        }),
        if (versioned) const SizedBox(height: 20),
        ...[
          if (category == 'plan' && versions.isNotEmpty)
            PlanCounts(
              key: ValueKey('plan-$selected'),
              quantities: selected == draftPlanVersion && planDraft != null
                  ? planDraft
                  : versions.firstWhere(
                      (v) => v['version'] == selected)['quantities'] as Map?,
              editable: !workflowReadOnly &&
                  (data['status'] == 'planning_in_progress' ||
                      versionForPlanningIssue) &&
                  selected == latest &&
                  ['planning', 'admin'].contains(widget.role),
              busy: busy,
              onChanged: (values) => editPlanCounts(selected, values),
            ),
          if (versions.isNotEmpty && documents.isEmpty)
            Text('No documents in V$selected.'),
          if (selected != latest) const Text('Historical version ·read-only'),
        ],
        if (uploadCategory == category && uploadingName != null)
          ListTile(
              leading: const SizedBox(
                  width: 24, height: 24, child: CircularProgressIndicator()),
              title: Text('Uploading $uploadingName')),
        if (uploadCategory == category && retryFiles.isNotEmpty && !busy)
          TextButton.icon(
              onPressed: () => addFiles(category,
                  files: List.of(retryFiles), targetVersion: uploadVersion),
              icon: const Icon(Icons.refresh),
              label: Text('Retry ${retryFiles.length} remaining file(s)')),
        if (!isScan && documents.isNotEmpty)
          Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text('ATTACHMENTS (${documents.length})')),
        for (final document in documents)
          redesignedFile(data, document, isScan),
        if (documents.isEmpty && versions.isEmpty) const Text('No files yet'),
        if (canEditVersioned &&
            data['status'] != 'cancelled' &&
            (!versioned || canEditVersionedDocuments) &&
            (!versioned || versions.isNotEmpty && selected == latest) &&
            ((isScan && widget.role != 'planning') ||
                (category == 'plan'
                    ? ['planning', 'admin'].contains(widget.role)
                    : (widget.role == 'admin' ||
                            data['can_prepare_documents'] == true) &&
                        (['scanner_review', 'scanner_missing']
                            .contains(data['status']) || documentTeamIssueOpen && ['scanner', 'marketing', 'admin'].contains(widget.role)))))
          UploadDropArea(
            onDrop: busy
                ? null
                : (files) => addFiles(category,
                    files: files.map(DroppedDocument.new).toList()),
            title: isScan
                ? 'Add scans'
                : category == 'plan'
                    ? 'Add to this plan'
                    : 'Add ${category == 'xray' ? 'X-rays' : 'photographs'}',
            subtitle: isScan
                ? 'Browse to add more to V$selected'
                : category == 'plan'
                    ? 'Choose a file type'
                    : 'Browse to add files',
            buttons: [
              for (final video in [false, if (category == 'plan') true])
                Builder(builder: (context) {
                  final primary = !video &&
                      (category != 'plan' ||
                          (SectionLayout.phoneOf(context) ?? false));
                  final callback = busy
                      ? null
                      : () async {
                          await addFiles(category, video: video);
                          rebuildMobilePage?.call();
                        };
                  return primary
                      ? FilledButton.icon(
                          onPressed: callback,
                          icon: const Icon(Icons.upload_file),
                          label: const Text('Upload documents'))
                      : OutlinedButton.icon(
                          onPressed: busy
                              ? null
                              : () async {
                                  final upload =
                                      addFiles(category, video: video);
                                  rebuildMobilePage?.call();
                                  await upload;
                                  rebuildMobilePage?.call();
                                },
                          icon: Icon(video
                              ? Icons.video_file_outlined
                              : Icons.upload_file),
                          label:
                              Text(video ? 'Upload video' : 'Upload documents'),
                        );
                }),
            ],
          ),
      ],
    );
    if (mobilePage) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(heading),
          const Divider(),
          if (error != null) const SizedBox.shrink(),
          content,
        ],
      );
    }
    final section = '${category}_documents';
    return DocumentSection(
        title: isScan ? 'Scan documents' : title,
        latestVersion: latest,
        collapsed: collapsedSections.contains(section),
        onToggle: () => setState(() {
              if (!collapsedSections.add(section)) {
                collapsedSections.remove(section);
              }
            }),
        child: content);
  }

  Widget redesignedFile(Map<String, dynamic> data, Map document, bool scan) {
    if (document['category'] == null) return documentTile(data, document);
    final name = document['name'] as String;
    final video =
        RegExp(r'\.(mp4|mov|webm)$', caseSensitive: false).hasMatch(name);
    final image =
        RegExp(r'\.(png|jpe?g)$', caseSensitive: false).hasMatch(name);
    final delete = documentDeleteButton(data, document) as IconButton?;
    return LayoutBuilder(
        builder: (context, c) => FileCard(
                name: name,
                meta:
                    '${video ? 'Video' : image ? 'Image' : 'Document'} · Uploaded by ${document['by']} (${document['role']})',
                icon: video
                    ? Icons.videocam_outlined
                    : image
                        ? Icons.image_outlined
                        : Icons.description_outlined,
                actions: [
                  if (SectionLayout.phoneOf(context) ?? c.maxWidth < 720)
                    PopupMenuButton<String>(
                        tooltip: 'File actions',
                        onSelected: (value) {
                          if (value == 'download') downloadFile(document);
                          if (value == 'preview') previewFile(document);
                          if (value == 'delete') delete?.onPressed?.call();
                        },
                        itemBuilder: (_) => [
                              PopupMenuItem(
                                  value: 'preview',
                                  child: Text(video ? 'Play' : 'Preview')),
                              const PopupMenuItem(
                                  value: 'download', child: Text('Download')),
                              if (delete is IconButton &&
                                  delete.onPressed != null)
                                const PopupMenuItem(
                                    value: 'delete', child: Text('Delete'))
                            ])
                  else ...[
                    IconButton(
                        tooltip: video ? 'Play video' : 'Preview file',
                        onPressed: () => previewFile(document),
                        icon: Icon(video
                            ? Icons.play_arrow_outlined
                            : Icons.visibility_outlined)),
                    IconButton(
                        tooltip: 'Download file',
                        onPressed: () => downloadFile(document),
                        icon: const Icon(Icons.download_outlined)),
                    if (delete != null) delete
                  ],
                ]));
  }

  Widget documentTile(Map<String, dynamic> data, Map document) {
    final unclassified = document['category'] == null;
    final path = '/api/orders/${widget.orderId}/documents/${document['id']}';
    return ListTile(
      title: Text(document['name'] as String),
      subtitle: Text('Uploaded by ${document['by']} (${document['role']})'
          '${unclassified ? ' • Needs classification' : ''}'),
      onTap: () => downloadFile(document),
      trailing: unclassified && widget.role == 'admin'
          ? PopupMenuButton<String>(
              enabled: !busy,
              tooltip: 'Classify document',
              onSelected: (category) =>
                  action('PATCH', '$path/category', {'category': category}),
              itemBuilder: (context) => const [
                PopupMenuItem(
                    value: 'scan', child: Text('Assign to Scan Documents')),
                PopupMenuItem(value: 'plan', child: Text('Assign to Plan')),
              ],
            )
          : documentDeleteButton(data, document),
    );
  }

  Widget? documentDeleteButton(Map data, Map document) {
    if (document['category'] == 'plan' &&
        (document['plan_version'] ?? 1) != (data['plan_version'] ?? 1)) {
      return null;
    }
    if (document['category'] == 'scan' &&
        (document['scan_version'] ?? 1) != (data['scan_version'] ?? 1)) {
      return null;
    }
    final canDelete = (document['category'] == 'plan'
            ? ['planning', 'admin'].contains(widget.role)
            : !['admin', 'clinician'].contains(widget.role) &&
                document['role'] == widget.role) &&
        (document['checklist_id'] == null || document['checklist_id'] == '') &&
        !(data['checklist'] as List? ?? []).any(
            (item) => (item['document_ids'] as List).contains(document['id']));
    if (workflowReadOnly || !canDelete ||
        (widget.role == 'planning' && document['category'] != 'plan')) return null;
    if (['scan', 'plan'].contains(document['category']) &&
        !const {
          'scanner_review',
          'scanner_missing',
          'planner_document_review',
          'submitted',
          'planning_in_progress',
          'issue_raised'
        }.contains(data['status'])) {
      return null;
    }
    if (data['status'] == 'issue_raised' &&
        ['scan', 'plan'].contains(document['category']) &&
        !(const {'planning', 'admin'}.contains(widget.role) &&
            (data['issues'] as List? ?? []).any((issue) =>
                issue['raised_to'] == 'planning' &&
                issue['resolved_at'] == null))) {
      return null;
    }
    return IconButton(
      tooltip: 'Delete',
      icon: Icon(Icons.delete_outline,
          color:
              document['category'] == 'plan' ? const Color(0xFFB3261E) : null),
      onPressed: busy
          ? null
          : () async {
              final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                          title: const Text('Delete attachment?'),
                          content: Text(document['name'] as String),
                          actions: [
                            TextButton(
                                onPressed: () => Navigator.pop(context, false),
                                child: const Text('Cancel')),
                            FilledButton(
                                onPressed: () => Navigator.pop(context, true),
                                child: const Text('Delete'))
                          ]));
              if (confirmed != true) return;
              try {
                await flushPlanCounts(submitting: true);
                await widget.api.request('DELETE',
                    '/api/orders/${widget.orderId}/documents/${document['id']}');
                await refresh();
              } catch (e) {
                if (mounted) setState(() => error = e.toString());
              }
            },
    );
  }

  final dispatchController = ExpansibleController();
  Widget panel(String title, Widget child, {String? section}) {
    final icon = switch (section) {
      'patient' => Icons.person_outline,
      'clinic' => Icons.local_hospital_outlined,
      'scan_documents' => Icons.document_scanner_outlined,
      'plan_documents' => Icons.description_outlined,
      'comments' => Icons.chat_bubble_outline,
      'issues' => Icons.warning_amber_outlined,
      _ => Icons.info_outline,
    };
    if (section != null && MediaQuery.sizeOf(context).width < 600) {
      return ListTile(
        minTileHeight: 52,
        leading: Icon(icon, size: 20, color: const Color(0xFF1B3A6B)),
        title: Text(title,
            style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Color(0xFF1B3A6B))),
        trailing: const Icon(Icons.chevron_right, size: 18),
        onTap: () => openMobileSection(section),
      );
    }
    final content = Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (section == null)
            Text(title,
                style:
                    const TextStyle(fontWeight: FontWeight.bold, fontSize: 16))
          else
            InkWell(
                onTap: () async {
                  final opening = collapsedSections.contains(section);
                  setState(() {
                    if (opening) {
                      collapsedSections.remove(section);
                    } else {
                      collapsedSections.add(section);
                    }
                  });
                  if (section == 'issues') {
                    issuePoll?.cancel();
                    if (opening) {
                      issuePoll = Timer.periodic(
                          const Duration(seconds: 10), (_) => pollIssues());
                    }
                  }
                  if (section == 'issues' && opening && !busy) {
                    setState(() => busy = true);
                    try {
                      await refresh();
                    } finally {
                      if (mounted) setState(() => busy = false);
                    }
                  }
                },
                child: Row(children: [
                  Icon(icon, size: 20, color: const Color(0xFF1B3A6B)),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Text(title,
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 16))),
                  Icon(collapsedSections.contains(section)
                      ? Icons.keyboard_arrow_down
                      : Icons.keyboard_arrow_up),
                ])),
          if (section == null || !collapsedSections.contains(section)) ...[
            const Divider(),
            child,
          ]
        ]));
    return section == null ? Card(child: content) : content;
  }

  @override
  Widget build(BuildContext context) {
    final number = batchNumber;
    final batches = order?['batches'] as List?;
    final data = number == null
        ? order
        : <String, dynamic>{
            ...order!,
            ...Map<String, dynamic>.from(batches![number - 1] as Map),
            if (number == order!['current_batch'] &&
                batches[number - 1]['status'] != 'dispatch_completed')
              'status': order!['status'],
            if (order!['status'] == 'issue_raised' &&
                !const {'upcoming', 'qc_approved', 'dispatch_completed'}
                    .contains(batches[number - 1]['status']))
              'status': 'issue_raised',
            'planner_assignment_open': const {
              'planning_in_progress',
              'submitted',
              'plan_completed',
              'clinician_issues'
            }.contains(batches[number - 1]['status']),
            'issues': (order!['issues'] as List)
                .where((i) => i['batch_number'] == number)
                .toList(),
          };
    final history = (data?['history'] as List? ?? const [])
        .where((entry) =>
            entry['batch_number'] == null || entry['batch_number'] == number)
        .toList();
    final cycleStart = history
        .lastIndexWhere((entry) => entry['status'] == 'planning_in_progress');
    final progress = <String>{
      for (final entry in history)
        if (_progressSteps.take(4).any((step) => step.$1 == entry['status']))
          entry['status'] as String,
      for (final entry in history.skip(cycleStart < 0 ? 0 : cycleStart))
        entry['status'] as String,
    };
    final stage =
        number != null ? batches![number - 1]['status'] : data?['status'];
    final stageIndex =
        _progressSteps.lastIndexWhere((step) => step.$1 == stage);
    if (stageIndex >= 0) {
      progress.removeAll(
          _progressSteps.skip(stageIndex + 1).map((step) => step.$1));
      progress.add(stage as String);
    }
    final revisedReview = data?['status'] == 'plan_completed' &&
        data?['revision_approval_required'] == true;
    final openCount = (data?['issues'] as List? ?? [])
        .where((i) => i['resolved_at'] == null)
        .length;
    final compact = MediaQuery.sizeOf(context).width < 600;
    final currentPhase = data?['status'] == 'dispatch_completed'
        ? 6
        : data?['status'] == 'qc_approved'
            ? 5
            : const {'awaiting_batch_request', 'upcoming'}
                        .contains(data?['status']) &&
                    number != null
                ? 3
                : stageIndex < 0
                    ? 0
                    : stageIndex < 4
                        ? 0
                        : stageIndex < 6
                            ? 1
                            : stageIndex < 9
                                ? 2
                                : stageIndex < 12
                                    ? 3
                                    : stageIndex < 15
                                        ? 4
                                        : 5;
    final counted = order?['dispatch_mode'] == 'plan_counts';
    final offsets = batchOffsets(counted ? batches ?? [] : []);
    final incremental =
        order?['dispatch_mode'] == 'first_batch_only' || counted;
    final allocated = batches?.fold<int>(
            0, (sum, batch) => sum + ((batch['quantity'] as int?) ?? 0)) ??
        0;
    final remaining = counted
        ? availablePlanCounts().values.fold<int>(0, (sum, value) => sum + value)
        : ((order?['aligner_quantity'] as int?) ?? 0) - allocated;
    final requestNumber = incremental
        ? (batches?.length ?? 0) + 1
        : order?['current_batch'] as int?;
    final canRequestBatch = incremental
        ? data != null &&
            batches != null &&
            batches.isNotEmpty &&
            remaining > 0 &&
            batches.every((batch) => batch['quantity'] is int) &&
            batches.last['status'] == 'dispatch_completed' &&
            const {'marketing', 'clinician', 'clinic_admin', 'admin'}
                .contains(widget.role) &&
            !(order!['issues'] as List)
                .any((issue) => issue['resolved_at'] == null) &&
            (selectedAlignerVersion == null ||
                selectedAlignerVersion == order!['aligner_version'])
        : data != null &&
            batches != null &&
            requestNumber != null &&
            requestNumber > 1 &&
            requestNumber <= batches.length &&
            const {'marketing', 'clinician', 'clinic_admin', 'admin'}
                .contains(widget.role) &&
            const {'awaiting_batch_request', 'upcoming'}
                .contains(batches[requestNumber - 1]['status']) &&
            const {'qc_approved', 'dispatch_completed'}
                .contains(batches[requestNumber - 2]['status']) &&
            !(order!['issues'] as List)
                .any((issue) => issue['resolved_at'] == null) &&
            (selectedAlignerVersion == null ||
                selectedAlignerVersion == order!['aligner_version']);
    final requestQuantity = canRequestBatch && !incremental
        ? batches[requestNumber! - 1]['quantity']
        : null;
    final requestLabel = counted
        ? 'Request batch $requestNumber'
        : incremental
            ? 'Request batch $requestNumber ·$remaining remaining'
            : 'Request batch $requestNumber ·$requestQuantity ${requestQuantity == 1 ? 'aligner' : 'aligners'}';
    final alignerVersions = (data?['aligner_versions'] as List? ?? []);
    final viewedVersion =
        selectedAlignerVersion ?? data?['aligner_version'] as int?;
    final viewedQuantity = alignerVersions
            .cast<Map>()
            .where((v) => v['version'] == viewedVersion)
            .firstOrNull?['aligner_quantity'] ??
        data?['aligner_quantity'];
    final Widget versionMenu = alignerVersions.isEmpty
        ? const SizedBox.shrink()
        : DropdownButton<int>(
            value: viewedVersion,
            items: [
              for (final version in alignerVersions)
                DropdownMenuItem<int>(
                    value: version['version'] as int,
                    child: Text(
                        'V${version['version']}${version['version'] == data?['aligner_version'] ? ' (Latest)' : ''}'))
            ],
            onChanged: (value) =>
                setState(() => selectedAlignerVersion = value));
    const phaseNames = [
      'Documents',
      'Planning',
      'Doctor review',
      'Manufacturing',
      'Quality check',
      'Dispatch'
    ];
    Widget requestButton({bool fullWidth = false}) => SizedBox(
          height: 52,
          width: fullWidth ? double.infinity : null,
          child: FilledButton.icon(
            onPressed: busy || pendingRequestNumber != null || !canRequestBatch
                ? null
                : () => counted
                    ? requestCountedBatch(requestNumber!)
                    : incremental
                        ? chooseNextBatch(requestNumber!, remaining)
                        : queueBatchRequest(
                            requestNumber!, requestQuantity as int),
            icon: busy || pendingRequestNumber != null
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.arrow_forward, size: 18),
            label: Text(requestLabel),
          ),
        );

    Widget dispatchQuantities(int index) {
      final batch = batches![index] as Map;
      final quantities = batch['quantities'] as Map?;
      Widget row(String label, String upper, String lower) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            Expanded(child: Text(label)),
            Expanded(child: Text(upper, textAlign: TextAlign.center)),
            Expanded(child: Text(lower, textAlign: TextAlign.center))
          ]));
      String arch(String key) {
        final count = quantities?[key];
        final range = alignerRange(key, count as int?, offsets[index]);
        return '${count ?? '—'}${range == null ? '' : '\n$range'}';
      }

      return Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Batch ${index + 1}',
                style: const TextStyle(fontWeight: FontWeight.w700)),
            Text(orderStatusLabel(batch['status'])),
            if (batch['status'] != 'dispatch_completed')
              const Text('Awaiting dispatch'),
            if (quantities != null) ...[
              row('', 'Upper', 'Lower'),
              if (quantities.containsKey('templates'))
                Text('Templates (combined): ${quantities['templates']}')
              else
                row('Templates', '${quantities['upper_templates'] ?? '—'}',
                    '${quantities['lower_templates'] ?? '—'}'),
              row('Aligners', arch('upper_aligners'), arch('lower_aligners')),
              Text('Retainers: ${quantities['retainers'] ?? '—'}'),
            ] else
              Text('Aligners: ${batch['quantity'] ?? '—'}'),
          ]));
    }

    final Widget batchesCard = batches == null || batches.isEmpty
        ? const SizedBox.shrink()
        : Column(children: [
            Card(
                child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(children: [
                      Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Batches',
                                style: TextStyle(
                                    fontSize: 16, fontWeight: FontWeight.w700)),
                            Text(
                                '${batches.where((b) => b['status'] == 'dispatch_completed').length} of ${batches.length} dispatched'),
                          ]),
                      for (var i = batches.length - 1; i >= 0; i--)
                        ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text('Batch ${i + 1}'),
                            subtitle:
                                Text(orderStatusLabel(batches[i]['status'])),
                            trailing: i + 1 == requestNumber && canRequestBatch
                                ? TextButton(
                                    onPressed: busy ||
                                            pendingRequestNumber != null
                                        ? null
                                        : () => counted
                                            ? requestCountedBatch(i + 1)
                                            : queueBatchRequest(i + 1,
                                                batches[i]['quantity'] as int),
                                    child: const Text('Request batch'))
                                : const Icon(Icons.chevron_right),
                            onTap: busy || savedIssueId != null
                                ? null
                                : () {
                                    setState(() => selectedBatch = i + 1);
                                    dispatchController.expand();
                                  }),
                    ]))),
            Card(
                child: ExpansionTile(
                    controller: dispatchController,
                    initiallyExpanded: false,
                    title: const Text('Dispatch'),
                    children: [
                  for (var i = batches.length - 1; i >= 0; i--)
                    dispatchQuantities(i)
                ])),
          ]);
    final Widget mobileBatches = batchesCard;
    Widget? mobileContent;
    String? mobileTitle;
    Widget sectionPanel(String title, Widget child, {required String section}) {
      if (mobileSection == section) {
        mobileContent = child;
        mobileTitle = title;
      }
      return panel(title, child, section: section);
    }

    final sectionWidgets = data == null
        ? <Widget>[]
        : <Widget>[
            sectionPanel(
                'patient & Casenotes',
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Name: ${data['patient_name']}'),
                  Text('Patient ID: ${data['patient_id'] ?? '—'}'),
                  Text('Case ID: ${data['case_id'] ?? '—'}'),
                  Text(
                      'Clinic patient ID: ${data['clinic_patient_id'] ?? '—'}'),
                  Text('Mobile: ${data['patient_mobile_number'] ?? '—'}'),
                  Text('Email: ${data['patient_email'] ?? '—'}'),
                  Text('Age: ${data['age'] ?? '—'}'),
                  const Divider(height: 16, thickness: 1),
                  Text('Case notes: ${data['notes'] ?? ''}'),
                  if (widget.role == 'marketing')
                    TextButton.icon(
                        onPressed: busy ? null : editPatient,
                        icon: const Icon(Icons.edit),
                        label: const Text('Edit patient')),
                ]),
                section: 'patient'),
            sectionPanel(
                'Clinic (view only)',
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Name: ${(data['clinic'] as Map)['name']}'),
                  Text('Doctor: ${assignedClinicianName(data)}'),
                  Text('Contact: ${(data['clinic'] as Map)['contact']}'),
                  Text('Email: ${(data['clinic'] as Map)['email'] ?? '—'}'),
                  Text(
                      'Business address: ${(data['clinic'] as Map)['business_address']}'),
                ]),
                section: 'clinic'),
            sectionPanel('Case Documents',
                LayoutBuilder(builder: (context, constraints) {
              final columns = constraints.maxWidth >= 780
                  ? 3
                  : constraints.maxWidth >= 520
                      ? 2
                      : 1;
              const categories = ['scan', 'xray', 'photograph'];
              return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(spacing: 12, runSpacing: 12, children: [
                      for (final category in categories)
                        SizedBox(
                          width: (constraints.maxWidth - 12 * (columns - 1)) /
                              columns,
                          child: Card(
                            color: selectedCaseDocument == category
                                ? const Color(0xFFE6F2F2)
                                : null,
                            child: InkWell(
                              onTap: () => setState(
                                  () => selectedCaseDocument = category),
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                          category == 'scan'
                                              ? 'Scan documents'
                                              : documentLabel(category),
                                          style: const TextStyle(
                                              fontWeight: FontWeight.bold)),
                                      const SizedBox(height: 8),
                                      Text((data['${category}_version']
                                                      as int? ??
                                                  0) >
                                              0
                                          ? 'Latest: V${data['${category}_version']}'
                                          : 'No version'),
                                    ]),
                              ),
                            ),
                          ),
                        ),
                    ]),
                    if (selectedCaseDocument != null) ...[
                      const SizedBox(height: 16),
                      documentPanel(data, selectedCaseDocument!,
                          mobilePage: true),
                    ],
                  ]);
            }), section: 'case_documents'),
            documentPanel(data, 'plan'),
            sectionPanel(
                'Comments (${(data['comments'] as List).length})',
                Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if ((data['comments'] as List).isEmpty)
                        const Text('No comments yet'),
                      for (final item in data['comments'] as List)
                        ListTile(
                            title: Text(item['text'] as String),
                            subtitle: Text('${item['by']} • ${item['at']}')),
                      if (!workflowReadOnly &&
                          !['admin', 'clinician'].contains(widget.role))
                        TextField(
                            controller: comment,
                            maxLines: 2,
                            decoration: const InputDecoration(
                                hintText: 'Write a comment')),
                      if (!workflowReadOnly &&
                          !['admin', 'clinician'].contains(widget.role))
                        Align(
                            alignment: Alignment.centerRight,
                            child: FilledButton(
                                onPressed: busy
                                    ? null
                                    : () async {
                                        if (comment.text.trim().isEmpty) return;
                                        await action(
                                            'POST',
                                            '/api/orders/${widget.orderId}/comments',
                                            {'text': comment.text.trim()});
                                        comment.clear();
                                      },
                                child: const Text('Post comment'))),
                    ]),
                section: 'comments'),
            sectionPanel(
                'Issues (${(data['issues'] as List).length})',
                Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if ((data['issues'] as List).isEmpty)
                        const Text('No issues'),
                      for (final item in data['issues'] as List)
                        issueRow(item as Map, data, openCount),
                      if (!workflowReadOnly &&
                          ((savedIssueId != null && issueBatch == number) ||
                              (savedIssueId == null &&
                                  (number == null ||
                                      number == order!['current_batch'] ||
                                      order!['independent_batches'] == true) &&
                                  !const {
                                    'cancelled',
                                    'upcoming',
                                    'qc_approved',
                                    'dispatch_completed',
                                    'manufacture_completed'
                                  }.contains(data['status']))))
                        issueForm(),
                    ]),
                section: 'issues'),
          ];
    if (mobileContent != null) {
      return Scaffold(
        appBar: AppBar(title: Text(mobileTitle!)),
        body: SafeArea(
          child: Column(children: [
            if (busy) const LinearProgressIndicator(),
            Expanded(
              child: ListView(
                key: PageStorageKey('order-section-$mobileSection'),
                controller: mobileSection == 'issues' ? issueScroll : null,
                padding: const EdgeInsets.all(16),
                children: [
                  if (error != null)
                    Text(error!,
                        style: const TextStyle(color: Color(0xFFB3261E))),
                  mobileContent!,
                ],
              ),
            ),
          ]),
        ),
      );
    }
    final sectionListCard = Card(
        child: Column(children: [
      for (var i = 0; i < sectionWidgets.length; i++) ...[
        sectionWidgets[i],
        if (i < sectionWidgets.length - 1)
          const Divider(height: 1, color: DemoStyle.line),
      ],
    ]));
    return Scaffold(
        appBar: AppBar(
          title: Text(compact ? widget.orderId : 'Orders / ${widget.orderId}',
              style: TextStyle(
                  fontSize: compact ? 16 : 14, fontWeight: FontWeight.w600)),
          actions: [
            if (compact)
              IconButton(
                  onPressed: showActivity,
                  tooltip: 'View activity',
                  icon: const Icon(Icons.history))
            else
              TextButton.icon(
                  onPressed: showActivity,
                  icon: const Icon(Icons.history, size: 18),
                  label: const Text('View activity')),
            const SizedBox(width: 12),
          ],
        ),
        bottomNavigationBar: compact && canRequestBatch
            ? SafeArea(
                child: Container(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                  decoration: const BoxDecoration(
                      color: Colors.white,
                      border: Border(top: BorderSide(color: DemoStyle.line))),
                  child: requestButton(fullWidth: true),
                ),
              )
            : null,
        body: data == null
            ? error == null
                ? ListView(padding: const EdgeInsets.all(16), children: [
                    for (final height in [120.0, 110.0, 220.0])
                      Card(child: SizedBox(height: height)),
                  ])
                : Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(
                        error!.contains('404') || error?.contains('403') == true
                            ? "This order isn't available"
                            : "Couldn't load this order"),
                    const SizedBox(height: 12),
                    FilledButton(
                        onPressed: error?.contains('404') == true ||
                                error?.contains('403') == true
                            ? () => Navigator.of(context).maybePop()
                            : refresh,
                        child: Text(error?.contains('404') == true ||
                                error?.contains('403') == true
                            ? 'Back to orders'
                            : 'Retry')),
                  ]))
            : Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1392),
                    child: RefreshIndicator(
                        onRefresh: refresh,
                        child: ListView(
                            key: const PageStorageKey('order-overview'),
                            controller: issueScroll,
                            padding: EdgeInsets.all(compact ? 12 : 24),
                            children: [
                              Card(
                                  child: Padding(
                                      padding:
                                          EdgeInsets.all(compact ? 16 : 20),
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Wrap(
                                                alignment:
                                                    WrapAlignment.spaceBetween,
                                                crossAxisAlignment:
                                                    WrapCrossAlignment.center,
                                                spacing: 16,
                                                runSpacing: 12,
                                                children: [
                                                  Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        Text(
                                                            data['patient_name']
                                                                as String,
                                                            maxLines: 1,
                                                            overflow:
                                                                TextOverflow
                                                                    .ellipsis,
                                                            style: TextStyle(
                                                                fontSize:
                                                                    compact
                                                                        ? 24
                                                                        : 28,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                                color: const Color(
                                                                    0xFF1B3A6B))),
                                                        const SizedBox(
                                                            height: 6),
                                                        DemoStatusPill(
                                                            label:
                                                                '${(data['batches'] as List?)?.isNotEmpty == true ? 'Batch ${data['current_batch']} ·' : ''}${orderStatusLabel(data['status'])}',
                                                            color: const {
                                                              'qc_approved',
                                                              'dispatch_completed'
                                                            }.contains(data[
                                                                    'status'])
                                                                ? const Color(
                                                                    0xFF17693E)
                                                                : data['status'] ==
                                                                        'issue_raised'
                                                                    ? DemoStyle
                                                                        .danger
                                                                    : const Color(
                                                                        0xFF855000),
                                                            background: const {
                                                              'qc_approved',
                                                              'dispatch_completed'
                                                            }.contains(data[
                                                                    'status'])
                                                                ? const Color(
                                                                    0xFFE4F4EB)
                                                                : data['status'] ==
                                                                        'issue_raised'
                                                                    ? const Color(
                                                                        0xFFFCE8E6)
                                                                    : const Color(
                                                                        0xFFFFF0D1)),
                                                      ]),
                                                  if (compact) versionMenu,
                                                  if (!compact)
                                                    Row(
                                                        mainAxisSize:
                                                            MainAxisSize.min,
                                                        children: [
                                                          if (data[
                                                                  'aligner_quantity'] !=
                                                              null)
                                                            Padding(
                                                                padding:
                                                                    const EdgeInsets
                                                                        .only(
                                                                        right:
                                                                            20),
                                                                child: Column(
                                                                    crossAxisAlignment:
                                                                        CrossAxisAlignment
                                                                            .start,
                                                                    children: [
                                                                      const Text(
                                                                          'Total aligners',
                                                                          style:
                                                                              TextStyle(fontSize: 12)),
                                                                      Text(
                                                                          '$viewedQuantity',
                                                                          style: const TextStyle(
                                                                              fontSize: 28,
                                                                              fontWeight: FontWeight.w700,
                                                                              color: Color(0xFF1B3A6B))),
                                                                    ])),
                                                          versionMenu,
                                                          const SizedBox(
                                                              width: 20),
                                                          if (canRequestBatch)
                                                            requestButton(),
                                                        ]),
                                                ]),
                                            const SizedBox(height: 8),
                                            if (compact)
                                              Text(
                                                  '$viewedQuantity aligners ·Planner: ${(data['assigned_planner'] as Map?)?['name'] ?? '—'}',
                                                  style: const TextStyle(
                                                      fontSize: 13,
                                                      color: DemoStyle.muted)),
                                            Text(
                                                'Created ${activityTimestamp(data['created_at'])} by ${(data['created_by'] as Map?)?['name'] ?? 'Unknown user'} ·Modified ${activityTimestamp(data['updated_at'])}',
                                                style: const TextStyle(
                                                    fontSize: 12,
                                                    color: DemoStyle.muted)),
                                            if (order!['status'] ==
                                                'issue_raised')
                                              const Text(
                                                  'Order on hold until all open issues are resolved.'),
                                            if (revisedReview)
                                              const Text(
                                                  'Awaiting revised plan approval'),
                                            if (selectedAlignerVersion !=
                                                    null &&
                                                selectedAlignerVersion !=
                                                    data['aligner_version'])
                                              const Text(
                                                  'Viewing an older version ·read only'),
                                            if (error != null)
                                              const SizedBox.shrink(),
                                          ]))),
                              Card(
                                  child: Padding(
                                      padding: const EdgeInsets.all(16),
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            if (!compact)
                                              const Text('Progress',
                                                  style: TextStyle(
                                                      fontSize: 16,
                                                      fontWeight:
                                                          FontWeight.w700)),
                                            const SizedBox(height: 12),
                                            Row(children: [
                                              for (var i = 0;
                                                  i < phaseNames.length;
                                                  i++)
                                                Expanded(
                                                    child: Container(
                                                        height: 6,
                                                        margin: EdgeInsets.only(
                                                            right: i ==
                                                                    phaseNames
                                                                            .length -
                                                                        1
                                                                ? 0
                                                                : 4),
                                                        decoration:
                                                            BoxDecoration(
                                                                borderRadius:
                                                                    BorderRadius
                                                                        .circular(
                                                                            6),
                                                                color: i <
                                                                        currentPhase
                                                                    ? DemoStyle
                                                                        .accent
                                                                    : i ==
                                                                            currentPhase
                                                                        ? const Color(
                                                                            0xFFB77300)
                                                                        : const Color(
                                                                            0xFFE1E7EB))))
                                            ]),
                                            const SizedBox(height: 10),
                                            if (compact)
                                              Text(
                                                  'Next: ${currentPhase == 3 ? 'Manufacturing' : orderStatusLabel(data['status'])}${number != null ? ' (batch $number)' : ''}',
                                                  style: const TextStyle(
                                                      fontSize: 12,
                                                      color: DemoStyle.muted))
                                            else
                                              Row(children: [
                                                for (var i = 0;
                                                    i < phaseNames.length;
                                                    i++)
                                                  Expanded(
                                                      child: Row(children: [
                                                    Icon(
                                                        i < currentPhase
                                                            ? Icons.check_circle
                                                            : i == currentPhase
                                                                ? Icons.schedule
                                                                : Icons
                                                                    .circle_outlined,
                                                        size: 20,
                                                        color: i < currentPhase
                                                            ? DemoStyle.accent
                                                            : i == currentPhase
                                                                ? const Color(
                                                                    0xFFB77300)
                                                                : DemoStyle
                                                                    .muted),
                                                    const SizedBox(width: 6),
                                                    Flexible(
                                                        child: Text(
                                                            phaseNames[i],
                                                            style: const TextStyle(
                                                                fontSize: 13,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w600))),
                                                  ]))
                                              ]),
                                            TextButton(
                                                onPressed: !compact
                                                    ? () => setState(() =>
                                                        showAllSteps =
                                                            !showAllSteps)
                                                    : () => showModalBottomSheet<
                                                            void>(
                                                        context: context,
                                                        isScrollControlled:
                                                            true,
                                                        builder: (context) =>
                                                            SafeArea(
                                                                child: ListView(
                                                                    shrinkWrap:
                                                                        true,
                                                                    children: [
                                                                  for (final step
                                                                      in _progressSteps)
                                                                    ListTile(
                                                                        title: Text(step
                                                                            .$2),
                                                                        trailing: Icon(progress.contains(step.$1)
                                                                            ? Icons.check_circle
                                                                            : Icons.circle_outlined))
                                                                ]))),
                                                child: Text(showAllSteps &&
                                                        !compact
                                                    ? 'Hide steps'
                                                    : 'Show all ${_progressSteps.length} steps')),
                                            if (!compact && showAllSteps)
                                              for (final step in _progressSteps)
                                                ListTile(
                                                    dense: true,
                                                    title: Text(step.$2),
                                                    trailing: Icon(progress
                                                            .contains(step.$1)
                                                        ? Icons.check_circle
                                                        : Icons
                                                            .circle_outlined)),
                                          ]))),
                              if (compact) mobileBatches,
                              if (compact)
                                sectionListCard
                              else if (MediaQuery.sizeOf(context).width < 1024)
                                Column(children: [batchesCard, sectionListCard])
                              else
                                Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      SizedBox(width: 340, child: batchesCard),
                                      const SizedBox(width: 16),
                                      Expanded(child: sectionListCard),
                                    ]),
                              if (number == null &&
                                  ['marketing', 'clinic_admin', 'clinician']
                                      .contains(widget.role) &&
                                  [
                                    'scanner_review',
                                    'scanner_missing',
                                    'planner_document_review',
                                    'submitted',
                                    'planning_in_progress',
                                    'plan_completed',
                                    'clinician_issues'
                                  ].contains(data['status']))
                                Align(
                                    alignment: Alignment.centerLeft,
                                    child: TextButton.icon(
                                        onPressed: busy
                                            ? null
                                            : () => action(
                                                'POST',
                                                '/api/orders/${widget.orderId}/status',
                                                {'status': 'cancelled'}),
                                        icon: const Icon(Icons.cancel_outlined),
                                        label: const Text('Cancel order'))),
                              if (data['assigned_planner'] != null)
                                Text(
                                    'Planner: ${data['assigned_planner']['name']}'),
                              if (!workflowReadOnly &&
                                  widget.role == 'planning' &&
                                  !widget.qcMode &&
                                  ['submitted', 'planner_document_review']
                                      .contains(data['status']) &&
                                  data['assigned_planner'] == null)
                                FilledButton(
                                    onPressed: busy
                                        ? null
                                        : () => action(
                                            'POST',
                                            '/api/orders/${widget.orderId}/assign',
                                            {}),
                                    child: const Text('Assign to me')),
                              if (widget.role == 'admin' &&
                                  ['submitted', 'planner_document_review']
                                      .contains(data['status']) &&
                                  data['assigned_planner'] == null)
                                Wrap(spacing: 8, children: [
                                  FilledButton(
                                      onPressed: busy || widget.userId == null
                                          ? null
                                          : () => action(
                                              'POST',
                                              '/api/admin/orders/${widget.orderId}/assign',
                                              {'user_id': widget.userId}),
                                      child: const Text('Assign to me')),
                                  PopupMenuButton<int>(
                                    enabled: !busy && planners.isNotEmpty,
                                    tooltip: 'Assign to planner',
                                    onSelected: (id) => action(
                                        'POST',
                                        '/api/admin/orders/${widget.orderId}/assign',
                                        {'user_id': id}),
                                    itemBuilder: (_) => [
                                      for (final planner in planners)
                                        PopupMenuItem<int>(
                                            value: planner['id'] as int,
                                            child: Text(
                                                planner['name'].toString())),
                                    ],
                                    child: const Padding(
                                        padding: EdgeInsets.all(10),
                                        child: Text('Assign to planner')),
                                  ),
                                ]),
                              if (!workflowReadOnly &&
                                  data['assigned_planner'] != null &&
                                  data['planner_assignment_open'] == true &&
                                  (widget.role == 'admin' ||
                                      (widget.role == 'planning' &&
                                          !widget.qcMode &&
                                          data['status'] ==
                                              'planning_in_progress' &&
                                          (data['assigned_planner']
                                                  as Map?)?['id'] ==
                                              widget.userId)))
                                Wrap(spacing: 8, runSpacing: 8, children: [
                                  if (data['status'] ==
                                          'planning_in_progress' &&
                                      (data['assigned_planner']
                                              as Map?)?['id'] ==
                                          widget.userId &&
                                      (widget.role == 'admin' ||
                                          (data['assigned_by']
                                                  as Map?)?['id'] ==
                                              null ||
                                          (data['assigned_by']
                                                  as Map?)?['id'] ==
                                              widget.userId))
                                    OutlinedButton(
                                      onPressed: busy
                                          ? null
                                          : () => changeAssignment(null,
                                              requireReason:
                                                  widget.role == 'planning'),
                                      child: const Text('Unassign Me'),
                                    ),
                                  if (widget.role == 'admin' ||
                                      (data['assigned_by'] as Map?)?['id'] ==
                                          null ||
                                      (data['assigned_by'] as Map?)?['id'] ==
                                          widget.userId)
                                    PopupMenuButton<int>(
                                      enabled: !busy && planners.isNotEmpty,
                                      tooltip: 'Change assignee',
                                      onSelected: (id) => changeAssignment(id,
                                          requireReason:
                                              widget.role == 'planning'),
                                      itemBuilder: (_) => [
                                        if (widget.role == 'admin' &&
                                            widget.userId != null &&
                                            widget.userId !=
                                                (data['assigned_planner']
                                                    as Map?)?['id'])
                                          PopupMenuItem<int>(
                                              value: widget.userId!,
                                              child:
                                                  const Text('Assign to me')),
                                        for (final planner in planners)
                                          if (planner['id'] !=
                                              (data['assigned_planner']
                                                  as Map?)?['id'])
                                            PopupMenuItem<int>(
                                                value: planner['id'] as int,
                                                child: Text(planner['name']
                                                    .toString())),
                                      ],
                                      child: const Chip(
                                          label: Text('Change assignee')),
                                    ),
                                  if (!widget.qcMode &&
                                      data['status'] ==
                                          'planning_in_progress' &&
                                      (data['assigned_planner']
                                              as Map?)?['id'] ==
                                          widget.userId)
                                    FilledButton(
                                        onPressed: busy ? null : submitPlan,
                                        child: const Text('Submit plan')),
                                ]),
                              if (canReviewPlan &&
                                  data['status'] == 'plan_completed' &&
                                  (data['revision_approval_required'] != true ||
                                      data['can_approve_revision'] == true))
                                FilledButton(
                                    onPressed: busy
                                        ? null
                                        : (order?['plan_versions'] as List? ??
                                                        [])
                                                    .isNotEmpty &&
                                                ((order?['plan_versions']
                                                                as List)
                                                            .last
                                                        as Map)['quantities'] !=
                                                    null
                                            ? approveCountedPlan
                                            : approvePlan,
                                    child: Text(revisedReview
                                        ? 'Approve revised plan'
                                        : 'Approve plan')),
                              if (canReviewPlan &&
                                  data['status'] == 'clinician_issues' &&
                                  (data['issues'] as List).isEmpty)
                                OutlinedButton(
                                    onPressed: busy
                                        ? null
                                        : () => action(
                                            'POST',
                                            '/api/orders/${widget.orderId}/status',
                                            {'status': 'plan_completed'}),
                                    child: const Text('Return to clinical review')),
                              if (canManufacture &&
                                  const {
                                    'clinician_approved',
                                    'manufacturing_yet_to_start'
                                  }.contains(data['status']))
                                FilledButton(
                                    onPressed: busy
                                        ? null
                                        : () => action(
                                            'POST',
                                            '/api/orders/${widget.orderId}/status',
                                            {'status': 'manufacturing_in_process'}),
                                    child: const Text('Start manufacturing')),
                              if (canManufacture &&
                                  data['status'] == 'manufacturing_in_process')
                                FilledButton(
                                    onPressed: busy
                                        ? null
                                        : () => action(
                                            'POST',
                                            '/api/orders/${widget.orderId}/status',
                                            {'status': 'manufactured'}),
                                    child: const Text('Send to QC')),
                              if (!workflowReadOnly &&
                                  canReviewQc &&
                                  data['status'] == 'manufactured')
                                FilledButton(
                                    onPressed: busy
                                        ? null
                                        : () => action(
                                            'POST',
                                            '/api/orders/${widget.orderId}/status',
                                            {'status': 'qc_approved'}),
                                    child: const Text('QC approved')),
                              if (['scanner_review', 'scanner_missing']
                                      .contains(data['status']) &&
                                  [
                                    'marketing',
                                    'scanner',
                                    'clinic_admin',
                                    'clinician',
                                    'admin'
                                  ].contains(widget.role) &&
                                  (widget.role == 'admin' ||
                                      data['can_prepare_documents'] != false))
                                FilledButton(
                                    onPressed: busy ||
                                            ![
                                              'xray',
                                              'photograph'
                                            ].every((category) => (data['documents'] as List).any((d) =>
                                                d['category'] == category)) ||
                                            !(data['documents'] as List)
                                                .any((d) => d['category'] == 'scan' && (d['scan_version'] ?? 1) == (data['scan_version'] ?? 1)) ||
                                            ((data['missing_request'] as Map?)?['scan_document_ids'] is List && !(data['documents'] as List).any((d) => d['category'] == 'scan' && (d['scan_version'] ?? 1) == (data['scan_version'] ?? 1) && !((data['missing_request'] as Map)['scan_document_ids'] as List).contains(d['id'])))
                                        ? null
                                        : () => action('POST', '/api/orders/${widget.orderId}/document-review/submit', {}),
                                    child: const Text('Submit for planner review')),
                              if (data['status'] == 'planner_document_review' &&
                                  ['planning', 'admin'].contains(widget.role) &&
                                  data['assigned_planner'] != null)
                                FilledButton(
                                    onPressed: busy ||
                                            !(data['documents'] as List).any(
                                                (d) =>
                                                    d['category'] == 'scan' &&
                                                    (d['scan_version'] ?? 1) ==
                                                        (data['scan_version'] ??
                                                            1))
                                        ? null
                                        : () => action(
                                            'POST',
                                            '/api/orders/${widget.orderId}/document-review/approve',
                                            {'revision': data['review_revision']}),
                                    child: const Text('Approve documents')),
                            ])))));
  }
}

String documentLabel(String category) =>
    const {
      'scan': 'Scan Documents',
      'plan': 'Plan',
      'xray': 'X-ray',
      'photograph': 'Photographs'
    }[category] ??
    category;

String formatBatchCounts(Map? counts, Map<String, int> allocated) {
  if (counts == null) return 'Counts not recorded';
  String arch(String key) {
    final range = alignerRange(key, counts[key] as int?, allocated);
    return range == null ? '${counts[key]}' : '${counts[key]} ($range)';
  }

  return '${counts.containsKey('templates') ? "Templates ${counts['templates']}" : "Upper templates ${counts['upper_templates']} · Lower templates ${counts['lower_templates']}"}  |  Upper ${arch('upper_aligners')}  |  '
      'Lower ${arch('lower_aligners')}  |  Retainers ${counts['retainers']}';
}
