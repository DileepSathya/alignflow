import 'dart:js_interop';

@JS('copyVclearPlanNote')
external JSPromise<JSAny?> _copy(JSString text, JSString html);

Future<void> copyPlanNote(String text, String html) async {
  try {
    await _copy(text.toJS, html.toJS).toDart;
  } catch (error) {
    throw Exception('Clipboard write failed: $error');
  }
}
