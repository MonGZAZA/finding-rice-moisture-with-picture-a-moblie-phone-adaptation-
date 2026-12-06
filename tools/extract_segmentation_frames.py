"""Sample source videos at a fixed rate, with per-image provenance."""

import argparse
from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
import subprocess
import tempfile

from PIL import Image

from sync_segmentation_dataset import DATASET, VIDEO_CACHE, sha256


def extract_video(source, source_path, source_hash, output_dir, every, ffmpeg, ffprobe):
    output_dir.mkdir(parents=True, exist_ok=True)
    info = json.loads(subprocess.check_output([
        ffprobe, "-v", "error", "-select_streams", "v:0", "-show_frames",
        "-show_entries", "frame=best_effort_timestamp_time", "-of", "json", str(source),
    ], text=True, encoding="utf-8"))
    frames = info["frames"]
    selected = list(range(0, len(frames), every))
    if not selected:
        raise RuntimeError(f"No decoded video frames: {source}")
    records = []
    with tempfile.TemporaryDirectory(prefix="frames-", dir=output_dir.parent) as tmp:
        pattern = str(Path(tmp) / "%06d.jpg")
        subprocess.run([
            ffmpeg, "-hide_banner", "-loglevel", "error", "-nostdin", "-i", str(source),
            "-map", "0:v:0", "-an", "-vf", f"select=not(mod(n\\,{every}))",
            "-fps_mode", "vfr", "-q:v", "2", "-map_metadata", "-1", pattern,
        ], check=True)
        images = sorted(Path(tmp).glob("*.jpg"))
        if len(images) != len(selected):
            raise RuntimeError(f"Frame count mismatch for {source}: {len(images)} != {len(selected)}")
        for image, index in zip(images, selected):
            dest = output_dir / f"{source.stem}_frame_{index:06d}.jpg"
            image.replace(dest)
            timestamp = frames[index].get("best_effort_timestamp_time")
            records.append({
                "path": dest.relative_to(DATASET).as_posix(),
                "source_video": source_path,
                "source_sha256": source_hash,
                "frame_index": index,
                "timestamp_seconds": float(timestamp) if timestamp is not None else None,
                "bytes": dest.stat().st_size,
                "sha256": sha256(dest),
            })
    return records


MAX_LONG_EDGE = 768
JPEG_QUALITY = 80


def write_compact_jpeg(source, destination):
    with Image.open(source) as image:
        image.thumbnail(
            (MAX_LONG_EDGE, MAX_LONG_EDGE), Image.Resampling.LANCZOS, reducing_gap=3
        )
        image.save(destination, "JPEG", quality=JPEG_QUALITY, optimize=True)


