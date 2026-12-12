class_name MotionTrack
extends Resource

## HMS 运动轨道：一个参考系随歌曲绝对时间变化的曲线。
## 只负责采样局部变换，不直接操作任何节点。

enum Interpolation { LINEAR, EASE, BEZIER }

@export var id := ""
@export var target_id := ""
@export var keyframes: Array[MotionKeyframe] = []
@export var interpolation := Interpolation.LINEAR
@export var enabled := true


func is_empty() -> bool:
	return keyframes.is_empty()


func sorted_keys() -> Array[MotionKeyframe]:
	var out: Array[MotionKeyframe] = []
	for k in keyframes:
		if k != null:
			out.append(k)
	out.sort_custom(func(a: MotionKeyframe, b: MotionKeyframe) -> bool: return a.time < b.time)
	return out


func sample(time: float, base: MotionTransform) -> MotionTransform:
	if not enabled or keyframes.is_empty():
		return base.copy() if base != null else MotionTransform.new()
	var keys := sorted_keys()
	if keys.is_empty():
		return base.copy() if base != null else MotionTransform.new()
	if time < keys[0].time:
		return base.copy() if base != null else MotionTransform.new()
	if time >= keys[keys.size() - 1].time:
		return keys[keys.size() - 1].transform.copy()
	for i in range(keys.size() - 1):
		var a := keys[i]
		var b := keys[i + 1]
		if time < a.time or time > b.time:
			continue
		var span := maxf(b.time - a.time, 0.0001)
		var w := clampf((time - a.time) / span, 0.0, 1.0)
		return a.transform.interpolate_to(b.transform, _ease(w))
	return keys[keys.size() - 1].transform.copy()


func _ease(w: float) -> float:
	match interpolation:
		Interpolation.EASE:
			return w * w * (3.0 - 2.0 * w)
		Interpolation.BEZIER:
			# 第一版不暴露贝塞尔手柄，先用对称的 cubic ease-in-out 占位。
			return w * w * w * (w * (w * 6.0 - 15.0) + 10.0)
		_:
			return w


func to_dict() -> Dictionary:
	var keys: Array = []
	for k in sorted_keys():
		keys.append(k.to_dict())
	return {
		"id": id,
		"target": target_id,
		"interpolation": int(interpolation),
		"enabled": enabled,
		"keyframes": keys,
	}


static func from_dict(raw) -> MotionTrack:
	var out := MotionTrack.new()
	if not (raw is Dictionary):
		return out
	out.id = str(raw.get("id", ""))
	out.target_id = str(raw.get("target", raw.get("target_id", "")))
	out.interpolation = clampi(int(raw.get("interpolation", 0)), 0, 2)
	out.enabled = bool(raw.get("enabled", true))
	var raw_keys = raw.get("keyframes", raw.get("keys", []))
	if raw_keys is Array:
		for item in raw_keys:
			out.keyframes.append(MotionKeyframe.from_dict(item))
	return out
