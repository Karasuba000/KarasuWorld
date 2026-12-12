class_name MotionKeyframe
extends Resource

## HMS 关键帧：歌曲绝对时间（秒）+ 该时刻的局部变换。
## 插值策略放在 MotionTrack 上，关键帧本身保持纯数据。

@export var time := 0.0
@export var transform: MotionTransform


func _init() -> void:
	if transform == null:
		transform = MotionTransform.new()


func copy() -> MotionKeyframe:
	var out := MotionKeyframe.new()
	out.time = time
	out.transform = transform.copy() if transform != null else MotionTransform.new()
	return out


func to_dict() -> Dictionary:
	return {
		"t": snappedf(time, 0.001),
		"transform": (transform if transform != null else MotionTransform.new()).to_dict(),
	}


static func from_dict(raw) -> MotionKeyframe:
	var out := MotionKeyframe.new()
	if not (raw is Dictionary):
		return out
	out.time = maxf(float(raw.get("t", raw.get("time", 0.0))), 0.0)
	out.transform = MotionTransform.from_dict(raw.get("transform", raw))
	return out
