# -*- coding: utf-8 -*-
"""从音频生成 karazip 关卡（三难度）

用法:
  python tools/make_level_from_audio.py --wav tmp.wav --audio song.ogg \
      --id hanshuang --title 寒霜 --artist 素材库 --bpm 111 --out songs/hanshuang.karazip \
      [--cover cover.jpg]

做法：
  1. 读 wav（单声道/任意采样率），算 spectral flux 作为起音强度
  2. 用已知 BPM 找节拍相位（对齐 to 最强的拍点）
  3. 按 EZ / HD / IN 三档网格（1/1、1/2、1/4）与阈值铺音符
  4. 写 charts/*.json + manifest + 音频，打成 karazip
"""
import argparse
import hashlib
import json
import os
import wave
import zipfile

import numpy as np

FORMAT = "karazip"
CHART_FORMAT = "karazip-chart"
VERSION = 1
LANES = 4


# ---------------- 音频 ----------------

def read_wav(path):
    with wave.open(path, "rb") as w:
        sr = w.getframerate()
        ch = w.getnchannels()
        sw = w.getsampwidth()
        raw = w.readframes(w.getnframes())
    if sw == 2:
        data = np.frombuffer(raw, dtype="<i2").astype(np.float32) / 32768.0
    elif sw == 1:
        data = (np.frombuffer(raw, dtype=np.uint8).astype(np.float32) - 128.0) / 128.0
    elif sw == 4:
        data = np.frombuffer(raw, dtype="<i4").astype(np.float32) / 2147483648.0
    else:
        raise ValueError("unsupported sample width %d" % sw)
    if ch > 1:
        data = data.reshape(-1, ch).mean(axis=1)
    return data, sr


def onset_envelope(y, sr, win=1024, hop=256):
    if len(y) < win:
        return np.zeros(1), np.zeros(1)
    n = 1 + (len(y) - win) // hop
    idx = np.arange(win)[None, :] + hop * np.arange(n)[:, None]
    frames = y[idx] * np.hanning(win)[None, :]
    spec = np.abs(np.fft.rfft(frames, axis=1))
    flux = np.sum(np.maximum(0.0, np.diff(spec, axis=0)), axis=1)
    flux = np.concatenate([[0.0], flux])
    if flux.max() > 0:
        flux /= flux.max()
    times = (np.arange(n) * hop + win / 2.0) / sr
    return times, flux


def strength_at(times, flux, t, half=0.045):
    lo = np.searchsorted(times, t - half)
    hi = np.searchsorted(times, t + half)
    if hi <= lo:
        return 0.0
    return float(flux[lo:hi].max())


def find_beat_phase(y, sr, bpm):
    times, flux = onset_envelope(y, sr)
    beat = 60.0 / bpm
    best_off, best_score = 0.0, -1.0
    for off in np.arange(0.0, beat, 0.01):
        ts = np.arange(off, times[-1] if len(times) else 0.0, beat)
        if len(ts) == 0:
            continue
        score = 0.0
        for t in ts:
            i = np.searchsorted(times, t)
            if i < len(flux):
                score += flux[i]
        score /= len(ts)
        if score > best_score:
            best_score, best_off = score, float(off)
    return best_off, times, flux


# ---------------- 谱面 ----------------

def build_notes(diff, bpm, duration, times, flux, rng, phase=0.0):
    beat = 60.0 / bpm
    if diff == "ez":
        divs, thresh, min_gap, chord_p = 1.0, 0.55, 0.24, 0.0
    elif diff == "hd":
        divs, thresh, min_gap, chord_p = 2.0, 0.40, 0.13, 0.12
    else:
        divs, thresh, min_gap, chord_p = 4.0, 0.30, 0.075, 0.22

    # 自适应阈值：按强度分位数，再与固定阈值取较低者，保证稀疏段也有内容
    sample = []
    t = 0.0
    while t < duration:
        sample.append(strength_at(times, flux, t))
        t += beat / divs
    if sample:
        pct = float(np.percentile(sample, 55 if diff == "ez" else 45))
        thresh = min(thresh, max(pct, 0.05))

    notes = []
    last_t = -10.0
    last_lane = -1
    streak = 0
    t = phase if phase < beat else phase - beat
    step = beat / divs
    while t < duration - 0.25:
        if t >= 0.0:
            s = strength_at(times, flux, t)
            on_beat = abs(((t - phase) / beat) - round((t - phase) / beat)) < 1e-6
            take = s >= thresh or (on_beat and diff != "ez")
            if diff == "ez" and on_beat and s > 0.2:
                take = True
            if take and (t - last_t) >= min_gap:
                lane = int(rng.integers(0, LANES))
                if lane == last_lane:
                    streak += 1
                else:
                    streak = 0
                if streak >= 2:
                    lane = (lane + 1) % LANES
                    streak = 0
                notes.append({"t": round(t, 3), "lane": lane, "type": "tap"})
                if diff != "ez" and s > 0.75 and rng.random() < chord_p + 0.15:
                    lane2 = (lane + 2) % LANES
                    notes.append({"t": round(t, 3), "lane": lane2, "type": "tap"})
                last_t = t
                last_lane = lane
        t += step
    notes.sort(key=lambda n: (n["t"], n["lane"]))
    notes = add_holds(notes, bpm, duration, diff, rng)
    notes = add_catches(notes, diff, rng)
    notes.sort(key=lambda n: (n["t"], n["lane"]))
    return notes