def extract_fixed_rate(source, record, output_dir, fps, ffmpeg):
    """Sample on a fixed output grid starting at time zero."""
    samples = []
    with tempfile.TemporaryDirectory(prefix="frames-", dir=output_dir.parent) as tmp:
        pattern = str(Path(tmp) / "%06d.jpg")
        subprocess.run([
            ffmpeg, "-hide_banner", "-loglevel", "error", "-nostdin",
            "-threads", "3", "-i", str(source), "-map", "0:v:0", "-an",
            "-vf", f"setpts=PTS-STARTPTS,fps={fps}:start_time=0",
            "-fps_mode", "passthrough", "-threads", "2", "-q:v", "2",
            "-map_metadata", "-1", "-start_number", "0", pattern,
        ], check=True)
        for image in sorted(Path(tmp).glob("*.jpg")):
            index = int(image.stem)
            dest = output_dir / f"{source.stem}_frame_{index:06d}.jpg"
            compressed = image.with_suffix(".compact")
            write_compact_jpeg(image, compressed)
            compressed.replace(dest)
            samples.append({
                "path": dest.relative_to(DATASET).as_posix(),
                "source_video": record["path"],
                "source_sha256": record["sha256"],
                "sample_index": index,
                "timestamp_seconds": index / fps,
                "bytes": dest.stat().st_size,
                "sha256": sha256(dest),
            })
    if not samples:
        raise RuntimeError(f"No sampled images: {source}")
    return samples


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sampling = parser.add_mutually_exclusive_group()
    sampling.add_argument("--fps", type=int, help="Samples per second (default: 17)")
    sampling.add_argument("--every", type=int, help="Sample every Nth decoded frame")
    parser.add_argument("--workers", type=int, default=3, help="Videos processed in parallel")
    parser.add_argument("--video-dir", type=Path, default=VIDEO_CACHE,
                        help="Directory containing the original source videos")
    parser.add_argument("--ffmpeg", default="ffmpeg")
    parser.add_argument("--ffprobe", default="ffprobe")
    args = parser.parse_args()
    if any(value is not None and value < 1 for value in (args.fps, args.every, args.workers)):
        parser.error("--fps, --every, and --workers must be positive")
    fps = (args.fps or 17) if args.every is None else None
    sampling_metadata = (
        {
            "frames_per_second": fps,
            "first_sample_index": 0,
            "max_long_edge_px": MAX_LONG_EDGE,
            "jpeg_quality": JPEG_QUALITY,
        }
        if fps is not None else {"every_n_frames": args.every, "first_frame_index": 0}
    )
    source_manifest = json.loads((DATASET / "manifest.json").read_text(encoding="utf-8"))
    version = subprocess.check_output([args.ffmpeg, "-version"], text=True).splitlines()[0]
    cached = {}
    frames_manifest = DATASET / "frames_manifest.json"
    if frames_manifest.exists():
        previous = json.loads(frames_manifest.read_text(encoding="utf-8"))
        if all(previous.get(key) == value for key, value in sampling_metadata.items()) and (
            previous["ffmpeg_version"] == version
        ):
            for image in previous["files"]:
                cached.setdefault(image["source_video"], []).append(image)
    videos = source_manifest["source_videos"]
    stems = [Path(r['path']).stem.lower() for r in videos]
    if len(stems) != len(set(stems)):
        raise RuntimeError('Video stems must be unique before extracting into the shared folder')
    folder = f"video_frames_{fps}fps" if fps is not None else "video_frames"
    output_dir = DATASET / "images" / folder
    output_dir.mkdir(parents=True, exist_ok=True)

    def process_video(record):
        source = args.video_dir / Path(record["path"]).name
        if sha256(source) != record["sha256"]:
            raise RuntimeError(f"Source checksum mismatch: {source}")
        existing = cached.get(record["path"], [])
        reusable = bool(existing) and all(
            image["source_sha256"] == record["sha256"]
            and (DATASET / image["path"]).is_file()
            and sha256(DATASET / image["path"]) == image["sha256"]
            for image in existing
        )
        if reusable:
            extracted = existing
        elif fps is not None:
            extracted = extract_fixed_rate(source, record, output_dir, fps, args.ffmpeg)
        else:
            extracted = extract_video(
                source, record["path"], record["sha256"], output_dir,
                args.every, args.ffmpeg, args.ffprobe,
            )
        for image in extracted:
            image['source_day'] = record.get('source_day')
        print(f"{source.name}: {len(extracted)} images", flush=True)
        return extracted

    with ThreadPoolExecutor(max_workers=args.workers) as executor:
        records = [image for video in executor.map(process_video, videos) for image in video]
    manifest = {
        **sampling_metadata,
        "ffmpeg_version": version,
        "video_count": len(videos), "image_count": len(records),
        "total_bytes": sum(r["bytes"] for r in records), "files": records,
    }
    temporary_manifest = frames_manifest.with_suffix(".json.tmp")
    temporary_manifest.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    temporary_manifest.replace(frames_manifest)
    print(f"Complete: {len(records)} images from {len(videos)} videos", flush=True)


if __name__ == "__main__":
    main()
