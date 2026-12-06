# Verification scope

## Completed on this Windows host

- Actual model SHA-256, size, Lite bytecode version, and forward inference in
  PyTorch Lite 1.13.1 on CPU; see [model_audit.json](model_audit.json).
- Dataset manifests record 74 original photos, JPEGs sampled at 17 fps, and
  provenance for the 17 source videos, including hashes, source IDs, sample indices,
  and timestamps.

The CPU audit uses Pillow's bilinear resize. It tests the model/runtime contract;
it is not a bit-for-bit substitute for the app's Dart image decoder/interpolator.
Dart tests cover the app's RGB tensor layout and orientation separately.

## Completed app checks

- Flutter 3.50.1 / Dart 3.14.0: **16 tests passed**.
- `flutter analyze --no-pub --no-fatal-infos`: no errors or warnings; eight
  informational notices concern Flutter 3.50's deprecation of the Material import.
  The existing import is retained for compatibility with the app's earlier Flutter SDKs.
- Android bridge Java API compilation passed using the Flutter 3.29.3 embedding,
  PyTorch Lite 1.13.1, fbjni 0.2.2 and Android API stubs. This is not an APK/Gradle build.
- Dependency resolution passed. `build_runner` is pinned to 2.4.13 to remain
  compatible with `hive_generator`'s older `source_gen` chain. The unused
  `permission_handler` dependency and the old `pytorch_mobile` bridge were removed.

On this Windows host, desktop platform flags were disabled only for the verification
commands (`FLUTTER_WINDOWS=false`, `FLUTTER_LINUX=false`, `FLUTTER_MACOS=false`) to
avoid the host's unavailable desktop symlink capability. No system settings were changed.

## Reproduce the Dart checks

```bash
flutter analyze --no-fatal-infos
flutter test
```

Tests cover input layout, normalization, one sigmoid, the .5 threshold, exact output
shape, non-finite values, load errors, duplicate initialization, timeout backpressure,
mask rejection, masked color selection, and EXIF rotation.

## Requires an Android/iOS device or suitable native runner

```bash
flutter test integration_test/segmentation_device_test.dart -d <device-id>
```

This loads the actual bundled model through the native bridge, checks a non-empty
mask, and exercises foreground-only moisture analysis and preview generation.
This host has no Android SDK/device or Xcode/iOS runner, so it cannot establish
native build success or physical-device latency. Those checks must not be reported
as passed by the CPU audit or mocked-channel unit tests.

No annotated segmentation validation set or phone moisture reference measurements
were supplied. Mask quality and moisture accuracy across real phone conditions
remain separate validation work.
