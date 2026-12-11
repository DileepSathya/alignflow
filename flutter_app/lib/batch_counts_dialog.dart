import 'error_notifications.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'batch_allocation.dart';

Future<Map<String, dynamic>?> showBatchCountsDialog(BuildContext context,
    {required int batchNumber,
    required Map available,
    required Map<String, int> allocated,
    Future<void> Function(Map<String, int>)? onSubmit}) {
  final phone = MediaQuery.sizeOf(context).width < 600;
  Widget form() => _BatchForm(
      batchNumber: batchNumber,
      available: available,
      allocated: allocated,
      phone: phone,
      onSubmit: onSubmit);
  if (phone) {
    return showModalBottomSheet<Map<String, dynamic>>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        isDismissible: true,
        enableDrag: false,
        backgroundColor: Colors.transparent,
        builder: (_) => form());
  }
  return showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: true,
      builder: (_) => Dialog(
          insetPadding: const EdgeInsets.all(24),
          backgroundColor: Colors.transparent,
          child: SizedBox(width: 520, child: form())));
}

class _BatchForm extends StatefulWidget {
  const _BatchForm(
      {required this.batchNumber,
      required this.available,
      required this.allocated,
      required this.phone,
      this.onSubmit});
  final int batchNumber;
  final Map available;
  final Map<String, int> allocated;
  final bool phone;
  final Future<void> Function(Map<String, int>)? onSubmit;
  @override
  State<_BatchForm> createState() => _BatchFormState();
}

