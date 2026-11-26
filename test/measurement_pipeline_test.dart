import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:moisturemate/services/segmentation_service.dart';
import 'package:moisturemate/services/vision_service.dart';
import 'package:rice_segmentation/rice_segmentation.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'production measurement and legacy entry point both require native inference',
    () async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var loads = 0;
      var predictions = 0;
      var emptyMask = false;
      messenger.setMockMethodCallHandler(RiceSegmentation.channel, (
        call,
      ) async {
        if (call.method == 'initialize') {
          loads++;
          return null;
        }
        predictions++;
        final logits = Float32List(65536)..fillRange(0, 65536, -10);
        if (!emptyMask) {
          for (var y = 64; y < 192; y++) {
            for (var x = 64; x < 192; x++) {
              logits[y * 256 + x] = 10;
            }
          }
        }
        return {
          'shape': [1, 1, 256, 256],
          'logits': logits,
        };
      });
      final directory = await Directory.systemTemp.createTemp(
        'rice-pipeline-test-',
      );
      File? preview;
      try {
        final image = img.Image(width: 256, height: 256);
        final reference = img.Image(width: 256, height: 256);
        for (var y = 0; y < 256; y++) {
          for (var x = 0; x < 256; x++) {
            final center = x >= 64 && x < 192 && y >= 64 && y < 192;
            image.setPixelRgb(
              x,
              y,
              center ? 130 : 200,
              center ? 150 : 230,
              center ? 70 : 40,
            );
            reference.setPixelRgb(x, y, 130, 150, 70);
          }
        }
        final file = await File(
          '${directory.path}/rice.png',
        ).writeAsBytes(img.encodePng(image));
        final expected = VisionService.analyzeBytesForTest(
          Uint8List.fromList(img.encodePng(reference)),
        );
        final result = await VisionService.analyzeWithSegmentation(file);
        preview = result.segmentedFile;
        expect(result.usedSegmentation, isTrue);
        expect(result.moisture, closeTo(expected[0], 1e-6));
        expect(preview.path, isNot(file.path));
        expect(await preview.exists(), isTrue);
        final legacy = await VisionService.analyze(file);
        expect(legacy[0], closeTo(expected[0], 1e-6));
        expect(loads, 1);
        expect(predictions, 2);
        emptyMask = true;
        await expectLater(
          VisionService.analyze(file),
          throwsA(isA<SegmentationException>()),
        );
        expect(predictions, 3);
      } finally {
        messenger.setMockMethodCallHandler(RiceSegmentation.channel, null);
        if (preview != null && await preview.exists()) {
          await preview.delete();
        }
        await directory.delete(recursive: true);
      }
    },
  );
}
