extends ExploreScene

## 探索架构的临时验证场景：没有美术资源，全部用色块和碰撞体搭出来，
## 目的是先证明"能走、能挡、能聚焦、能弹提示、能拉剧情"这条链路是通的。
## 等神社素材到位，把这一层整体替换成 TileMapLayer 和 Sprite，控制器一行都不用改。

const GROUND_SIZE := Vector2(1920, 1280)

func _ready() -> void:
	_build_world()
	# 基类在这之后才去找 player / probe，所以属性必须先设
	player_path = ^"Player"
	probe_path = ^"Player/Probe"
	super._ready()
	exit_requested.connect(func(t: String) -> void: print("[explore] 出口触发：", t))
	print("[explore] 测试场景就绪：方向键/WASD 移动，靠近蓝色方块按 E")

func _build_world() -> void:
	var ground := ColorRect.new()
	ground.name = "Ground"
	ground.color = Color(0.10, 0.09, 0.11)
	ground.position = Vector2.ZERO
	ground.size = GROUND_SIZE
	ground.z_index = -10
	add_child(ground)

	_add_wall(Rect2(0, 0, GROUND_SIZE.x, 40))
	_add_wall(Rect2(0, GROUND_SIZE.y - 40, GROUND_SIZE.x, 40))
	_add_wall(Rect2(0, 0, 40, GROUND_SIZE.y))
	_add_wall(Rect2(GROUND_SIZE.x - 40, 0, 40, GROUND_SIZE.y))

	# 中间一堵带门洞的墙，用来验证"柱子挡人、门洞能过"
	_add_wall(Rect2(300, 520, 360, 48))
	_add_wall(Rect2(300, 760, 360, 48))
	_add_wall(Rect2(960, 300, 48, 420))

	var start := Marker2D.new()
	start.name = "start"
	start.position = Vector2(640, 1080)
	add_child(start)

	var player := CharacterBody2D.new()
	player.name = "Player"
	player.position = start.position
	player.set_script(load("res://scripts/explore_actor.gd"))
	player.collision_layer = 1
	player.collision_mask = 1
	player.y_sort_enabled = true

	var body_shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 10.0
	body_shape.shape = circle
	body_shape.position = Vector2(0, -6)
	player.add_child(body_shape)

	var visual := ColorRect.new()
	visual.name = "Placeholder"
	visual.color = Color(0.86, 0.32, 0.30)
	visual.size = Vector2(24, 32)
	visual.position = Vector2(-12, -30)
	visual.mouse_filter = Control.MOUSE_FILTER_IGNORE
	player.add_child(visual)

	var probe := Area2D.new()
	probe.name = "Probe"
	probe.set_script(load("res://scripts/interact_probe.gd"))
	probe.collision_layer = 0
	probe.collision_mask = 2
	probe.set("actor_path", ^"..")
	var probe_shape := CollisionShape2D.new()
	var probe_circle := CircleShape2D.new()
	probe_circle.radius = 46.0
	probe_shape.shape = probe_circle
	probe_shape.position = Vector2(0, -8)
	probe.add_child(probe_shape)
	player.add_child(probe)

	add_child(player)

	_add_interactable("鸟居", Vector2(640, 860), "参拜", "torii")
	_add_interactable("赛钱箱", Vector2(1080, 640), "投币", "saisen")
	_add_interactable("千本鸟居入口", Vector2(640, 240), "进入", "exit_senbon")

	var cam := Camera2D.new()
	cam.name = "Camera"
	cam.set_script(load("res://scripts/explore_camera.gd"))
	cam.set("target_path", ^"../Player")
	cam.set("map_bounds", Rect2(Vector2.ZERO, GROUND_SIZE))
	cam.set("pixel_snap", true)
	cam.zoom = Vector2(2, 2)
	add_child(cam)
	cam.make_current()

	var pad := Control.new()
	pad.name = "TouchPad"
	pad.set_script(load("res://scripts/touch_pad.gd"))
	pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(pad)

func _add_wall(rect: Rect2) -> void:
	var body := StaticBody2D.new()
	body.position = rect.position
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = rect.size
	shape.shape = box
	shape.position = rect.size * 0.5
	body.add_child(shape)
	var vis := ColorRect.new()
	vis.color = Color(0.26, 0.20, 0.22)
	vis.size = rect.size
	vis.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(vis)
	add_child(body)

func _add_interactable(label_text: String, pos: Vector2, prompt: String, tag: String) -> void:
	var area := Area2D.new()
	area.name = "Int_" + tag
	area.position = pos
	area.set_script(load("res://scripts/interactable.gd"))
	area.collision_layer = 2
	area.collision_mask = 0
	area.set("prompt_text", prompt)
	area.set("tag", tag)
	area.set("interact_priority", 1 if tag.begins_with("exit") else 0)

	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(64, 64)
	shape.shape = box
	area.add_child(shape)

	var vis := ColorRect.new()
	vis.color = Color(0.35, 0.55, 0.85)
	vis.size = Vector2(48, 48)
	vis.position = Vector2(-24, -24)
	vis.mouse_filter = Control.MOUSE_FILTER_IGNORE
	area.add_child(vis)

	var name_label := Label.new()
	name_label.text = label_text
	name_label.position = Vector2(-24, -72)
	name_label.add_theme_font_size_override("font_size", 14)
	area.add_child(name_label)

	area.connect("interacted", _on_test_interact.bind(tag))
	add_child(area)

## 出口的 exit_requested 由 ExploreScene._on_activated 统一发，这里只负责记录
func _on_test_interact(_by: Node, tag: String) -> void:
	print("[explore] 交互成功：", tag)