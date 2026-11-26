# Segmentation image collection

Original media comes from the project's [Drive Segment folder](https://drive.google.com/drive/folders/1OiMFgZN_q3j0Z2iFKm6Kd02dQSdumCNT).
All photos are together, all source videos are together, and all extracted images
are together. The original collection days are retained as `source_day` metadata;
they do not create folders or evaluation splits.

```text
segmentation/
├── README.md
├── manifest.json               # Original IDs, URLs, source days, sizes, SHA-256
├── frames_manifest.json        # Video, frame number, timestamp, sizes, SHA-256
├── raw/
│   ├── photos/                 # 62 HEIC + 12 JPEG originals
│   └── videos/                 # 11 MOV + 6 MP4 originals
└── images/
    └── video_frames/           # 703 JPEGs, together in one folder
```

The original 91 files occupy 1,766,633,002 bytes; the 703 JPEG frames occupy
427,014,054 bytes. Media is tracked with Git LFS and is not packaged with the app.

## Extracted images

Videos provide additional images at decoded frame indices **0, 30, 60, …**.
This is every 30 frames, not a fixed time interval. Filenames such as
`IMG_0002_frame_000030.jpg` identify the source video and zero-based frame index.
The manifest also records its timestamp and source video hash. FFmpeg applies the
source display rotation, keeps native resolution, strips copied metadata, and uses
JPEG quality 2. The raw originals are preserved without conversion.

These are unannotated source media and extracted frames. No foreground masks,
training notebook, or train/validation/test assignments were supplied. Keep frames
from the same source video, and related captures of the same rice sample, in the
same evaluation split to avoid near-duplicate leakage.

## Retrieve or reproduce

```bash
git lfs pull --include="datasets/segmentation/**"
python -m pip install -r tools/requirements.txt
python tools/sync_segmentation_dataset.py
python tools/extract_segmentation_frames.py --every 30
```

Install FFmpeg and ffprobe before extraction. Run these commands from the repository
root. The importer verifies existing files against the previous manifest before
reusing them. It rejects duplicate photo/video filenames rather than overwriting
unrelated sources. Extraction reuses unchanged outputs with matching checksums,
checks frame counts, and rejects colliding video stems. Refreshes do not delete
files removed from Drive or frames produced with a previous interval; use a clean
checkout when changing intervals. JPEG bytes can vary across FFmpeg versions.

The moisture-labelled lightbox data remains in the separate
[research repository](https://github.com/MonGZAZA/Rice-Moisture-Predict-via-Color).
The [deployable model](../../assets/models/README.md) remains under `assets/models/`.
