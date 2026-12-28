class_name InteractProbe
extends Area2D

## 玩家的交互探测器：统计范围内所有可交互物，挑出一个"当前焦点"，
## 按键时只作用于焦点。焦点变化通过信号抛给 HUD，探测器本身不碰界面。

signal focus_changed(target: Interactable)
signal activated(target: Interactable)

## 焦点判定用谁的位置算距离，一般是玩家本体
@export var actor_path: NodePath
## 按键后锁一小段时间，防止一次按下触发两个物件
@export var repeat_guard := 0.18

var _inside: Array = []
var _focus: Interactable = null
var _actor: Node2D = null
var _prev_pressed := false
var _guard := 0.0

func _ready() -> void:
	monitoring = true
	_actor = get_node_or_null(actor_path) as Node2D
	area_entered.connect(_on_area_entered)
	area_exited.connect(_on_area_exited)

func _on_area_entered(a: Area2D) -> void:
	if a is Interactable and not _inside.has(a):
		_inside.append(a)

func _on_area_exited(a: Area2D) -> void:
	_inside.erase(a)

## 当前焦点，HUD 或剧情脚本可以随时读
func focus() -> Interactable:
	return _focus

func _physics_process(delta: float) -> void:
	if _guard > 0.0:
		_guard -= delta
	_refresh_focus()
	var pressed := ExploreInput.interact_pressed()
	if pressed and not _prev_pressed and _guard <= 0.0 and _focus != null:
		_guard = repeat_guard
		activated.emit(_focus)
		_focus.interact(_actor)
	_prev_pressed = pressed

func _refresh_focus() -> void:
	var best: Interactable = null
	var best_priority := -2147483648
	var best_dist := INF
	for item in _inside:
		var it := item as Interactable
		if it == null or not is_instance_valid(it) or not it.can_interact():
			continue
		var d := 0.0
		if _actor != null:
			d = _actor.global_position.distance_squared_to(it.global_position)
		if it.interact_priority > best_priority or (it.interact_priority == best_priority and d < best_dist):
			best = it
			best_priority = it.interact_priority
			best_dist = d
	if best == _focus:
		return
	_focus = best
	focus_changed.emit(_focus)