class _BatchFormState extends State<_BatchForm> {
  static const labels = {
    'templates': 'Templates (combined)',
    'upper_templates': 'Upper templates',
    'lower_templates': 'Lower templates',
    'upper_aligners': 'Upper aligners',
    'lower_aligners': 'Lower aligners',
    'retainers': 'Retainers'
  };
  late final controllers = {
    for (final key in labels.keys.where(widget.available.containsKey))
      key: TextEditingController(text: '0')
  };
  bool busy = false;
  bool leaving = false;
  bool confirming = false;
  late final fields = {for (final key in controllers.keys) key: FocusNode()};
  Future<void> close() async {
    if (busy || confirming || leaving) return;
    if (counts.values.any((n) => n > 0)) {
      confirming = true;
      final discard = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
                  title: const Text('Discard quantities?'),
                  content: const Text('Your quantities have not been saved.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(c, false),
                        child: const Text('Keep editing')),
                    FilledButton(
                        onPressed: () => Navigator.pop(c, true),
                        child: const Text('Discard'))
                  ]));
      confirming = false;
      if (discard != true || !mounted) return;
    }
    finish();
  }

  void finish([Map<String, int>? result]) {
    setState(() => leaving = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.pop(context, result);
    });
  }

  String? _error;

  String? get error => _error;

  set error(String? value) {
    _error = value;
    if (value != null) ErrorNotifications.show(value);
  }

  Map<String, int> get counts => {
        for (final e in controllers.entries)
          e.key: int.tryParse(e.value.text) ?? 0
      };
  Future<void> submit() async {
    final values = counts;
    if (busy ||
        values.values.every((v) => v == 0) ||
        values.entries
            .any((e) => e.value > (widget.available[e.key] as int? ?? 0))) {
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.onSubmit?.call(values);
      if (mounted) finish(values);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'Could not save this batch. Please try again.';
        });
      }
    }
  }

  @override
  void dispose() {
    for (final c in controllers.values) {
      c.dispose();
    }
    for (final node in fields.values) {
      node.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final values = counts;
    final total = values.values.fold(0, (int a, b) => a + b);
    final invalid = values.entries
        .where((e) => e.value > (widget.available[e.key] as int? ?? 0))
        .length;
    final status = (invalid > 0
        ? 'Fix $invalid ${invalid == 1 ? 'quantity' : 'quantities'} to continue'
        : total == 0
            ? 'Enter at least one quantity'
            : '$total ${total == 1 ? 'piece' : 'pieces'} in this batch');
    final statusView = Semantics(
        liveRegion: true,
        child: Text(status,
            style: TextStyle(
                fontSize: 13,
                color: invalid > 0 || error != null
                    ? colors.error
                    : colors.onSurfaceVariant)));
    final primary = FilledButton(
        onPressed: busy || total == 0 || invalid > 0 ? null : submit,
        style: FilledButton.styleFrom(
            minimumSize: Size(
                widget.phone ? double.infinity : 0, widget.phone ? 52 : 48)),
        child: busy
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2))
            : Text(widget.batchNumber == 1
                ? 'Approve and create batch'
                : 'Request batch'));
    final cancel =
        TextButton(onPressed: busy ? null : close, child: const Text('Cancel'));
    return PopScope(
        canPop: leaving,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) close();
        },
        child: Padding(
            padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom),
            child: GestureDetector(
                onVerticalDragEnd: widget.phone
                    ? (details) {
                        if ((details.primaryVelocity ?? 0) > 300) close();
                      }
                    : null,
                child: Material(
                    color: colors.surface,
                    clipBehavior: Clip.antiAlias,
                    borderRadius: BorderRadius.vertical(
                        top: const Radius.circular(28),
                        bottom: Radius.circular(widget.phone ? 0 : 28)),
                    child: SizedBox(
                        height: math.min(
                            705,
                            math.max(
                                160,
                                MediaQuery.sizeOf(context).height -
                                    MediaQuery.viewInsetsOf(context).bottom -
                                    (widget.phone ? 72 : 48))),
                        child: Column(children: [
                          if (widget.phone)
                            Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: Container(
                                    width: 40,
                                    height: 4,
                                    decoration: BoxDecoration(
                                        color: colors.outlineVariant,
                                        borderRadius:
                                            BorderRadius.circular(4)))),
                          Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(24, 16, 12, 12),
                              child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                        child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                          Text(
                                              'Batch ${widget.batchNumber} quantities',
                                              style: TextStyle(
                                                  fontSize:
                                                      widget.phone ? 22 : 24,
                                                  fontWeight: FontWeight.w600)),
                                          const SizedBox(height: 6),
                                          Text(
                                              widget.phone
                                                  ? "Quantities can't go over what's remaining."
                                                  : "Choose how many of each item go into this batch. Quantities can't go over what's remaining.",
                                              style: TextStyle(
                                                  fontSize:
                                                      widget.phone ? 13 : 14,
                                                  color:
                                                      colors.onSurfaceVariant))
                                        ])),
                                    IconButton(
                                        tooltip: 'Close',
                                        onPressed: busy ? null : close,
                                        icon: const Icon(Icons.close))
                                  ])),
                          Expanded(
                              child: ListView(
                                  padding: EdgeInsets.symmetric(
                                      horizontal: widget.phone ? 16 : 24),
                                  children: [
                                for (final key in controllers.keys) ...[
                                  if (key == controllers.keys.first ||
                                      key == 'upper_aligners' ||
                                      key == 'retainers')
                                    Padding(
                                        padding: const EdgeInsets.only(
                                            top: 12, bottom: 8),
                                        child: Text(
                                            key.contains('template')
                                                ? 'TEMPLATES'
                                                : key == 'retainers'
                                                    ? 'RETAINERS'
                                                    : 'ALIGNERS',
                                            style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                letterSpacing: .72,
                                                color:
                                                    colors.onSurfaceVariant))),
                                  QuantityRow(
                                      focusNode: fields[key]!,
                                      autofocus: key == controllers.keys.first,
                                      last: key == controllers.keys.last,
                                      onNext: () {
                                        final keys = controllers.keys.toList();
                                        final index = keys.indexOf(key);
                                        if (index + 1 < keys.length) {
                                          fields[keys[index + 1]]!
                                              .requestFocus();
                                        }
                                      },
                                      label: labels[key]!,
                                      count: values[key]!,
                                      available:
                                          widget.available[key] as int? ?? 0,
                                      range: alignerRange(
                                          key, values[key], widget.allocated),
                                      controller: controllers[key]!,
                                      phone: widget.phone,
                                      enabled: !busy,
                                      onChanged: () =>
                                          setState(() => error = null),
                                      onSubmit: submit),
                                  const SizedBox(height: 8)
                                ]
                              ])),
                          Container(
                              padding:
                                  const EdgeInsets.fromLTRB(16, 12, 16, 16),
                              decoration: BoxDecoration(
                                  border: Border(
                                      top: BorderSide(
                                          color: colors.outlineVariant))),
                              child: SafeArea(
                                  top: false,
                                  child: widget.phone
                                      ? Column(children: [
                                          statusView,
                                          const SizedBox(height: 8),
                                          primary,
                                          cancel
                                        ])
                                      : Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                              statusView,
                                              const SizedBox(height: 8),
                                              Row(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment.end,
                                                  children: [
                                                    cancel,
                                                    const SizedBox(width: 12),
                                                    Flexible(child: primary)
                                                  ])
                                            ])))
                        ]))))));
  }
}

