// Private authenticated bytes are exposed only through a temporary browser blob.
// ignore_for_file: deprecated_member_use, avoid_web_libraries_in_flutter
import 'dart:html' as html;
import 'dart:typed_data';
import 'package:video_player/video_player.dart';

class PreviewVideoSource {
  PreviewVideoSource(Uint8List bytes, String name)
      : url = html.Url.createObjectUrlFromBlob(html.Blob(
            [bytes],
            name.toLowerCase().endsWith('.webm')
                ? 'video/webm'
                : name.toLowerCase().endsWith('.mov')
                    ? 'video/quicktime'
                    : 'video/mp4'));
  final String url;
  Future<VideoPlayerController> controller() async =>
      VideoPlayerController.networkUrl(Uri.parse(url));
  Future<void> dispose() async {
    html.Url.revokeObjectUrl(url);
  }
}
