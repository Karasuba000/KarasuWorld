extends Node2D
## 稻荷神社 · 夜间参道 —— 可探索的大地图（真实素材 + 手绘夜景地面）
##
## 运行：
##   godot --path <项目> res://scenes/shrine_map_real.tscn
## 截图 / 自动行走调试（参数写在 `--` 之后）：
##   ... res://scenes/shrine_map_real.tscn -- --shot --out=res://shrine_shot.png --at=800,852
##   ... res://scenes/shrine_map_real.tscn -- --walk --walk-frames=200
##
## 布局与碰撞数据都在 content/shrine_map/layout.json；地面与预览由
## tools/build_shrine_map.py 生成。这里只负责把数据变成能走、能遮挡的场景。

const PP := preload("res://scripts/pixel_player.gd")
const ATMOSPHERE := preload("res://scripts/shrine_atmosphere.gd")
const WALK_SPEED := 120.0
const CAM_ZOOM := 2.0
const DEFAULT_SHOT := "res://shrine_scene_shot.png"

var layout: Dictionary = {}
var world_size := Vector2i(1600, 900)

var player: CharacterBody2D
var player_sprite: Sprite2D
var player_shadow: Sprite2D
var cam: Camera2D
var sheets := {}
var facing := "down"
var anim_t := 0.0

var _ysort: Node2D
var _shadows: Node2D
var _glows_root: Node2D
var _glow_entries: Array = []
var _atmosphere: Node2D
var _glow_texture: Texture2D
var _add_mat: CanvasItemMaterial

var _prop_count := 0
var _prop_missing := 0
var _collider_count := 0

var _t := 0.0
var _frames := 0
var _shot := false
var _shot_saved := false
var _shot_path := DEFAULT_SHOT
var _spawn_override := Vector2.INF
var _auto_walk := false
var _walk_dir := Vector2.UP
var _walk_frames := 0
var _walk_limit := 200
var _walk_start := Vector2.ZERO


func _ready() -> void:
	_parse_args()
	layout = ShrineLayout.load_layout()
	if layout.is_empty():
		push_error("ShrineMap: layout 为空，场景不启动")
		set_process(false)
		set_physics_process(false)
		return
	world_size = ShrineLayout.world_size(layout)

	_build_ground()
	_build_props()
	_build_blockers()
	_ensure_outer_walls()
	_spawn_player()
	_build_atmosphere()
	_build_ui()

	print("BUILD props=", _prop_count, " missing=", _prop_missing,
		" colliders=", _collider_count, " world=", world_size,
		" spawn=", player.position, " shot=", _shot)


func _parse_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--shot":
			_shot = true
		elif arg == "--walk":
			_auto_walk = true
		elif arg.begins_with("--out="):
			_shot_path = arg.substr("--out=".length())
		elif arg.begins_with("--at="):
			var parts := arg.substr("--at=".length()).split(",")
			if parts.size() == 2:
				_spawn_override = Vector2(float(parts[0]), float(parts[1]))
		elif arg.begins_with("--walk-dir="):
			match arg.substr("--walk-dir=".length()):
				"left": _walk_dir = Vector2.LEFT
				"right": _walk_dir = Vector2.RIGHT
				"down": _walk_dir = Vector2.DOWN
				_: _walk_dir = Vector2.UP
		elif arg.begins_with("--walk-frames="):
			_walk_limit = int(arg.substr("--walk-frames=".length()))


# --------------------------------------------------------------------------- 地面

func _build_ground() -> void:
	var ground_path := str(layout.get("ground", "res://assets/shrine_map/ground.png"))
	if not ResourceLoader.exists(ground_path):
		push_error("ShrineMap: 找不到地面图 " + ground_path)
		return
	var tex: Texture2D = load(ground_path)
	var ground := Sprite2D.new()
	ground.name = "Ground"
	ground.texture = tex
	ground.centered = false
	ground.position = Vector2.ZERO
	ground.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ground.z_index = -10
	add_child(ground)


# --------------------------------------------------------------------------- 物件

