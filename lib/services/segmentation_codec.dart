import 'dart:math' as math;
import 'dart:typed_data';
import 'package:image/image.dart' as img;

/// The exported SingleChannelWrapper consumes RGB CHW and returns raw logits.
class SegmentationCodec {
  static const size = 256;
  static const foregroundThreshold = 128;
  static const mean = [0.485, 0.456, 0.406];
  static const std = [0.229, 0.224, 0.225];

  static Float32List prepare(Uint8List bytes) {
    final image = img.decodeImage(bytes);
    if (image == null) throw const FormatException('Cannot decode image');
    final upright = img.bakeOrientation(image);
    final resized = img.copyResize(
      upright,
      width: size,
      height: size,
      interpolation: img.Interpolation.linear,
    );
    const plane = size * size;
    final tensor = Float32List(3 * plane);
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        final pixel = resized.getPixel(x, y);
        final index = y * size + x;
        tensor[index] = (pixel.r / 255 - mean[0]) / std[0];
        tensor[plane + index] = (pixel.g / 255 - mean[1]) / std[1];
        tensor[2 * plane + index] = (pixel.b / 255 - mean[2]) / std[2];
      }
    }
    return tensor;
  }

  static Uint8List decode(Map<Object?, Object?> output) {
    final shape = output['shape'];
    final logits = output['logits'];
    if (shape is! List ||
        shape.length != 4 ||
        shape[0] != 1 ||
        shape[1] != 1 ||
        shape[2] != size ||
        shape[3] != size ||
        logits is! List ||
        logits.length != size * size) {
      throw const FormatException('Expected [1,1,256,256] float logits');
    }
    final mask = Uint8List(size * size);
    for (var i = 0; i < mask.length; i++) {
      final value = logits[i];
      if (value is! num || !value.isFinite) {
        throw const FormatException('Non-finite or non-numeric model output');
      }
      final x = value.toDouble();
      final probability =
          x >= 0 ? 1 / (1 + math.exp(-x)) : math.exp(x) / (1 + math.exp(x));
      // Rounding maps logit 0 (probability .5) to foreground byte 128.
      mask[i] = (255 * probability).round();
    }
    return mask;
  }
}
