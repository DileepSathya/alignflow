import 'package:flutter/services.dart';

Future<void> copyPlanNote(String text, String html) =>
    const MethodChannel('alignflow/plan_notes')
        .invokeMethod<void>('copy', {'text': text, 'html': html});
