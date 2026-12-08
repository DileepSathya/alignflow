import 'document_section_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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

  void changed() => widget.onChanged(
      {for (final field in controllers.entries) field.key: field.value.text});
  Widget field(String name, bool phone) {
    final controller = controllers[name]!;
    final value = int.tryParse(controller.text) ?? 0;
    final editable = widget.editable && !widget.busy;
    final label = {
          'upper_aligners': 'Upper aligners',
          'lower_aligners': 'Lower aligners'
        }[name] ??
        labels[name]!;
    Widget button(int delta) => SizedBox(
        width: 40,
        height: 40,
        child: IconButton(
            tooltip: '${delta < 0 ? 'Decrease' : 'Increase'} $label',
            style: IconButton.styleFrom(
                backgroundColor: const Color(0xFFF6F9F9),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10))),
            onPressed: editable && (delta > 0 || value > 0)
                ? () {
                    setState(() => controller.text = '${value + delta}');
                    changed();
                  }
                : null,
            icon: Icon(delta < 0 ? Icons.remove : Icons.add, size: 20)));
    final input = SizedBox(
        width: 44,
        height: 32,
        child: TextFormField(
            controller: controller,
            readOnly: !editable,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            decoration: InputDecoration(
                border: InputBorder.none,
                hintText: '—',
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
                labelText: null),
            onChanged: (_) {
              setState(() {});
              changed();
            }));
    return Container(
        height: phone ? 56 : 64,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
            border: phone
                ? const Border(bottom: BorderSide(color: Color(0xFFE7ECEE)))
                : Border.all(color: const Color(0xFFCFD8DC)),
            borderRadius: phone ? null : BorderRadius.circular(12)),
        child: phone
            ? Row(children: [
                Expanded(child: Text(label)),
                button(-1),
                input,
                button(1)
              ])
            : Row(children: [
                Expanded(
                    child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12)),
                      input
                    ])),
                button(-1),
                const SizedBox(width: 4),
                button(1)
              ]));
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final phone = SectionLayout.phoneOf(context) ?? c.maxWidth < 720;
        Widget group(String title, List<String> names) => Padding(
            padding: const EdgeInsets.only(bottom: 24),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title,
                  style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF5B6B72))),
              const SizedBox(height: 10),
              if (phone)
                Container(
                    decoration: BoxDecoration(
                        border: Border.all(color: const Color(0xFFCFD8DC)),
                        borderRadius: BorderRadius.circular(12)),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                        children:
                            names.map((name) => field(name, true)).toList()))
              else
                Row(children: [
                  for (var i = 0; i < names.length; i++) ...[
                    if (i > 0) const SizedBox(width: 16),
                    Expanded(child: field(names[i], false))
                  ]
                ]),
            ]));
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (widget.quantities?['templates'] != null)
            Text('Templates (combined): ${widget.quantities?['templates']}'),
          group('TEMPLATES', ['upper_templates', 'lower_templates']),
          group('ALIGNERS & RETAINERS',
              ['upper_aligners', 'lower_aligners', 'retainers']),
        ]);
      });
}
