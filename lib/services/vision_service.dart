// lib/services/vision_service.dart

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import 'segmentation_service.dart';
import 'segmentation_codec.dart';

/// Result returned by [VisionService.analyzeWithSegmentation].
class MoistureAnalysisResult {
  final double moisture;
  final double avgL;
  final double avgA;
  final double avgB;
  final File segmentedFile;
  final bool usedSegmentation;

  const MoistureAnalysisResult({
    required this.moisture,
    required this.avgL,
    required this.avgA,
    required this.avgB,
    required this.segmentedFile,
    required this.usedSegmentation,
  });
}

class _AnalyzeRequest {
  final Uint8List imageBytes;
  final Uint8List? mask256;
  final bool generatePreviewPng;
  final bool requireSegmentation;

  const _AnalyzeRequest({
    required this.imageBytes,
    required this.mask256,
    required this.generatePreviewPng,
    this.requireSegmentation = true,
  });
}

class _AnalyzeResponse {
  final double moisture;
  final double avgL;
  final double avgA;
  final double avgB;
  final bool usedSegmentation;
  final Uint8List? previewPngBytes;

  const _AnalyzeResponse({
    required this.moisture,
    required this.avgL,
    required this.avgA,
    required this.avgB,
    required this.usedSegmentation,
    required this.previewPngBytes,
  });
}

const int _maxAnalysisDimension = 512;
const int _maskSize = SegmentationCodec.size;
const int _maskThreshold = SegmentationCodec.foregroundThreshold;
const int _minForegroundPixels = 50;

// Simplified 3-feature CIELAB regression: y = c0 + cL*L + cA*a + cB*b
const double _c0 = 38.610;
const double _cL = -0.487;
const double _cA = -0.978;
const double _cB = 0.270;

bool _isGreenHsv(double h, double s, double v) =>
    h >= 25.0 && h <= 85.0 && s >= 0.2 && v >= 0.2;

List<double> _rgbToHsv(double r, double g, double b) {
  final rr = r / 255.0;
  final gg = g / 255.0;
  final bb = b / 255.0;
  final maxC = math.max(rr, math.max(gg, bb));
  final minC = math.min(rr, math.min(gg, bb));
  final d = maxC - minC;

  double h;
  if (d == 0.0) {
    h = 0.0;
  } else if (maxC == rr) {
    h = 60.0 * (((gg - bb) / d) % 6.0);
  } else if (maxC == gg) {
    h = 60.0 * (((bb - rr) / d) + 2.0);
  } else {
    h = 60.0 * (((rr - gg) / d) + 4.0);
  }
  if (h < 0.0) {
    h += 360.0;
  }
  final s = maxC == 0.0 ? 0.0 : d / maxC;
  return [h, s, maxC];
}

List<double> _rgbToLab(double r, double g, double b) {
  double linearize(double c) {
    final norm = c / 255.0;
    return norm > 0.04045
        ? math.pow((norm + 0.055) / 1.055, 2.4).toDouble()
        : norm / 12.92;
  }

  final lr = linearize(r);
  final lg = linearize(g);
  final lb = linearize(b);

  final x = (lr * 0.4124 + lg * 0.3576 + lb * 0.1805) / 0.95047;
  final y = lr * 0.2126 + lg * 0.7152 + lb * 0.0722;
  final z = (lr * 0.0193 + lg * 0.1192 + lb * 0.9505) / 1.08883;

  double f(double t) =>
      t > 0.008856
          ? math.pow(t, 1.0 / 3.0).toDouble()
          : (7.787 * t + 16.0 / 116.0);

  final fx = f(x);
  final fy = f(y);
  final fz = f(z);

  return [116.0 * fy - 16.0, 500.0 * (fx - fy), 200.0 * (fy - fz)];
}

