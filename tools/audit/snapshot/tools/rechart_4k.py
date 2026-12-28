# -*- coding: utf-8 -*-
"""4K 谱面重写器：按真实谱面工艺重建 karazip 的三张谱（不是随机铺点）

工艺依据（osu!mania 通行做法，逐条落到代码里）：
 1. 网格纪律：先 BPM + phase 对齐，再落音符；1/4 为骨架，1/8 只在能量段，1/16 仅在顶点做短爆发
 2. 音色分工：底鼓(low)=锚点、军鼓/踩镲(high)=米粒流与重音、铺底长音=长条 LN
 3. Jack 只在“同一个声音重复”处出现，≤2 连；1/8 间距上禁止同轨（否则抢键）
 4. 楼梯方向成段保留（pendulum walk），让玩家能“听声辨位”
 5. 和弦按重音给：小节头/乐句头=双押，三押只在高潮，四押全曲最多 1 次
 6. 密度随段落曲线走，禁止孤立超难块（difficulty spike）
 7. 双手负载均衡，限制 0↔3 大跨，避免拇指跨度
 8. 同一声部→同一图案；乐句重复→图案重复（deterministic，不用随机数）

用法：
  python tools/rechart_4k.py --pack content/songs/hanshuang.karazip --out content/songs/hanshuang_4k.karazip --id hanshuang_4k --title "寒霜 · 4K重制" [--dry] [--viz out.html]
"""
import argparse
import io
import json
import math
import os
import zipfile
from collections import Counter

import numpy as np

LANES = 4
CHART_FORMAT = "karazip-chart"
VERSION = 1

# 每档：grid=每拍用几个格子(1=1/4, 2=1/8, 4=1/16)
DIFFS = {
    "ez": dict(grid=1, lane_gap=0.30, floor=0.20,
               slots_by_level={0: 0, 1: 1, 2: 3, 3: 3, 4: 4},
               chord=0.0, max_chord=1, jack=False, burst=False, level=5),
    "hd": dict(grid=2, lane_gap=0.19, floor=0.13,
               slots_by_level={0: 0, 1: 2, 2: 4, 3: 6, 4: 7},
               chord=0.35, max_chord=2, jack=True, burst=False, level=10),
    "in": dict(grid=2, lane_gap=0.155, floor=0.10,
               slots_by_level={0: 0, 1: 4, 2: 8, 3: 8, 4: 8},
               chord=0.62, max_chord=3, jack=True, burst=True, level=13),
    "ex": dict(grid=2, lane_gap=0.135, floor=0.08,
               slots_by_level={0: 0, 1: 5, 2: 9, 3: 10, 4: 10},
               chord=0.80, max_chord=3, jack=True, burst=True, level=17),
}


# ---------------------------------------------------------------- 音频分析

def decode(raw):
    import soundfile as sf
    y, sr = sf.read(io.BytesIO(raw), dtype="float32", always_2d=False)
    if getattr(y, "ndim", 1) > 1:
        y = y.mean(axis=1)
    return y, sr


