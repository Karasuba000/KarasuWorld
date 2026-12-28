#!/usr/bin/env python3
"""按 BPM 比例重排 .karazip 谱面时间。

用途：
  谱面是按旧 BPM 的网格排的，后来发现真实 BPM 是 new_bpm。
  改 manifest 的 bpm 只会换网格/HUD，不会移动已经写好的秒数；
  本脚本把 t / end / 特效 / 血日事件按 old_bpm -> new_bpm 缩放，再可选整体平移。

公式：
  t' = origin + (t - origin) * old_bpm / new_bpm + shift

示例：
  python tools/retime_karazip.py input.karazip out.karazip --old-bpm 120 --new-bpm 128
  python tools/retime_karazip.py input.karazip out.karazip --old-bpm 120 --new-bpm 128 --shift-ms -35
  python tools/retime_karazip.py input.karazip out.karazip --shift-ms 158
"""

from __future__ import annotations

import argparse
import json
import os
import sys
import zipfile


def _round_ms(v: float) -> float:
    return round(float(v), 3)


def transform_times(data: dict, ratio: float, origin: float, shift: float) -> int:
    changed = 0
    for item in data.get("notes", []) or []:
        if not isinstance(item, dict) or "t" not in item:
            continue
        item["t"] = _round_ms(origin + (float(item["t"]) - origin) * ratio + shift)
        if "end" in item:
            item["end"] = _round_ms(origin + (float(item["end"]) - origin) * ratio + shift)
        changed += 1
    for key in ("effects", "hp_events", "bpm_changes"):
        for item in data.get(key, []) or []:
            if isinstance(item, dict) and "t" in item:
                item["t"] = _round_ms(origin + (float(item["t"]) - origin) * ratio + shift)
                changed += 1
    # 编辑器/未来的运动系统若带关键帧时间，一并缩放；未知结构保持原样。
    motion = data.get("motion")
    if isinstance(motion, dict):
        for track in motion.get("tracks", []) or []:
            if not isinstance(track, dict):
                continue
            for kf in track.get("keyframes", []) or []:
                if isinstance(kf, dict) and "t" in kf:
                    kf["t"] = _round_ms(origin + (float(kf["t"]) - origin) * ratio + shift)
                    changed += 1
    return changed


def retime(src: str, dst: str, old_bpm: float, new_bpm: float, origin: float, shift: float, new_id: str = "") -> int:
    if old_bpm <= 0 or new_bpm <= 0:
        raise ValueError("BPM 必须为正数")
    ratio = old_bpm / new_bpm
    total = 0
    with zipfile.ZipFile(src, "r") as zin:
        infos = zin.infolist()
        names = {i.filename for i in infos}
        if "manifest.json" not in names:
            raise ValueError("缺少 manifest.json")
        with zipfile.ZipFile(dst, "w") as zout:
            for info in infos:
                raw = zin.read(info.filename)
                if info.filename == "manifest.json":
                    man = json.loads(raw.decode("utf-8"))
                    song = man.get("song", {})
                    song["bpm"] = _round_ms(new_bpm)
                    if new_id:
                        song["id"] = new_id.strip()
                    raw = json.dumps(man, ensure_ascii=False, indent=2).encode("utf-8")
                elif info.filename.startswith("charts/") and info.filename.endswith(".json"):
                    chart = json.loads(raw.decode("utf-8"))
                    n = transform_times(chart, ratio, origin, shift)
                    chart["bpm"] = _round_ms(new_bpm)
                    chart["offset"] = _round_ms(origin)
                    raw = json.dumps(chart, ensure_ascii=False, indent=2).encode("utf-8")
                    total += n
                    print(f"  {info.filename}: {n} 个时间点")
                # 复制原压缩信息，保留音频/曲绘字节
                zout.writestr(info, raw)
    return total


def main() -> int:
    ap = argparse.ArgumentParser(description="按 BPM 比例重排 karazip 谱面时间")
    ap.add_argument("input", help="输入 .karazip")
    ap.add_argument("output", nargs="?", help="输出 .karazip；默认 <输入>.retimed.karazip")
    ap.add_argument("--old-bpm", type=float, default=0.0, help="排谱时使用的 BPM（默认读 manifest）")
    ap.add_argument("--new-bpm", type=float, default=0.0, help="真实 BPM（默认读 manifest）")
    ap.add_argument("--origin", type=float, default=0.0, help="首拍所在秒数，默认 0")
    ap.add_argument("--shift-ms", type=float, default=0.0, help="缩放后再整体平移的毫秒数")
    ap.add_argument("--id", default="", help="可选：改写 song.id，避免和旧包同 ID")
    args = ap.parse_args()

    src = args.input
    if not os.path.isfile(src):
        print("找不到文件：" + src, file=sys.stderr)
        return 2
    if not src.lower().endswith(".karazip"):
        print("输入必须是 .karazip", file=sys.stderr)
        return 2
    dst = args.output or (os.path.splitext(src)[0] + ".retimed.karazip")
    if os.path.abspath(src) == os.path.abspath(dst):
        print("输出不能覆盖输入，请换一个路径", file=sys.stderr)
        return 2

    old_bpm, new_bpm = args.old_bpm, args.new_bpm
    if old_bpm <= 0 or new_bpm <= 0:
        with zipfile.ZipFile(src, "r") as z:
            man = json.loads(z.read("manifest.json").decode("utf-8"))
            bpm = float(man.get("song", {}).get("bpm", 0))
        if old_bpm <= 0:
            old_bpm = bpm
        if new_bpm <= 0:
            new_bpm = bpm

    try:
        count = retime(src, dst, old_bpm, new_bpm, args.origin, args.shift_ms / 1000.0, args.id)
    except Exception as e:
        print("失败：" + str(e), file=sys.stderr)
        return 1
    print(f"完成：{count} 个时间点，ratio={old_bpm / new_bpm:.6f}，输出 {dst}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
