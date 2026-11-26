# MoistureMate — Rice-Paddy Segmentation & Mobile Moisture Estimation

[![IEEE Xplore](https://img.shields.io/badge/IEEE%20Xplore-iSAI--NLP%202025-00629B?logo=ieee&logoColor=white)](https://ieeexplore.ieee.org/document/11320486)
[![Flutter](https://img.shields.io/badge/Flutter-3.29%2B-02569B?logo=flutter&logoColor=white)](pubspec.yaml)
[![Dart](https://img.shields.io/badge/Dart-3.7%2B-0175C2?logo=dart&logoColor=white)](pubspec.yaml)

Mobile phone adaptation (iOS & Android) of our non-destructive rice paddy moisture estimation research:

> **[Developing Prediction Model for Estimating Moisture of Rice Paddy using Correlation Between Color Values of Rice Paddy and Moisture Content](https://ieeexplore.ieee.org/document/11320486)**  
> *Kirati Pothidang, Ritchanon Bunseng, Waiyawat Suansawan*  
> Department of Mathematics, Princess Chulabhorn Science High School Phetchaburi, Thailand  
> Published in *IEEE iSAI-NLP 2025* · [IEEE Xplore](https://ieeexplore.ieee.org/document/11320486) · [Python Research & Dataset Repo](https://github.com/MonGZAZA/Rice-Moisture-Predict-via-Color)

---

## Custom segmentation model

The project includes a **custom rice-paddy segmentation model**, trained specifically
for this application. It selects foreground before the app extracts green-pixel
color features and estimates moisture. The segmentation mask and the moisture
regression are separate stages.

- **Deployable model:** [`assets/models/deeplabv3_singlechan.ptl`](assets/models/deeplabv3_singlechan.ptl), tracked with Git LFS.
- **Model card:** [runtime contract, normalization, mask threshold, and limitations](assets/models/README.md).
- **Segmentation collection:** [original photos/videos and images extracted every 30 frames](datasets/segmentation/README.md), with a [source and checksum manifest](datasets/segmentation/manifest.json).
- **App integration:** [`SegmentationService`](lib/services/segmentation_service.dart) produces the mask; [`VisionService`](lib/services/vision_service.dart) applies it to color analysis.

If segmentation fails or yields an unusable mask, the current app falls back to
unmasked green-pixel analysis. A successful moisture result alone does not prove
that the segmentation model was used (`usedSegmentation` reports that distinction).
The paper's research regression metrics do not validate this mobile pipeline or
measure segmentation quality.

---

## Features

- **Three Measurement Modes:**
  - **Take a Photo** — capture paddy photos directly via the device camera.
  - **Pick from Gallery** — analyze existing rice paddy images from photo storage.
  - **Real-Time Meter** — live camera stream with torch toggle showing continuous moisture (%) and estimated paddy price (฿/ton).
- **Custom On-Device Rice-Paddy Segmentation (`SegmentationService`):** Runs PyTorch Mobile segmentation (`256×256`, ImageNet-normalized) off the main UI isolate with automatic timeout and unmasked fallback.
- **Simplified Mobile Color Model (`VisionService`):** Fast off-isolate HSV green-grain filtering (`H ∈ [25°, 85°], S ≥ 0.2, V ≥ 0.2`) and D65 CIELAB regression (`moisture = 38.610 − 0.487·L* − 0.978·a* + 0.270·b*`).
- **Selling Price Estimation & History:** Animated moisture gauge, Thai paddy price estimator (`9,500 ฿/ton` base with `1.5%` moisture-shrink deduction above `12%`), and persistent local measurement log via **Hive**.

---

## On-Device Pipeline

```mermaid
flowchart LR
    A["Camera / Gallery Image"] --> B["Custom Rice-Paddy Segmentation<br/>(DeepLabV3, PyTorch Mobile)"]
    A --> C["Downscale ≤512 px<br/>(Isolate via compute)"]
    B -->|Mask ≥ 128| C
    C --> D["HSV Green Filter<br/>H ∈ [25°, 85°], S ≥ 0.2, V ≥ 0.2"]
    D --> E["D65 CIELAB Means<br/>avgL, avgA, avgB"]
    E --> F["Simplified Regression<br/>38.610 - 0.487L - 0.978a + 0.270b"]
    F --> G["Moisture (%) & Price (฿/ton)"]
```

---

## Project Structure

```text
moisturemate/
├── lib/
│   ├── main.dart                          # App entry, non-blocking model init, Hive setup
│   ├── models/
│   │   ├── history_record.dart            # Hive TypeAdapter model for saved measurements
│   │   └── history_record.g.dart
│   ├── services/
│   │   ├── segmentation_service.dart      # PyTorch Mobile DeepLabV3 + isolate pre/postprocess
│   │   └── vision_service.dart            # Off-isolate HSV/CIELAB feature extraction & regression
│   └── pages/
│       ├── home_page.dart                 # Dashboard & reactive Hive history carousel
│       ├── measure1.dart                  # Measurement mode selector
│       ├── captureimage.dart              # Camera capture flow
│       ├── pickimage.dart                 # Gallery picker flow
│       ├── realtime.dart                  # Real-time moisture & price meter
│       ├── result_page.dart               # Animated moisture gauge & price output
│       └── history_page.dart              # Full measurement history list
├── test/
│   └── vision_service_test.dart           # Unit tests for CIELAB regression & mask filtering
├── assets/
│   ├── images/                            # UI background & sample paddy photos
│   └── models/                            # Custom segmentation weights (Git LFS) + model card
├── datasets/segmentation/                  # Raw collection by day + provenance manifest (Git LFS media)
├── tools/                                 # Reproducible Drive dataset importer
└── pubspec.yaml
```

---

## Getting Started

### 1. Model Weights (`deeplabv3_singlechan.ptl`)
The custom segmentation weights are included through **Git LFS**, along with the
raw dataset media. Retrieve the actual binaries before building:

```bash
git lfs install
git lfs pull
```

The model must exist at `assets/models/deeplabv3_singlechan.ptl` (158,346,933 bytes),
not just as a small LFS pointer. See the [model card](assets/models/README.md).
Flutter declares this model as an asset, so retrieve it before building; the
runtime fallback handles inference failures, not missing build-time assets.
Dataset media stays outside `assets/` and is not bundled in the app.

### 2. Install Dependencies & Run Checks
```bash
flutter pub get
flutter analyze
flutter test
```

### 3. Run on a Physical Device
> **Platform Note:** `pytorch_mobile` bundles a device-only `arm64` LibTorch binary for iOS, so iOS runs require a **physical iPhone/iPad** (rather than an Apple Silicon iOS Simulator) or an **Android device**.

```bash
# Run on a connected iPhone or Android device
flutter run
```

---

## Citation

If you use this application or our research, please cite:

```bibtex
@inproceedings{pothidang2025rice,
  author    = {Pothidang, Kirati and Bunseng, Ritchanon and Suansawan, Waiyawat},
  title     = {Developing Prediction Model for Estimating Moisture of Rice Paddy using Correlation Between Color Values of Rice Paddy and Moisture Content},
  booktitle = {Proceedings of the International Joint Symposium on Artificial Intelligence and Natural Language Processing (iSAI-NLP 2025)},
  year      = {2025},
  publisher = {IEEE},
  url       = {https://ieeexplore.ieee.org/document/11320486}
}
```

## Acknowledgments

We thank **Mr. Jirakoon Erbim** (Department of Mathematics, Princess Chulabhorn Science High School Phetchaburi) for his mentorship and **Mr. Nat Satapanapitakkit** of **Poonsin Thai Ricemill** (Suphanburi, Thailand) for providing the rice paddy samples.
