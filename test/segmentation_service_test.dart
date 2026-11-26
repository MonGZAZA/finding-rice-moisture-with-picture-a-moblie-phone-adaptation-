import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:moisturemate/services/segmentation_codec.dart';
import 'package:moisturemate/services/segmentation_service.dart';
import 'package:rice_segmentation/rice_segmentation.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  Uint8List imageBytes() {
    final image = img.Image(width: 8, height: 8);
    img.fill(image, color: img.ColorRgb8(255, 0, 0));
    return Uint8List.fromList(img.encodePng(image));
  }

  Map<String, Object> output() => {
    'shape': [1, 1, 256, 256],
    'logits': Float32List(256 * 256),
  };
  tearDown(
    () => messenger.setMockMethodCallHandler(RiceSegmentation.channel, null),
  );

  test('RGB normalization is CHW float32, with no native re-normalization', () {
    final tensor = SegmentationCodec.prepare(imageBytes());
    expect(tensor.length, 3 * 256 * 256);
    expect(tensor[0], closeTo((1 - .485) / .229, 1e-6));
    expect(tensor[256 * 256], closeTo(-.456 / .224, 1e-6));
    expect(tensor[2 * 256 * 256], closeTo(-.406 / .225, 1e-6));
  });

  test('logits receive one sigmoid and .5 is foreground', () {
    final result = output();
    final values = result['logits'] as Float32List;
    values[0] = -1000;
    values[1] = 0;
    values[2] = 1000;
    expect(SegmentationCodec.decode(result).take(3), [0, 128, 255]);
  });

  test('wrong channel count, short data and NaN are rejected', () {
    final wrong = output()..['shape'] = [1, 2, 256, 256];
    expect(() => SegmentationCodec.decode(wrong), throwsFormatException);
    expect(
      () => SegmentationCodec.decode(output()..['logits'] = [1.0]),
      throwsFormatException,
    );
    final invalid = output();
    (invalid['logits'] as Float32List)[10] = double.nan;
    expect(() => SegmentationCodec.decode(invalid), throwsFormatException);
  });

  test(
    'concurrent initialization loads the exact LFS model only once',
    () async {
      var loads = 0;
      messenger.setMockMethodCallHandler(RiceSegmentation.channel, (
        call,
      ) async {
        expect(call.method, 'initialize');
        loads++;
        expect(call.arguments['asset'], SegmentationService.asset);
        expect(call.arguments['sha256'], SegmentationService.modelSha256);
        expect(call.arguments['bytes'], SegmentationService.modelBytes);
        return null;
      });
      final service = SegmentationService.testing();
      await Future.wait([service.init(), service.init()]);
      expect(loads, 1);
      expect(service.isReady, isTrue);
    },
  );

  test(
    'native prediction receives typed data and produces a usable byte mask',
    () async {
      messenger.setMockMethodCallHandler(RiceSegmentation.channel, (
        call,
      ) async {
        if (call.method == 'initialize') return null;
        final tensor = call.arguments['data'];
        expect(tensor, isA<Float32List>());
        expect((tensor as Float32List).length, 3 * 256 * 256);
        return output();
      });
      final mask = await SegmentationService.testing().segmentBytes(
        imageBytes(),
      );
      expect(mask.length, 256 * 256);
      expect(mask.every((p) => p == 128), isTrue);
    },
  );

  test(
    'load errors are surfaced and an actual failed load can be retried',
    () async {
      var loads = 0;
      messenger.setMockMethodCallHandler(RiceSegmentation.channel, (
        call,
      ) async {
        if (call.method == 'initialize') {
          loads++;
          if (loads == 1) throw PlatformException(code: 'missing_asset');
          return null;
        }
        return output();
      });
      final service = SegmentationService.testing();
      await expectLater(
        service.segmentBytes(imageBytes()),
        throwsA(isA<SegmentationException>()),
      );
      expect(service.isReady, isFalse);
      await service.segmentBytes(imageBytes());
      expect(loads, 2);
    },
  );

  test(
    'a timed-out load is not duplicated while native work is pending',
    () async {
      final loaded = Completer<void>();
      var loads = 0;
      messenger.setMockMethodCallHandler(RiceSegmentation.channel, (
        call,
      ) async {
        if (call.method == 'initialize') {
          loads++;
          await loaded.future;
          return null;
        }
        return output();
      });
      final service = SegmentationService.testing(
        loadTimeout: const Duration(milliseconds: 20),
      );
      await expectLater(
        service.segmentBytes(imageBytes()),
        throwsA(isA<SegmentationException>()),
      );
      await expectLater(
        service.segmentBytes(imageBytes()),
        throwsA(isA<SegmentationException>()),
      );
      expect(loads, 1);
      loaded.complete();
      await service.segmentBytes(imageBytes());
      expect(loads, 1);
    },
  );

  test(
    'a timed-out prediction cannot queue another native prediction',
    () async {
      final finished = Completer<Map<String, Object>>();
      var calls = 0;
      messenger.setMockMethodCallHandler(RiceSegmentation.channel, (
        call,
      ) async {
        if (call.method == 'initialize') return null;
        calls++;
        return finished.future;
      });
      final service = SegmentationService.testing(
        inferenceTimeout: const Duration(milliseconds: 20),
      );
      await expectLater(
        service.segmentBytes(imageBytes()),
        throwsA(isA<SegmentationException>()),
      );
      expect(service.isProcessing, isTrue);
      await expectLater(
        service.segmentBytes(imageBytes()),
        throwsA(isA<SegmentationException>()),
      );
      expect(calls, 1);
      finished.complete(output());
      await Future<void>.delayed(Duration.zero);
      expect(service.isProcessing, isFalse);
    },
  );

  test(
    'short native output is an error rather than a zero-padded mask',
    () async {
      messenger.setMockMethodCallHandler(RiceSegmentation.channel, (
        call,
      ) async {
        if (call.method == 'initialize') return null;
        return {
          'shape': [1, 1, 256, 256],
          'logits': [0.0],
        };
      });
      await expectLater(
        SegmentationService.testing().segmentBytes(imageBytes()),
        throwsA(isA<SegmentationException>()),
      );
    },
  );
}
