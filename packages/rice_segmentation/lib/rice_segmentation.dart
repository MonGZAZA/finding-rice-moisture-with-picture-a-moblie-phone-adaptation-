import 'dart:typed_data';
import 'package:flutter/services.dart';

/// One native worker owns the Lite module; only tensor data crosses the channel.
class RiceSegmentation {
  static const channel = MethodChannel('moisturemate/rice_segmentation');

  static Future<void> initialize(String asset, String sha256, int bytes) async {
    await channel.invokeMethod<void>('initialize', {
      'asset': asset,
      'sha256': sha256,
      'bytes': bytes,
    });
  }

  static Future<Map<Object?, Object?>> predict(Float32List data) async {
    final output = await channel.invokeMapMethod<Object?, Object?>('predict', {
      'data': data,
    });
    if (output == null) throw const FormatException('Missing native output');
    return output;
  }
}
