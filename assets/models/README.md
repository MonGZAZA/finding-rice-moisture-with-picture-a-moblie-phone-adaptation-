# Custom rice-paddy segmentation model

`deeplabv3_singlechan.ptl` is the custom rice-paddy foreground model used by all
three measurement modes. It predicts a rice mask; moisture is estimated afterward
from selected foreground colors.

| Artifact property | Value |
| --- | --- |
| Storage | Git LFS; 158,346,933 bytes |
| SHA-256 | `70c75f0b846d45f1f91ec18c31b7c8e32e24282f92831fb430cb986c5729aeb4` |
| Export | Mobile-optimized TorchScript Lite, bytecode version 8 |
| Export wrapper | `SingleChannelWrapper` |
| Input used by app | RGB float32 `[1,3,256,256]`, CHW |
| Output verified from export | Raw float32 logits `[1,1,256,256]`; not a class dictionary or probabilities |
| Android runtime | PyTorch Lite 1.13.1, `LiteModuleLoader` |
| iOS runtime | LibTorch-Lite 1.13.0.1, `_load_for_mobile` |

## App preprocessing and mask use

1. Decode and bake EXIF orientation, then resize to 256 × 256 with linear interpolation.
2. Divide RGB by 255 and normalize by ImageNet means `[.485,.456,.406]` and standard
   deviations `[.229,.224,.225]`, arranging channels as CHW.
3. Native workers verify the bundled weights' identity, load the Lite module, and
   check a zero-input forward pass before reporting readiness.
4. Every inference must return the exact output shape and finite values. Apply
   sigmoid once and round to a 0–255 mask; byte 128 represents probability .5.
5. Map the mask onto the upright analysis image (maximum dimension 512). Require
   at least 50 foreground analysis pixels and at least one accepted green pixel.
6. Estimate moisture only from those accepted foreground pixels. Missing/invalid/
   empty masks and unusable grain colors cause a retry message, not unmasked analysis.

The original training normalization, annotation definitions, and split assignments
were not supplied. ImageNet normalization is retained from the existing app; it is
an explicit deployment assumption, not something that can be proven from the
exported weights. Segmentation accuracy needs an annotated validation set.

## Verification

The actual artifact was loaded using the CPU Lite interpreter in PyTorch 1.13.1.
Two real photos produced finite single-channel logits and non-empty foreground
masks. See the [recorded audit](../../docs/verification/model_audit.json). This checks
runtime compatibility and tensor behavior; it does not validate mask accuracy or
phone moisture accuracy. Android/iOS native builds and physical-device execution
must be checked with the included device smoke test.

```bash
git lfs pull --include="assets/models/*.ptl"
flutter test integration_test/segmentation_device_test.dart -d <device-id>
```

If replacing the model, update its SHA-256 and byte count in
[`SegmentationService`](../../lib/services/segmentation_service.dart), keep the
contract above or update the native bridge/codec, and rerun the audit and device test.
The model binary has not been retrained or replaced by this integration fix.
