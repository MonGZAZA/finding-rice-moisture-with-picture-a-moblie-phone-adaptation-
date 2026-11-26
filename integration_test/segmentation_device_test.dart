import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:moisturemate/services/segmentation_service.dart';
import 'package:moisturemate/services/vision_service.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'bundled Lite model loads and isolates rice through the native bridge',
    (tester) async {
      final bytes = await rootBundle.load('assets/images/sample1.jpg');
      final service = SegmentationService();
      final mask = await service.segmentBytes(bytes.buffer.asUint8List());
      expect(service.isReady, isTrue);
      expect(mask.length, 65536);
      final foreground = mask.where((p) => p >= 128).length;
      expect(foreground, greaterThan(0));
      expect(foreground, lessThan(mask.length));
      final directory = await Directory.systemTemp.createTemp(
        'rice-device-test-',
      );
      try {
        final file = await File(
          '${directory.path}/sample.jpg',
        ).writeAsBytes(bytes.buffer.asUint8List());
        final result = await VisionService.analyzeWithSegmentation(file);
        expect(result.usedSegmentation, isTrue);
        expect(result.moisture.isFinite, isTrue);
        expect(await result.segmentedFile.exists(), isTrue);
        if (result.segmentedFile.path != file.path) {
          await result.segmentedFile.delete();
        }
      } finally {
        await directory.delete(recursive: true);
      }
    },
  );
}
