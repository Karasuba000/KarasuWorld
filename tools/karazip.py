# -*- coding: utf-8 -*-
"""karazip 谱面包工具（与游戏内 Karazip 类同一格式）

用法:
  python tools/karazip.py pack   <曲目目录> <输出.karazip>
  python tools/karazip.py unpack <包.karazip> <输出目录>
  python tools/karazip.py validate <包.karazip> [--json]
  python tools/karazip.py info <包.karazip>

包结构（v1）:
  manifest.json        曲目元数据 + 判定窗口 + 难度表
  charts/<难度>.json   谱面（{"format":"karazip-chart","notes":[{"t":秒,"lane":0..3}]}）
  audio/<文件>         wav / ogg / mp3
  cover.png            可选曲绘

manifest.json:
{
  "format": "karazip", "version": 1, "created_by": "karazip.py",
  "song": {
    "id": "song_id", "title": "曲名", "artist": "作者",
    "bpm": 120, "duration": 107.0, "approach": 1.2,
    "audio": "audio/song.wav",
    "judge": {"perfect_ms": 45, "good_ms": 100},
    "difficulties": {"ez": {"chart": "charts/ez.json", "level": 3}},
    "cover": "cover.png"
  }
}
"""
import argparse
import json
import os
import sys
import zipfile

FORMAT = "karazip"
CHART_FORMAT = "karazip-chart"
VERSION = 1
EXT = ".karazip"
MANIFEST = "manifest.json"
AUDIO_EXTS = {".wav", ".ogg", ".mp3"}
LANE_COUNT = 4


# ---------------- 读取 ----------------

def read_manifest(path):
    with zipfile.ZipFile(path) as z:
        try:
            raw = z.read(MANIFEST)
        except KeyError:
            raise ValueError("缺少 manifest.json")
    man = json.loads(raw.decode("utf-8"))
    if not isinstance(man, dict):
        raise ValueError("manifest.json 不是对象")
    if man.get("format") != FORMAT:
        raise ValueError("不是 karazip 包（format=%r）" % man.get("format"))
    if int(man.get("version", 0)) > VERSION:
        raise ValueError("包版本 %s 高于支持的 %s" % (man.get("version"), VERSION))
    return man


def read_chart(path, entry):
    with zipfile.ZipFile(path) as z:
        return json.loads(z.read(entry).decode("utf-8"))


# ---------------- 校验 ----------------

def validate(path):
    errors, warnings = [], []
    stats = {"files": 0, "diffs": 0, "notes": 0, "size": 0}
    if not os.path.isfile(path):
        return {"ok": False, "errors": ["文件不存在: %s" % path], "warnings": [], "stats": stats}
    stats["size"] = os.path.getsize(path)
    try:
        with zipfile.ZipFile(path) as z:
            names = [n for n in z.namelist() if not n.endswith("/")]
            bad = z.testzip()
            if bad is not None:
                errors.append("压缩包损坏: %s" % bad)
    except zipfile.BadZipFile as exc:
        return {"ok": False, "errors": ["不是合法 zip: %s" % exc], "warnings": [], "stats": stats}
    stats["files"] = len(names)

    try:
        man = read_manifest(path)
    except (ValueError, json.JSONDecodeError) as exc:
        return {"ok": False, "errors": [str(exc)], "warnings": [], "stats": stats}

    song = man.get("song")
    if not isinstance(song, dict):
        return {"ok": False, "errors": ["manifest 缺少 song 对象"], "warnings": [], "stats": stats}

    for key in ("id", "title", "audio"):
        if not str(song.get(key, "")).strip():
            errors.append("song.%s 缺失" % key)
    diffs = song.get("difficulties")
    if not isinstance(diffs, dict) or not diffs:
        errors.append("song.difficulties 缺失或为空")
        diffs = {}
    stats["diffs"] = len(diffs)

    if float(song.get("bpm", 0) or 0) <= 0:
        warnings.append("bpm 非正数")
    if float(song.get("duration", 0) or 0) <= 0:
        warnings.append("duration 非正数")

    audio = str(song.get("audio", ""))
    if audio:
        if audio not in names:
            errors.append("音频缺失: %s" % audio)
        if os.path.splitext(audio)[1].lower() not in AUDIO_EXTS:
            errors.append("音频格式不支持: %s" % audio)
    cover = str(song.get("cover", ""))
    if cover and cover not in names:
        warnings.append("cover 声明的文件不存在: %s" % cover)

    total = 0
    for diff, d in diffs.items():
        if not isinstance(d, dict):
            errors.append("difficulties.%s 不是对象" % diff)
            continue
        entry = str(d.get("chart", ""))
        if not entry:
            errors.append("difficulties.%s.chart 缺失" % diff)
            continue
        if entry not in names:
            errors.append("谱面缺失: %s" % entry)
            continue
        try:
            chart = read_chart(path, entry)
        except (ValueError, json.JSONDecodeError):
            errors.append("谱面 JSON 非法: %s" % entry)
            continue
        if chart.get("format") not in (None, CHART_FORMAT):
            errors.append("谱面 format 非法: %s" % entry)
        notes = chart.get("notes")
        if not isinstance(notes, list):
            errors.append("谱面 notes 不是数组: %s" % entry)
            continue
        last_t = -1.0
        bad = 0
        for n in notes:
            if not isinstance(n, dict) or "t" not in n or "lane" not in n:
                bad += 1
                continue
            t, lane = float(n["t"]), int(n["lane"])
            if t < 0 or not (0 <= lane < LANE_COUNT):
                bad += 1
            if t + 1e-4 < last_t:
                warnings.append("谱面未按时间排序: %s" % entry)
            last_t = max(last_t, t)
        if bad:
            errors.append("谱面 %s 有 %d 个非法音符" % (entry, bad))
        total += len(notes) - bad
    stats["notes"] = total
    return {"ok": not errors, "errors": errors, "warnings": warnings, "stats": stats}


