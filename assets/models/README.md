# Custom rice-paddy segmentation model

`deeplabv3_singlechan.ptl` is the project's custom segmentation model, trained
specifically for this rice-paddy application (as identified by the project owner).
It isolates foreground before color features are used to estimate moisture.
It predicts a foreground mask, not moisture content itself.

The 158,346,933-byte model is versioned with Git LFS. Its SHA-256 is
`70c75f0b846d45f1f91ec18c31b7c8e32e24282f92831fb430cb986c5729aeb4`.

```bash
git lfs install
git lfs pull
```

## Current app inference contract

These settings describe `lib/services/segmentation_service.dart`; they are not
a substitute for the original training configuration.

| Stage | Current behavior |
| --- | --- |
| Runtime | PyTorch Mobile / TorchScript Lite (`pytorch_mobile`) |
| Input | RGB float tensor `[1, 3, 256, 256]`, CHW layout |
| Resize | Linear interpolation to 256 × 256 |
| Normalization | RGB / 255, then mean `[0.485, 0.456, 0.406]`, std `[0.229, 0.224, 0.225]` |
| Expected output | One foreground logit per pixel (65,536 values) |
| Postprocessing | Sigmoid, scale to bytes 0–255 |
| Foreground selection | Mask byte ≥128 |
| Color analysis | Foreground must contain ≥50 pixels and at least one accepted green pixel |
| Fallback | Unmasked green-pixel analysis if model loading/inference fails or mask is unusable |

Training code, annotation masks, training/validation split assignments, class
definitions, and segmentation accuracy metrics were not present in the imported
Drive collection. Do not infer those details or claim segmentation accuracy from
the moisture regression paper's metrics.

## Related files

- [Raw segmentation collection and provenance](../../datasets/segmentation/README.md)
- [Segmentation service](../../lib/services/segmentation_service.dart)
- [Mask filtering and moisture regression](../../lib/services/vision_service.dart)

Keep deployable weights here. Keep training media in `datasets/segmentation/`,
outside Flutter's bundled assets.
