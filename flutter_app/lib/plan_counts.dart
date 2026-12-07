import 'package:flutter/material.dart';

class PlanCounts extends StatefulWidget {
  const PlanCounts(
      {super.key,
      required this.quantities,
      required this.editable,
      required this.busy,
      required this.onChanged});
  final Map? quantities;
  final bool editable;
  final bool busy;
  final ValueChanged<Map<String, String>> onChanged;

  @override
  State<PlanCounts> createState() => _PlanCountsState();
}

class _PlanCountsState extends State<PlanCounts> {
  final formKey = GlobalKey<FormState>();
  static const labels = {
    'templates': 'Templates (combined)',
    'upper_templates': 'Upper templates',
    'lower_templates': 'Lower templates',
    'upper_aligners': 'Upper',
    'lower_aligners': 'Lower',
    'retainers': 'Retainers',
  };
  late final controllers = {
    for (final name in labels.keys.where((key) => key != 'templates'))
      name: TextEditingController(
          text: widget.quantities?[name]?.toString() ?? ''),
  };

  @override
  void dispose() {
    for (final controller in controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Form(
        key: formKey,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (widget.quantities?['templates'] != null) Text('Templates (combined): ${widget.quantities?['templates']}'),
          for (final entry in labels.entries.where((entry) => entry.key != 'templates')) ...[
            if (entry.key == 'upper_aligners') const Text('Aligners'),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: TextFormField(
                controller: controllers[entry.key],
                readOnly: !widget.editable,
                enabled: !widget.busy,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                onChanged: (_) => widget.onChanged({
                  for (final field in controllers.entries)
                    field.key: field.value.text,
                }),
                decoration: InputDecoration(
                    labelText: entry.value,
                    hintText: widget.editable ? 'Enter count' : 'Not recorded'),
                validator: (value) {
                  final count = int.tryParse(value ?? '');
                  return count == null || count < 0
                      ? 'Enter a whole number of zero or more'
                      : null;
                },
              ),
            ),
          ],
        ]),
      );
}
