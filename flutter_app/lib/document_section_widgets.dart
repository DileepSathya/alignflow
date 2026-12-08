import 'package:desktop_drop/desktop_drop.dart';
import 'package:cross_file/cross_file.dart';
import 'package:flutter/material.dart';

abstract final class SectionTokens {
  static const primary = Color(0xFF00767C),
      ink = Color(0xFF1B2A5A),
      muted = Color(0xFF5B6B72),
      border = Color(0xFFDFE5E7),
      tint = Color(0xFFE6F2F2);
  static ThemeData theme(BuildContext context) => Theme.of(context).copyWith(
        textTheme: Theme.of(context)
            .textTheme
            .apply(fontFamily: 'Inter', bodyColor: ink, displayColor: ink),
        colorScheme: Theme.of(context)
            .colorScheme
            .copyWith(primary: primary, surface: Colors.white, onSurface: ink),
        outlinedButtonTheme: OutlinedButtonThemeData(
            style: OutlinedButton.styleFrom(
                foregroundColor: primary,
                side: const BorderSide(color: primary),
                shape: const StadiumBorder(),
                minimumSize: const Size(44, 48))),
        filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(
                backgroundColor: primary,
                shape: const StadiumBorder(),
                minimumSize: const Size(44, 48))),
      );
}

class SectionLayout extends InheritedWidget {
  const SectionLayout({super.key, required this.phone, required super.child});
  final bool phone;
  static bool? phoneOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SectionLayout>()?.phone;
  @override
  bool updateShouldNotify(SectionLayout oldWidget) => phone != oldWidget.phone;
}

class VersionChip extends StatelessWidget {
  const VersionChip(
      {super.key,
      required this.versions,
      required this.selected,
      required this.latest,
      this.onChanged});
  final List<int> versions;
  final int selected, latest;
  final ValueChanged<int>? onChanged;
  @override
  Widget build(BuildContext context) => PopupMenuButton<int>(
        enabled: onChanged != null && versions.isNotEmpty,
        onSelected: onChanged,
        tooltip: 'Select version',
        itemBuilder: (_) => versions.reversed
            .map((v) => PopupMenuItem(
                value: v, child: Text('V$v${v == latest ? ' Latest' : ''}')))
            .toList(),
        child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: SectionTokens.tint,
                borderRadius: BorderRadius.circular(12)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(selected > 0
                  ? 'V$selected${selected == latest ? ' Latest' : ''}'
                  : 'No version'),
              const Icon(Icons.expand_more, size: 20)
            ])),
      );
}

class DocumentSection extends StatelessWidget {
  const DocumentSection(
      {super.key,
      required this.title,
      required this.latestVersion,
      required this.collapsed,
      required this.onToggle,
      required this.child});
  final String title;
  final int latestVersion;
  final bool collapsed;
  final VoidCallback onToggle;
  final Widget child;
  @override
  Widget build(BuildContext context) => Theme(
        data: SectionTokens.theme(context),
        child: DefaultTextStyle.merge(
          style: const TextStyle(
              fontFamily: 'Inter', fontSize: 14, color: SectionTokens.ink),
          child: LayoutBuilder(
              builder: (context, constraints) => Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Semantics(
                        button: true,
                        expanded: !collapsed,
                        label: '${collapsed ? 'Expand' : 'Collapse'} $title',
                        child: InkWell(
                            onTap: onToggle,
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Row(children: [
                                Icon(
                                    title == 'Plan'
                                        ? Icons.description_outlined
                                        : Icons.document_scanner_outlined,
                                    size: 20,
                                    color: const Color(0xFF1B3A6B)),
                                const SizedBox(width: 12),
                                Expanded(
                                    child: Row(children: [
                                  Flexible(
                                      child: Text(title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.bold,
                                              color: Color(0xFF1B3A6B)))),
                                  const SizedBox(width: 8),
                                  Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 7, vertical: 2),
                                      decoration: BoxDecoration(
                                          color: SectionTokens.tint,
                                          borderRadius:
                                              BorderRadius.circular(24)),
                                      child: Text(latestVersion > 0 ? 'Latest: V$latestVersion' : 'No version',
                                          style: const TextStyle(
                                              fontSize: 12,
                                              color: SectionTokens.primary))),
                                ])),
                                Icon(
                                    collapsed
                                        ? Icons.keyboard_arrow_down
                                        : Icons.keyboard_arrow_up,
                                    size: 24),
                              ]),
                            )),
                      ),
                      if (!collapsed) ...[
                        const Divider(height: 1),
                        Padding(
                            padding: EdgeInsets.all(
                                constraints.maxWidth < 720 ? 16 : 24),
                            child: SectionLayout(
                                phone: constraints.maxWidth < 720,
                                child: child)),
                      ],
                    ],
                  )),
        ),
      );
}

class FileCard extends StatelessWidget {
  const FileCard(
      {super.key,
      required this.name,
      required this.meta,
      required this.icon,
      required this.actions});
  final String name, meta;
  final IconData icon;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) => Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          border: Border.all(color: SectionTokens.border),
          borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
                color: SectionTokens.tint,
                borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, color: SectionTokens.primary, size: 20)),
        const SizedBox(width: 12),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style:
                  const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          Text(meta,
              style: const TextStyle(fontSize: 13, color: SectionTokens.muted))
        ])),
        ...actions,
      ]));
}

class UploadDropArea extends StatelessWidget {
  const UploadDropArea(
      {super.key,
      required this.title,
      required this.subtitle,
      required this.buttons,
      this.onDrop});
  final String title, subtitle;
  final List<Widget> buttons;
  final ValueChanged<List<XFile>>? onDrop;
  @override
  Widget build(BuildContext context) => DropTarget(
      enable: onDrop != null,
      onDragDone: (details) => onDrop?.call(details.files),
      child: CustomPaint(
          foregroundPainter: _DashedBorder(),
          child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                  color: const Color(0xFFF6FAFA),
                  borderRadius: BorderRadius.circular(12)),
              child: LayoutBuilder(builder: (context, c) {
                final label = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text(subtitle,
                          style: const TextStyle(
                              color: SectionTokens.muted, fontSize: 13))
                    ]);
                if (SectionLayout.phoneOf(context) ?? c.maxWidth < 640) {
                  return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        label,
                        const SizedBox(height: 16),
                        for (final button in buttons)
                          Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: button)
                      ]);
                }
                return Row(children: [
                  Expanded(child: label),
                  const SizedBox(width: 12),
                  ...buttons.map((b) => Padding(
                      padding: const EdgeInsets.only(left: 8), child: b))
                ]);
              }))));
}

class _DashedBorder extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
          Offset.zero & size, const Radius.circular(12)));
    final paint = Paint()
      ..color = const Color(0xFF9BB8BB)
      ..style = PaintingStyle.stroke;
    for (final metric in path.computeMetrics()) {
      for (double d = 0; d < metric.length; d += 7) {
        canvas.drawPath(metric.extractPath(d, d + 4), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
