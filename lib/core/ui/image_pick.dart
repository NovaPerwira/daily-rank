import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

/// image_picker wrapper: gallery + camera, returning JPEG bytes scaled to [maxWidth].
class AppImagePicker {
  AppImagePicker._();

  static final ImagePicker _picker = ImagePicker();

  /// Camera capture exists on phones; desktop and web fall back to the gallery/file chooser.
  static bool get cameraSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static Future<Uint8List?> pick(
    ImageSource source, {
    int maxWidth = 1920,
    int quality = 85,
  }) async {
    final f = await _picker.pickImage(
      source: source,
      maxWidth: maxWidth.toDouble(),
      imageQuality: quality,
    );
    if (f == null) return null;
    return f.readAsBytes();
  }

  static Future<Uint8List?> gallery({int maxWidth = 1920, int quality = 85}) =>
      pick(ImageSource.gallery, maxWidth: maxWidth, quality: quality);

  static Future<Uint8List?> camera({int maxWidth = 1920, int quality = 85}) =>
      pick(ImageSource.camera, maxWidth: maxWidth, quality: quality);
}
