# Rice-paddy segmentation collection

Original media imported from the project's [Drive Segment folder](https://drive.google.com/drive/folders/1OiMFgZN_q3j0Z2iFKm6Kd02dQSdumCNT).
Collection-day folders and original filenames are preserved. Media is stored
with Git LFS and is not included in the Flutter app bundle.

```text
datasets/segmentation/
├── README.md
├── manifest.json       # Source file IDs/URLs, sizes, SHA-256 checksums
├── frames_manifest.json # Per-frame video/frame/timestamp/checksum provenance
├── images/video_frames/ # JPEG images sampled every 30 frames, by day/video
└── raw/
    ├── Day0/
    ├── Day1/
    ├── Day2/
    └── Day 3/
```

The collection contains HEIC/JPEG photos and MOV/MP4 videos. These are raw source
media supplied for the segmentation project, not a complete annotated benchmark.
No segmentation masks, annotation project, original frame-extraction recipe, training
notebook, or train/validation/test assignments were supplied in this folder.
The folder names identify collection days; they do not define evaluation splits.

The moisture-labelled color-regression dataset is maintained separately in the
[research repository](https://github.com/MonGZAZA/Rice-Moisture-Predict-via-Color).
Do not assume that these media have moisture labels or that every imported file
was used to train the deployed model.

## Imported snapshot

| Material | Count | Bytes |
| --- | ---: | ---: |
| Original photos (62 HEIC + 12 JPEG) and videos (11 MOV + 6 MP4) | 91 | 1,766,633,002 |
| JPEG images extracted every 30 frames from all 17 videos | 703 | 427,014,054 |

## Obtain and verify the media

```bash
git lfs install
git lfs pull
```

`manifest.json` records every imported file's dataset-relative path, original
Drive ID and URL, byte count, and SHA-256 checksum. Its count and total size describe
the imported snapshot. Original media bytes are preserved, including embedded
metadata. No additional dataset license is asserted by this import.

To refresh from Drive and regenerate the manifest:

```bash
python -m pip install -r tools/requirements.txt
python tools/sync_segmentation_dataset.py
```

Run these commands from the repository root. Review new files and manifest changes
before committing a refresh. The script verifies existing files against the
previous manifest, downloads new or changed entries, and writes a new manifest
only when every listed download succeeds. It does not remove files that have
disappeared from Drive.

Deployable weights and the documented app inference contract are in
[`assets/models/`](../../assets/models/README.md).

## Dataset workflow

```mermaid
flowchart LR
    A[Original photos] --> D[Images for annotation]
    B[Source videos] --> C[Extract every 30 frames]
    C --> D
    D --> E[Foreground masks required for training]
    E --> F[Custom segmentation model]
    F --> G[Mobile foreground selection]
```

The import provides the original media and extracted frames. The annotation and
training steps are shown for context; their files are not included in this snapshot.

## Extracted training images

Videos are source material for generating additional images. The committed JPEG
frames are sampled at decoded frame indices **0, 30, 60, …**, as requested by the
project owner. This is a frame interval, not a fixed time interval: 30 frames is
about one second for a 30 fps video, but timestamps can differ for other frame rates.
FFmpeg applies the source display rotation; JPEG quality is set to 2. Original
photos remain in `raw/` without conversion. Video-derived JPEGs are in
`images/video_frames/<day>/<video-stem>/` and are tracked with Git LFS.

To reproduce the extracted images, install FFmpeg (including ffprobe), then run:

```bash
python tools/extract_segmentation_frames.py --every 30
```

`frames_manifest.json` records the extraction interval, FFmpeg version, source
video hash, zero-based decoded frame index, source timestamp, output size and hash.
JPEG bytes may vary across FFmpeg versions. The script verifies each source video
against the raw manifest and checks extracted frame counts against ffprobe.
It overwrites matching output names but does not remove old frames from a different
interval; use a clean checkout to reproduce this snapshot with another interval.

These additional images still need foreground annotations before supervised
segmentation training. Keep all frames from the same video in the same evaluation
split, and group related captures of the same rice sample together, to prevent
near-duplicate images from leaking between training and evaluation sets.
