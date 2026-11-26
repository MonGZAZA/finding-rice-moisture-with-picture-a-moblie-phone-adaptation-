import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:rice_segmentation/rice_segmentation.dart';
import 'segmentation_codec.dart';

class SegmentationException implements Exception {
  final String message;
  const SegmentationException(this.message);
  @override
  String toString() => message;
}

/// Keeps initialization and timed-out native calls from accumulating.
class SegmentationService {
  static final _instance = SegmentationService._();
  factory SegmentationService() => _instance;
  SegmentationService._();

  @visibleForTesting
  SegmentationService.testing({
    this.loadTimeout = const Duration(seconds: 30),
    this.inferenceTimeout = const Duration(seconds: 30),
  });

  static const asset = 'assets/models/deeplabv3_singlechan.ptl';
  static const modelSha256 =
      '70c75f0b846d45f1f91ec18c31b7c8e32e24282f92831fb430cb986c5729aeb4';
  static const modelBytes = 158346933;
  Duration loadTimeout = const Duration(seconds: 30);
  Duration inferenceTimeout = const Duration(seconds: 30);
  Future<void>? _initialization;
  Future<Map<Object?, Object?>>? _pendingPrediction;
  bool _ready = false;

  bool get isReady => _ready;
  bool get isProcessing => _pendingPrediction != null;

  Future<void> init() {
    if (_ready) return Future.value();
    if (_initialization != null) return _initialization!;
    final future = RiceSegmentation.initialize(
      asset,
      modelSha256,
      modelBytes,
    ).then((_) {
      _ready = true;
    });
    _initialization = future;
    // Future.timeout cannot cancel native work. Preserve its actual lifetime.
    unawaited(
      future.then<void>(
        (_) {},
        onError: (Object error, StackTrace stack) {
          if (identical(_initialization, future)) _initialization = null;
          debugPrint('[Segmentation] Initialization failed: $error\n$stack');
        },
      ),
    );
    return future;
  }

  Future<Uint8List> segmentBytes(Uint8List bytes) async {
    try {
      await init().timeout(
        loadTimeout,
        onTimeout: () {
          throw const SegmentationException(
            'Rice detection is still starting. Please try again shortly.',
          );
        },
      );
      if (_pendingPrediction != null) {
        throw const SegmentationException(
          'Rice detection is still processing. Please wait and try again.',
        );
      }
      final tensor = await compute(SegmentationCodec.prepare, bytes);
      if (_pendingPrediction != null) {
        throw const SegmentationException(
          'Rice detection is still processing. Please wait and try again.',
        );
      }
      final prediction = RiceSegmentation.predict(tensor);
      _pendingPrediction = prediction;
      void release() {
        if (identical(_pendingPrediction, prediction)) {
          _pendingPrediction = null;
        }
      }

      unawaited(
        prediction.then<void>(
          (_) {
            release();
          },
          onError: (Object _, StackTrace __) {
            release();
          },
        ),
      );
      final output = await prediction.timeout(
        inferenceTimeout,
        onTimeout: () {
          throw const SegmentationException(
            'Rice detection took too long. Please wait before trying again.',
          );
        },
      );
      return await compute(SegmentationCodec.decode, output);
    } catch (error, stack) {
      debugPrint('[Segmentation] Analysis failed: $error\n$stack');
      if (error is SegmentationException) rethrow;
      throw const SegmentationException(
        'Rice detection is unavailable. Restart the app and try again.',
      );
    }
  }
}
