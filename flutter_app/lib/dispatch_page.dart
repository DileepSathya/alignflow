import 'error_notifications.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';
import 'app_router.dart';
import 'branding.dart';
import 'demo_style.dart';
import 'role_shell.dart';

class DispatchPage extends StatefulWidget {
  const DispatchPage(
      {super.key,
      required this.api,
      required this.user,
      required this.onLogout,
      required this.showDispatched,
      this.viewingDetails = false});
  final Api api;
  final Map<String, dynamic> user;
  final VoidCallback onLogout;
  final bool showDispatched;
  final bool viewingDetails;

  @override
  State<DispatchPage> createState() => _DispatchPageState();
}

class _DispatchPageState extends State<DispatchPage> {
  late Future<Map<String, dynamic>> orders = widget.api.request(
      'GET',
      widget.showDispatched
          ? '/api/dispatch/dispatched-orders'
          : '/api/dispatch/orders');
  final search = TextEditingController();
  String query = '';

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  void refresh() => setState(() {
        orders = widget.api.request(
            'GET',
            widget.showDispatched
                ? '/api/dispatch/dispatched-orders'
                : '/api/dispatch/orders');
      });

  @override
  void didUpdateWidget(DispatchPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.viewingDetails && !widget.viewingDetails) refresh();
  }

  void openOrder(String orderId) => AppRouter.of(context).openOrder(orderId);

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width <= 900;
    final username = widget.user['username']?.toString() ?? '';
    return RoleShell(
      title: widget.showDispatched ? 'Dispatched orders' : 'Dispatch Orders',
      sidebar: Material(
        color: Colors.white,
        child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 20, 12, 16),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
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
                              username.isEmpty
                                  ? 'D'
                                  : username[0].toUpperCase(),
                              style: const TextStyle(color: DemoStyle.accent))),
                      const SizedBox(width: 8),
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Text(username,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 12, fontWeight: FontWeight.w700)),
                            const Text('Dispatch team',
                                style: TextStyle(
                                    fontSize: 11, color: DemoStyle.muted)),
                          ])),
                    ]),
                  ),
                  const SizedBox(height: 24),
                  ListTile(
                      dense: true,
                      selected: !widget.showDispatched,
                      selectedTileColor: DemoStyle.accentSoft,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: const BorderSide(color: DemoStyle.accent)),
                      leading: const Icon(Icons.local_shipping_outlined,
                          size: 19, color: DemoStyle.accent),
                      title:
                          const Text('Orders', style: TextStyle(fontSize: 13)),
                      onTap: () =>
                          AppRouter.of(context).go('/dispatch/orders')),
                  ListTile(
                      dense: true,
                      selected: widget.showDispatched,
                      selectedTileColor: DemoStyle.accentSoft,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: const BorderSide(color: DemoStyle.accent)),
                      leading: const Icon(Icons.inventory_2_outlined,
                          size: 19, color: DemoStyle.accent),
                      title: const Text('Dispatched orders',
                          style: TextStyle(fontSize: 13)),
                      onTap: () => AppRouter.of(context)
                          .go('/dispatch/dispatched-orders')),
                  const Spacer(),
                  const Divider(),
                  OutlinedButton(
                      onPressed: () async {
                        await widget.api.logout();
                        widget.onLogout();
                      },
                      child: const Text('Log out')),
                ])),
      ),
      content: Center(
          child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1180),
        child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
            child: FutureBuilder<Map<String, dynamic>>(
              future: orders,
              builder: (context, snapshot) {
                final all = (snapshot.data?['orders'] as List<dynamic>? ?? [])
                    .cast<Map<String, dynamic>>();
                final rows = all
                    .where((order) =>
                        '${order['order_id']} ${(order['clinic'] as Map?)?['name'] ?? ''}'
                            .toLowerCase()
                            .contains(query))
                    .toList();
                return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DemoPageHeading(
                          title: widget.showDispatched
                              ? 'Dispatched orders'
                              : 'Dispatch Orders',
                          subtitle: widget.showDispatched
                              ? 'Orders with at least one dispatched batch.'
                              : 'QC approved orders awaiting dispatch.'),
                      const SizedBox(height: 20),
                      Align(
                          alignment: Alignment.centerLeft,
                          child: ChoiceChip(
                              label: Text(
                                  '${widget.showDispatched ? 'Dispatched' : 'Awaiting dispatch'}  ${all.length}'),
                              selected: true,
                              selectedColor: DemoStyle.accent,
                              labelStyle: const TextStyle(color: Colors.white),
                              showCheckmark: false,
                              onSelected: (_) {})),
                      const SizedBox(height: 16),
                      TextField(
                          controller: search,
                          decoration: const InputDecoration(
                              prefixIcon: Icon(Icons.search),
                              hintText: 'Search order ID or clinic name'),
                          onChanged: (value) => setState(
                              () => query = value.trim().toLowerCase())),
                      const SizedBox(height: 16),
                      Expanded(
                          child: snapshot.hasError
                              ? ErrorNotificationFailure(error: snapshot.error!)
                              : !snapshot.hasData
                                  ? const Center(
                                      child: CircularProgressIndicator())
                                  : rows.isEmpty
                                      ? Center(
                                          child: Text(query.isEmpty
                                              ? widget.showDispatched
                                                  ? 'No dispatched orders yet.'
                                                  : 'No QC approved orders awaiting dispatch.'
                                              : 'No matching orders.'))
                                      : compact
                                          ? ListView.separated(
                                              itemCount: rows.length,
                                              separatorBuilder: (_, __) =>
                                                  const SizedBox(height: 8),
                                              itemBuilder: (_, i) {
                                                final clinic =
                                                    rows[i]['clinic'] as Map? ??
                                                        {};
                                                return DemoPanel(
                                                    child: Material(
                                                        type: MaterialType
                                                            .transparency,
                                                        child: ListTile(
                                                            onTap: () => openOrder(
                                                                '${rows[i]['order_id']}'),
                                                            title: Text(
                                                                '${rows[i]['order_id']}',
                                                                style: const TextStyle(
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w700)),
                                                            subtitle: Column(
                                                                crossAxisAlignment:
                                                                    CrossAxisAlignment
                                                                        .start,
                                                                children: [
                                                                  Text(
                                                                      '${clinic['name'] ?? ''}  ·  ${clinic['contact'] ?? ''}'),
                                                                  if (widget
                                                                      .showDispatched)
                                                                    _DispatchStatus(
                                                                        rows[
                                                                            i]),
                                                                  if (widget
                                                                      .showDispatched)
                                                                    _DispatchProgress(
                                                                        rows[
                                                                            i]),
                                                                ]),
                                                            trailing: OutlinedButton(
                                                                onPressed: () =>
                                                                    openOrder(
                                                                        '${rows[i]['order_id']}'),
                                                                child: const Text(
                                                                    'View')))));
                                              })
                                          : Align(
                                              alignment: Alignment.topCenter,
                                              child: SingleChildScrollView(
                                                  child: DemoPanel(
                                                      child: Column(children: [
                                                Container(
                                                    color: DemoStyle.surface2,
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                        horizontal: 16,
                                                        vertical: 12),
                                                    child: Row(children: [
                                                      Expanded(
                                                          flex: 2,
                                                          child:
                                                              _DispatchHeading(
                                                                  'ORDER ID')),
                                                      Expanded(
                                                          flex: 3,
                                                          child: _DispatchHeading(
                                                              'CLINIC NAME')),
                                                      Expanded(
                                                          flex: 2,
                                                          child:
                                                              _DispatchHeading(
                                                                  'CONTACT')),
                                                      if (widget.showDispatched)
                                                        const Expanded(
                                                            flex: 2,
                                                            child:
                                                                _DispatchHeading(
                                                                    'STATUS')),
                                                      if (widget.showDispatched)
                                                        const Expanded(
                                                            flex: 3,
                                                            child: _DispatchHeading(
                                                                'DISPATCH PROGRESS')),
                                                      SizedBox(
                                                          width: 76,
                                                          child: Align(
                                                              alignment: Alignment
                                                                  .centerRight,
                                                              child: _DispatchHeading(
                                                                  'DETAILS'))),
                                                    ])),
                                                for (final order in rows) ...[
                                                  const Divider(
                                                      height: 1,
                                                      color: DemoStyle.line),
                                                  InkWell(
                                                      onTap: () => openOrder(
                                                          '${order['order_id']}'),
                                                      child: Padding(
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                                  horizontal:
                                                                      16,
                                                                  vertical: 13),
                                                          child: Row(children: [
                                                            Expanded(
                                                                flex: 2,
                                                                child: Text(
                                                                    '${order['order_id']}',
                                                                    style: const TextStyle(
                                                                        fontFamily:
                                                                            'monospace',
                                                                        fontSize:
                                                                            12,
                                                                        color: DemoStyle
                                                                            .muted))),
                                                            Expanded(
                                                                flex: 3,
                                                                child: Text(
                                                                    '${(order['clinic'] as Map?)?['name'] ?? ''}',
                                                                    style: const TextStyle(
                                                                        fontWeight:
                                                                            FontWeight.w700))),
                                                            Expanded(
                                                                flex: 2,
                                                                child: Text(
                                                                    '${(order['clinic'] as Map?)?['contact'] ?? ''}',
                                                                    style: const TextStyle(
                                                                        color: DemoStyle
                                                                            .muted))),
                                                            if (widget
                                                                .showDispatched)
                                                              Expanded(
                                                                  flex: 2,
                                                                  child:
                                                                      _DispatchStatus(
                                                                          order)),
                                                            if (widget
                                                                .showDispatched)
                                                              Expanded(
                                                                  flex: 3,
                                                                  child:
                                                                      _DispatchProgress(
                                                                          order)),
                                                            SizedBox(
                                                                width: 76,
                                                                child: Align(
                                                                    alignment:
                                                                        Alignment
                                                                            .centerRight,
                                                                    child: OutlinedButton(
                                                                        onPressed: () =>
                                                                            openOrder(
                                                                                '${order['order_id']}'),
                                                                        style: OutlinedButton.styleFrom(
                                                                            padding:
                                                                                const EdgeInsets.symmetric(horizontal: 11)),
                                                                        child: const Text('View')))),
                                                          ]))),
                                                ],
                                              ]))))),
                    ]);
              },
            )),
      )),
    );
  }
}