class QuantityRow extends StatelessWidget {
  const QuantityRow(
      {super.key,
      required this.label,
      required this.count,
      required this.available,
      required this.controller,
      required this.phone,
      required this.enabled,
      required this.onChanged,
      required this.onSubmit,
      required this.focusNode,
      required this.autofocus,
      required this.last,
      required this.onNext,
      this.range});
  final FocusNode focusNode;
  final bool autofocus, last;
  final VoidCallback onNext;
  final String label;
  final int count, available;
  final String? range;
  final TextEditingController controller;
  final bool phone, enabled;
  final VoidCallback onChanged, onSubmit;
  void change(int value) {
    controller.text = '$value';
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final over = count > available;
    final meta = over
        ? 'Exceeds by ${count - available} · $available available'
        : '${range == null ? '' : '$range · '}Remaining ${math.max(0, available - count)}';
    final stepper = Semantics(
        label: '$label quantity',
        value: '$count',
        increasedValue: '${count + 1}',
        decreasedValue: '${count - 1}',
        onIncrease: enabled && count < available && count < 99
            ? () => change(count + 1)
            : null,
        onDecrease: enabled && count > 0 ? () => change(count - 1) : null,
        child: Focus(child: Builder(builder: (context) {
          final focused = Focus.of(context).hasFocus;
          return Container(
              decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: focused
                      ? [
                          BoxShadow(
                              color: colors.primary.withValues(alpha: .28),
                              spreadRadius: 3)
                        ]
                      : [],
                  border: Border.all(
                      color: over ? colors.error : colors.outline, width: 1.5)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(
                    tooltip: 'Decrease $label',
                    onPressed:
                        enabled && count > 0 ? () => change(count - 1) : null,
                    icon: const Icon(Icons.remove, size: 18)),
                SizedBox(
                    width: phone ? 44 : 52,
                    child: TextFormField(
                        focusNode: focusNode,
                        autofocus: autofocus,
                        textInputAction: phone
                            ? (last
                                ? TextInputAction.done
                                : TextInputAction.next)
                            : TextInputAction.done,
                        controller: controller,
                        enabled: enabled,
                        textAlign: TextAlign.center,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(2)
                        ],
                        decoration: InputDecoration.collapsed(hintText: '')
                            .copyWith(semanticCounterText: '$label quantity'),
                        style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: over
                                ? colors.error
                                : count == 0
                                    ? colors.onSurfaceVariant
                                    : colors.onSurface),
                        onChanged: (_) => onChanged(),
                        onFieldSubmitted: (_) {
                          if (!phone) {
                            onSubmit();
                          } else if (last) {
                            focusNode.unfocus();
                          } else {
                            onNext();
                          }
                        })),
                IconButton(
                    tooltip: 'Increase $label',
                    onPressed: enabled && count < available && count < 99
                        ? () => change(count + 1)
                        : null,
                    icon: const Icon(Icons.add, size: 18))
              ]));
        })));
    final text =
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
      const SizedBox(height: 2),
      Text(meta,
          style: TextStyle(
              fontSize: 13,
              fontWeight: over ? FontWeight.w600 : FontWeight.w400,
              color: over ? colors.error : colors.onSurfaceVariant))
    ]);
    return Container(
        padding: EdgeInsets.fromLTRB(phone ? 14 : 16, 12, 12, 12),
        decoration: BoxDecoration(
            color: over ? colors.errorContainer : colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
                color: over ? colors.error : colors.surfaceContainerLow,
                width: 1.5)),
        child: LayoutBuilder(
            builder: (_, constraints) => constraints.maxWidth < 280 ||
                    MediaQuery.textScalerOf(context).scale(1) > 1.3
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                        text,
                        const SizedBox(height: 8),
                        Align(alignment: Alignment.centerRight, child: stepper)
                      ])
                : Row(children: [
                    Expanded(child: text),
                    const SizedBox(width: 12),
                    stepper
                  ])));
  }
}
