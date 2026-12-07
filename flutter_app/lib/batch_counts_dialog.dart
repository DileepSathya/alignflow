import 'package:flutter/material.dart';
import 'batch_allocation.dart';

Future<Map<String, dynamic>?> showBatchCountsDialog(BuildContext context,
    {required int batchNumber,
    required Map available,
    required Map<String, int> allocated}) {
  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (context) => _BatchCountsDialog(
        batchNumber: batchNumber, available: available, allocated: allocated),
  );
}

class _BatchCountsDialog extends StatefulWidget {
  const _BatchCountsDialog(
      {required this.batchNumber,
      required this.available,
      required this.allocated});
  final int batchNumber;
  final Map available;
  final Map<String, int> allocated;

  @override
  State<_BatchCountsDialog> createState() => _BatchCountsDialogState();
}

class _BatchCountsDialogState extends State<_BatchCountsDialog> {
  static const labels = {
    'templates': 'Templates (combined)',
    'upper_templates': 'Upper templates',
    'lower_templates': 'Lower templates',
    'upper_aligners': 'Upper aligners',
    'lower_aligners': 'Lower aligners',
    'retainers': 'Retainers',
  };
  late final controllers = {
    for (final name in labels.keys.where(widget.available.containsKey)) name: TextEditingController(text: '0')
  };

  @override
  void dispose() {
    for (final controller in controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final counts = {
      for (final entry in controllers.entries)
        entry.key: int.tryParse(entry.value.text),
    };
    final valid = counts.entries.every((entry) =>
            entry.value != null &&
            entry.value! >= 0 &&
            entry.value! <= (widget.available[entry.key] as int? ?? 0)) &&
        counts.values.any((count) => count != null && count > 0);
    return AlertDialog(
      title: Text('Batch ${widget.batchNumber} quantities'),
      content: SizedBox(
        width: 380,
        child: ListView(shrinkWrap: true, children: [
          for (final entry in labels.entries.where((entry) => widget.available.containsKey(entry.key)))
            TextFormField(
              controller: controllers[entry.key],
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: entry.value,
                helperText: [
                  if (alignerRange(
                          entry.key, counts[entry.key], widget.allocated)
                      case final range?)
                    range,
                  'Remaining ${(widget.available[entry.key] as int? ?? 0) - (counts[entry.key] ?? 0)}',
                ].join('  |  '),
                errorText: counts[entry.key] == null || counts[entry.key]! < 0
                    ? 'Enter zero or a whole number'
                    : counts[entry.key]! >
                            (widget.available[entry.key] as int? ?? 0)
                        ? 'Exceeds by ${counts[entry.key]! - (widget.available[entry.key] as int? ?? 0)}'
                        : null,
              ),
            ),
        ]),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
            onPressed: valid
                ? () => Navigator.pop(context, {
                      for (final entry in counts.entries)
                        entry.key: entry.value!,
                    })
                : null,
            child: Text(widget.batchNumber == 1
                ? 'Approve and create batch'
                : 'Request batch')),
      ],
    );
  }
}
