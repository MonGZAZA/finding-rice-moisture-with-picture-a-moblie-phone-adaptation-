"""Extract frame 0 and every Nth decoded frame, with per-image provenance."""

import argparse
import json
from pathlib import Path
import subprocess
import tempfile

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


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--every", type=int, default=30, help="Decoded-frame interval (default: 30)")
    parser.add_argument("--video-dir", type=Path, default=VIDEO_CACHE,
                        help="Directory containing the original source videos")
    parser.add_argument("--ffmpeg", default="ffmpeg")
    parser.add_argument("--ffprobe", default="ffprobe")
    args = parser.parse_args()
    if args.every < 1:
        parser.error("--every must be positive")
    source_manifest = json.loads((DATASET / "manifest.json").read_text(encoding="utf-8"))
    version = subprocess.check_output([args.ffmpeg, "-version"], text=True).splitlines()[0]
    cached = {}
    frames_manifest = DATASET / "frames_manifest.json"
    if frames_manifest.exists():
        previous = json.loads(frames_manifest.read_text(encoding="utf-8"))
        if previous["every_n_frames"] == args.every and previous["ffmpeg_version"] == version:
            for image in previous["files"]:
                cached.setdefault(image["source_video"], []).append(image)
    records = []
    videos = source_manifest["source_videos"]
    stems = [Path(r['path']).stem.lower() for r in videos]
    if len(stems) != len(set(stems)):
        raise RuntimeError('Video stems must be unique before extracting into the shared folder')
    for record in videos:
        source = args.video_dir / Path(record["path"]).name
        if sha256(source) != record["sha256"]:
            raise RuntimeError(f"Source checksum mismatch: {source}")
        output_dir = DATASET / "images" / "video_frames"
        existing = cached.get(record["path"], [])
        reusable = bool(existing) and all(
            image["source_sha256"] == record["sha256"]
            and (DATASET / image["path"]).is_file()
            and sha256(DATASET / image["path"]) == image["sha256"]
            for image in existing
        )
        extracted = existing if reusable else extract_video(
            source, record["path"], record["sha256"], output_dir,
            args.every, args.ffmpeg, args.ffprobe,
        )
        for image in extracted:
            image['source_day'] = record.get('source_day')
        records.extend(extracted)
        print(f"{source.name}: {len(extracted)} images", flush=True)
    manifest = {
        "every_n_frames": args.every, "first_frame_index": 0,
        "ffmpeg_version": version,
        "video_count": len(videos), "image_count": len(records),
        "total_bytes": sum(r["bytes"] for r in records), "files": records,
    }
    (DATASET / "frames_manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(f"Complete: {len(records)} images from {len(videos)} videos", flush=True)


if __name__ == "__main__":
    main()
