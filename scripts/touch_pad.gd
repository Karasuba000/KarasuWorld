extends Control

## 触屏虚拟摇杆：按下右下角区域才出现，拖动摇杆写入 ExploreInput.touch_vector。
## 只在触屏设备显示，桌面下整个节点自我隐藏，不占输入。

@export var radius := 96.0
@export var knob_radius := 34.0
## 低于这个比例算松手，防止拇指轻放就让角色乱走
@export var dead_zone := 0.12

var _touch_index := -1
var _origin := Vector2.ZERO
var _knob := Vector2.ZERO

func _ready() -> void:
	visible = ExploreInput.is_touch()
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _notification(what: int) -> void:
	if what == NOTIFICATION_EXIT_TREE:
		# 切场景时别把向量留给下一个场景
		ExploreInput.touch_vector = Vector2.ZERO

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			if _touch_index == -1:
				_touch_index = event.index
				_origin = event.position
				_knob = event.position
				queue_redraw()
		elif event.index == _touch_index:
			_touch_index = -1
			ExploreInput.touch_vector = Vector2.ZERO
			queue_redraw()
	elif event is InputEventScreenDrag:
		if event.index != _touch_index:
			return
		var d: Vector2 = (event as InputEventScreenDrag).position - _origin
		if d.length() > radius:
			d = d.normalized() * radius
		_knob = _origin + d
		var v: Vector2 = d / radius
		ExploreInput.touch_vector = Vector2.ZERO if v.length() < dead_zone else v
		queue_redraw()

func _draw() -> void:
	if _touch_index == -1:
		return
	draw_circle(_origin, radius, Color(1, 1, 1, 0.08))
	draw_arc(_origin, radius, 0.0, TAU, 48, Color(1, 1, 1, 0.32), 2.0, true)
	draw_circle(_knob, knob_radius, Color(1, 1, 1, 0.26))