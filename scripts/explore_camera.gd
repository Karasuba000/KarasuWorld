class_name ExploreCamera
extends Camera2D

## 跟随摄像机：自己插值而不开 position_smoothing，方便做像素吸附（取整），
## 不然像素图会在非整数坐标上抖出半像素毛边。

@export var target_path: NodePath
@export var follow_speed := 6.0
## 地图世界坐标范围，超出就卡边。size 为 0 表示不限制
@export var map_bounds := Rect2()
## 开启后每帧把位置取整，代价是移动有一点点步进感，像素图建议开
@export var pixel_snap := true

var _target: Node2D = null

func _ready() -> void:
	_target = get_node_or_null(target_path) as Node2D
	position_smoothing_enabled = false
	if _target != null:
		global_position = _target.global_position
	if map_bounds.size != Vector2.ZERO:
		limit_left = int(map_bounds.position.x)
		limit_top = int(map_bounds.position.y)
		limit_right = int(map_bounds.end.x)
		limit_bottom = int(map_bounds.end.y)

func _physics_process(delta: float) -> void:
	if _target == null or not is_instance_valid(_target):
		return
	var want := _target.global_position
	global_position = global_position.lerp(want, clampf(follow_speed * delta, 0.0, 1.0))
	if pixel_snap:
		global_position = global_position.round()

## 换地图或换目标时调用
func retarget(node: Node2D) -> void:
	_target = node
	if _target != null:
		global_position = _target.global_position

func set_bounds(bounds: Rect2) -> void:
	map_bounds = bounds
	if bounds.size == Vector2.ZERO:
		return
	limit_left = int(bounds.position.x)
	limit_top = int(bounds.position.y)
	limit_right = int(bounds.end.x)
	limit_bottom = int(bounds.end.y)