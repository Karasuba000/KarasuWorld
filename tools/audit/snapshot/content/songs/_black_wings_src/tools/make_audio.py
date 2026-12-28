# -*- coding: utf-8 -*-
"""把魔王曲原始 WAV 规范化为游戏用 OGG。

- 保留 44.1kHz / 双声道
- 峰值压到 -1.0 dBFS，避免原文件 0dB 贴顶在手机上破音
- OGG Vorbis，分块写入（libsndfile 一次性写长文件会栈溢出）
"""
from pathlib import Path
import numpy as np
import soundfile as sf

SRC = Path(r"F:\新建文件夹 (6)\Black Wings 2026-12-01 16_45_53.wav")
DST = Path(r"E:\乌羽世界\乌羽世界-godot\content\songs\_black_wings_src\audio\black_wings.ogg")

y, sr = sf.read(SRC, always_2d=True, dtype="float64")
assert sr == 44100, sr
peak = float(np.max(np.abs(y)))
gain = (10 ** (-3.0 / 20.0)) / max(peak, 1e-9)
y = (y * gain).astype(np.float32)
y = np.clip(y, -0.708, 0.708)

DST.parent.mkdir(parents=True, exist_ok=True)
chunk = 44100 * 5
with sf.SoundFile(DST, "w", samplerate=sr, channels=2, format="OGG", subtype="VORBIS") as out:
    for i in range(0, len(y), chunk):
        out.write(y[i:i + chunk])

print("peak", peak, "gain_db", round(20 * np.log10(gain), 3))
print("out", DST, DST.stat().st_size, "bytes")
data, out_sr = sf.read(DST, always_2d=True)
print("readback", data.shape, out_sr, "seconds", round(len(data) / out_sr, 3),
      "peak", round(float(np.max(np.abs(data))), 4))