func _build_props() -> void:
	_shadows = Node2D.new()
	_shadows.name = "Shadows"
	_shadows.z_index = -4
	add_child(_shadows)

	_ysort = Node2D.new()
	_ysort.name = "Props"
	_ysort.y_sort_enabled = true
	add_child(_ysort)

	_glows_root = Node2D.new()
	_glows_root.name = "Glows"
	_glows_root.z_index = 5
	add_child(_glows_root)

	_glow_texture = load("res://assets/shrine_map/glow.png")
	_add_mat = CanvasItemMaterial.new()
	_add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD

	var tex_cache := {}
	var used_cache := {}
	var glow_index := 0
	for p in layout.get("props", []):
		var id := str(p.get("id", "prop"))
		var tex_path := str(p.get("tex", ""))
		if not ResourceLoader.exists(tex_path):
			push_warning("ShrineMap: 缺少贴图 " + tex_path)
			_prop_missing += 1
			continue
		var tex: Texture2D = null
		if tex_cache.has(tex_path):
			tex = tex_cache[tex_path]
		else:
			tex = load(tex_path)
			tex_cache[tex_path] = tex
		if tex == null:
			_prop_missing += 1
			continue
		if not used_cache.has(tex_path):
			used_cache[tex_path] = ShrineLayout.used_rect(tex)
		var used: Rect2 = used_cache[tex_path]
		var x := float(p.get("x", 0.0))
		var y := float(p.get("y", 0.0))
		var s := float(p.get("scale", 1.0))
		var flip := bool(p.get("flip", false))
		var tint_arr: Array = p.get("tint", [1.0, 1.0, 1.0])
		var tint := _to_color(tint_arr)
		var off := ShrineLayout.sprite_offset(used, s)

		var node := Node2D.new()
		node.name = id
		node.position = Vector2(x, y)
		_ysort.add_child(node)

		var spr := Sprite2D.new()
		spr.name = "Sprite"
		spr.texture = tex
		spr.centered = false
		spr.position = off
		spr.scale = Vector2(s, s)
		spr.flip_h = flip
		spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		spr.modulate = tint
		node.add_child(spr)

		# 独立影子层：阴影统一在人物/物件下面；光源方向固定，所以不跟着 flip
		var shadow_path := ShrineLayout.shadow_path(tex_path)
		if ResourceLoader.exists(shadow_path):
			var sh_tex: Texture2D = load(shadow_path)
			var sh := Sprite2D.new()
			sh.name = "Shadow_" + id
			sh.texture = sh_tex
			sh.centered = false
			sh.position = Vector2(x, y) + off
			sh.scale = Vector2(s, s)
			sh.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			sh.modulate = Color(1.0, 1.0, 1.0, 0.56)
			_shadows.add_child(sh)

		# 底部中心碰撞盒；脚底在锚点，盒子从锚点往上长
		var blk: Array = p.get("block", [0, 0])
		var bw := float(blk[0])
		var bh := float(blk[1])
		if bw > 0.0 and bh > 0.0:
			var body := StaticBody2D.new()
			body.collision_layer = 1
			body.collision_mask = 0
			body.position = Vector2(0, -bh * 0.5)
			var shape := CollisionShape2D.new()
			var rect := RectangleShape2D.new()
			rect.size = Vector2(bw, bh)
			shape.shape = rect
			body.add_child(shape)
			node.add_child(body)
			_collider_count += 1

		# 灯笼/窗户的暖光：独立加色层，盖在场景上，再由 atmosphere 做呼吸
		for gl in p.get("glow", []):
			if _glow_texture == null:
				break
			var gx := x + float(gl[0])
			var gy := y + float(gl[1])
			var radius := float(gl[2])
			var gc := _to_color(gl[3])
			var ga := float(gl[4])
			var gs := Sprite2D.new()
			gs.name = "Glow_" + id + "_" + str(glow_index)
			gs.texture = _glow_texture
			gs.centered = true
			gs.position = Vector2(gx, gy)
			gs.scale = Vector2(radius / 128.0, radius / 128.0)
			gs.material = _add_mat
			gs.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			gs.modulate = Color(gc.r, gc.g, gc.b, ga)
			_glows_root.add_child(gs)
			_glow_entries.append({
				"sprite": gs,
				"alpha": ga,
				"phase": fmod(gx * 0.031 + gy * 0.047, TAU),
				"speed": 1.35 + 0.35 * sin(gx * 0.013 + gy * 0.017),
			})
			glow_index += 1

		_prop_count += 1


func _to_color(arr: Array) -> Color:
	if arr.size() >= 4:
		return Color(float(arr[0]), float(arr[1]), float(arr[2]), float(arr[3]))
	if arr.size() == 3:
		return Color(float(arr[0]), float(arr[1]), float(arr[2]), 1.0)
	return Color(1, 1, 1, 1)