# ---------------- 写包 ----------------

def pack_dir(song_dir, out_path, created_by="karazip.py"):
    """把目录曲目（song.json + chart + audio）打成 karazip。返回 (ok, message)"""
    meta_path = os.path.join(song_dir, "song.json")
    if not os.path.isfile(meta_path):
        return False, "缺少 song.json: %s" % meta_path
    with open(meta_path, "r", encoding="utf-8") as f:
        meta = json.load(f)
    files = {}
    audio = str(meta.get("audio", ""))
    if not audio:
        return False, "song.json 缺少 audio"
    audio_path = os.path.join(song_dir, audio)
    if not os.path.isfile(audio_path):
        return False, "音频缺失: %s" % audio
    files[audio] = audio_path
    for diff, d in (meta.get("difficulties") or {}).items():
        entry = str(d.get("chart", "")) if isinstance(d, dict) else ""
        if not entry:
            return False, "difficulties.%s.chart 缺失" % diff
        p = os.path.join(song_dir, entry)
        if not os.path.isfile(p):
            return False, "谱面缺失: %s" % p
        files[entry] = p
    cover = str(meta.get("cover", "") or "")
    if cover:
        p = os.path.join(song_dir, cover)
        if os.path.isfile(p):
            files[cover] = p

    out_dir = os.path.dirname(os.path.abspath(out_path))
    if out_dir and not os.path.isdir(out_dir):
        os.makedirs(out_dir, exist_ok=True)
    manifest = {"format": FORMAT, "version": VERSION, "created_by": created_by, "song": meta}
    with zipfile.ZipFile(out_path, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr(MANIFEST, json.dumps(manifest, ensure_ascii=False, indent=2))
        for entry, p in files.items():
            z.write(p, entry)
    return True, out_path


def unpack(path, out_dir):
    man = read_manifest(path)
    os.makedirs(out_dir, exist_ok=True)
    with zipfile.ZipFile(path) as z:
        for name in z.namelist():
            if name.endswith("/"):
                continue
            target = os.path.join(out_dir, name)
            os.makedirs(os.path.dirname(target), exist_ok=True)
            with open(target, "wb") as f:
                f.write(z.read(name))
    with open(os.path.join(out_dir, "song.json"), "w", encoding="utf-8") as f:
        json.dump(man["song"], f, ensure_ascii=False, indent=2)
    return out_dir


# ---------------- CLI ----------------

def _print_validation(res):
    stats = res["stats"]
    print("状态:", "通过" if res["ok"] else "失败")
    for e in res["errors"]:
        print("  错误:", e)
    for w in res["warnings"]:
        print("  警告:", w)
    print("  文件 %d · 难度 %d · 音符 %d · 大小 %.1f KB"
          % (stats["files"], stats["diffs"], stats["notes"], stats["size"] / 1024.0))


def main(argv=None):
    ap = argparse.ArgumentParser(description="karazip 谱面包工具")
    sub = ap.add_subparsers(dest="cmd", required=True)

    p = sub.add_parser("pack", help="目录曲目 → karazip")
    p.add_argument("song_dir")
    p.add_argument("out")
    p.add_argument("--created-by", default="karazip.py")

    u = sub.add_parser("unpack", help="karazip → 目录")
    u.add_argument("pack")
    u.add_argument("out_dir")

    v = sub.add_parser("validate", help="校验包")
    v.add_argument("pack")
    v.add_argument("--json", action="store_true")

    i = sub.add_parser("info", help="查看包信息")
    i.add_argument("pack")

    args = ap.parse_args(argv)
    if args.cmd == "pack":
        ok, msg = pack_dir(args.song_dir, args.out, args.created_by)
        print(("已打包 " if ok else "打包失败 ") + str(msg))
        return 0 if ok else 1
    if args.cmd == "unpack":
        print("已解包到", unpack(args.pack, args.out_dir))
        return 0
    if args.cmd == "validate":
        res = validate(args.pack)
        if args.json:
            print(json.dumps(res, ensure_ascii=False, indent=2))
        else:
            _print_validation(res)
        return 0 if res["ok"] else 1
    if args.cmd == "info":
        man = read_manifest(args.pack)
        song = man["song"]
        print("格式:", man.get("format"), "v%s" % man.get("version"), "·", man.get("created_by", ""))
        print("曲目: %s / %s" % (song.get("title", ""), song.get("artist", "")))
        print("BPM %s · 时长 %.2fs · 判定 ±%s/%sms" % (
            song.get("bpm"), float(song.get("duration", 0) or 0),
            (song.get("judge") or {}).get("perfect_ms", 45), (song.get("judge") or {}).get("good_ms", 100)))
        for diff, d in (song.get("difficulties") or {}).items():
            print("  %s Lv.%s → %s" % (diff.upper(), d.get("level", "?"), d.get("chart")))
        return 0
    return 2


if __name__ == "__main__":
    sys.exit(main())