_AnalyzeResponse _analyzeIsolate(_AnalyzeRequest req) {
  final decoded = img.decodeImage(req.imageBytes);
  if (decoded == null) {
    throw Exception('Cannot decode image');
  }

  final upright = img.bakeOrientation(decoded);
  final maxDim = math.max(upright.width, upright.height);
  final img.Image work;
  if (maxDim > _maxAnalysisDimension) {
    final scale = _maxAnalysisDimension / maxDim;
    work = img.copyResize(
      upright,
      width: math.max(1, (upright.width * scale).round()),
      height: math.max(1, (upright.height * scale).round()),
      interpolation: img.Interpolation.average,
    );
  } else {
    work = upright;
  }

  final w = work.width;
  final h = work.height;
  final mask = req.mask256;
  final hasValidMask = mask != null && mask.length == _maskSize * _maskSize;
  if (req.requireSegmentation && !hasValidMask) {
    throw const SegmentationException(
      'Rice detection returned an invalid mask. Please try again.',
    );
  }

  int fgPixels = 0;
  int fgGreenCount = 0;
  double fgSumL = 0.0, fgSumA = 0.0, fgSumB = 0.0;
  int minX = w, minY = h, maxX = -1, maxY = -1;

  int allGreenCount = 0;
  double allSumL = 0.0, allSumA = 0.0, allSumB = 0.0;

  for (int y = 0; y < h; y++) {
    final my = hasValidMask ? (y * _maskSize) ~/ h : 0;
    final maskRowOffset = my * _maskSize;
    for (int x = 0; x < w; x++) {
      final px = work.getPixel(x, y);
      final r = px.r.toDouble();
      final g = px.g.toDouble();
      final b = px.b.toDouble();

      bool isFg = false;
      if (hasValidMask) {
        final mx = (x * _maskSize) ~/ w;
        if (mask[maskRowOffset + mx] >= _maskThreshold) {
          isFg = true;
          fgPixels++;
          if (x < minX) minX = x;
          if (y < minY) minY = y;
          if (x > maxX) maxX = x;
          if (y > maxY) maxY = y;
        }
      }

      final hsv = _rgbToHsv(r, g, b);
      if (!_isGreenHsv(hsv[0], hsv[1], hsv[2])) {
        continue;
      }

      final lab = _rgbToLab(r, g, b);
      allSumL += lab[0];
      allSumA += lab[1];
      allSumB += lab[2];
      allGreenCount++;

      if (isFg) {
        fgSumL += lab[0];
        fgSumA += lab[1];
        fgSumB += lab[2];
        fgGreenCount++;
      }
    }
  }

  final useSeg =
      hasValidMask && fgPixels >= _minForegroundPixels && fgGreenCount > 0;
  if (req.requireSegmentation && !useSeg) {
    throw const SegmentationException(
      'Could not isolate enough usable rice grains. Move closer, use even lighting, and try again.',
    );
  }

  final int finalCount;
  final double sumL, sumA, sumB;
  if (useSeg) {
    finalCount = fgGreenCount;
    sumL = fgSumL;
    sumA = fgSumA;
    sumB = fgSumB;
  } else {
    if (allGreenCount == 0) {
      throw Exception('No green pixels found');
    }
    finalCount = allGreenCount;
    sumL = allSumL;
    sumA = allSumA;
    sumB = allSumB;
  }

  final avgL = sumL / finalCount;
  final avgA = sumA / finalCount;
  final avgB = sumB / finalCount;
  final moisture = _c0 + _cL * avgL + _cA * avgA + _cB * avgB;

  Uint8List? previewPngBytes;
  if (req.generatePreviewPng && useSeg && maxX >= minX && maxY >= minY) {
    final cropW = maxX - minX + 1;
    final cropH = maxY - minY + 1;
    final maskedCrop = img.Image(width: cropW, height: cropH);
    for (int y = minY; y <= maxY; y++) {
      final my = (y * _maskSize) ~/ h;
      final maskRowOffset = my * _maskSize;
      for (int x = minX; x <= maxX; x++) {
        final mx = (x * _maskSize) ~/ w;
        if (mask[maskRowOffset + mx] >= _maskThreshold) {
          final px = work.getPixel(x, y);
          maskedCrop.setPixelRgba(
            x - minX,
            y - minY,
            px.r.toInt(),
            px.g.toInt(),
            px.b.toInt(),
            255,
          );
        } else {
          maskedCrop.setPixelRgba(x - minX, y - minY, 0, 0, 0, 255);
        }
      }
    }
    previewPngBytes = Uint8List.fromList(img.encodePng(maskedCrop));
  }

  return _AnalyzeResponse(
    moisture: moisture,
    avgL: avgL,
    avgA: avgA,
    avgB: avgB,
    usedSegmentation: useSeg,
    previewPngBytes: previewPngBytes,
  );
}

class VisionService {
  static const double c0 = _c0;
  static const double cL = _cL;
  static const double cA = _cA;
  static const double cB = _cB;

  /// Requires a valid rice mask before estimating moisture from foreground color.
  static Future<MoistureAnalysisResult> analyzeWithSegmentation(
    File file, {
    bool saveSegmentedPreview = true,
  }) async {
    final imageBytes = await file.readAsBytes();
    final mask256 = await SegmentationService().segmentBytes(imageBytes);

    final response = await compute(
      _analyzeIsolate,
      _AnalyzeRequest(
        imageBytes: imageBytes,
        mask256: mask256,
        generatePreviewPng: saveSegmentedPreview,
      ),
    );

    File displayFile = file;
    if (saveSegmentedPreview && response.previewPngBytes != null) {
      final previewPath =
          '${Directory.systemTemp.path}/segmented_${DateTime.now().microsecondsSinceEpoch}.png';
      displayFile = await File(
        previewPath,
      ).writeAsBytes(response.previewPngBytes!, flush: true);
    }

    debugPrint(
      '[Vision] seg=${response.usedSegmentation} '
      'avgL=${response.avgL.toStringAsFixed(1)} '
      'avgA=${response.avgA.toStringAsFixed(1)} '
      'avgB=${response.avgB.toStringAsFixed(1)} '
      'moisture=${response.moisture.toStringAsFixed(2)}%',
    );

    return MoistureAnalysisResult(
      moisture: response.moisture,
      avgL: response.avgL,
      avgA: response.avgA,
      avgB: response.avgB,
      segmentedFile: displayFile,
      usedSegmentation: response.usedSegmentation,
    );
  }

  /// Backward-compatible analyzer returning `[predictedMoisture, avgL, avgA, avgB]`.
  static Future<List<double>> analyze(File file) async {
    final response = await analyzeWithSegmentation(
      file,
      saveSegmentedPreview: false,
    );
    return [response.moisture, response.avgL, response.avgA, response.avgB];
  }

  @visibleForTesting
  static List<double> analyzeBytesForTest(
    Uint8List bytes, {
    Uint8List? mask256,
    bool requireSegmentation = false,
  }) {
    final res = _analyzeIsolate(
      _AnalyzeRequest(
        imageBytes: bytes,
        mask256: mask256,
        generatePreviewPng: false,
        requireSegmentation: requireSegmentation,
      ),
    );
    return [res.moisture, res.avgL, res.avgA, res.avgB];
  }
}