# --------------------------------------------------------------------------- 碰撞

func _build_blockers() -> void:
	for b in layout.get("blockers", []):
		var shape_name := str(b.get("shape", "rect"))
		var body := StaticBody2D.new()
		body.name = "Blocker_" + str(_collider_count)
		body.collision_layer = 1
		body.collision_mask = 0
		var cs := CollisionShape2D.new()
		if shape_name == "circle":
			var cx := float(b.get("x", 0.0))
			var cy := float(b.get("y", 0.0))
			body.position = Vector2(cx, cy)
			var circle := CircleShape2D.new()
			circle.radius = float(b.get("r", 1.0))
			cs.shape = circle
		else:
			var rx := float(b.get("x", 0.0))
			var ry := float(b.get("y", 0.0))
			var rw := float(b.get("w", 0.0))
			var rh := float(b.get("h", 0.0))
			body.position = Vector2(rx + rw * 0.5, ry + rh * 0.5)
			var rect := RectangleShape2D.new()
			rect.size = Vector2(rw, rh)
			cs.shape = rect
		body.add_child(cs)
		add_child(body)
		_collider_count += 1


func _ensure_outer_walls() -> void:
	# 数据里已经有贴边阻挡，这里再补一圈硬边，防止任何情况掉出地图
	var w := float(world_size.x)
	var h := float(world_size.y)
	var t := 32.0
	for e in [
		[Vector2(w * 0.5, -t * 0.5), Vector2(w + t * 2.0, t)],
		[Vector2(w * 0.5, h + t * 0.5), Vector2(w + t * 2.0, t)],
		[Vector2(-t * 0.5, h * 0.5), Vector2(t, h + t * 2.0)],
		[Vector2(w + t * 0.5, h * 0.5), Vector2(t, h + t * 2.0)],
	]:
		var body := StaticBody2D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = e[0]
		var shape := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = e[1]
		shape.shape = rect
		body.add_child(shape)
		add_child(body)


# --------------------------------------------------------------------------- 主角

func _spawn_player() -> void:
	sheets["down"] = PP.texture("down")
	sheets["up"] = PP.texture("up")
	sheets["left"] = PP.texture("left")
	sheets["right"] = PP.texture("left")

	player = CharacterBody2D.new()
	player.name = "Player"
	player.collision_layer = 2
	player.collision_mask = 1
	player.position = _spawn_override if _spawn_override != Vector2.INF else ShrineLayout.spawn_point(layout)

	var shape := CollisionShape2D.new()
	var cap := CapsuleShape2D.new()
	cap.radius = 5.0
	cap.height = 10.0
	shape.shape = cap
	shape.position = Vector2(0, -5)
	player.add_child(shape)

	# 脚下一小圈软阴影，让像素小人真正"踩"在地面上
	var shadow_tex: Texture2D = null
	if ResourceLoader.exists("res://assets/shrine_map/player_shadow.png"):
		shadow_tex = load("res://assets/shrine_map/player_shadow.png")
	if shadow_tex != null:
		player_shadow = Sprite2D.new()
		player_shadow.name = "FootShadow"
		player_shadow.texture = shadow_tex
		player_shadow.centered = true
		player_shadow.position = Vector2(0, -2)
		player_shadow.scale = Vector2(0.78, 0.78)
		player_shadow.modulate = Color(1, 1, 1, 0.72)
		player_shadow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		player.add_child(player_shadow)

	player_sprite = Sprite2D.new()
	player_sprite.name = "Sprite"
	player_sprite.texture = sheets["down"]
	player_sprite.centered = true
	player_sprite.region_enabled = true
	player_sprite.region_rect = Rect2(0, 0, PP.W, PP.H)
	player_sprite.offset = Vector2(0, -PP.H * 0.5)
	player_sprite.scale = Vector2(2, 2)
	player_sprite.modulate = Color(0.93, 0.94, 1.0, 1.0)
	player_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	player.add_child(player_sprite)

	cam = Camera2D.new()
	cam.name = "Camera"
	cam.zoom = Vector2(CAM_ZOOM, CAM_ZOOM)
	cam.limit_left = 0
	cam.limit_top = 0
	cam.limit_right = world_size.x
	cam.limit_bottom = world_size.y
	cam.position_smoothing_enabled = not _shot
	cam.position_smoothing_speed = 8.0
	player.add_child(cam)
	_ysort.add_child(player)
	cam.make_current()
	cam.reset_smoothing()

	facing = "down"
	_apply_frame(facing, 0)
	_walk_start = player.position


