// lib/services/segmentation_service.dart

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:pytorch_mobile/enums/dtype.dart';
import 'package:pytorch_mobile/model.dart';
import 'package:pytorch_mobile/pytorch_mobile.dart';

const int _segSize = 256;
const List<double> _imagenetMean = [0.485, 0.456, 0.406];
const List<double> _imagenetStd = [0.229, 0.224, 0.225];

/// Decodes [imageBytes], resizes to 256x256, and returns a CHW float32 tensor with ImageNet normalization.
Float32List _preprocessIsolate(Uint8List imageBytes) {
  final decoded = img.decodeImage(imageBytes);
  if (decoded == null) {
    throw StateError('Cannot decode image for segmentation');
  }
  final resized = (decoded.width == _segSize && decoded.height == _segSize)
      ? decoded
      : img.copyResize(
          decoded,
          width: _segSize,
          height: _segSize,
          interpolation: img.Interpolation.linear,
        );

  final planeSize = _segSize * _segSize;
  final input = Float32List(3 * planeSize);
  for (int y = 0; y < _segSize; y++) {
    final rowOffset = y * _segSize;
    for (int x = 0; x < _segSize; x++) {
      final px = resized.getPixel(x, y);
      final idx = rowOffset + x;
      input[idx] = (px.r / 255.0 - _imagenetMean[0]) / _imagenetStd[0];
      input[planeSize + idx] =
          (px.g / 255.0 - _imagenetMean[1]) / _imagenetStd[1];
      input[2 * planeSize + idx] =
          (px.b / 255.0 - _imagenetMean[2]) / _imagenetStd[2];
    }
  }
  return input;
}

/// Applies sigmoid to raw DeepLabV3 logits and packs a 256x256 grayscale byte mask (0..255).
Uint8List _postprocessIsolate(List<double> raw) {
  final count = math.min(raw.length, _segSize * _segSize);
  final mask = Uint8List(_segSize * _segSize);
  for (int i = 0; i < count; i++) {
    final p = 1.0 / (1.0 + math.exp(-raw[i]));
    mask[i] = (p * 255.0).clamp(0, 255).toInt();
  }
  return mask;
}

class SegmentationService {
  static final SegmentationService _instance = SegmentationService._();
  factory SegmentationService() => _instance;
  SegmentationService._();

  Model? _model;
  Future<void>? _initFuture;
  bool _isLoaded = false;

  bool get isReady => _isLoaded;

  /// Idempotently loads the DeepLabV3 PyTorch Mobile model without duplicate work.
  Future<void> init() {
    if (_isLoaded && _model != null) {
      return Future.value();
    }
    _initFuture ??= _loadModel().catchError((Object e, StackTrace st) {
      _initFuture = null;
      debugPrint('[Segmentation] Model load failed: $e\n$st');
      throw e;
    });
    return _initFuture!;
  }

  Future<void> _loadModel() async {
    _model = await PyTorchMobile.loadModel(
      'assets/models/deeplabv3_singlechan.ptl',
    ).timeout(const Duration(seconds: 8));
    _isLoaded = true;
    debugPrint('[Segmentation] Model loaded');
  }

  /// Runs DeepLabV3 segmentation on [imageBytes], returning a 256x256 mask (0..255)
  /// or `null` if model loading or inference fails/times out.
  Future<Uint8List?> segmentBytes(Uint8List imageBytes) async {
    try {
      await init().timeout(const Duration(seconds: 5));
      final model = _model;
      if (model == null) {
        return null;
      }

      final Float32List tensor = await compute(_preprocessIsolate, imageBytes);
      final raw = await model
          .getPrediction(
            tensor.toList(),
            [1, 3, _segSize, _segSize],
            DType.float32,
          )
          .timeout(const Duration(seconds: 5));
      if (raw == null || raw.isEmpty) {
        return null;
      }

      final logits = raw.map((e) => (e as num).toDouble()).toList(growable: false);
      final mask = await compute(_postprocessIsolate, logits);
      debugPrint('[Segmentation] Mask generated (${_segSize}x$_segSize)');
      return mask;
    } catch (e, st) {
      debugPrint('[Segmentation] Inference failed, falling back: $e\n$st');
      return null;
    }
  }
}
