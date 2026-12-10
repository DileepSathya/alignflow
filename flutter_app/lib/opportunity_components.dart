import 'package:flutter/material.dart';
import 'opportunity_theme.dart';

class OpportunityStatus extends StatelessWidget {
  const OpportunityStatus(this.client, {super.key, this.large = false});
  final bool client;
  final bool large;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<OpportunityColors>() ??
        const OpportunityColors();
    final color =
        client ? colors.clientForeground : colors.opportunityForeground;
    return Container(
        padding: EdgeInsets.symmetric(
            horizontal: large ? 12 : 10, vertical: large ? 6 : 4),
        decoration: BoxDecoration(
            color:
                client ? colors.clientBackground : colors.opportunityBackground,
            borderRadius: BorderRadius.circular(999)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Text(client ? 'Client' : 'Opportunity',
              style: TextStyle(
                  fontSize: large ? 13 : 12,
                  fontWeight: FontWeight.w600,
                  color: color)),
        ]));
  }
}

class DetailSection extends StatelessWidget {
  const DetailSection(
      {super.key,
      required this.title,
      required this.child,
      this.trailing,
      this.counter,
      this.phone = false,
      this.flush = false});

  final String title;

  final Widget child;

  final Widget? trailing;

  final String? counter;

  final bool phone, flush;

  @override
  Widget build(BuildContext context) {
    final padding = phone ? 16.0 : 24.0;

    return Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: OpportunityTheme.outline),
            borderRadius: BorderRadius.circular(14)),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
              padding: EdgeInsets.all(padding),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(children: [
                      Expanded(
                          child: Wrap(
                              spacing: 10,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                            Semantics(
                                header: true,
                                child: Text(title,
                                    style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600))),
                            if (counter != null)
                              Text(counter!,
                                  style: const TextStyle(
                                      fontSize: 13,
                                      color: OpportunityTheme.secondary)),
                          ])),
                      if (!phone && trailing != null) trailing!
                    ]),
                    if (phone && trailing != null) ...[
                      const SizedBox(height: 12),
                      trailing!
                    ],
                    if (!flush) ...[const SizedBox(height: 20), child],
                  ])),
          if (flush) child,
        ]));
  }
}

class LabelValue extends StatelessWidget {
  const LabelValue(
      {super.key, required this.label, required this.value, this.onTap});

  final String label, value;

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content =
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label,
          style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: OpportunityTheme.secondary)),
      const SizedBox(height: 4),
      Text(value,
          style: TextStyle(
              fontSize: 14,
              color: onTap == null
                  ? OpportunityTheme.ink
                  : OpportunityTheme.primary)),
    ]);
    return onTap == null
        ? content
        : Semantics(
            link: true,
            child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(4),
                child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 44),
                    child: content)));
  }
}

class NoteTile extends StatelessWidget {
  const NoteTile(
      {super.key,
      required this.text,
      required this.metadata,
      this.phone = false});

  final String text, metadata;

  final bool phone;

  @override
  Widget build(BuildContext context) => Container(
      padding: EdgeInsets.symmetric(horizontal: phone ? 16 : 24, vertical: 16),
      decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: OpportunityTheme.outline))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(text, style: const TextStyle(fontSize: 14)),
        const SizedBox(height: 6),
        Text(metadata,
            style: const TextStyle(
                fontSize: 12, color: OpportunityTheme.secondary)),
      ]));
}
