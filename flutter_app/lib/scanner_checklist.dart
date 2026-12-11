import 'error_notifications.dart';
import 'package:flutter/material.dart';
import 'api.dart';

/// Upload-based document review with legacy instructions preserved.
class ScannerChecklist extends StatefulWidget {
  final Api api;
  final Map<String, dynamic> order;
  final String role;
  final Future<void> Function() onChanged;
  const ScannerChecklist(
      {super.key,
      required this.api,
      required this.order,
      required this.role,
      required this.onChanged});
  @override
  State<ScannerChecklist> createState() => _ScannerChecklistState();
}

class _ScannerChecklistState extends State<ScannerChecklist> {
  bool busy = false;
  String? _error;
  String? get error => _error;
  set error(String? value) {
    _error = value;
    if (value != null) ErrorNotifications.show(value);
  }

  List get documents => (widget.order['documents'] as List? ?? [])
      .where((d) =>
          d['category'] == 'scan' &&
          (d['scan_version'] ?? 1) == (widget.order['scan_version'] ?? 1))
      .toList();
  bool get pending =>
      ['scanner_review', 'scanner_missing'].contains(widget.order['status']);
  bool get canEdit =>
      pending &&
      (widget.role == 'admin' ||
          (widget.order['can_prepare_documents'] != false &&
              ['marketing', 'scanner', 'clinic_admin', 'clinician']
                  .contains(widget.role)));
  bool get reviewing =>
      ['planning', 'admin'].contains(widget.role) &&
      widget.order['status'] == 'planner_document_review';
  final flagged = <String>{};
  @override
  void didUpdateWidget(covariant ScannerChecklist oldWidget) {
    super.didUpdateWidget(oldWidget);
    final ids = documents.map((d) => d['id']).toSet();
    flagged.removeWhere((id) => !ids.contains(id));
  }

  String get base => '/api/orders/${widget.order['order_id']}';
  bool get needsCorrection {
    final previous =
        widget.order['missing_request']?['scan_document_ids'] as List?;
    return previous != null &&
        !documents.any((d) => !previous.contains(d['id']));
  }

  Future<void> run(Future<void> Function() task) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await task();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      await widget.onChanged();
      if (mounted) setState(() => busy = false);
    }
  }

  Future<String?> ask(String title) async {
    var text = '';
    final result = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
                title: Text(title),
                content: TextField(
                    onChanged: (value) => text = value,
                    maxLines: 4,
                    decoration: const InputDecoration(
                        labelText: 'Reason / instructions')),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () {
                        if (text.trim().isNotEmpty) {
                          Navigator.pop(context, text.trim());
                        }
                      },
                      child: const Text('Save'))
                ]));
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final approved = (widget.order['planner_document_approval'] ??
        widget.order['scanner_approval']) as Map?;
    final request = widget.order['missing_request'] as Map?;
    final raisedIssues = (widget.order['scanner_history'] as List? ?? [])
        .map((event) => event['details']?['missing_request'])
        .whereType<Map>();
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Document review',
                      style: Theme.of(context).textTheme.titleLarge),
                  if (canEdit)
                    const Text(
                        'Upload at least one file each in Scan Documents, X-ray, and Photographs, then submit for planner review.'),
                  if (reviewing)
                    const Text(
                        'Review Scan Documents. Select files that need correction, or raise an issue for missing documents.'),
                  if (request != null)
                    Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                            'Requested by ${request['by']}: ${request['note']}\n${(request['items'] as List).join(', ')}')),
                  if (approved != null)
                    Text('Approved by ${approved['by']} at ${approved['at']}'),
                  if (error != null) const SizedBox.shrink(),
                  if (busy) const LinearProgressIndicator(),
                  for (final document in documents)
                    if (reviewing)
                      CheckboxListTile(
                        title: Text(document['name'] as String),
                        value: flagged.contains(document['id']),
                        onChanged: busy
                            ? null
                            : (value) => setState(() {
                                  if (value == true) {
                                    flagged.add(document['id'] as String);
                                  } else {
                                    flagged.remove(document['id']);
                                  }
                                }),
                      )
                    else
                      Text('• ${document['name']}'),
                  for (final item in widget.order['checklist'] as List? ?? [])
                    if ((item['text'] as String? ?? '').trim().isNotEmpty)
                      Text('${item['label']}: ${item['text']}'),
                  if (needsCorrection && canEdit)
                    const Text(
                        'Upload corrected or missing Scan Documents before resubmitting.'),
                  if (canEdit)
                    Wrap(spacing: 12, runSpacing: 8, children: [
                      FilledButton(
                          onPressed: busy ||
                                  documents.isEmpty ||
                                  !['xray', 'photograph'].every((category) =>
                                      (widget.order['documents'] as List? ?? [])
                                          .any((d) =>
                                              d['category'] == category)) ||
                                  needsCorrection
                              ? null
                              : () => run(() async {
                                    await widget.api.request(
                                        'POST', '$base/document-review/submit');
                                  }),
                          child: const Text('Submit for planner review')),
                    ]),
                  if (reviewing)
                    Wrap(spacing: 12, children: [
                      if (widget.order['assigned_planner'] != null)
                        FilledButton(
                            onPressed:
                                busy || flagged.isNotEmpty || documents.isEmpty
                                    ? null
                                    : () => run(() async {
                                          await widget.api.request('POST',
                                              '$base/document-review/approve', {
                                            'revision':
                                                widget.order['review_revision']
                                          });
                                        }),
                            child: const Text('Approve documents')),
                      OutlinedButton(
                          onPressed: busy
                              ? null
                              : () async {
                                  final note = await ask(
                                      'Describe the required corrections');
                                  if (note != null) {
                                    await run(() async {
                                      await widget.api.request('POST',
                                          '$base/document-review/issues', {
                                        'note': note,
                                        'document_ids': flagged.toList(),
                                        'revision':
                                            widget.order['review_revision']
                                      });
                                      flagged.clear();
                                    });
                                  }
                                },
                          child: const Text('Raise issues')),
                    ]),
                  if (raisedIssues.isNotEmpty)
                    ExpansionTile(
                        title: const Text('Issues raised'),
                        children: [
                          for (final issue in raisedIssues)
                            ListTile(
                                title: Text('${issue['note']}'),
                                subtitle: Text([
                                  (issue['items'] as List).join(', '),
                                  "${issue['by']} • ${issue['at']}"
                                ].join('\n'))),
                        ]),
                ])));
  }
}
