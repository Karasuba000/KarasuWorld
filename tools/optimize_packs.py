"""Release-only audio slimming for karazip packs.

Only touches a build staging directory: 320 kbps MP3 tracks are re-encoded to
Ogg Vorbis ~128 kbps, the manifest audio path is updated, and the karazip is
rewritten atomically. Source masters under content/songs are never modified.

Usage:
    python tools/optimize_packs.py <stage-songs-dir>
"""

import io
import json
import os
import shutil
import subprocess
import sys
import tempfile
import zipfile

import imageio_ffmpeg

FFMPEG = imageio_ffmpeg.get_ffmpeg_exe()
TARGET_KBPS = 128
SKIP_EXT = {".ogg"}


def probe_mp3_kbps(info, duration):
    if duration <= 0:
        return 999
    return info.file_size * 8 / duration / 1000


def transcode(src_path):
    fd, out_path = tempfile.mkstemp(suffix=".ogg")
    os.close(fd)
    cmd = [
        FFMPEG, "-hide_banner", "-loglevel", "error", "-y",
        "-i", src_path,
        "-map_metadata", "-1",
        "-ac", "2", "-ar", "44100",
        "-c:a", "libvorbis", "-q:a", "4",
        out_path,
    ]
    proc = subprocess.run(cmd, capture_output=True)
    if proc.returncode != 0:
        os.remove(out_path)
        raise RuntimeError(proc.stderr.decode("utf-8", "replace")[-400:])
    return out_path


def rewrite_pack(pack_path, audio_entry, new_audio_path, new_entry, manifest):
    tmp_fd, tmp_path = tempfile.mkstemp(suffix=".karazip", dir=os.path.dirname(pack_path))
    os.close(tmp_fd)
    with zipfile.ZipFile(pack_path, "r") as zin, zipfile.ZipFile(
        tmp_path, "w", zipfile.ZIP_DEFLATED, compresslevel=6
    ) as zout:
        for item in zin.infolist():
            if item.filename == audio_entry:
                continue
            if item.filename == "manifest.json":
                data = json.dumps(manifest, ensure_ascii=False, indent=1).encode("utf-8")
            else:
                data = zin.read(item.filename)
            zout.writestr(item.filename, data, compress_type=zipfile.ZIP_DEFLATED)
        zout.write(new_audio_path, new_entry, compress_type=zipfile.ZIP_STORED)
    os.replace(tmp_path, pack_path)


def optimize(pack_path):
    with zipfile.ZipFile(pack_path, "r") as z:
        manifest = json.loads(z.read("manifest.json").decode("utf-8-sig"))
        song = manifest.get("song", {})
        audio_entry = str(song.get("audio", ""))
        if not audio_entry or audio_entry not in z.namelist():
            return False
        info = z.getinfo(audio_entry)
        duration = float(song.get("duration", 0.0))
        ext = os.path.splitext(audio_entry)[1].lower()
        if ext in SKIP_EXT or probe_mp3_kbps(info, duration) < 170:
            return False
        raw = z.read(audio_entry)

    fd, src_path = tempfile.mkstemp(suffix=ext)
    os.close(fd)
    with open(src_path, "wb") as f:
        f.write(raw)
    out_path = None
    try:
        out_path = transcode(src_path)
        old_size = info.file_size
        new_size = os.path.getsize(out_path)
        if new_size >= old_size * 0.82:
            return False
        new_entry = os.path.splitext(audio_entry)[0] + ".ogg"
        song["audio"] = new_entry
        manifest["song"] = song
        rewrite_pack(pack_path, audio_entry, out_path, new_entry, manifest)
        print(
            "SLIM %s %.1fMB -> %.1fMB (%s -> %s)"
            % (os.path.basename(pack_path), old_size / 1048576.0,
               new_size / 1048576.0, audio_entry, new_entry)
        )
        return True
    finally:
        os.remove(src_path)
        if out_path and os.path.exists(out_path):
            os.remove(out_path)


def main():
    root = sys.argv[1] if len(sys.argv) > 1 else ""
    if not root or not os.path.isdir(root):
        raise SystemExit("stage songs dir not found")
    changed = 0
    total = 0
    for dirpath, _dirs, files in os.walk(root):
        for name in files:
            if not name.endswith(".karazip"):
                continue
            total += 1
            if optimize(os.path.join(dirpath, name)):
                changed += 1
    print("DONE packs=%d slimmed=%d" % (total, changed))


if __name__ == "__main__":
    main()
