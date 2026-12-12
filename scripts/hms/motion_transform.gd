class_name MotionTransform
extends Resource

## HMS 最小变换单元：位置、旋转、缩放、斜切。
## 内部旋转/斜切使用弧度；编辑器 UI 再换算成角度。
## 这是「某一时刻」的局部变换，不负责时间轴。

@export var position := Vector2.ZERO
@export var rotation := 0.0
@export var scale := Vector2.ONE
@export var skew := 0.0


func to_transform() -> Transform2D:
	var x_axis := Vector2(cos(rotation), sin(rotation)) * scale.x
	var y_axis := Vector2(cos(rotation + PI * 0.5 + skew), sin(rotation + PI * 0.5 + skew)) * scale.y
	return Transform2D(x_axis, y_axis, position)


func is_identity() -> bool:
	return position.is_zero_approx() and is_zero_approx(rotation) and scale.is_equal_approx(Vector2.ONE) and is_zero_approx(skew)


func copy() -> MotionTransform:
	var out := MotionTransform.new()
	out.position = position
	out.rotation = rotation
	out.scale = scale
	out.skew = skew
	return out


func interpolate_to(other: MotionTransform, weight: float) -> MotionTransform:
	var w := clampf(weight, 0.0, 1.0)
	var out := MotionTransform.new()
	out.position = position.lerp(other.position, w)
	# 不做 lerp_angle：HMS 允许 0 → 2π 这种整圈旋转，走最短弧会把整圈吃掉。
	out.rotation = rotation + (other.rotation - rotation) * w
	out.scale = scale.lerp(other.scale, w)
	out.skew = skew + (other.skew - skew) * w
	return out


func to_dict() -> Dictionary:
	return {
		"position": [snappedf(position.x, 0.001), snappedf(position.y, 0.001)],
		"rotation": snappedf(rotation, 0.0001),
		"scale": [snappedf(scale.x, 0.0001), snappedf(scale.y, 0.0001)],
		"skew": snappedf(skew, 0.0001),
	}


static func from_dict(raw) -> MotionTransform:
	var out := MotionTransform.new()
	if not (raw is Dictionary):
		return out
	out.position = _vec2(raw.get("position", [0.0, 0.0]))
	out.rotation = float(raw.get("rotation", 0.0))
	out.scale = _vec2(raw.get("scale", [1.0, 1.0]))
	out.skew = float(raw.get("skew", 0.0))
	return out


static func _vec2(raw) -> Vector2:
	if raw is Vector2:
		return raw
	if raw is Array and raw.size() >= 2:
		return Vector2(float(raw[0]), float(raw[1]))
	if raw is Dictionary:
		return Vector2(float(raw.get("x", 0.0)), float(raw.get("y", 0.0)))
	return Vector2.ZERO