# --------------------------------------------------------------------------- 气氛与 UI

func _build_atmosphere() -> void:
	_atmosphere = ATMOSPHERE.new()
	_atmosphere.name = "Atmosphere"
	add_child(_atmosphere)
	_atmosphere.setup(Vector2(world_size), _glow_entries)


func _build_ui() -> void:
	# 暗角：画面四周压暗，视线自然收到参道和本殿上
	var vignette_layer := CanvasLayer.new()
	vignette_layer.name = "VignetteLayer"
	vignette_layer.layer = 10
	add_child(vignette_layer)
	if ResourceLoader.exists("res://assets/shrine_map/vignette.png"):
		var vig := TextureRect.new()
		vig.name = "Vignette"
		vig.texture = load("res://assets/shrine_map/vignette.png")
		vig.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		vig.stretch_mode = TextureRect.STRETCH_SCALE
		vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vig.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		vignette_layer.add_child(vig)

	var hud := CanvasLayer.new()
	hud.name = "HUD"
	hud.layer = 20
	add_child(hud)

	var panel := PanelContainer.new()
	panel.name = "TitleCard"
	panel.position = Vector2(18, 16)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.024, 0.038, 0.045, 0.62)
	style.corner_radius_top_left = 8
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_left = 8
	style.corner_radius_bottom_right = 8
	style.content_margin_left = 14.0
	style.content_margin_right = 16.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	style.border_width_left = 2
	style.border_color = Color(0.95, 0.62, 0.32, 0.62)
	panel.add_theme_stylebox_override("panel", style)
	hud.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 1)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)

	var title := Label.new()
	title.text = "稻荷神社 · 参道"
	title.add_theme_font_size_override("font_size", 19)
	title.add_theme_color_override("font_color", Color(0.97, 0.93, 0.85, 0.96))
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(title)

	var hint := Label.new()
	hint.text = "WASD / 方向键 移动"
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", Color(0.74, 0.80, 0.83, 0.86))
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(hint)


# --------------------------------------------------------------------------- 输入与动画

func _physics_process(delta: float) -> void:
	if player == null:
		return
	var dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		dir.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		dir.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		dir.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		dir.y += 1.0
	dir = dir.normalized()
	if _auto_walk:
		dir = _walk_dir.normalized()

	player.velocity = dir * WALK_SPEED
	player.move_and_slide()

	if _auto_walk:
		_walk_frames += 1
		if _walk_frames == 1:
			_walk_start = player.position
			print("WALK_START ", player.position)
		if _walk_frames >= _walk_limit:
			print("WALK_END pos=", player.position, " moved=", player.position.distance_to(_walk_start),
				" blocked=", player.get_slide_collision_count())
			get_tree().quit()
			return

	if dir != Vector2.ZERO:
		facing = _facing_for(dir)
		anim_t += delta
		var idx := int(anim_t * 8.0) % PP.FRAMES
		_apply_frame(facing, idx)
	else:
		anim_t = 0.0
		_apply_frame(facing, 0)


func _apply_frame(dir_name: String, idx: int) -> void:
	player_sprite.texture = sheets[dir_name]
	player_sprite.flip_h = dir_name == "right"
	player_sprite.region_rect = Rect2(idx * PP.W, 0, PP.W, PP.H)


func _facing_for(dir: Vector2) -> String:
	if absf(dir.x) > absf(dir.y):
		return "right" if dir.x > 0.0 else "left"
	return "down" if dir.y > 0.0 else "up"


# --------------------------------------------------------------------------- 截图

func _process(delta: float) -> void:
	_t += delta
	if not _shot:
		return
	_frames += 1
	if _frames >= 40 and not _shot_saved:
		_shot_saved = true
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var out_path := _shot_path
		if out_path.begins_with("res://"):
			out_path = ProjectSettings.globalize_path(out_path)
		var err := img.save_png(out_path)
		print("SHOT_OK path=", out_path, " err=", err, " player=", player.position,
			" camera=", cam.get_screen_center_position())
		get_tree().quit()
