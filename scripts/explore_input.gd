class_name ExploreInput
extends RefCounted

## 探索场景的输入抽象层：键盘（物理键位）与触屏摇杆在这里合成一个方向向量。
## 不注册 InputMap，避免和工程里现有的裸键处理（D/F/J/K 那套）互相干扰。

const KEYS_LEFT := [KEY_A, KEY_LEFT]
const KEYS_RIGHT := [KEY_D, KEY_RIGHT]
const KEYS_UP := [KEY_W, KEY_UP]
const KEYS_DOWN := [KEY_S, KEY_DOWN]
const KEYS_INTERACT := [KEY_E, KEY_SPACE, KEY_ENTER]

## 触屏摇杆写这里，由 TouchPad 每帧更新；没有触屏时恒为 0
static var touch_vector := Vector2.ZERO
static var _enabled := true

## 对话、转场、菜单打开时整层失效，连键一起吞掉
static func set_enabled(value: bool) -> void:
	_enabled = value
	if not value:
		touch_vector = Vector2.ZERO

static func enabled() -> bool:
	return _enabled

static func is_touch() -> bool:
	if OS.has_feature("mobile"):
		return true
	return DisplayServer.is_touchscreen_available()

static func _any(keys: Array) -> bool:
	if not _enabled:
		return false
	for k in keys:
		if Input.is_physical_key_pressed(k):
			return true
	return false

## 返回 -1..1 的向量，斜向已归一，不会被 sqrt(2) 加速
static func move_vector() -> Vector2:
	if not _enabled:
		return Vector2.ZERO
	var v := Vector2.ZERO
	if _any(KEYS_LEFT):
		v.x -= 1.0
	if _any(KEYS_RIGHT):
		v.x += 1.0
	if _any(KEYS_UP):
		v.y -= 1.0
	if _any(KEYS_DOWN):
		v.y += 1.0
	if v.length_squared() > 1.0:
		v = v.normalized()
	if touch_vector.length() > 0.0:
		v = (v + touch_vector).limit_length(1.0)
	return v

static func interact_pressed() -> bool:
	return _any(KEYS_INTERACT)

## 给测试和自动化用：绕过键盘直接推一个方向
static func push_vector(v: Vector2) -> void:
	touch_vector = v.limit_length(1.0)