# MoistureMate — Mobile Rice Paddy Moisture Estimator

[![IEEE Xplore](https://img.shields.io/badge/IEEE%20Xplore-iSAI--NLP%202025-00629B?logo=ieee&logoColor=white)](https://ieeexplore.ieee.org/document/11320486)
[![Flutter](https://img.shields.io/badge/Flutter-3.29%2B-02569B?logo=flutter&logoColor=white)](pubspec.yaml)
[![Dart](https://img.shields.io/badge/Dart-3.7%2B-0175C2?logo=dart&logoColor=white)](pubspec.yaml)

Mobile phone adaptation (iOS & Android) of our non-destructive rice paddy moisture estimation research:

> **[Developing Prediction Model for Estimating Moisture of Rice Paddy using Correlation Between Color Values of Rice Paddy and Moisture Content](https://ieeexplore.ieee.org/document/11320486)**  
> *Kirati Pothidang, Ritchanon Bunseng, Waiyawat Suansawan*  
> Department of Mathematics, Princess Chulabhorn Science High School Phetchaburi, Thailand  
> Published in *IEEE iSAI-NLP 2025* · [IEEE Xplore](https://ieeexplore.ieee.org/document/11320486) · [Python Research & Dataset Repo](https://github.com/MonGZAZA/Rice-Moisture-Predict-via-Color)

---

## Features

- **Three Measurement Modes:**
  - **Take a Photo** — capture paddy photos directly via the device camera.
  - **Pick from Gallery** — analyze existing rice paddy images from photo storage.
  - **Real-Time Meter** — live camera stream with torch toggle showing continuous moisture (%) and estimated paddy price (฿/ton).
- **On-Device DeepLabV3 Segmentation (`SegmentationService`):** Runs PyTorch Mobile segmentation (`256×256`, ImageNet-normalized) off the main UI isolate with automatic timeout and unmasked fallback.
- **Simplified Mobile Color Model (`VisionService`):** Fast off-isolate HSV green-grain filtering (`H ∈ [25°, 85°], S ≥ 0.2, V ≥ 0.2`) and D65 CIELAB regression (`moisture = 38.610 − 0.487·L* − 0.978·a* + 0.270·b*`).
- **Selling Price Estimation & History:** Animated moisture gauge, Thai paddy price estimator (`9,500 ฿/ton` base with `1.5%` moisture-shrink deduction above `12%`), and persistent local measurement log via **Hive**.

---

## On-Device Pipeline

```mermaid
flowchart LR
    A["Camera / Gallery Image"] --> B["DeepLabV3 Segmentation<br/>(256×256 ImageNet, PyTorch Mobile)"]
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
│   └── models/                            # Place deeplabv3_singlechan.ptl here (gitignored)
└── pubspec.yaml
```

---

## Getting Started

### 1. Model Weights (`deeplabv3_singlechan.ptl`)
Due to GitHub's 100 MB single-file limit, the 158 MB DeepLabV3 PyTorch Mobile weights (`assets/models/deeplabv3_singlechan.ptl`) are excluded from Git (download from GitHub Releases if hosted there, or place your exported `.ptl` model at `assets/models/deeplabv3_singlechan.ptl`). If the model file is absent or times out, `VisionService` falls back gracefully to unmasked green-pixel analysis.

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

## Model
The DeepLabV3 segmentation model (`deeplabv3_singlechan.ptl`) is tracked with Git LFS under `assets/models/`.