class _DispatchStatus extends StatelessWidget {
  const _DispatchStatus(this.order);
  final Map<String, dynamic> order;

  @override
  Widget build(BuildContext context) => Text(
      "${order['dispatched_count'] ?? '—'}/${order['aligner_quantity'] ?? '—'} aligners dispatched");
}

class _DispatchProgress extends StatelessWidget {
  const _DispatchProgress(this.order);
  final Map<String, dynamic> order;

  @override
  Widget build(BuildContext context) {
    final number = order['next_batch_number'];
    final status = order['next_batch_status'];
    final next = switch (status) {
      'awaiting_batch_request' => 'Awaiting next batch request',
      'qc_approved' => 'QC approved · ready for dispatch',
      'qc_issues' => 'QC issues',
      _ => status.toString().replaceAll('_', ' '),
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(number == null ? 'Fully dispatched' : 'Partially dispatched',
          style: const TextStyle(fontWeight: FontWeight.w700)),
      Text("${order['remaining_count'] ?? '—'} aligners remaining"),
      if (number != null) Text('Batch $number · $next'),
    ]);
  }
}

class _DispatchHeading extends StatelessWidget {
  const _DispatchHeading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(text,
      style: const TextStyle(
          fontSize: 10,
          letterSpacing: 1,
          fontWeight: FontWeight.w700,
          color: DemoStyle.muted));
}

