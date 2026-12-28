# -*- coding: utf-8 -*-
"""把已有 karazip 谱面里的部分单点改成黄键（长条），音频不动。

用法: python tools/convert_holds.py songs/*.karazip
规则（Phigros 风）：黄键要按住到白色尾端；这里只做数据，判定在游戏端。
"""
import json
import os
import random
import sys
import zipfile

PROB = {"ez": 0.12, "hd": 0.16, "in": 0.18}
CATCH_PROB = {"ez": 0.06, "hd": 0.08, "in": 0.10}


def convert(pack_path):
    with zipfile.ZipFile(pack_path) as z:
        names = z.namelist()
        man = json.loads(z.read("manifest.json").decode("utf-8"))
        files = {n: z.read(n) for n in names if not n.endswith("/")}
    song = man["song"]
    bpm = float(song["bpm"])
    beat = 60.0 / bpm
    duration = float(song.get("duration", 0)) or 1e9
    rng = random.Random(song["id"])

    changed = {}
    for diff, d in song["difficulties"].items():
        entry = d["chart"]
        chart = json.loads(files[entry].decode("utf-8"))
        notes = chart["notes"]
        for i, n in enumerate(notes):
            if n.get("type", "tap") != "tap":
                continue
            if rng.random() > PROB.get(diff, 0.15):
                continue
            t = float(n["t"])
            lane = int(n["lane"])
            length = beat * (2 if rng.random() < 0.25 else 1)
            end = t + length
            if end > duration - 0.3:
                continue
            # 同轨在 hold 期间不能有别的音符
            blocked = False
            for m in notes:
                if m is n:
                    continue
                if int(m["lane"]) != lane:
                    continue
                mt = float(m["t"])
                if t + 0.02 < mt <= end + 0.05:
                    blocked = True
                    break
            if blocked:
                continue
            n["type"] = "hold"
            n["end"] = round(end, 3)
        chart["notes"] = notes
        files[entry] = json.dumps(chart, ensure_ascii=False, indent=1).encode("utf-8")
        changed[diff] = sum(1 for n in notes if n.get("type") == "hold")

        # 再把一部分剩余单点改成黄键（catch：只看是否按住）
        cp = CATCH_PROB.get(diff, 0.08)
        for n in notes:
            if n.get("type", "tap") != "tap":
                continue
            if rng.random() <= cp:
                n["type"] = "catch"
        chart["notes"] = notes
        files[entry] = json.dumps(chart, ensure_ascii=False, indent=1).encode("utf-8")
        changed[diff] = "%d hold / %d catch" % (
            sum(1 for n in notes if n.get("type") == "hold"),
            sum(1 for n in notes if n.get("type") == "catch"),
        )

    tmp = pack_path + ".tmp"
    with zipfile.ZipFile(tmp, "w", zipfile.ZIP_DEFLATED) as z:
        for name, data in files.items():
            z.writestr(name, data)
    os.replace(tmp, pack_path)
    return changed


def main():
    for path in sys.argv[1:]:
        if not path.endswith(".karazip"):
            continue
        print(os.path.basename(path), convert(path))


if __name__ == "__main__":
    main()
