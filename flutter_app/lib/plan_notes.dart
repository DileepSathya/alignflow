import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'plan_note_format.dart';
import 'plan_clipboard.dart'
    if (dart.library.js_interop) 'plan_clipboard_web.dart';

bool canEditPlanReport(String role, int? userId, Map? assignedPlanner) =>
    role == 'admin' ||
    (role == 'planning' &&
        userId != null &&
        assignedPlanner?['id'] == userId);

String treatmentPlanNote({
  required String patient,
  required String doctor,
  required String clinic,
  required Map? quantities,
}) {
  int? count(String key) {
    final value = int.tryParse(quantities?[key]?.toString().trim() ?? '');
    return value != null && value >= 0 ? value : null;
  }

  final upper = count('upper_aligners');
  final lower = count('lower_aligners');
  final upperTemplates = count('upper_templates');
  final lowerTemplates = count('lower_templates');
  final templates = upperTemplates != null && lowerTemplates != null ? upperTemplates + lowerTemplates : count('templates');
  final retainers = count('retainers');
  final total =
      upper != null && lower != null && templates != null && retainers != null
          ? upper + lower + templates + retainers
          : null;

  return '''Dear Doctor,

Greetings from V-Clear Aligners. Please find attached the video and PDF of the treatment plan for aligner fabrication.

Client name: $patient
Doctor: $doctor
Clinic name: $clinic
Requirement:

ALIGNERS
Upper aligners: ${upper ?? ''}    Upper templates: ${upperTemplates ?? ''}
Lower aligners: ${lower ?? ''}    Lower templates: ${lowerTemplates ?? ''}
Retainers are mandatory after the final aligner stage.

TOTAL TRAYS
Upper aligners: ${upper ?? ''} + Lower aligners: ${lower ?? ''} + Templates: ${templates ?? ''} + Retainers: ${retainers ?? ''}
Total trays: ${total ?? ''}

TREATMENT DURATION
Upper arch:
Lower arch:

Clinical notes:
Planned extractions:
If the approved plan includes extractions, an intraoral rescan is required after extraction. The number of aligners may vary after the rescan.
Please provide an OPG for evaluation before proceeding. The plan and attachments may vary after OPG review.
Corrections not possible:
IPR details (arch and status):
Need for refinements based on severity of malocclusion:

Production notes:
Your confirmation by email is mandatory before we start aligner fabrication.
A complete set of aligners and retainers shall be preserved for one year after treatment for evaluation.
If required, a permanent retainer should be given after the use of clear retainers. We are not responsible if relapse occurs after completion of treatment.
In case of a high frenal attachment or the presence of any habit, please evaluate clinically and manage as needed.
Some cases may have aligner seating issues in the third molar region. The clinician should adapt the aligner if required.
If discomfort persists in the third molar region, extraction of the third molars is advised as they may supraerupt if relieved in the aligner, which may cause an open bite.

Refinement aligners will be charged extra.

Please review the video and PDF and let us know if any changes are required. If you approve the plan, please reply to this email.

Thanks and regards,
V-Clear Aligners Pvt Ltd
Plot No. 232, lane beside Centro
Near South India Shopping Mall, Madinaguda
Hyderabad - 500049
Phone: 9866300700
Email: info@vclearaligners.com
www.vclearaligners.com

Disclaimer: The information transmitted, including attachments, is intended only for the person(s) or entity to which it is addressed and may contain confidential and/or privileged material. Any review, re-transmission, dissemination, or other use of, or taking of any action in reliance upon this information by persons or entities other than the intended recipient is strictly prohibited. If you received this in error, please contact the sender and destroy any copies of this information.

Go Green: Save paper, save trees, save the planet. Please print only when necessary.''';
}

class PlanNotesDialog extends StatefulWidget {
  const PlanNotesDialog({
    super.key,
    required this.initialText,
    this.version,
    this.download = false,
    this.editable = true,
  });
  final String initialText;
  final int? version;
  final bool download;
  final bool editable;

  @override
  State<PlanNotesDialog> createState() => _PlanNotesDialogState();
}

class _PlanNotesDialogState extends State<PlanNotesDialog> {
  late final controller = PlanNoteController(text: widget.initialText);
  String? status;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> copy() async {
    try {
      await copyPlanNote(controller.text, planNoteHtml(controller.text));
      if (mounted) setState(() => status = 'Copied to clipboard.');
    } on Exception {
      if (mounted) {
        setState(() => status =
            'Formatted copy failed. Allow clipboard access and try again.');
      }
    }
  }

  Future<void> download() async {
    try {
      final path = await FilePicker.saveFile(
        fileName:
            'plan-report${widget.version == null ? '' : '-v${widget.version}'}.txt',
        bytes: Uint8List.fromList(utf8.encode(controller.text)),
      );
      if (mounted && path != null) {
        setState(() => status = 'Report downloaded.');
      }
    } on Exception {
      if (mounted) setState(() => status = 'Download failed. Please try again.');
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: Text(widget.version == null
            ? 'Reports'
            : 'Reports · V${widget.version}'),
        content: SizedBox(
          width: 680,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.editable
                  ? (widget.download
                      ? 'Complete the report below, then download it as a text file.'
                      : 'Complete the details below. After pasting into Gmail, attach the plan video and PDF.')
                  : 'Review the report below.'),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                readOnly: !widget.editable,
                minLines: 5,
                maxLines: 14,
                decoration: const InputDecoration(
                    labelText: 'Email body', border: OutlineInputBorder()),
                onChanged: (_) {
                  if (status != null) setState(() => status = null);
                },
              ),
              if (status != null)
                Semantics(liveRegion: true, child: Text(status!)),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close')),
          FilledButton.icon(
              onPressed: widget.download ? download : copy,
              icon: Icon(widget.download ? Icons.download : Icons.copy),
              label: Text(widget.download ? 'Download TXT' : 'Copy for Gmail')),
        ],
      );
}