class DispatchDetailsPage extends StatefulWidget {
  const DispatchDetailsPage(
      {super.key,
      required this.api,
      required this.orderId,
      this.useWebLayout = kIsWeb});
  final Api api;
  final String orderId;
  final bool useWebLayout;

  @override
  State<DispatchDetailsPage> createState() => _DispatchDetailsPageState();
}

class _DispatchDetailsPageState extends State<DispatchDetailsPage> {
  final count = TextEditingController();
  final packedCounts = {
    for (final key in [
      'templates',
      'upper_templates',
      'lower_templates',
      'upper_aligners',
      'lower_aligners',
      'retainers'
    ])
      key: TextEditingController(),
  };
  final referenceNumber = TextEditingController();
  final courierName = TextEditingController();
  String? courierAgent;
  String get courier =>
      courierAgent == 'Others' ? courierName.text.trim() : courierAgent ?? '';
  int? packedValue(String text, dynamic expected) =>
      text.trim().isEmpty && expected == 0 ? 0 : int.tryParse(text);
  Map<String, dynamic>? order;
  String? _error;
  String? get error => _error;
  set error(String? value) {
    _error = value;
    if (value != null) ErrorNotifications.show(value);
  }

  bool busy = false;
  int? selectedBatch;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final result = await widget.api.request(
          'GET', '/api/dispatch/orders/${Uri.encodeComponent(widget.orderId)}');
      if (mounted) {
        setState(() {
          order = result['order'] as Map<String, dynamic>;
          error = null;
          count.clear();
          for (final controller in packedCounts.values) {
            controller.clear();
          }
          referenceNumber.clear();
          courierAgent = null;
          courierName.clear();
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  Future<void> complete(int batchNumber, int quantity) async {
    final batches = order?['batches'] as List? ?? [];
    final batch = batches.isEmpty ? null : batches[batchNumber - 1] as Map;
    final counted = batch?['quantities'] != null;
    final packed = counted
        ? {
            for (final entry in packedCounts.entries.where((entry) =>
                (batch?['quantities'] as Map).containsKey(entry.key)))
              entry.key: packedValue(
                  entry.value.text, (batch?['quantities'] as Map)[entry.key])!
          }
        : <String, int>{};
    final clinic = order!['clinic'] as Map? ?? {};
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
                title: Text('Dispatch batch $batchNumber?'),
                content: Text(
                    '${order!['order_id']} · ${clinic['name'] ?? ''}\n${counted ? batchCountSummary({
                            'quantities': packed
                          }) : '$quantity aligners'}\nCourier: $courier\nRef: ${referenceNumber.text.trim()}'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialogContext, false),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(dialogContext, true),
                      child: const Text('Confirm dispatch'))
                ]));
    if (confirmed != true || !mounted) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.api.request(
          'POST',
          '/api/dispatch/orders/${Uri.encodeComponent(widget.orderId)}/complete',
          {
            'batch_number': batchNumber,
            if (counted)
              'packed_quantities': packed
            else
              'aligner_count': quantity,
            'reference_number': referenceNumber.text.trim(),
            'courier_agent': courier,
          });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content:
                Text('${widget.orderId} · Batch $batchNumber dispatched.')));
        AppRouter.of(context).go('/dispatch/dispatched-orders');
      }
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> editShippingAddress() async {
    final clinic = order?['clinic'] as Map? ?? {};
    final address = TextEditingController(
        text:
            '${order?['shipping_address'] ?? clinic['business_address'] ?? ''}');
    final contact = TextEditingController(
        text: '${order?['shipping_contact'] ?? clinic['contact'] ?? ''}');
    final value = await showDialog<Map<String, String>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Edit shipping details'),
        content: SizedBox(
          width: 400,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: address,
              autofocus: true,
              maxLines: 4,
              maxLength: 1000,
              decoration: const InputDecoration(labelText: 'Shipping address'),
            ),
            TextField(
              controller: contact,
              keyboardType: TextInputType.phone,
              maxLength: 100,
              decoration:
                  const InputDecoration(labelText: 'Clinic contact number'),
            ),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, {
                    'address': address.text.trim(),
                    'contact': contact.text.trim(),
                  }),
              child: const Text('Save')),
        ],
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 350), () {
      address.dispose();
      contact.dispose();
    });
    if (value == null || !mounted) return;
    if (value['address']!.isEmpty || value['contact']!.isEmpty) {
      setState(
          () => error = 'Enter a shipping address and clinic contact number');
      return;
    }
    try {
      final result = await widget.api.request(
          'PATCH',
          '/api/dispatch/orders/${Uri.encodeComponent(widget.orderId)}/shipping-address',
          value);
      if (mounted) {
        setState(() {
          order = result['order'] as Map<String, dynamic>;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  @override
  void dispose() {
    count.dispose();
    for (final controller in packedCounts.values) {
      controller.dispose();
    }
    referenceNumber.dispose();
    courierName.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final batches =
        (order?['batches'] as List<dynamic>?)?.cast<Map<String, dynamic>>() ??
            [];
    final schedule = batches.isEmpty && order != null
        ? <Map<String, dynamic>>[
            {
              'quantity': order!['aligner_quantity'],
              'status': order!['status'],
              'dispatch_reference_number': order!['dispatch_reference_number'],
              'courier_agent': order!['courier_agent'],
              'dispatched_count': order!['dispatched_count'],
              'dispatched_at': order!['dispatched_at'],
              'dispatched_by': order!['dispatched_by'],
              'shipping_details': order!['shipping_details']
            }
          ]
        : batches;
    final current =
        schedule.indexWhere((batch) => batch['status'] != 'dispatch_completed');
    final viewed = selectedBatch != null &&
            selectedBatch! < schedule.length &&
            schedule[selectedBatch!]['status'] == 'dispatch_completed'
        ? selectedBatch!
        : current < 0 && schedule.isNotEmpty
            ? schedule.length - 1
            : current;
    final readOnly =
        viewed >= 0 && schedule[viewed]['status'] == 'dispatch_completed';
    final expected = current < 0 ? null : schedule[current]['quantity'] as int?;
    final entered = int.tryParse(count.text);
    final expectedCounts =
        current < 0 ? null : schedule[current]['quantities'] as Map?;
    final counted = expectedCounts != null;
    final packedValues = {
      for (final entry in packedCounts.entries)
        entry.key: packedValue(entry.value.text, expectedCounts?[entry.key])
    };
    final countsMatch = counted &&
        expectedCounts.entries
            .every((entry) => packedValues[entry.key] == entry.value);
    final clinic = order?['clinic'] as Map? ?? {};
    final address =
        '${order?['shipping_address'] ?? clinic['business_address'] ?? ''}'
            .trim();
    final phone =
        '${order?['shipping_contact'] ?? clinic['contact'] ?? ''}'.trim();
    final qcApproved =
        current >= 0 && schedule[current]['status'] == 'qc_approved';
    final ready = qcApproved &&
        expected != null &&
        (counted ? countsMatch : entered == expected) &&
        referenceNumber.text.trim().isNotEmpty &&
        courier.isNotEmpty &&
        address.isNotEmpty &&
        phone.isNotEmpty &&
        '${clinic['name'] ?? ''}'.trim().isNotEmpty;
    final width = MediaQuery.sizeOf(context).width;
    final phoneLayout = width < 600;
    final wideWeb = widget.useWebLayout && width > 900;
    if (order == null) {
      return Scaffold(
          appBar:
              AppBar(title: const BrandLogo(), backgroundColor: Colors.white),
          body: Center(
              child: error == null
                  ? const CircularProgressIndicator()
                  : TextButton(onPressed: load, child: const Text('Retry'))));
    }
    final heading = <Widget>[
      Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
              style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(44, 44),
                  alignment: Alignment.centerLeft),
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.arrow_back),
              label: const Text('Back'))),
      Text('${clinic['name'] ?? ''}',
          style: Theme.of(context).textTheme.headlineMedium),
      Text('${order!['order_id']} · Batches ship in order',
          style: const TextStyle(color: DemoStyle.muted)),
      const SizedBox(height: 16),
    ];
    final batchList = LayoutBuilder(
        builder: (context, constraints) => Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (var i = 0; i < schedule.length; i++)
                  SizedBox(
                      width: wideWeb
                          ? constraints.maxWidth
                          : phoneLayout
                              ? (constraints.maxWidth - 16) / 3
                              : (constraints.maxWidth - 20) / 3,
                      child: InkWell(
                          onTap: schedule[i]['status'] ==
                                      'dispatch_completed' ||
                                  i == current
                              ? () => setState(
                                  () => selectedBatch = i == current ? null : i)
                              : null,
                          child: Container(
                              padding: EdgeInsets.all(phoneLayout ? 8 : 14),
                              decoration: BoxDecoration(
                                  color: i == viewed
                                      ? const Color(0xFFFFFAF0)
                                      : Colors.white,
                                  border: Border.all(
                                      color: i == viewed
                                          ? const Color(0xFFB77300)
                                          : DemoStyle.line,
                                      width: i == viewed ? 2 : 1),
                                  borderRadius: BorderRadius.circular(12)),
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Batch ${i + 1}',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700)),
                                    Text(batchCountSummary(schedule[i])),
                                    Text(
                                        schedule[i]['status'] ==
                                                'dispatch_completed'
                                            ? '✓ Dispatched'
                                            : schedule[i]['status'] ==
                                                    'qc_approved'
                                                ? '✓ QC approved'
                                                : 'Upcoming',
                                        style: const TextStyle(fontSize: 11)),
                                    if (i == current)
                                      const Text('Current',
                                          style: TextStyle(fontSize: 11)),
                                    if (!phoneLayout &&
                                        i > current &&
                                        current >= 0)
                                      Text(
                                          'Locked until batch $i is dispatched',
                                          style: const TextStyle(
                                              fontSize: 11,
                                              color: DemoStyle.muted)),
                                  ]))))
              ],
            ));
    Widget panel({required Widget child}) =>
        wideWeb ? child : DemoPanel(child: child);
    final details = <Widget>[
      if (readOnly) ...[
        if (!wideWeb) const SizedBox(height: 16),
        panel(
            child: Padding(
                padding: EdgeInsets.all(phoneLayout ? 16 : 24),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Batch ${viewed + 1} · Dispatched',
                          style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 12),
                      Text('Expected: ${batchCountSummary(schedule[viewed])}'),
                      Text(
                          'Packed aligners: ${schedule[viewed]['dispatched_count'] ?? '—'}'),
                      Text(
                          'Reference no.: ${schedule[viewed]['dispatch_reference_number'] ?? '—'}'),
                      Text(
                          'Courier agent: ${schedule[viewed]['courier_agent'] ?? '—'}'),
                      Text(
                          'Dispatched by: ${schedule[viewed]['dispatched_by'] ?? '—'}'),
                      Text(
                          'Dispatched at: ${schedule[viewed]['dispatched_at'] ?? '—'}'),
                      const SizedBox(height: 16),
                      Text('Shipping details',
                          style: Theme.of(context).textTheme.titleMedium),
                      Text(
                          'Clinic: ${(schedule[viewed]['shipping_details'] as Map?)?['clinic_name'] ?? clinic['name'] ?? '—'}'),
                      Text(
                          'Address: ${(schedule[viewed]['shipping_details'] as Map?)?['address'] ?? address}'),
                      Text(
                          'Contact: ${(schedule[viewed]['shipping_details'] as Map?)?['contact'] ?? phone}'),
                      if (schedule[viewed]['shipping_details'] == null)
                        const Text(
                            'Current recorded address shown. Original shipping address was not saved.',
                            style: TextStyle(color: DemoStyle.muted)),
                    ]))),
        if (current >= 0)
          TextButton(
              onPressed: () => setState(() => selectedBatch = null),
              child: Text('Return to batch ${current + 1}')),
      ] else if (current < 0) ...[
        const SizedBox(height: 16),
        Text('All ${schedule.length} batches dispatched',
            style: Theme.of(context).textTheme.titleLarge),
        TextButton(
            onPressed: () => Navigator.of(context).maybePop(),
            child: const Text('Back to dispatch queue')),
      ] else if (!qcApproved) ...[
        panel(
            child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                    'Batch ${current + 1} is not ready for dispatch. QC approval is pending.'))),
      ] else ...[
        if (!wideWeb) const SizedBox(height: 16),
        panel(
            child: Padding(
                padding: EdgeInsets.all(phoneLayout ? 16 : 24),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(children: [
                        Expanded(
                            child: Text('1. Check the Shipping address',
                                style:
                                    Theme.of(context).textTheme.titleMedium)),
                        if (phoneLayout)
                          IconButton(
                              tooltip: 'Edit shipping address',
                              onPressed: editShippingAddress,
                              icon: const Icon(Icons.edit_outlined))
                        else
                          TextButton.icon(
                              onPressed: editShippingAddress,
                              icon: const Icon(Icons.edit_outlined),
                              label: const Text('Edit')),
                      ]),
                      const SizedBox(height: 12),
                      Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                              color: DemoStyle.bg,
                              borderRadius: BorderRadius.circular(12)),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('${clinic['name'] ?? '—'}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700)),
                                Text(address.isEmpty
                                    ? 'Business address missing'
                                    : address),
                                if (phone.isEmpty)
                                  const Text('Clinic contact missing')
                                else
                                  TextButton.icon(
                                      onPressed: () async {
                                        final opened = await launchUrl(
                                            Uri(scheme: 'tel', path: phone));
                                        if (!opened) {
                                          await Clipboard.setData(
                                              ClipboardData(text: phone));
                                          if (context.mounted) {
                                            ScaffoldMessenger.of(context)
                                                .showSnackBar(const SnackBar(
                                                    content: Text(
                                                        'Calling unavailable. Clinic contact copied.')));
                                          }
                                        }
                                      },
                                      icon: const Icon(Icons.call_outlined,
                                          size: 16),
                                      label: Text('Call $phone')),
                              ])),
                      const SizedBox(height: 20),
                      Text(
                          counted
                              ? '2. Items packed'
                              : '2. No. of Aligners packed',
                          style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: courierAgent,
                        decoration: const InputDecoration(
                            labelText: 'Courier agent (required)'),
                        items: const [
                          'Maruthi',
                          'DTDC',
                          'Delhivery',
                          'APSRTC',
                          'TGSRTC',
                          'Others'
                        ]
                            .map((name) => DropdownMenuItem(
                                value: name, child: Text(name)))
                            .toList(),
                        onChanged: (value) =>
                            setState(() => courierAgent = value),
                      ),
                      if (courierAgent == 'Others')
                        TextField(
                          controller: courierName,
                          maxLength: 100,
                          decoration: const InputDecoration(
                              labelText: 'Courier name (required)'),
                          onChanged: (_) => setState(() {}),
                        ),
                      const SizedBox(height: 12),
                      LayoutBuilder(builder: (context, constraints) {
                        if (counted) {
                          return Column(children: [
                            for (final entry in packedCounts.entries.where(
                                (entry) =>
                                    expectedCounts.containsKey(entry.key)))
                              Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: TextField(
                                  controller: entry.value,
                                  keyboardType: TextInputType.number,
                                  inputFormatters: [
                                    FilteringTextInputFormatter.digitsOnly
                                  ],
                                  decoration: InputDecoration(
                                    labelText: const {
                                      'templates': 'Templates (combined)',
                                      'upper_templates': 'Upper templates',
                                      'lower_templates': 'Lower templates',
                                      'upper_aligners': 'Upper aligners',
                                      'lower_aligners': 'Lower aligners',
                                      'retainers': 'Retainers'
                                    }[entry.key],
                                    helperText:
                                        'Expected ${expectedCounts[entry.key]}',
                                    errorText: entry.value.text.isEmpty ||
                                            int.tryParse(entry.value.text) ==
                                                expectedCounts[entry.key]
                                        ? null
                                        : 'Entered ${entry.value.text}, expected ${expectedCounts[entry.key]}',
                                  ),
                                  onChanged: (_) => setState(() {}),
                                ),
                              ),
                            TextField(
                                controller: referenceNumber,
                                decoration: const InputDecoration(
                                    labelText: 'Reference no. (required)'),
                                onChanged: (_) => setState(() {})),
                          ]);
                        }
                        final countField = TextField(
                            controller: count,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly
                            ],
                            decoration: const InputDecoration(
                                labelText: 'Aligners packed (required)'),
                            onChanged: (_) => setState(() {}));
                        final referenceField = TextField(
                            controller: referenceNumber,
                            decoration: const InputDecoration(
                                labelText: 'Reference no. (required)'),
                            onChanged: (_) => setState(() {}));
                        if (phoneLayout) {
                          return Column(children: [
                            countField,
                            const SizedBox(height: 12),
                            referenceField
                          ]);
                        }
                        return Row(children: [
                          Expanded(child: countField),
                          const SizedBox(width: 12),
                          Expanded(child: referenceField)
                        ]);
                      }),
                      const SizedBox(height: 10),
                      if (!counted)
                        Text(
                            count.text.isEmpty
                                ? 'Expected: $expected aligners'
                                : entered == expected
                                    ? '✓ Matches expected $expected'
                                    : 'Entered ${count.text}, expected $expected',
                            style: TextStyle(
                                color: count.text.isEmpty
                                    ? DemoStyle.muted
                                    : entered == expected
                                        ? const Color(0xFF17693E)
                                        : DemoStyle.danger)),
                      if (error != null) const SizedBox.shrink(),
                      const Divider(height: 32),
                      Text(
                          ready
                              ? 'Ready to dispatch'
                              : address.isEmpty ||
                                      phone.isEmpty ||
                                      '${clinic['name'] ?? ''}'.trim().isEmpty
                                  ? 'Complete the clinic shipping details first'
                                  : counted
                                      ? 'Match all four batch counts and enter a reference no.'
                                      : 'Enter $expected aligners and a reference no.',
                          style: const TextStyle(color: DemoStyle.muted)),
                      const SizedBox(height: 10),
                      if (!phoneLayout)
                        FilledButton(
                            onPressed: ready && !busy
                                ? () => complete(current + 1, expected)
                                : null,
                            child: Text(counted
                                ? 'Dispatch batch ${current + 1} →'
                                : 'Dispatch batch ${current + 1} · $expected aligners →')),
                    ]))),
      ],
    ];
    return Scaffold(
      appBar: AppBar(title: const BrandLogo(), backgroundColor: Colors.white),
      body: wideWeb
          ? Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ...heading,
                    Expanded(
                        child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                          SizedBox(
                              width:
                                  (width * 0.24).clamp(220.0, 320.0).toDouble(),
                              child: SingleChildScrollView(
                                  primary: false, child: batchList)),
                          const SizedBox(width: 24),
                          Expanded(
                              child: DemoPanel(
                                  child: ListView(
                                      primary: false,
                                      padding: EdgeInsets.zero,
                                      children: details))),
                        ])),
                  ]))
          : Center(
              child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: ListView(
                      padding: EdgeInsets.all(phoneLayout ? 12 : 24),
                      children: [
                        ...heading,
                        batchList,
                        const SizedBox(height: 16),
                        ...details,
                      ]))),
      bottomNavigationBar: phoneLayout && qcApproved && !readOnly
          ? SafeArea(
              child: Container(
                  color: Colors.white,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: FilledButton(
                            onPressed: ready && !busy
                                ? () => complete(current + 1, expected)
                                : null,
                            child: Text(counted
                                ? 'Dispatch batch ${current + 1} →'
                                : 'Dispatch batch ${current + 1} · $expected aligners →'))),
                    const SizedBox(height: 6),
                    Text(
                        ready
                            ? 'Ready to dispatch'
                            : counted
                                ? 'Match all four batch counts and enter a reference no.'
                                : 'Enter $expected aligners and a reference no.',
                        style: const TextStyle(
                            fontSize: 12, color: DemoStyle.muted)),
                  ])))
          : null,
    );
  }
}

String batchCountSummary(Map batch) {
  final counts = batch['quantities'] as Map?;
  if (counts == null) return "${batch['quantity'] ?? '—'} aligners";
  return "${counts.containsKey('templates') ? "Templates ${counts['templates']}" : "Upper templates ${counts['upper_templates']} · Lower templates ${counts['lower_templates']}"} · Upper ${counts['upper_aligners']} · "
      "Lower ${counts['lower_aligners']} · Retainers ${counts['retainers']}";
}
