# Segmentation image collection

Original media comes from the project's [Drive Segment folder](https://drive.google.com/drive/folders/1OiMFgZN_q3j0Z2iFKm6Kd02dQSdumCNT).
The repository contains 74 original photos and 11,935 JPEGs sampled at 17 frames
per second from 17 source videos on Drive. Original collection days are recorded as `source_day` metadata.

```text
segmentation/
├── README.md
├── manifest.json               # Photo inventory and source-video provenance
├── frames_manifest.json        # Video, sample index, timestamp, sizes, SHA-256
├── raw/
│   └── photos/                 # 62 HEIC + 12 JPEG originals
└── images/
    └── video_frames_17fps/     # JPEGs sampled at 17 fps
```

The images are tracked with Git LFS and kept outside the app bundle.
The `source_videos` entries in `manifest.json` provide the Drive links, original
filenames, and checksums. Each frame references one of these entries.

## Extracted images

FFmpeg samples each source video on a fixed **17 fps** time grid starting at
zero, with about **58.8 ms** between samples. Filenames such as
`IMG_0002_frame_000030.jpg` identify the source video and zero-based output
sample index. The manifest records the output timestamp and the source video
hash. FFmpeg applies the source display rotation. The extractor preserves the full
field of view and aspect ratio, caps the long edge at 768 pixels, and exports an
optimized JPEG at quality 80. The images preserve natural changes in angle,
lighting, and background across the source footage. The original photos retain
their native resolution.

These are unannotated source media and extracted frames. No foreground masks,
training notebook, or train/validation/test assignments were supplied. Keep frames
from the same source video, and related captures of the same rice sample, in the
same evaluation split to avoid near-duplicate leakage.

## Retrieve or reproduce

```bash
git lfs pull --include="datasets/segmentation/**"
python -m pip install -r tools/requirements.txt
python tools/sync_segmentation_dataset.py
python tools/extract_segmentation_frames.py --fps 17
```

Run these commands from the repository root. Install FFmpeg and ffprobe for
extraction. The importer caches source videos in the ignored
`.segmentation-source/raw/videos/` directory. If you already have the original videos,
pass their directory to the extractor with `--video-dir`. The importer verifies existing files against the previous manifest before
reusing them. It rejects duplicate photo/video filenames rather than overwriting
unrelated sources. Extraction reuses unchanged outputs with matching checksums,
checks frame counts, and rejects colliding video stems. Refreshes do not delete
files removed from Drive or frames produced with other sampling settings; use a clean
checkout when changing intervals. JPEG bytes can vary across FFmpeg and Pillow versions.

The moisture-labelled lightbox data remains in the separate
[research repository](https://github.com/MonGZAZA/Rice-Moisture-Predict-via-Color).
The [deployable model](../../assets/models/README.md) remains under `assets/models/`.
