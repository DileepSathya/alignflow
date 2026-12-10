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

  static String capacityMessage(int remaining) =>
      'Only $remaining ${remaining == 1 ? 'file' : 'files'} allowed.';

  static void validateCount(int count, int remaining) {
    if (count > remaining) {
      throw PlatformException(
          code: 'capacity', message: capacityMessage(remaining));
    }
  }

  static Future<OpportunityPhoto?> pick() async {
    final photos = await pickMany(remaining: 1);
    return photos.isEmpty ? null : photos.first;
  }

  static Future<List<OpportunityPhoto>> pickMany(
      {required int remaining}) async {
    if (remaining <= 0) {
      throw PlatformException(code: 'capacity', message: capacityMessage(0));
    }
    if (android) {
      final result = await _channel.invokeMapMethod<String, dynamic>('capture');
      if (result == null) return [];
      return [
        OpportunityPhoto(result['bytes'] as Uint8List, {
          'latitude': result['latitude'],
          'longitude': result['longitude'],
          'captured_at': DateTime.fromMillisecondsSinceEpoch(
                  result['captured_at'] as int,
                  isUtc: true)
              .toIso8601String(),
        })
      ];
    }
    final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['jpg', 'jpeg', 'png', 'webp']);
    // Reject the whole selection before reading or uploading any file.
    validateCount(result.length, remaining);
    final photos = <OpportunityPhoto>[];
    for (final file in result) {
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
      photos.add(OpportunityPhoto(bytes));
    }
    return photos;
  }

  static Future<void> settings(String code) => _channel.invokeMethod<void>(
      code == 'gps_disabled' ? 'locationSettings' : 'appSettings');
}
