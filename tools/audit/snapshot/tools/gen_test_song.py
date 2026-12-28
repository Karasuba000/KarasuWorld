# -*- coding: utf-8 -*-
"""生成框架内置测试曲「测试节拍」，并打成 songs/test_beat.karazip
用法: python tools/gen_test_song.py
产物:
  songs/_source/test_beat/   目录源（编辑器可继续改）
  songs/test_beat.karazip    实际进曲库的独立关卡包
"""
import json
import math
import os
import struct
import sys
import wave

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)

import karazip  # noqa: E402  (tools/karazip.py)

SONG_DIR = os.path.join(ROOT, "songs", "_source", "test_beat")
PACK_PATH = os.path.join(ROOT, "songs", "test_beat.karazip")


def mulberry32(seed):
    state = seed & 0xFFFFFFFF

    def rnd():
        nonlocal state
        state = (state + 0x6D2B79F5) & 0xFFFFFFFF
        t = state
        t = ((t ^ (t >> 15)) * (t | 1)) & 0xFFFFFFFF
        t ^= (t + ((t ^ (t >> 7)) * (t | 61))) & 0xFFFFFFFF
        return ((t ^ (t >> 14)) & 0xFFFFFFFF) / 4294967296.0

    return rnd


BPM = 120
BEAT = 0.5
N_BEATS = 64
DURATION = 32.0
SR = 44100


def gen_chart(single_p, double_p, seed):
    r = mulberry32(seed)
    notes = []
    for b in range(N_BEATS):
        t = round(b * BEAT, 3)
        lanes = []
        if r() < single_p:
            lanes.append(int(r() * 4))
        if r() < double_p:
            l2 = int(r() * 4)
            if l2 not in lanes:
                lanes.append(l2)
        lanes.sort()
        for l in lanes:
            notes.append({"t": t, "lane": l})
    return notes


def write_json(name, obj):
    path = os.path.join(SONG_DIR, name)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(obj, f, ensure_ascii=False, indent=2)
    print("write", path)


def main():
    os.makedirs(SONG_DIR, exist_ok=True)

    ez = gen_chart(0.30, 0.07, 20261012)
    hd = gen_chart(0.55, 0.22, 20261013)

    write_json("song.json", {
        "id": "test_beat",
        "title": "测试节拍",
        "artist": "框架内置 · 占位曲（上传真实歌曲后可删除）",
        "bpm": BPM,
        "duration": DURATION,
        "audio": "audio.wav",
        "approach": 1.2,
        "difficulties": {
            "ez": {"chart": "chart_ez.json", "level": 3},
            "hd": {"chart": "chart_hd.json", "level": 8},
        },
    })
    write_json("chart_ez.json", {"format": karazip.CHART_FORMAT, "version": karazip.VERSION,
                                 "bpm": BPM, "offset": 0.0, "notes": ez})
    write_json("chart_hd.json", {"format": karazip.CHART_FORMAT, "version": karazip.VERSION,
                                 "bpm": BPM, "offset": 0.0, "notes": hd})

    n = int(DURATION * SR)
    frames = bytearray()
    for i in range(n):
        t = i / SR
        s = 0.0
        beat_idx = int(t / BEAT)
        if 0 <= beat_idx < N_BEATS:
            dt = t - beat_idx * BEAT
            if 0.0 <= dt <= 0.06:
                freq = 440.0 if beat_idx % 8 == 0 else 880.0
                s += 0.5 * math.sin(2.0 * math.pi * freq * dt) * (1.0 - dt / 0.06)
        v = int(max(-1.0, min(1.0, s)) * 32767.0)
        frames += struct.pack("<h", v)

    wav_path = os.path.join(SONG_DIR, "audio.wav")
    with wave.open(wav_path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(bytes(frames))
    print("write", wav_path, len(frames), "samples | ez=%d hd=%d notes" % (len(ez), len(hd)))

    ok, msg = karazip.pack_dir(SONG_DIR, PACK_PATH, created_by="gen_test_song.py")
    print(("已打包 " if ok else "打包失败 ") + str(msg))
    if ok:
        res = karazip.validate(PACK_PATH)
        print("校验:", "通过" if res["ok"] else res["errors"])


if __name__ == "__main__":
    main()
