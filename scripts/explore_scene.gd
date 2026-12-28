class_name ExploreScene
extends Node2D

## 探索场景调度层：负责出生点、淡入淡出、提示条、对话拉起与输入锁。
## 它不认识具体地图内容，只认识 player / probe / interactable 三种角色。

signal prompt_changed(text: String)
signal dialogue_opened(path: String)
signal dialogue_closed()
signal exit_requested(tag: String)

const STORY_PLAYER := "res://scripts/story_player.gd"

@export var player_path: NodePath
@export var probe_path: NodePath
## 进入场景时找这个名字的 Marker2D 当落点，找不到就用玩家当前坐标
@export var spawn_marker := "start"
@export var fade_time := 0.24
@export var camera_path: NodePath

var _player: Node = null
var _probe: InteractProbe = null
var _fade: ColorRect = null
var _prompt: Label = null
var _hud: CanvasLayer = null
var _story_layer: CanvasLayer = null
var _story: Node = null
var _busy := false

func _ready() -> void:
	_player = get_node_or_null(player_path)
	_probe = get_node_or_null(probe_path) as InteractProbe
	_build_hud()
	if _probe != null:
		_probe.focus_changed.connect(_on_focus_changed)
		_probe.activated.connect(_on_activated)
	_place_at_spawn()
	_set_input_locked(false)
	_fade_in()

## 从黑场淡入；进入场景的第一帧不该看见任何东西
func _fade_in() -> void:
	if _fade == null:
		return
	_fade.color.a = 1.0
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 0.0, fade_time)

func fade_out_and(callback: Callable) -> void:
	if _fade == null:
		callback.call()
		return
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, fade_time)
	tw.tween_callback(callback)

func _build_hud() -> void:
	_hud = CanvasLayer.new()
	_hud.layer = 20
	add_child(_hud)

	_prompt = Label.new()
	_prompt.visible = false
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_prompt.position = Vector2(28, -64)
	_prompt.add_theme_font_size_override("font_size", 18)
	_hud.add_child(_prompt)

	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.add_child(_fade)

func _place_at_spawn() -> void:
	if _player == null or spawn_marker.is_empty():
		return
	var mk := find_child(spawn_marker, true, false) as Node2D
	if mk == null:
		return
	if _player.has_method("snap_to"):
		_player.call("snap_to", mk.global_position)
	else:
		(_player as Node2D).global_position = mk.global_position

func _on_focus_changed(target: Interactable) -> void:
	var text := ""
	if target != null:
		text = target.prompt()
	if _prompt != null:
		_prompt.text = text
		_prompt.visible = not text.is_empty()
	prompt_changed.emit(text)

func _on_activated(target: Interactable) -> void:
	if _busy or target == null:
		return
	if not target.dialogue_file.is_empty():
		open_dialogue(target.dialogue_file)
	elif not target.tag.is_empty():
		exit_requested.emit(target.tag)

## 拉起剧情时把玩家与探测一起锁住，避免对话框后面还在走
func open_dialogue(path: String) -> void:
	if _busy:
		return
	_busy = true
	_set_input_locked(true)
	var script_res := load(STORY_PLAYER) as Script
	if script_res == null:
		push_warning("找不到剧情播放器: " + STORY_PLAYER)
		_busy = false
		_set_input_locked(false)
		return
	_story_layer = CanvasLayer.new()
	_story_layer.layer = 30
	add_child(_story_layer)
	_story = script_res.new()
	_story.set("story_file", path)
	_story.set("auto_start", true)
	_story_layer.add_child(_story)
	if _story.has_signal("exit_requested"):
		_story.connect("exit_requested", _on_dialogue_end)
	if _story.has_signal("story_finished"):
		_story.connect("story_finished", _on_dialogue_end)
	dialogue_opened.emit(path)

func _on_dialogue_end() -> void:
	if _story_layer != null and is_instance_valid(_story_layer):
		_story_layer.queue_free()
	_story_layer = null
	_story = null
	_busy = false
	_set_input_locked(false)
	dialogue_closed.emit()

func _set_input_locked(locked: bool) -> void:
	ExploreInput.set_enabled(not locked)
	if _player != null:
		_player.set("input_locked", locked)

## 外部（比如场景脚本）临时接管，比如播放过场时
func lock_input(locked: bool) -> void:
	_busy = locked
	_set_input_locked(locked)