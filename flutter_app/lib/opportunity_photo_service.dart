import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class OpportunityPhoto {
  const OpportunityPhoto(this.bytes, [this.capture]);
  final Uint8List bytes;
  final Map<String, dynamic>? capture;
}

class OpportunityPhotoService {
  static const _channel = MethodChannel('alignflow/opportunity_camera');
  static bool get android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<OpportunityPhoto?> pick() async {
    if (android) {
      final result = await _channel.invokeMapMethod<String, dynamic>('capture');
      if (result == null) return null;
      return OpportunityPhoto(result['bytes'] as Uint8List, {
        'latitude': result['latitude'],
        'longitude': result['longitude'],
        'captured_at': DateTime.fromMillisecondsSinceEpoch(
                result['captured_at'] as int,
                isUtc: true)
            .toIso8601String(),
      });
    }
    final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['jpg', 'jpeg', 'png', 'webp']);
    if (result.isEmpty) return null;
    final file = result.single;
    const limit = 12 * 1024 * 1024;
    if ((await file.length() ?? 0) > limit) {
      throw PlatformException(
          code: 'size', message: 'Each photo must be 12 MB or smaller.');
    }
    final bytes = await file.readAsBytes();
    if (bytes.length > limit) {
      throw PlatformException(
          code: 'size', message: 'Each photo must be 12 MB or smaller.');
    }
    return OpportunityPhoto(bytes);
  }

  static Future<void> settings(String code) => _channel.invokeMethod<void>(
      code == 'gps_disabled' ? 'locationSettings' : 'appSettings');
}