def add_holds(notes, bpm, duration, diff, rng):
    """把一部分单点升级成长条（黄键），按 Phigros 的"按住到白尾"逻辑"""
    beat = 60.0 / bpm
    prob = {"ez": 0.12, "hd": 0.16, "in": 0.18}.get(diff, 0.15)
    by_lane = {}
    for n in notes:
        by_lane.setdefault(n["lane"], []).append(n)
    for n in notes:
        if rng.random() > prob:
            continue
        length = beat * (2 if rng.random() < 0.25 else 1)
        end = n["t"] + length
        if end > duration - 0.3:
            continue
        blocked = False
        for m in by_lane[n["lane"]]:
            if m is n:
                continue
            if n["t"] + 0.02 < m["t"] <= end + 0.05:
                blocked = True
                break
        if blocked:
            continue
        n["type"] = "hold"
        n["end"] = round(end, 3)
    return notes


def add_catches(notes, diff, rng):
    """再把一部分单点改成黄键（catch：只看是否按住）"""
    cp = {"ez": 0.06, "hd": 0.08, "in": 0.10}.get(diff, 0.08)
    for n in notes:
        if n.get("type", "tap") == "tap" and rng.random() <= cp:
            n["type"] = "catch"
    return notes


def level_for(notes, duration):
    if duration <= 0:
        return 1
    nps = len(notes) / duration
    return int(max(1, min(15, round(nps * 2.6 + 1.5))))


# ---------------- 打包 ----------------

def write_pack(out_path, song, charts, audio_bytes, audio_name, cover_path=None):
    manifest = {
        "format": FORMAT,
        "version": VERSION,
        "created_by": "make_level_from_audio.py",
        "song": song,
    }
    os.makedirs(os.path.dirname(os.path.abspath(out_path)), exist_ok=True)
    with zipfile.ZipFile(out_path, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("manifest.json", json.dumps(manifest, ensure_ascii=False, indent=2))
        for diff, notes in charts.items():
            chart = {"format": CHART_FORMAT, "version": VERSION,
                     "bpm": song["bpm"], "offset": 0.0, "notes": notes}
            z.writestr("charts/%s.json" % diff, json.dumps(chart, ensure_ascii=False, indent=1))
        z.writestr(audio_name, audio_bytes)
        if cover_path and os.path.isfile(cover_path):
            with open(cover_path, "rb") as f:
                z.writestr("cover" + os.path.splitext(cover_path)[1], f.read())
    return out_path


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--wav", required=True)
    ap.add_argument("--audio", required=True, help="打包进包的音频文件")
    ap.add_argument("--id", required=True)
    ap.add_argument("--title", required=True)
    ap.add_argument("--artist", default="素材库")
    ap.add_argument("--bpm", type=float, required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--cover", default="")
    ap.add_argument("--approach", type=float, default=1.2)
    ap.add_argument("--perfect-ms", type=float, default=60.0)
    ap.add_argument("--good-ms", type=float, default=120.0)
    args = ap.parse_args()

    y, sr = read_wav(args.wav)
    duration = len(y) / float(sr)
    phase, times, flux = find_beat_phase(y, sr, args.bpm)
    seed = int(hashlib.md5(args.id.encode("utf-8")).hexdigest()[:8], 16)
    rng = np.random.default_rng(seed)

    charts = {}
    for diff in ["ez", "hd", "in"]:
        charts[diff] = build_notes(diff, args.bpm, duration, times, flux, rng, phase)

    song = {
        "id": args.id,
        "title": args.title,
        "artist": args.artist,
        "bpm": args.bpm,
        "duration": round(duration, 3),
        "approach": args.approach,
        "audio": "audio/" + os.path.basename(args.audio),
        "judge": {"perfect_ms": args.perfect_ms, "good_ms": args.good_ms},
        "difficulties": {
            d: {"chart": "charts/%s.json" % d, "level": level_for(charts[d], duration)}
            for d in ["ez", "hd", "in"]
        },
    }
    if args.cover:
        song["cover"] = "cover" + os.path.splitext(args.cover)[1]

    with open(args.audio, "rb") as f:
        audio_bytes = f.read()
    write_pack(args.out, song, charts, audio_bytes, song["audio"], args.cover or None)

    print(json.dumps({
        "out": args.out, "duration": round(duration, 2), "beat_phase": round(phase, 3),
        "notes": {d: len(charts[d]) for d in charts},
        "levels": {d: song["difficulties"][d]["level"] for d in song["difficulties"]},
    }, ensure_ascii=False))


if __name__ == "__main__":
    main()
