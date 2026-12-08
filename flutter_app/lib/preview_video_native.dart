import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

class PreviewVideoSource {
  PreviewVideoSource(this.bytes, this.name);
  final Uint8List bytes;
  final String name;
  Directory? directory;
  Future<VideoPlayerController> controller() async {
    directory =
        await (await getTemporaryDirectory()).createTemp('plan-preview-');
    final file = File('${directory!.path}/video.${name.split('.').last}');
    await file.writeAsBytes(bytes, flush: true);
    return VideoPlayerController.file(file);
  }

  Future<void> dispose() async {
    await directory?.delete(recursive: true);
  }
}
