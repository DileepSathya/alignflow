import 'package:flutter/services.dart';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:alignflow/document_section_widgets.dart';
import 'package:alignflow/plan_counts.dart';

void main() {
  setUpAll(() async {
    final font = FontLoader('Inter')
      ..addFont(rootBundle.load('assets/fonts/Inter.ttf'));
    await font.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });
  for (final width in [390.0, 880.0]) {
    for (final scan in [true, false]) {
      testWidgets('Artboard ${scan ? 'scan' : 'plan'} $width', (tester) async {
        tester.view.physicalSize = Size(width, scan ? 500 : 1450);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final key = GlobalKey();
        await tester.pumpWidget(MaterialApp(
            home: Scaffold(
                backgroundColor: const Color(0xFFF1F5F5),
                body: RepaintBoundary(
                    key: key,
                    child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: DocumentSection(
                            title: scan ? 'Scan documents' : 'Plan',
                            count: scan ? 1 : 2,
                            collapsed: false,
                            onToggle: () {},
                            child: Builder(builder: (context) {
                              final phone = SectionLayout.phoneOf(context)!;
                              final create = OutlinedButton.icon(
                                  onPressed: () {},
                                  icon: const Icon(Icons.add),
                                  label: Text(phone
                                      ? 'New version'
                                      : 'Create new version'));
                              final notes = OutlinedButton.icon(
                                  onPressed: () {},
                                  icon: const Icon(Icons.edit_note),
                                  label: const Text('Prefilled notes'));
                              return Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Row(children: [
                                      VersionChip(
                                          versions: const [1],
                                          selected: 1,
                                          latest: 1,
                                          onChanged: (_) {}),
                                      const Spacer(),
                                      if (!scan && !phone) ...[
                                        notes,
                                        const SizedBox(width: 12)
                                      ],
                                      create
                                    ]),
                                    if (!scan && phone) ...[
                                      const SizedBox(height: 12),
                                      notes
                                    ],
                                    const SizedBox(height: 20),
                                    if (!scan)
                                      PlanCounts(
                                          quantities: const {
                                            'upper_templates': 1,
                                            'lower_templates': 1,
                                            'upper_aligners': 12,
                                            'lower_aligners': 12,
                                            'retainers': 1
                                          },
                                          editable: true,
                                          busy: false,
                                          onChanged: (_) {}),
                                    if (!scan) const Text('ATTACHMENTS (2)'),
                                    FileCard(
                                        name:
                                            'Screenshot 2026-12-08 120230.png',
                                        meta:
                                            'Image · Uploaded by Admin (admin)',
                                        icon: Icons.image_outlined,
                                        actions: [
                                          if (phone)
                                            const IconButton(
                                                onPressed: null,
                                                icon: Icon(Icons.more_vert))
                                          else
                                            const IconButton(
                                                onPressed: null,
                                                icon: Icon(
                                                    Icons.visibility_outlined))
                                        ]),
                                    if (!scan)
                                      const FileCard(
                                          name:
                                              'ChatGPT 2026-11-24 17-08-43.mp4',
                                          meta:
                                              'Video · Uploaded by Admin (admin)',
                                          icon: Icons.videocam_outlined,
                                          actions: [
                                            IconButton(
                                                onPressed: null,
                                                icon: Icon(Icons.play_arrow))
                                          ]),
                                    UploadDropArea(
                                        title: scan
                                            ? 'Add scans'
                                            : 'Add to this plan',
                                        subtitle: 'Choose a file type',
                                        buttons: [
                                          FilledButton(
                                              onPressed: () {},
                                              child: const Text(
                                                  'Upload documents')),
                                          if (!scan)
                                            OutlinedButton(
                                                onPressed: () {},
                                                child:
                                                    const Text('Upload video'))
                                        ]),
                                  ]);
                            })))))));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        if (const bool.fromEnvironment('CAPTURE')) {
          await tester.runAsync(() async {
            final boundary =
                key.currentContext!.findRenderObject() as RenderRepaintBoundary;
            final image = await boundary.toImage();
            final bytes =
                await image.toByteData(format: ui.ImageByteFormat.png);
            await Directory('../.local/scan-plan-review')
                .create(recursive: true);
            await File(
                    '../.local/scan-plan-review/${scan ? 'scan' : 'plan'}-${width.toInt()}.png')
                .writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }
      });
    }
  }
}
