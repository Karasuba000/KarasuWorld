class_name Judge
extends RefCounted

## 判定核心（v2）
## - 窗口可配置：默认 Perfect 45ms / Good 100ms（与 Web 版同口径），可由曲目覆盖
## - 单次判定返回结构化结果（评级 / 早晚 / 偏差 ms）
## - 评级阈值与 Web 版保持一致：SS≥.98 S≥.94 A≥.88 B≥.78 C≥.65 D≥.50 F

const PERFECT_MS := 45.0
const GOOD_MS := 100.0

## 允许的窗口范围（防止谱面写出离谱参数）
const PERFECT_RANGE := Vector2(20.0, 120.0)
const GOOD_RANGE := Vector2(60.0, 250.0)

enum Verdict { NONE, PERFECT, GOOD, MISS }

## 默认窗口
static func default_windows() -> Dictionary:
	return {"perfect_ms": PERFECT_MS, "good_ms": GOOD_MS}

## 从曲目元数据读取判定窗口：song["judge"] = {"perfect_ms": 45, "good_ms": 100}
static func windows_for_song(song: Dictionary) -> Dictionary:
	var w := default_windows()
	var custom = song.get("judge", {})
	if custom is Dictionary:
		if custom.has("perfect_ms"):
			w["perfect_ms"] = clampf(float(custom["perfect_ms"]), PERFECT_RANGE.x, PERFECT_RANGE.y)
		if custom.has("good_ms"):
			w["good_ms"] = clampf(float(custom["good_ms"]), GOOD_RANGE.x, GOOD_RANGE.y)
	# good 必须大于 perfect，否则窗口重叠
	if float(w["good_ms"]) <= float(w["perfect_ms"]):
		w["good_ms"] = minf(float(w["perfect_ms"]) + 30.0, GOOD_RANGE.y)
	return w

## 用玩家设置覆盖窗口（设置里的 perfect_ms / good_ms 优先于谱面 judge）
static func with_settings(windows: Dictionary, settings: Dictionary) -> Dictionary:
	var w := windows.duplicate()
	if settings.has("perfect_ms"):
		w["perfect_ms"] = clampf(float(settings["perfect_ms"]), PERFECT_RANGE.x, PERFECT_RANGE.y)
	if settings.has("good_ms"):
		w["good_ms"] = clampf(float(settings["good_ms"]), GOOD_RANGE.x, GOOD_RANGE.y)
	if float(w["good_ms"]) <= float(w["perfect_ms"]):
		w["good_ms"] = minf(float(w["perfect_ms"]) + 20.0, GOOD_RANGE.y)
	return w

## 兼容旧调用：默认窗口下按绝对偏差分级
static func hit_grade(now: float, judge_time: float) -> String:
	return grade_for_delta(absf(now - judge_time) * 1000.0, default_windows())

## 按绝对偏差（ms）分级："perfect" / "good" / ""（窗口外）
static func grade_for_delta(abs_ms: float, windows: Dictionary) -> String:
	if abs_ms <= float(windows.get("perfect_ms", PERFECT_MS)):
		return "perfect"
	if abs_ms <= float(windows.get("good_ms", GOOD_MS)):
		return "good"
	return ""

## 早/晚标签：命中偏早为 "early"，偏晚为 "late"，正中为 ""
static func timing_tag(delta_ms: float, windows: Dictionary) -> String:
	var dead := float(windows.get("perfect_ms", PERFECT_MS)) * 0.25
	if delta_ms < -dead:
		return "early"
	if delta_ms > dead:
		return "late"
	return ""

## 单次判定：时间单位秒，返回 {verdict, grade, delta_ms, tag}
static func resolve(now: float, judge_time: float, windows: Dictionary) -> Dictionary:
	var delta_ms := (now - judge_time) * 1000.0
	var grade := grade_for_delta(absf(delta_ms), windows)
	var out := {
		"grade": grade,
		"delta_ms": delta_ms,
		"tag": timing_tag(delta_ms, windows),
	}
	match grade:
		"perfect":
			out["verdict"] = Verdict.PERFECT
		"good":
			out["verdict"] = Verdict.GOOD
		_:
			out["verdict"] = Verdict.NONE
	return out

## 加权准确率：(P*100 + G*60) / (N*100)
static func accuracy(p: int, g: int, n: int) -> float:
	if n <= 0:
		return 1.0
	return (p * 100.0 + g * 60.0) / (n * 100.0)

## 评级阈值：SS≥.98 S≥.94 A≥.88 B≥.78 C≥.65 D≥.50 F
static func grade_for(acc: float) -> String:
	if acc >= 0.98:
		return "SS"
	if acc >= 0.94:
		return "S"
	if acc >= 0.88:
		return "A"
	if acc >= 0.78:
		return "B"
	if acc >= 0.65:
		return "C"
	if acc >= 0.50:
		return "D"
	return "F"

## 评级对应的颜色（统一给结算/编辑器用）
static func grade_color(grade: String) -> Color:
	match grade:
		"SS":
			return UIKit.GOLD
		"S":
			return UIKit.ACCENT
		"A":
			return Color("#7FD8C8")
		"B":
			return Color("#9D8CFF")
		"C", "D":
			return UIKit.DIM
		_:
			return UIKit.DANGER

## 全连 / 全 Perfect 判定
static func is_full_combo(counts: Dictionary) -> bool:
	return int(counts.get("miss", 0)) == 0 and int(counts.get("perfect", 0)) + int(counts.get("good", 0)) > 0

static func is_all_perfect(counts: Dictionary) -> bool:
	return int(counts.get("good", 0)) == 0 and int(counts.get("miss", 0)) == 0 and int(counts.get("perfect", 0)) > 0

## 结算摘要：把原始计数换成展示用文字
static func summary(counts: Dictionary) -> Dictionary:
	var total := int(counts.get("perfect", 0)) + int(counts.get("good", 0)) + int(counts.get("miss", 0))
	var acc := accuracy(int(counts.get("perfect", 0)), int(counts.get("good", 0)), total)
	return {
		"total": total,
		"acc": acc,
		"grade": grade_for(acc),
		"fc": is_full_combo(counts),
		"ap": is_all_perfect(counts),
	}
