# MoistureMate

**Estimate rice-paddy moisture from a phone photo, with rice detection running on the device.**

Take a photo or select one from the gallery. MoistureMate uses a custom segmentation
model to separate rice grains from the scene, estimates moisture from their color,
and shows an indicative paddy price. A camera meter provides repeated measurements,
and successful photo measurements can be saved to local history.

This repository is the **mobile adaptation**: the phone application, its on-device
model integration, and the mobile-image collection used by the segmentation project.
The [original research implementation](https://github.com/MonGZAZA/Rice-Moisture-Predict-via-Color)
is maintained separately.

## What the mobile adaptation adds

- **Foreground detection on the phone.** A custom DeepLabV3 single-channel model
  identifies rice before moisture estimation, rather than assuming a fixed lightbox crop.
- **Three ways to measure.** Camera capture, gallery selection, and a periodic live
  camera meter with a torch control. The meter skips captures while inference is busy;
  it does not claim video-rate predictions.
- **Consistent phone-image handling.** EXIF rotation is applied before segmentation
  and color analysis so portrait photos and masks use the same coordinates.
- **Responsive native inference.** Android and iOS use the TorchScript Lite interpreter
  on a dedicated serial worker; image preprocessing and color analysis run in Dart isolates.
- **Visible detection results.** Photo results show the isolated rice preview and a
  detection status. The live meter clears a failed reading instead of displaying a stale value.
- **Measurements require detected rice.** Missing weights, incompatible outputs, empty
  masks, or unusable grain colors produce a retry message. The app does not silently
  substitute background pixels to produce a moisture reading.
- **Offline results and local history.** Photos and measurements stay on the device;
  the measurement pipeline makes no network requests. The price display uses a local
  illustrative formula, not a live market feed.

## From photo to result

```mermaid
flowchart LR
    A[Camera or gallery photo] --> B[Apply photo orientation]
    B --> C[Custom rice segmentation on device]
    C --> D{Usable rice detected?}
    D -->|Yes| E[Foreground color analysis]
    E --> F[Moisture estimate and indicative price]
    F --> G[Preview and optional local history]
    D -->|No| H[Retry guidance]
```

The segmentation network predicts **where rice is**, not moisture itself. After
masking, the current mobile estimator uses green-pixel filtering and mean CIELAB
values:

```text
moisture (%) = 38.610 − 0.487 L* − 0.978 a* + 0.270 b*
```

This is a prototype estimator. The phone pipeline needs validation against measured
moisture across cameras, lighting conditions, and rice varieties. The research
paper's accuracy figures do not establish the accuracy of this mobile implementation.

## Run the app

Use Flutter with Dart 3.7.2 or newer, Git LFS, and an Android or iOS development setup.
Retrieve the model before building; dataset media is not required to run the app:

```bash
git lfs install
git lfs pull --include="assets/models/*.ptl"
flutter pub get
flutter run -d <device-id>
```

The bundled model must be **158,346,933 bytes**, rather than a small LFS pointer.
Android packages PyTorch Lite 1.13.1; iOS uses LibTorch-Lite 1.13.0.1. The app includes
a small [native bridge](packages/rice_segmentation/) for this model instead of the
old `pytorch_mobile`/LibTorch 1.8 bridge. After changing dependencies, run `pod install`
in `ios/` on the Mac used for the iOS build. Test deployment on a physical phone;
simulator/runtime availability depends on the packaged native libraries.

## Check the integration

```bash
flutter analyze --no-fatal-infos
flutter test
flutter test integration_test/segmentation_device_test.dart -d <device-id>
```

Unit tests cover RGB tensor layout, mask decoding, invalid outputs, native-call
failures/timeouts, foreground-only color analysis, and photo rotation. The device
smoke test loads the actual bundled model through the platform bridge and checks
that a photo is segmented and analyzed. See [verification scope and results](docs/verification/README.md)
and the [model card](assets/models/README.md).

## Files

```text
lib/pages/                       Camera, gallery, meter, result, and history screens
lib/services/                    Tensor preparation, model calls, masked color analysis
packages/rice_segmentation/       Android/iOS Lite interpreter bridge
assets/models/                   Deployable model and model card
assets/images/                   App artwork and sample photos
datasets/segmentation/raw/photos/ Original segmentation photos together
datasets/segmentation/images/video_frames_17fps/ JPEGs sampled at 17 frames per second
tools/                           Dataset import, frame extraction, and model audit
test/                            Automated regression tests
integration_test/                Actual-device model smoke test
```

The [segmentation collection](datasets/segmentation/README.md) contains **12,009 images**: 74 original photos and 11,935 JPEGs sampled at
**17 frames per second** from 17 source videos. Extracted JPEGs are capped at
768 pixels on the long edge to reduce download size. The videos remain on Drive. The manifests retain collection days and
source-video links for the extracted frames. The images are tracked with Git LFS
outside Flutter assets.
Masks, training code, and training split assignments are not included in that collection.

## Research and credits

This adaptation builds on the rice-paddy color/moisture research by Kirati Pothidang,
Ritchanon Bunseng, and Waiyawat Suansawan. See [research background, citation, and
acknowledgments](docs/research_background.md).