def band_flux(y, sr, win=1024, hop=256):
    """分频段起音强度。返回 times 与 (all, low, mid, high)"""
    n = 1 + max(0, (len(y) - win) // hop)
    idx = np.arange(win)[None, :] + hop * np.arange(n)[:, None]
    frames = y[idx] * np.hanning(win)[None, :]
    spec = np.abs(np.fft.rfft(frames, axis=1))
    freqs = np.fft.rfftfreq(win, 1.0 / sr)
    lo = freqs < 250.0
    mid = (freqs >= 250.0) & (freqs < 1500.0)
    hi = freqs >= 1500.0
    out = {}
    for name, mask in (("low", lo), ("mid", mid), ("high", hi)):
        d = np.maximum(0.0, np.diff(spec[:, mask], axis=0)).sum(axis=1)
        d = np.concatenate([[0.0], d])
        p = np.percentile(d, 99.0) if d.size else 0.0
        out[name] = d / p if p > 0 else d
    total = out["low"] * 0.45 + out["mid"] * 0.35 + out["high"] * 0.20
    p = np.percentile(total, 99.0) if total.size else 0.0
    if p > 0:
        total = total / p
    times = (np.arange(n) * hop + win / 2.0) / sr
    return times, total, out


def sample_at(times, arr, t, half=0.028):
    i0 = np.searchsorted(times, t - half)
    i1 = np.searchsorted(times, t + half)
    if i1 <= i0:
        return 0.0
    return float(arr[i0:i1].max())


def find_phase(times, total, bpm, dur):
    """把节拍网格相位对齐到最强起音，返回 phase（秒，落在 [0, beat)）"""
    beat = 60.0 / bpm
    best_ph, best = 0.0, -1.0
    for k in range(64):
        ph = beat * k / 64.0
        ts = np.arange(ph, dur, beat)
        if len(ts) < 8:
            continue
        sc = 0.0
        for t in ts[::2]:
            sc += sample_at(times, total, t, half=0.022)
        sc /= max(1, len(ts[::2]))
        if sc > best:
            best, best_ph = sc, ph
    # 规范到 (-beat/2, beat/2]，尽量贴近 0
    if best_ph > beat / 2.0:
        best_ph -= beat
    return best_ph, best


def bar_levels(times, total, low, high, bpm, phase, dur):
    """按小节给出强度等级 0..4（带 3 小节平滑），并返回每小节细节"""
    beat = 60.0 / bpm
    bar = 4.0 * beat
    nbars = int(math.ceil((dur - phase) / bar))
    rows = []
    for b in range(nbars):
        t0 = phase + b * bar
        flux_sum, low_sum, hi_sum, strong = 0.0, 0.0, 0.0, 0
        cnt = 0
        for i in range(16):
            t = t0 + i * beat / 4.0
            if t < 0 or t >= dur:
                continue
            cnt += 1
            s = sample_at(times, total, t)
            flux_sum += s
            low_sum += sample_at(times, low, t)
            hi_sum += sample_at(times, high, t)
            if s >= 0.35:
                strong += 1
        rows.append(dict(flux=flux_sum / max(1, cnt), low=low_sum / max(1, cnt),
                         high=hi_sum / max(1, cnt), strong=strong, cnt=cnt))
    emax = max((r["flux"] for r in rows), default=1.0) or 1.0
    raw = [r["flux"] / emax for r in rows]
    raw = [min(1.0, max(0.0, v)) for v in raw]
    # 3 小节平滑，避免等级抖成锯齿
    smooth = []
    for i in range(len(raw)):
        lo, hi = max(0, i - 1), min(len(raw), i + 2)
        smooth.append(sum(raw[lo:hi]) / (hi - lo))
    # 静音段判 0；其余按“本曲自己的能量分布”排位分档，
    # 否则整曲都很响的歌（比如全程 160BPM 的短曲）会全挤在 2 档，谱面集体偏稀
    content = [v for v in smooth if v >= 0.10]
    levels = []
    if len(content) >= 8:
        qs = sorted(content)
        lo25 = qs[int(len(qs) * 0.25)]
        lo50 = qs[int(len(qs) * 0.50)]
        lo75 = qs[int(len(qs) * 0.75)]
        for v in smooth:
            if v < 0.10:
                levels.append(0)
            elif v <= lo25:
                levels.append(1)
            elif v <= lo50:
                levels.append(2)
            elif v <= lo75:
                levels.append(3)
            else:
                levels.append(4)
    else:
        for v in smooth:
            if v < 0.22:
                levels.append(0)
            elif v < 0.45:
                levels.append(1)
            elif v < 0.70:
                levels.append(2)
            elif v < 0.90:
                levels.append(3)
            else:
                levels.append(4)
    return rows, levels, emax


# ---------------------------------------------------------------- 图案引擎

class Walker:
    """4 轨摆动式走位：方向成段保留，换向只在边缘，双手自然交替"""

    # 6 拍一循环的“回旋楼梯”：0 1 2 3 2 1，边缘不重复、无 0↔3 大跨；
    # 每 8 小节整体旋转一次起点，让四条轨的占比长期拉平。
    CYCLE = [0, 1, 2, 3, 2, 1]

    def __init__(self, cfg, rng_seed=0):
        self.cfg = cfg
        self.oi = 1
        self.shift = 0
        self.last_lane = -1
        self.last_t = -9.0
        self.last_role = ""
        self.lane_free = [-9.0] * LANES
        self.used = [0] * LANES
        self.notes = []
        self.runs = 0

    def _ideal(self):
        lane = self.CYCLE[(self.oi + self.shift) % 6]
        self.oi += 1
        return lane

    def set_phrase(self, bar_index):
        self.shift = (bar_index // 8) % 4

    def _balance(self, lane):
        left = self.used[0] + self.used[1]
        right = self.used[2] + self.used[3]
        side_left = lane <= 1
        d = (left + 0.5) - (right + 0.5)
        if side_left:
            return max(0.0, d) * 1.4      # 左边已经更重 → 罚左边
        return max(0.0, -d) * 1.4

    def pick(self, ideal, t, gap):
        best, best_sc = -1, 1e9
        for lane in range(LANES):
            if self.lane_free[lane] > t - gap:
                continue
            sc = abs(lane - ideal) * 1.6 + self._balance(lane) + self.used[lane] * 0.5
            if lane == self.last_lane:
                sc += 2.4
            if sc < best_sc:
                best, best_sc = lane, sc
        return best

    def add(self, t, role, strength, gap, allow_jack=False, force_lane=-1):
        ideal = self._ideal() if force_lane < 0 else force_lane
        lane = self.pick(ideal, t, gap) if force_lane < 0 else force_lane
        if lane < 0:
            return -1
        # 允许的 jack：同一音色、同一时刻间隔=1 拍，且 ≤2 连
        if allow_jack and self.last_lane == ideal and t - self.last_t >= 0.9 * gap and self.runs < 1:
            lane = ideal
        self.notes.append(dict(t=round(t, 3), lane=lane, type="tap", strength=round(strength, 3), role=role))
        self.lane_free[lane] = t + gap
        self.used[lane] += 1
        self.runs = 1 if lane == self.last_lane else 0
        self.last_lane = lane
        self.last_t = t
        self.last_role = role
        return lane

    def add_chord(self, t, lane, partner, gap, kind="tap"):
        if partner < 0 or partner == lane:
            return False
        if self.lane_free[partner] > t - gap:
            return False
        self.notes.append(dict(t=round(t, 3), lane=partner, type=kind, strength=0.0, role="chord"))
        self.lane_free[partner] = t + gap
        self.used[partner] += 1
        return True


def role_of(total, low, high, mid):
    if low >= max(high, mid) and low > 0.25:
        return "kick"
    if high >= max(low, mid) and high > 0.20:
        return "snare"
    return "melody"


def choose_slots(s_series, level, cfg, beat):
    """按档位挑这一小节要落点的格子（返回 [(time_offset_in_bar, strength, role)]）"""
    want = cfg["slots_by_level"][level]
    if want <= 0:
        return []
    div = cfg["grid"]
    n = 4 * div
    slots = []
    for i in range(n):
        t = i * beat / div
        s, low, hi, mid = s_series(i, div)
        if s < cfg["floor"] and i != 0:
            continue
        slots.append((i, t, s, role_of(s, low, hi, mid)))
    if not slots:
        return []
    slots.sort(key=lambda x: (-x[2], x[0]))
    keep = []
    for cand in slots:
        # 同小节内至少隔 1 个格子
        if any(abs(cand[0] - k[0]) < 1 for k in keep):
            continue
        keep.append(cand)
        if len(keep) >= want:
            break
    keep.sort(key=lambda x: x[0])
    return [(k[1], k[2], k[3]) for k in keep]


def upgrade_holds(notes, sustain, cfg, beat, rng_like=0):
    """把一部分点按升级为长条：只在真的“音还在响”的拍上，同轨不重叠，尾部落在 1/4"""
    max_ln = {"ez": 6, "hd": 8, "in": 10, "ex": 12}[_diff_key(cfg)]
    by_lane = {}
    for i, n in enumerate(notes):
        by_lane.setdefault(n["lane"], []).append(i)
    made = 0
    for i in sorted(by_lane.get(0, []) + by_lane.get(3, []) + by_lane.get(1, []) + by_lane.get(2, [])):
        if made >= max_ln:
            break
        n = notes[i]
        if n["type"] != "tap" or n["role"] == "chord":
            continue
        t = n["t"]
        if sustain(t) < 1.2:          # 至少 1.2 拍还在响
            continue
        nxt = next((notes[j]["t"] for j in by_lane[n["lane"]] if notes[j]["t"] > t + 0.02), None)
        room = (nxt - 0.06) if nxt else 1e9
        ln = min(3.0, max(1.0, math.floor(sustain(t)), (room - t) / beat)) if room > t + beat * 0.9 else 0
        length = min(room - t, ln * beat)
        if length < beat / 4.0:
            continue
        # 记录结尾，随后清理落在长条内部的同轨音符
        n["type"] = "hold"
        n["end"] = round(t + length, 3)
        made += 1
    # 长条覆盖的同轨音符删掉（LS 不重叠）
    drop = set()
    for n in notes:
        if n["type"] != "hold":
            continue
        for j, m in enumerate(notes):
            if m is n or m["lane"] != n["lane"]:
                continue
            if n["t"] + 0.02 < m["t"] < n["end"] - 0.02:
                drop.add(j)
    return [n for i, n in enumerate(notes) if i not in drop]


def _diff_key(cfg):
    for k, v in DIFFS.items():
        if v is cfg:
            return k
    return "in"


def add_catches(notes, catch_ok, cfg, beat):
    """黄键（只判“是否按住”）：用在“短持续音”，同轨前后各留 0.25s 空档"""
    limit = {"ez": 3, "hd": 5, "in": 7, "ex": 9}[_diff_key(cfg)]
    made = 0
    by_lane = {}
    for n in notes:
        by_lane.setdefault(n["lane"], []).append(n["t"])
    for n in notes:
        if made >= limit:
            break
        if n["type"] != "tap" or n["role"] == "chord":
            continue
        if not catch_ok(n["t"]):
            continue
        ts = by_lane[n["lane"]]
        near = [x for x in ts if x != n["t"] and abs(x - n["t"]) < 0.30]
        if near:
            continue
        n["type"] = "catch"
        made += 1
    return notes


# ---------------------------------------------------------------- 谱面构建

def build(diff, song, times, total, low, high, mid, levels, phase, beat, dur, sustain_fn, burst_fn):
    cfg = DIFFS[diff]
    w = Walker(cfg)
    bar = 4.0 * beat
    chord_total = [0, 0]
    for b, level in enumerate(levels):
        chord_left = {2: 4, 3: 8, 4: 12}.get(level, 0)
        w.set_phrase(b)
        t0 = phase + b * bar
        if t0 < 0 or t0 >= dur - 0.3:
            continue

        def series(i, div, _t0=t0):
            t = _t0 + i * beat / div
            return (sample_at(times, total, t), sample_at(times, low, t),
                    sample_at(times, high, t), sample_at(times, mid, t))

        for (off, s, role) in choose_slots(series, level, cfg, beat):
            t = t0 + off
            if t < 0.25 or t > dur - 0.35:
                continue
            on_beat = abs(((t - phase) / beat) - round((t - phase) / beat)) < 1e-6
            allow_jack = bool(cfg["jack"] and role == "kick" and on_beat and w.last_role == "kick")
            lane = w.add(t, role, s, cfg["lane_gap"], allow_jack=allow_jack)
            if lane < 0:
                continue
            # 和弦：按小节预算给。双押=左右手各一；三押只在高潮，全曲最多 2 次
            if cfg["max_chord"] >= 2 and level >= 2 and chord_left > 0 and s >= 0.60 and (on_beat or (level >= 4 and s >= 0.70)):
                bar_head = off < beat * 0.5          # 小节头
                big = s >= 0.82
                if bar_head or (level >= 4 and big):
                    # 伙伴轨取“外侧对位”（0↔2 / 1↔3），避免双押把中间两轨越堆越重
                    partner = {0: 2, 1: 3, 2: 0, 3: 1}[lane]
                    if not w.add_chord(t, lane, partner, cfg["lane_gap"]):
                        partner = 3 - lane
                    if w.add_chord(t, lane, partner, cfg["lane_gap"]):
                        chord_left -= 1
                        chord_total[0] += 1
                        if cfg["max_chord"] >= 3 and level >= 4 and big and chord_total[1] < 2 and bar_head:
                            third = 0 if partner >= 2 else 3
                            if third not in (lane, partner):
                                w.add_chord(t, lane, third, cfg["lane_gap"])
                                chord_total[1] += 1
        # 顶点段的 1/8/1/16 短爆发：只允许成串，不做孤立切分
        if cfg["burst"] and level >= 3:
            for (bt0, n_notes) in burst_fn(t0, bar, beat):
                for k in range(n_notes):
                    t = bt0 + k * beat / 8.0
                    if t >= dur - 0.3 or t - w.last_t < beat / 8.0 - 1e-6:
                        continue
                    w.add(t, "melody", 0.5, cfg["lane_gap"])
    notes = w.notes
    notes = upgrade_holds(notes, sustain_fn, cfg, beat)
    notes = add_catches(notes, lambda t: 0.40 <= sustain_fn(t) < 2.60, cfg, beat)
    notes.sort(key=lambda n: (n["t"], n["lane"]))
    for n in notes:
        n.pop("strength", None)
        n.pop("role", None)
    return notes


# ---------------------------------------------------------------- EX 加密

def augment_ex(notes, times, total, phase, beat, dur, target):
    """在 1/8 网格的强起音上补点，把 EX 从 IN 的密度拉到魔王档。
    规则：同刻最多 3 押；同轨前后留 0.10s；不压长条；只补“真的有声音”的位置。"""
    import bisect
    def r3(x):
        return round(float(x), 3)
    by_lane = {i: [] for i in range(LANES)}
    for n in notes:
        by_lane[n["lane"]].append(n)
    for lane in by_lane:
        by_lane[lane].sort(key=lambda n: n["t"])
    times_at = {}
    for n in notes:
        times_at[r3(n["t"])] = times_at.get(r3(n["t"]), 0) + 1

    def lane_ok(lane, t):
        arr = by_lane[lane]
        i = bisect.bisect_left([n["t"] for n in arr], t)
        for j in (i - 1, i, i + 1):
            if 0 <= j < len(arr):
                m = arr[j]
                if abs(m["t"] - t) < 0.10:
                    return False
                if m["type"] == "hold" and m["t"] - 0.02 <= t <= float(m.get("end", m["t"])) + 0.02:
                    return False
        return True

    added = 0
    k = 0
    span = dur - 0.6
    while len(notes) < target and k * beat / 2.0 < span:
        t = phase + k * beat / 2.0
        k += 1
        if t < 0.30 or t > dur - 0.40:
            continue
        key = r3(t)
        if times_at.get(key, 0) >= 3:
            continue
        s = sample_at(times, total, t, half=0.030)
        if s < 0.52:
            continue
        # 选一个前后最空的轨道，优先外侧，读起来像“补重音”而不是乱塞
        best, best_gap = -1, -1.0
        for lane in (0, 3, 1, 2):
            if not lane_ok(lane, t):
                continue
            arr = [n["t"] for n in by_lane[lane]]
            i = bisect.bisect_left(arr, t)
            prev = arr[i - 1] if i > 0 else -99
            nxt = arr[i] if i < len(arr) else 99
            gap = min(t - prev, nxt - t)
            if gap > best_gap:
                best, best_gap = lane, gap
        if best < 0:
            continue
        n = {"t": key, "lane": best, "type": "tap"}
        notes.append(n)
        by_lane[best].append(n)
        by_lane[best].sort(key=lambda x: x["t"])
        times_at[key] = times_at.get(key, 0) + 1
        added += 1
    notes.sort(key=lambda n: (n["t"], n["lane"]))
    return notes


# ---------------------------------------------------------------- 自检

def lint(notes, bpm, dur, diff, levels):
    beat = 60.0 / bpm
    problems = []
    by_lane = {i: [] for i in range(LANES)}
    for n in notes:
        by_lane[n["lane"]].append(n)
        if n["type"] == "hold":
            if float(n["end"]) - float(n["t"]) < beat / 4.0 - 1e-6:
                problems.append("长条短于 1/4 拍 @%.2f" % n["t"])
    # 同轨重叠 / 抢键
    gap = {"ez": 0.26, "hd": 0.16, "in": 0.11, "ex": 0.10}[diff]
    for lane in range(LANES):
        items = sorted(by_lane[lane], key=lambda x: x["t"])
        for a, b in zip(items, items[1:]):
            if a["type"] == "hold" and float(a["end"]) > b["t"] - 0.03:
                problems.append("轨%d 长条压到后面的音符 @%.2f" % (lane, b["t"]))
            elif b["t"] - a["t"] < gap:
                problems.append("轨%d 间隔 %.3f @%.2f" % (lane, b["t"] - a["t"], b["t"]))
    # 同轨同刻
    seen = set()
    for n in notes:
        k = (n["lane"], round(n["t"], 3))
        if k in seen:
            problems.append("同轨同刻重复 %s" % (k,))
        seen.add(k)
    # 轨道均衡
    counts = [len(by_lane[i]) for i in range(LANES)]
    if min(counts) == 0:
        problems.append("空轨 %s" % (counts,))
    elif max(counts) > min(counts) * 1.7:
        problems.append("轨道失衡 %s" % (counts,))
    # 首尾
    if notes and notes[0]["t"] < 0.2:
        problems.append("开头太早 %.2f" % notes[0]["t"])
    if notes and notes[-1]["t"] > dur - 0.4:
        problems.append("贴尾 %.2f" % notes[-1]["t"])
    # 和弦上限
    cnt = Counter(round(n["t"], 3) for n in notes)
    if cnt and max(cnt.values()) > {"ez": 1, "hd": 2, "in": 3, "ex": 3}[diff]:
        problems.append("和弦过大 %d" % max(cnt.values()))
    # 难度尖峰：1 秒窗内音符数
    ts = sorted(n["t"] for n in notes)
    peak, j = 0, 0
    for i in range(len(ts)):
        while ts[i] - ts[j] > 1.0:
            j += 1
        peak = max(peak, i - j + 1)
    if peak > {"ez": 4, "hd": 8, "in": 12, "ex": 15}[diff]:
        problems.append("1 秒峰值过密 %d" % peak)
    return problems, peak


def metrics(notes, bpm, dur):
    beat = 60.0 / bpm
    cnt = Counter(round(n["t"], 3) for n in notes)
    lanes = Counter(n["lane"] for n in notes)
    holds = sum(1 for n in notes if n["type"] == "hold")
    catches = sum(1 for n in notes if n["type"] == "catch")
    ts = sorted(n["t"] for n in notes)
    peak, j = 0, 0
    for i in range(len(ts)):
        while ts[i] - ts[j] > 1.0:
            j += 1
        peak = max(peak, i - j + 1)
    # jack：同轨相邻 ≤1/2 拍
    jacks = 0
    for l in range(LANES):
        x = sorted(n["t"] for n in notes if n["lane"] == l)
        jacks += sum(1 for a, b in zip(x, x[1:]) if b - a <= beat / 2 + 1e-6)
    return dict(notes=len(notes), nps=round(len(notes) / dur, 2),
                lanes=dict(lanes), holds=holds, catches=catches,
                chords2=sum(1 for v in cnt.values() if v == 2),
                chords3=sum(1 for v in cnt.values() if v == 3),
                chords4=sum(1 for v in cnt.values() if v >= 4),
                jack_pairs=jacks, peak_1s=peak)


# ---------------------------------------------------------------- 预览

def viz(path, bpm, dur, sets, levels, phase):
    beat = 60.0 / bpm
    bar = 4 * beat
    scale = 46.0  # px/s
    lane_w = 132
    height = int(dur * scale / 1.0)
    rows = []
    for (label, notes, level_list, stats_text) in sets:
        blocks = []
        for n in notes:
            top = int(float(n["t"]) * scale)
            if n["type"] == "hold":
                h = max(6, int((float(n["end"]) - float(n["t"])) * scale))
            else:
                h = 6
            blocks.append(dict(l=str(n["lane"]), top=top, h=h, t=n["type"]))
        bars = []
        for i, lv in enumerate(level_list):
            bars.append(dict(top=int((phase + i * bar) * scale), h=int(bar * scale), lv=lv))
        rows.append(dict(label=label, stats=stats_text, blocks=blocks, bars=bars))
    html = """<!doctype html><meta charset="utf-8"><title>寒霜 · 4K 重制预览</title>
<style>
body{margin:0;background:#08090b;color:#cfd8dc;font:13px/1.5 system-ui,-apple-system,'Microsoft YaHei'}
.wrap{display:flex;gap:28px;padding:18px 24px}
.col{position:relative;width:%dpx;background:#0d0f12;border:1px solid #1c2229;border-radius:10px}
.hd{position:sticky;top:0;z-index:9;background:#0b0d10;padding:8px 10px;border-bottom:1px solid #1c2229;font-weight:700}
.lanes{position:relative;display:flex;height:%dpx}
.ln{position:relative;width:%dpx;border-right:1px dashed #1a2027}
.ln:last-child{border-right:0}
.n{position:absolute;left:9px;right:9px;border-radius:4px;z-index:2}
.tap{background:#59c8ff}
.hold{background:linear-gradient(#59c8ff,#2f7fd6);border-radius:4px}
.catch{background:#ffd24a}
.bar{position:absolute;left:0;right:0;z-index:0}
.panel{position:relative;width:120px;font-size:11px;color:#8090a0}
</style>
<div class="wrap" id="w"></div>
<script>
const DATA = %s;
const LANES = 4, LANEW = %d, SCALE = %s, DUR = %s;
function build(){
  const w = document.getElementById('w');
  DATA.forEach(col=>{
    const c = document.createElement('div'); c.className='col';
    const hd = document.createElement('div'); hd.className='hd'; hd.textContent = col.label + '  ·  ' + col.stats;
    const box = document.createElement('div'); box.className='lanes'; box.style.height = (DUR*SCALE)+'px';
    const panel = document.createElement('div'); panel.className='panel'; panel.style.height=(DUR*SCALE)+'px';
    for(let i=0;i<LANES;i++){ const l=document.createElement('div'); l.className='ln'; box.appendChild(l); }
    col.blocks.forEach(b=>{
      const el = document.createElement('div'); el.className='n '+b.t;
      el.style.top=b.top+'px'; el.style.height=b.h+'px'; el.style.left=(parseInt(b.l)*LANEW)+9+'px';
      el.style.width=(LANEW-18)+'px'; el.title=b.t+' lane'+b.l;
      box.appendChild(el);
    });
    col.bars.forEach(b=>{
      const el = document.createElement('div'); el.className='bar';
      el.style.top=b.top+'px'; el.style.height=b.h+'px';
      const cols=['#0e1116','#0f141a','#111a22','#13212b','#162a36'];
      el.style.background=cols[b.lv];
      box.appendChild(el);
      const tag=document.createElement('div'); tag.className='bar'; tag.style.top=b.top+'px';
      tag.style.height='1px'; tag.style.background='#1d2732';
      box.appendChild(tag);
    });
    c.appendChild(hd); c.appendChild(box); c.appendChild(panel);
    w.appendChild(c);
  });
}
build();
</script>""" % (lane_w * LANES + 2, int(dur * scale), lane_w, json.dumps(rows, ensure_ascii=False),
                 lane_w, scale, dur)
    open(path, "w", encoding="utf-8").write(html)


# ---------------------------------------------------------------- 打包

def read_pack(path):
    with zipfile.ZipFile(path) as z:
        names = z.namelist()
        manifest = json.loads(z.read("manifest.json").decode("utf-8-sig"))
        audio = z.read(manifest["song"]["audio"])
        cover = {n: z.read(n) for n in names if n.startswith("cover")}
        old = {}
        for d in ("ez", "hd", "in"):
            try:
                old[d] = json.loads(z.read("charts/%s.json" % d).decode("utf-8-sig"))
            except KeyError:
                old[d] = {"notes": []}
    return manifest, audio, cover, old, names


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--pack", required=True)
    ap.add_argument("--out", default="")
    ap.add_argument("--id", default="")
    ap.add_argument("--title", default="")
    ap.add_argument("--dry", action="store_true")
    ap.add_argument("--ex", action="store_true", help="额外生成 EX 难度（魔王曲四档）")
    ap.add_argument("--viz", default="")
    args = ap.parse_args()

    manifest, audio, cover, old, names = read_pack(args.pack)
    song = manifest["song"]
    bpm = float(song["bpm"])
    beat = 60.0 / bpm
    y, sr = decode(audio)
    dur = len(y) / float(sr)

    times, total, bands = band_flux(y, sr)
    phase, align = find_phase(times, total, bpm, dur)
    bars, levels, emax = bar_levels(times, total, bands["low"], bands["high"], bpm, phase, dur)

    def sustain(t, span=0.55):
        """t 之后声音还"连着"多久（拍）"""
        n = 0.0
        while n < 4.0:
            s = sample_at(times, total, t + n * beat, half=0.05)
            if s < 0.05:
                break
            n += 0.25
        return n

    def burst_fn(t0, bar, beat):
        """顶点小节只给一处短爆发，返回 (start, count)"""
        best, best_t = -1, None
        for k in range(8):
            t = t0 + k * beat / 2.0
            s = sample_at(times, total, t)
            if s > best:
                best, best_t = s, t
        if best_t is None or best < 0.55:
            return []
        return [(best_t, 4)]

    charts, report = {}, {}
    diffs = ("ez", "hd", "in", "ex") if args.ex else ("ez", "hd", "in")
    for diff in diffs:
        notes = build(diff, song, times, total, bands["low"], bands["high"], bands["mid"],
                      levels, phase, beat, dur, sustain, burst_fn)
        if diff == "ex":
            target = int(min(dur * 7.0, max(len(charts.get("in", [])), 1) * 1.45))
            notes = augment_ex(notes, times, total, phase, beat, dur, target)
        problems, peak = lint(notes, bpm, dur, diff, levels)
        charts[diff] = notes
        report[diff] = dict(metrics(notes, bpm, dur), problems=problems, peak=peak)

    out_metrics = {}
    for diff in diffs:
        out_metrics[diff] = dict(new=metrics(charts[diff], bpm, dur),
                                 old=metrics(old.get(diff, {"notes": []})["notes"], bpm, dur))

    print(json.dumps(dict(bpm=bpm, dur=round(dur, 2), bars=len(bars), phase=round(phase, 4),
                          phase_score=round(align, 3), levels=Counter(levels).most_common(),
                          report=report, compare=out_metrics), ensure_ascii=False, indent=1))

    if args.dry:
        return

    out = args.out or (args.pack.replace(".karazip", "_4k.karazip"))
    sid = args.id or (song["id"] + "_4k")
    title = args.title or (song["title"] + " · 4K重制")
    new_song = dict(song)
    new_song["id"] = sid
    new_song["title"] = title
    new_song["difficulties"] = {}
    for d in diffs:
        if d == "ex":
            lv = 17 if len(charts[d]) / dur < 6.5 else 18
        else:
            lv = int(max(1, min(15, round(len(charts[d]) / dur * 2.6 + 1.5))))
        new_song["difficulties"][d] = {"chart": "charts/%s.json" % d, "level": lv}
    manifest["song"] = new_song
    manifest["created_by"] = "tools/rechart_4k.py"
    manifest["version"] = VERSION
    manifest["remark"] = "4K 工艺重制：图案化（楼梯/长条/和弦/爆发），非随机铺点"

    tmp = out + ".tmp"
    with zipfile.ZipFile(tmp, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("manifest.json", json.dumps(manifest, ensure_ascii=False, indent=2))
        for d in diffs:
            chart = {"format": CHART_FORMAT, "version": VERSION, "bpm": bpm, "offset": 0.0,
                     "notes": [dict(t=n["t"], lane=n["lane"], type=n["type"],
                                    **({"end": n["end"]} if n["type"] == "hold" else {}))
                               for n in charts[d]],
                     "effects": (old.get(d, {}) or {}).get("effects", []) or []}
            z.writestr("charts/%s.json" % d, json.dumps(chart, ensure_ascii=False, indent=1))
        z.writestr(song["audio"], audio)
        for name, data in cover.items():
            z.writestr(name, data)
    os.replace(tmp, out)
    print("written:", out)

    if args.viz:
        viz(args.viz, bpm, dur, [
            ("旧：%s" % song["title"], old.get("in", {"notes": []})["notes"], levels, "原始自动生成"),
            ("新：%s" % title, charts["in"], levels, "%d 音符 / %.2f nps / %d 长条 / %d 黄键" % (len(charts["in"]), len(charts["in"])/dur, sum(1 for n in charts["in"] if n["type"]=="hold"), sum(1 for n in charts["in"] if n["type"]=="catch"))),
        ], levels, phase)


if __name__ == "__main__":
    main()
