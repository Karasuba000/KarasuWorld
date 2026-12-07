"""Precompute waveform peak caches for the chart editor.

Reads every karazip under songs/ and content/songs/, decodes its audio with
miniaudio, and writes assets/waveforms/<song-id>.json (2048 normalized peaks).
Run from the project root:

    python tools/gen_waveforms.py
"""

import io
import json
import os
import zipfile

import miniaudio

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "waveforms")
BUCKETS = 2048


def iter_packs():
    for base in ("songs", os.path.join("content", "songs")):
        for dirpath, _dirs, files in os.walk(os.path.join(ROOT, base)):
            for name in files:
                if name.endswith(".karazip"):
                    yield os.path.join(dirpath, name)


def peaks_for(data):
    decoded = miniaudio.decode(
        data,
        nchannels=1,
        sample_rate=8000,
        output_format=miniaudio.SampleFormat.SIGNED16,
    )
    samples = decoded.samples
    total = len(samples)
    if total == 0:
        return 0.0, []
    peaks = []
    step = max(1.0, total / float(BUCKETS))
    for i in range(BUCKETS):
        start = int(i * step)
        end = min(total, max(start + 1, int((i + 1) * step)))
        peak = 0
        for j in range(start, end):
            value = samples[j]
            if value < 0:
                value = -value
            if value > peak:
                peak = value
        peaks.append(round(peak / 32768.0, 4))
    return round(total / 8000.0, 3), peaks


def main():
    os.makedirs(OUT, exist_ok=True)
    done = 0
    for pack in iter_packs():
        with zipfile.ZipFile(pack) as z:
            names = z.namelist()
            if "manifest.json" not in names:
                continue
            manifest = json.loads(z.read("manifest.json").decode("utf-8-sig"))
            song = manifest.get("song", {})
            sid = str(song.get("id", "")).strip()
            audio = str(song.get("audio", "")).strip()
            if not sid or not audio or audio not in names:
                continue
            target = os.path.join(OUT, sid + ".json")
            if os.path.exists(target):
                done += 1
                continue
            duration, peaks = peaks_for(z.read(audio))
            payload = {"id": sid, "duration": duration, "buckets": BUCKETS, "peaks": peaks}
            with io.open(target, "w", encoding="utf-8", newline="\n") as f:
                json.dump(payload, f, ensure_ascii=False, separators=(",", ":"))
            done += 1
            print("OK", sid, os.path.basename(pack), "%.1fs" % duration)
    print("TOTAL", done)


if __name__ == "__main__":
    main()
