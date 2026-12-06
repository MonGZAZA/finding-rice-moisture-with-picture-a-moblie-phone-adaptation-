"""Download the public segmentation collection and record its provenance.

Install tools/requirements.txt first. Run from any working directory.
Existing files are verified against the previous manifest before reuse.
"""

import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
from pathlib import Path
import re
import shutil
import urllib.request

import gdown

FOLDER_ID = "1OiMFgZN_q3j0Z2iFKm6Kd02dQSdumCNT"
ROOT = Path(__file__).resolve().parents[1]
DATASET = ROOT / "datasets" / "segmentation"
VIDEO_CACHE = ROOT / ".segmentation-source" / "raw" / "videos"
PHOTO_SUFFIXES = {".jpg", ".jpeg", ".heic"}
VIDEO_SUFFIXES = {".mov", ".mp4"}


def sha256(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def download_public_media(file_id, dest):
    """Use bounded HTTP ranges so large source videos can transfer reliably."""
    url = f"https://drive.usercontent.google.com/download?id={file_id}&export=download&confirm=t"
    partial = dest.with_name(dest.name + ".part")
    # Resume a completed prefix left by an interrupted transfer.
    candidates = list(dest.parent.glob(dest.name + "*.part"))
    if candidates:
        candidate = max(candidates, key=lambda p: p.stat().st_size)
        existing_size = partial.stat().st_size if partial.exists() else 0
        if candidate != partial and candidate.stat().st_size > existing_size:
            shutil.copyfile(candidate, partial)
    start = partial.stat().st_size if partial.exists() else 0
    total = None
    with partial.open("ab") as output:
        while True:
            for attempt in range(4):
                try:
                    request = urllib.request.Request(
                        url + f"&offset={start}&attempt={attempt}",
                        headers={"Range": f"bytes={start}-{start + 1024 * 1024 - 1}"},
                    )
                    with urllib.request.urlopen(request, timeout=20) as response:
                        if "text/html" in response.headers.get("Content-Type", ""):
                            raise RuntimeError("Drive returned a confirmation page")
                        match = re.fullmatch(r"bytes (\d+)-(\d+)/(\d+)", response.headers.get("Content-Range", ""))
                        if response.status == 206:
                            if not match or int(match[1]) != start:
                                raise RuntimeError("Unexpected HTTP byte range")
                            expected = int(match[2]) - start + 1
                            total = int(match[3])
                        elif response.status == 200 and start == 0:
                            expected = int(response.headers.get("Content-Length", 0)) or None
                            total = expected
                        else:
                            raise RuntimeError("Server did not honor download range")
                        data = response.read()
                        if expected is not None and len(data) != expected:
                            raise RuntimeError("Incomplete download range")
                        if not data:
                            raise RuntimeError("Empty download range")
                        output.write(data)
                        output.flush()
                        start += len(data)
                        done = response.status == 200 or start == total
                    break
                except (OSError, RuntimeError) as error:
                    if attempt == 3:
                        raise RuntimeError(f"Range download failed at byte {start}: {error}") from error
            if done:
                break
    if total is not None and partial.stat().st_size != total:
        raise RuntimeError("Incomplete media file")
    partial.replace(dest)
    return str(dest)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--workers", type=int, default=4)
    args = parser.parse_args()
    photos = DATASET / "raw" / "photos"
    manifest_path = DATASET / "manifest.json"
    previous = {}
    if manifest_path.exists():
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
        previous = {r["path"]: r for r in manifest["files"] + manifest.get("source_videos", [])}
    files = gdown.download_folder(id=FOLDER_ID, skip_download=True, quiet=True)
    if not files:
        raise RuntimeError("Drive returned no files; manifest was not changed")

    files = [entry for entry in files if Path(entry.path).suffix.lower() in PHOTO_SUFFIXES | VIDEO_SUFFIXES]
    if not files:
        raise RuntimeError("Drive returned no supported media; manifest was not changed")
    destinations = [(Path(f.path).suffix.lower() in VIDEO_SUFFIXES, Path(f.path).name.lower()) for f in files]
    if len(set(destinations)) != len(destinations):
        raise RuntimeError("Duplicate source filenames; resolve before importing")

    def download(entry):
        original = Path(entry.path)
        directory = VIDEO_CACHE if original.suffix.lower() in VIDEO_SUFFIXES else photos
        dest = (directory / original.name).resolve()
        if not dest.is_relative_to(directory.resolve()):
            raise ValueError(f"Unsafe download path: {dest}")
        rel = f"raw/{directory.name}/{original.name}"
        old = previous.get(rel)
        reusable = (old and dest.is_file() and dest.stat().st_size == old["bytes"]
                    and sha256(dest) == old["sha256"] and entry.id == old["drive_id"])
        if not reusable:
            dest.parent.mkdir(parents=True, exist_ok=True)
            # gdown writes to a temporary file and renames after completion.
            result = None
            # The public uc endpoint can work when gdown's confirmation parser fails.
            try:
                result = download_public_media(entry.id, dest)
            except (OSError, RuntimeError) as error:
                print(f"Range download retry via gdown for {rel}: {error}", flush=True)
            if result is None:
                result = gdown.download(id=entry.id, output=str(dest), quiet=True,
                                        resume=True, timeout=120, retries=3)
            if result is None:
                raise RuntimeError(f"Download failed: {rel}")
        if not dest.is_file() or not dest.stat().st_size:
            raise RuntimeError(f"Empty or missing file: {rel}")
        with dest.open("rb") as stream:
            header = stream.read(512).lstrip().lower()
        if header.startswith((b"<!doctype html", b"<html")):
            raise RuntimeError(f"Drive returned HTML instead of media: {rel}")
        record = {"path": rel, "source_day": original.parts[0], "drive_id": entry.id,
                  "source_url": f"https://drive.google.com/file/d/{entry.id}/view",
                  "bytes": dest.stat().st_size, "sha256": sha256(dest)}
        print(f"Verified {rel} ({record['bytes']} bytes)", flush=True)
        return record

    with ThreadPoolExecutor(max_workers=max(1, args.workers)) as pool:
        records = sorted(pool.map(download, files), key=lambda r: r["path"])
    photos = [r for r in records if r["path"].startswith("raw/photos/")]
    source_videos = [r for r in records if r["path"].startswith("raw/videos/")]
    manifest = {"source_folder": f"https://drive.google.com/drive/folders/{FOLDER_ID}",
                "description": "Original photos; source videos are listed separately for frame provenance.",
                "file_count": len(photos), "total_bytes": sum(r["bytes"] for r in photos),
                "files": photos, "source_videos": source_videos}
    manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(f"Complete: {len(photos)} original photos and {len(source_videos)} cached videos", flush=True)


if __name__ == "__main__":
    main()
