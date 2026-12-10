import 'package:alignflow/opportunity_photo_service.dart';
import 'package:cross_file/cross_file.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

final class PickedPhoto extends PlatformFile {
  PickedPhoto(int value)
      : xFile = XFile.fromData(Uint8List.fromList([value]), name: '$value.png');
  int reads = 0;
  @override
  final XFile xFile;
  @override
  String get name => xFile.name;
  @override
  Uri get uri => Uri.parse('memory:$name');
  @override
  int? lengthSync() => 1;
  @override
  Future<int?> length() async => 1;
  @override
  Future<Uint8List> readAsBytes() {
    reads++;
    return xFile.readAsBytes();
  }

  @override
  Stream<Uint8List> readAsByteStream() => Stream.fromFuture(readAsBytes());
}

class PhotoPicker extends FilePickerPlatform {
  List<PlatformFile> files = [];
  @override
  Future<List<PlatformFile>> pickFiles(
          {String? dialogTitle,
          String? initialDirectory,
          FileType type = FileType.any,
          List<String>? allowedExtensions,
          Function(FilePickerStatus)? onFileLoading,
          int compressionQuality = 0,
          AndroidOptions androidOptions = const AndroidOptions(),
          DarwinOptions darwinOptions = const DarwinOptions(),
          WindowsOptions windowsOptions = const WindowsOptions(),
          LinuxOptions linuxOptions = const LinuxOptions(),
          WebOptions webOptions = const WebOptions()}) async =>
      files;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late PhotoPicker picker;
  late FilePickerPlatform original;
  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    original = FilePickerPlatform.instance;
    picker = PhotoPicker();
    FilePickerPlatform.instance = picker;
  });
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    FilePickerPlatform.instance = original;
  });
  test('all selected photos are read without a single-file assumption',
      () async {
    picker.files = [PickedPhoto(1), PickedPhoto(2)];
    final selected = await OpportunityPhotoService.pickMany(remaining: 2);
    expect(selected.map((photo) => photo.bytes.single), [1, 2]);
  });
  test('over-capacity selection is rejected before reading any photos',
      () async {
    final files = [PickedPhoto(1), PickedPhoto(2), PickedPhoto(3)];
    picker.files = files;
    await expectLater(
        OpportunityPhotoService.pickMany(remaining: 2),
        throwsA(isA<PlatformException>()
            .having((e) => e.message, 'message', 'Only 2 files allowed.')));
    expect(files.every((file) => file.reads == 0), isTrue);
  });
  test('cancelling the picker returns an empty selection', () async {
    expect(await OpportunityPhotoService.pickMany(remaining: 4), isEmpty);
  });
}
