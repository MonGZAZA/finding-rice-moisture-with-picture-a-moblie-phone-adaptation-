// test/vision_service_test.dart

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:moisturemate/services/vision_service.dart';
import 'package:moisturemate/services/segmentation_service.dart';

void main() {
  Uint8List makeSyntheticImage({
    required int width,
    required int height,
    required List<int> outerRgb,
    required List<int> centerRgb,
  }) {
    final image = img.Image(width: width, height: height);
    final x0 = width ~/ 4;
    final x1 = (width * 3) ~/ 4;
    final y0 = height ~/ 4;
    final y1 = (height * 3) ~/ 4;

    for (int y = 0; y < height; y++) {
      for (int x = 0; x < width; x++) {
        final inCenter = x >= x0 && x < x1 && y >= y0 && y < y1;
        final rgb = inCenter ? centerRgb : outerRgb;
        image.setPixelRgba(x, y, rgb[0], rgb[1], rgb[2], 255);
      }
    }
    return Uint8List.fromList(img.encodePng(image));
  }

  Uint8List makeCenterMask256() {
    final mask = Uint8List(256 * 256);
    for (int y = 64; y < 192; y++) {
      for (int x = 64; x < 192; x++) {
        mask[y * 256 + x] = 255;
      }
    }
    return mask;
  }

  test(
    'computes simplified 3-feature CIELAB moisture on unmasked green paddy',
    () {
      // RGB (130, 150, 70) -> HSV H=75°, S=0.53, V=0.59 (passes green filter)
      final bytes = makeSyntheticImage(
        width: 64,
        height: 64,
        outerRgb: [130, 150, 70],
        centerRgb: [130, 150, 70],
      );

      final result = VisionService.analyzeBytesForTest(bytes);
      final moisture = result[0];
      final avgL = result[1];
      final avgA = result[2];
      final avgB = result[3];

      final expected =
          VisionService.c0 +
          VisionService.cL * avgL +
          VisionService.cA * avgA +
          VisionService.cB * avgB;

      expect(avgL, closeTo(58.5, 1.0));
      expect(avgA, lessThan(0.0));
      expect(avgB, greaterThan(0.0));
      expect(moisture, closeTo(expected, 1e-9));
    },
  );

  test('segmentation mask excludes non-paddy green distractor background', () {
    // Both colors pass HSV green threshold [25..85]°, but have distinct Lab values.
    final centerOnlyBytes = makeSyntheticImage(
      width: 128,
      height: 128,
      outerRgb: [130, 150, 70],
      centerRgb: [130, 150, 70],
    );
    final pureCenterResult = VisionService.analyzeBytesForTest(centerOnlyBytes);

    final mixedBytes = makeSyntheticImage(
      width: 128,
      height: 128,
      outerRgb: [200, 230, 40], // bright yellow-green distractor (H ~ 69°)
      centerRgb: [130, 150, 70], // actual paddy center
    );
    final unmaskedResult = VisionService.analyzeBytesForTest(mixedBytes);
    final maskedResult = VisionService.analyzeBytesForTest(
      mixedBytes,
      mask256: makeCenterMask256(),
    );

    // Unmasked should be pulled far away by the distractor background.
    expect((unmaskedResult[0] - pureCenterResult[0]).abs(), greaterThan(5.0));
    // Masked should isolate the center paddy and match pureCenterResult cleanly.
    expect(maskedResult[0], closeTo(pureCenterResult[0], 1e-6));
    expect(maskedResult[1], closeTo(pureCenterResult[1], 1e-6));
    expect(maskedResult[2], closeTo(pureCenterResult[2], 1e-6));
    expect(maskedResult[3], closeTo(pureCenterResult[3], 1e-6));
  });

  test('explicit test reference mode permits unmasked comparison', () {
    final bytes = makeSyntheticImage(
      width: 64,
      height: 64,
      outerRgb: [130, 150, 70],
      centerRgb: [130, 150, 70],
    );

    final emptyMask = Uint8List(256 * 256); // all zeros
    final fallbackResult = VisionService.analyzeBytesForTest(
      bytes,
      mask256: emptyMask,
    );
    final unmaskedResult = VisionService.analyzeBytesForTest(bytes);

    expect(fallbackResult[0], closeTo(unmaskedResult[0], 1e-9));
  });

  test(
    'production mode refuses absent, malformed or empty masks despite green background',
    () {
      final bytes = makeSyntheticImage(
        width: 64,
        height: 64,
        outerRgb: [130, 150, 70],
        centerRgb: [130, 150, 70],
      );
      for (final mask in [null, Uint8List(10), Uint8List(256 * 256)]) {
        expect(
          () => VisionService.analyzeBytesForTest(
            bytes,
            mask256: mask,
            requireSegmentation: true,
          ),
          throwsA(isA<SegmentationException>()),
        );
      }
    },
  );

  test(
    'green background cannot rescue a mask that contains no usable grain color',
    () {
      final bytes = makeSyntheticImage(
        width: 128,
        height: 128,
        outerRgb: [130, 150, 70],
        centerRgb: [140, 70, 40],
      );
      expect(
        () => VisionService.analyzeBytesForTest(
          bytes,
          mask256: makeCenterMask256(),
          requireSegmentation: true,
        ),
        throwsA(isA<SegmentationException>()),
      );
    },
  );

  test('a single usable pixel cannot produce a moisture reading', () {
    final image = img.Image(width: 64, height: 64);
    image.setPixelRgb(32, 32, 130, 150, 70);
    expect(
      () => VisionService.analyzeBytesForTest(
        Uint8List.fromList(img.encodePng(image)),
        mask256: makeCenterMask256(),
        requireSegmentation: true,
      ),
      throwsA(isA<SegmentationException>()),
    );
  });

  test('EXIF rotation is baked before mapping the mask to color pixels', () {
    final image = img.Image(width: 64, height: 32);
    for (var y = 0; y < 32; y++) {
      for (var x = 0; x < 64; x++) {
        final rgb = x < 32 ? [130, 150, 70] : [200, 230, 40];
        image.setPixelRgb(x, y, rgb[0], rgb[1], rgb[2]);
      }
    }
    image.exif.imageIfd.orientation = 6;
    final bytes = Uint8List.fromList(img.encodeJpg(image, quality: 100));
    final mask = Uint8List(256 * 256);
    for (var i = 0; i < 256 * 128; i++) {
      mask[i] = 255;
    }
    final actual = VisionService.analyzeBytesForTest(
      bytes,
      mask256: mask,
      requireSegmentation: true,
    );
    final reference = VisionService.analyzeBytesForTest(
      makeSyntheticImage(
        width: 32,
        height: 64,
        outerRgb: [130, 150, 70],
        centerRgb: [130, 150, 70],
      ),
    );
    expect(actual[0], closeTo(reference[0], .5));
  });
}
