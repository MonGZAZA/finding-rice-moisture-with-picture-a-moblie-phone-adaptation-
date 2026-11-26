# Rice segmentation native bridge

This local Flutter plugin runs the bundled single-channel TorchScript Lite model.
It replaces the old generic `pytorch_mobile` full-JIT/LibTorch 1.8 integration.

- Android: `LiteModuleLoader`, PyTorch Lite 1.13.1, one background executor.
- iOS: `_load_for_mobile`, LibTorch-Lite 1.13.0.1, one background dispatch queue.
- `initialize`: verify the asset SHA-256 and size, load it, and check a zero-input
  forward pass. Android caches a verified copy under its content hash.
- `predict`: consume 196,608 normalized CHW float32 values and return a typed float32
  buffer of raw logits plus its actual shape. Require `[1,1,256,256]` finite output.
- Replies are delivered on the platform thread, including load and inference errors.

Image decoding, EXIF handling, normalization and sigmoid are performed in Dart;
the native layer must not apply them a second time. See the
[model card](../../assets/models/README.md) and
[verification notes](../../docs/verification/README.md).

The Android Java source was compiled against Flutter 3.29.3 embedding and PyTorch
Lite 1.13.1 APIs during this audit. This does not substitute for a Gradle APK build
or an Android/iOS device run. Run `pod install` on the Mac used for iOS development
to generate the new dependency lock; the obsolete LibTorch 1.8 lock was removed.
