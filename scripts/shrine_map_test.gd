extends ExploreScene

## 神社测试图：全部贴图都是运行时逐像素画出来的占位瓦片，
## 目的是先验证「32 网格对齐 / 边界拼接 / 大规模铺设时的性能与碰撞」，
## 素材到位后只要把 _make_atlas() 换成读 PNG，其余坐标逻辑一行不改。

const TILE := 32
const MAP_W := 24
const MAP_H := 40
const ZOOM := 2.0

# 图集里每一格的序号
const T_GROUND := 0
const T_STONE := 1
const T_MOSS := 2
const T_WOOD := 3
const T_ROOF := 4
const T_TORII := 5
const T_DARK := 6
const T_WALL := 7
const ATLAS_COUNT := 8

var _ground: TileMapLayer
var _blockers: TileMapLayer
var _roof: TileMapLayer


func _ready() -> void:
	var ts := _build_tileset()
	_make_layers(ts)
	_paint()
	_build_player()
	_build_camera()
	_build_pad()
	_add_points()

	# 这俩必须在 super._ready() 之前设，基类在那时才去找节点
	player_path = ^"Player"
	probe_path = ^"Player/Probe"
	super._ready()

	exit_requested.connect(func(t: String) -> void: print("[map] 出口触发：", t))
	print("[map] 神社测试图就绪  地面格=", _ground.get_used_cells().size(),
		"  阻挡格=", _blockers.get_used_cells().size(),
		"  地图像素=", MAP_W * TILE, "x", MAP_H * TILE)


# ---------------------------------------------------------------- 瓦片与图集

func _build_tileset() -> TileSet:
	var ts := TileSet.new()
	ts.tile_size = Vector2i(TILE, TILE)
	# 物理层 0：阻挡。碰撞层第 1 位就是地形阻挡
	ts.add_physics_layer()
	ts.set_physics_layer_collision_layer(0, 1)
	ts.set_physics_layer_collision_mask(0, 0)

	var src := TileSetAtlasSource.new()
	src.texture = _make_atlas()
	src.texture_region_size = Vector2i(TILE, TILE)
	ts.add_source(src, 0)

	var half := float(TILE) * 0.5
	var box := PackedVector2Array([
		Vector2(-half, -half), Vector2(half, -half),
		Vector2(half, half), Vector2(-half, half),
	])

	for i in ATLAS_COUNT:
		src.create_tile(Vector2i(i, 0))
		# 只有实心瓦片带碰撞，地面瓦片不带
		if i >= T_TORII:
			var td := src.get_tile_data(Vector2i(i, 0), 0)
			td.add_collision_polygon(0)
			td.set_collision_polygon_points(0, 0, box)
	return ts


func _make_atlas() -> ImageTexture:
	var img := Image.create_empty(ATLAS_COUNT * TILE, TILE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	_noise_tile(img, T_GROUND, Color8(96, 82, 66), Color8(84, 72, 58), 18)
	_noise_tile(img, T_STONE, Color8(150, 148, 142), Color8(134, 132, 126), 12)
	_grid(img, T_STONE, 16, Color8(118, 116, 110))
	_noise_tile(img, T_MOSS, Color8(74, 92, 58), Color8(62, 80, 50), 24)
	_noise_tile(img, T_WOOD, Color8(120, 86, 54), Color8(108, 76, 46), 10)
	_hlines(img, T_WOOD, 8, Color8(92, 64, 40))
	_noise_tile(img, T_ROOF, Color8(128, 52, 44), Color8(112, 44, 38), 8)
	_vlines(img, T_ROOF, 8, Color8(96, 38, 32))
	_noise_tile(img, T_TORII, Color8(176, 58, 44), Color8(160, 50, 38), 8)
	_frame(img, T_TORII, 2, Color8(132, 40, 30))
	_noise_tile(img, T_DARK, Color8(46, 40, 40), Color8(38, 33, 33), 14)
	_noise_tile(img, T_WALL, Color8(110, 106, 100), Color8(96, 92, 88), 14)
	_hlines(img, T_WALL, 8, Color8(80, 76, 72))

	return ImageTexture.create_from_image(img)


func _noise_tile(img: Image, idx: int, base: Color, speck: Color, density: int) -> void:
	var ox := idx * TILE
	for y in TILE:
		for x in TILE:
			var h := absi((x + idx * 37 + 11) * 73856093 ^ (y + 7) * 19349663)
			img.set_pixel(ox + x, y, speck if h % 100 < density else base)


func _grid(img: Image, idx: int, step: int, c: Color) -> void:
	_hlines(img, idx, step, c)
	_vlines(img, idx, step, c)


func _hlines(img: Image, idx: int, step: int, c: Color) -> void:
	var ox := idx * TILE
	for y in range(0, TILE, step):
		for x in TILE:
			img.set_pixel(ox + x, y, c)


func _vlines(img: Image, idx: int, step: int, c: Color) -> void:
	var ox := idx * TILE
	for x in range(0, TILE, step):
		for y in TILE:
			img.set_pixel(ox + x, y, c)


func _frame(img: Image, idx: int, thick: int, c: Color) -> void:
	var ox := idx * TILE
	for y in TILE:
		for x in TILE:
			if x < thick or y < thick or x >= TILE - thick or y >= TILE - thick:
				img.set_pixel(ox + x, y, c)


# ---------------------------------------------------------------- 图层

func _make_layers(ts: TileSet) -> void:
	_ground = _new_layer(ts, "Ground", -10)
	_blockers = _new_layer(ts, "Blockers", -5)
	_roof = _new_layer(ts, "Roof", -4)


func _new_layer(ts: TileSet, layer_name: String, z: int) -> TileMapLayer:
	var layer := TileMapLayer.new()
	layer.name = layer_name
	layer.tile_set = ts
	layer.z_index = z
	# 工程里还没设全局纹理过滤，这里逐节点钉死最近邻，否则像素会发糊
	layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(layer)
	return layer


# ---------------------------------------------------------------- 铺设

func _paint() -> void:
	_rect(_ground, 0, 0, MAP_W - 1, MAP_H - 1, T_GROUND)

	# 中轴参道
	_rect(_ground, 9, 18, 14, MAP_H - 1, T_STONE)
	# 底部广场
	_rect(_ground, 4, 34, 19, MAP_H - 1, T_STONE)
	# 两侧苔地
	_rect(_ground, 0, 24, 8, 33, T_MOSS)
	_rect(_ground, 15, 24, 23, 33, T_MOSS)
	# 本殿木地板
	_rect(_ground, 6, 9, 17, 13, T_WOOD)

	# 外围玉垣：正好用来验证四条边界上的碰撞与贴图接缝
	for x in MAP_W:
		_put(_blockers, x, 0, T_WALL)
		_put(_blockers, x, MAP_H - 1, T_WALL)
	for y in MAP_H:
		_put(_blockers, 0, y, T_WALL)
		_put(_blockers, MAP_W - 1, y, T_WALL)

	# 千本鸟居两排立柱（大规模铺设的压测区）
	for y in range(3, 9):
		_put(_blockers, 7, y, T_TORII)
		_put(_blockers, 16, y, T_TORII)
	_rect(_roof, 7, 2, 16, 2, T_ROOF)

	# 本殿：后墙 + 前墙（中间留两格门洞，玩家从这里进）+ 屋顶
	_rect(_blockers, 6, 9, 17, 9, T_TORII)
	_rect(_blockers, 6, 12, 10, 12, T_TORII)
	_rect(_blockers, 13, 12, 17, 12, T_TORII)
	_rect(_roof, 5, 7, 18, 8, T_ROOF)

	# 楼门：两根柱子夹一个门洞
	_put(_blockers, 8, 18, T_TORII)
	_put(_blockers, 8, 19, T_TORII)
	_put(_blockers, 15, 18, T_TORII)
	_put(_blockers, 15, 19, T_TORII)
	_rect(_roof, 7, 17, 16, 17, T_ROOF)

	# 石灯笼四座
	for p in [Vector2i(6, 29), Vector2i(6, 32), Vector2i(17, 29), Vector2i(17, 32)]:
		_put(_blockers, p.x, p.y, T_DARK)

	# 手水舍：实体挡路，站旁边用交互键
	_rect(_blockers, 8, 20, 9, 20, T_WALL)


func _put(layer: TileMapLayer, x: int, y: int, idx: int) -> void:
	layer.set_cell(Vector2i(x, y), 0, Vector2i(idx, 0))


func _rect(layer: TileMapLayer, x0: int, y0: int, x1: int, y1: int, idx: int) -> void:
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			layer.set_cell(Vector2i(x, y), 0, Vector2i(idx, 0))


# ---------------------------------------------------------------- 主角

func _build_player() -> void:
	var spawn := Vector2(12 * TILE + TILE * 0.5, 37 * TILE + TILE * 0.5)

	var player := CharacterBody2D.new()
	player.name = "Player"
	player.position = spawn
	player.set_script(load("res://scripts/explore_actor.gd"))
	player.collision_layer = 1
	player.collision_mask = 1

	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 9.0
	shape.shape = circle
	shape.position = Vector2(0, -6)
	player.add_child(shape)

	var sprite := AnimatedSprite2D.new()
	sprite.name = "Sprite"
	sprite.sprite_frames = PixelPlayer.build_frames()
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.position = Vector2(0, -16)
	sprite.animation = &"idle_down"
	sprite.play()
	player.add_child(sprite)

	var probe := Area2D.new()
	probe.name = "Probe"
	probe.set_script(load("res://scripts/interact_probe.gd"))
	probe.collision_layer = 0
	probe.collision_mask = 2
	probe.set("actor_path", ^"..")
	var probe_shape := CollisionShape2D.new()
	var probe_circle := CircleShape2D.new()
	probe_circle.radius = 40.0
	probe_shape.shape = probe_circle
	probe_shape.position = Vector2(0, -8)
	probe.add_child(probe_shape)
	player.add_child(probe)

	add_child(player)


# ---------------------------------------------------------------- 摄像机 / 摇杆 / 交互点

func _build_camera() -> void:
	var cam := Camera2D.new()
	cam.name = "Camera"
	cam.set_script(load("res://scripts/explore_camera.gd"))
	cam.set("target_path", ^"../Player")
	cam.set("map_bounds", Rect2(0, 0, MAP_W * TILE, MAP_H * TILE))
	cam.set("pixel_snap", true)
	cam.zoom = Vector2(ZOOM, ZOOM)
	add_child(cam)
	cam.make_current()


func _build_pad() -> void:
	var pad := Control.new()
	pad.name = "TouchPad"
	pad.set_script(load("res://scripts/touch_pad.gd"))
	pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(pad)


func _add_points() -> void:
	_add_point("本殿赛钱箱", Vector2(12 * TILE + 16, 13 * TILE + 16), "投币参拜", "saisen", false)
	_add_point("手水舍", Vector2(9 * TILE + 16, 20 * TILE + 16), "净手", "chozuya", false)
	_add_point("一之鸟居", Vector2(12 * TILE + 16, 36 * TILE + 16), "仰望", "torii", false)
	_add_point("千本鸟居入口", Vector2(12 * TILE + 16, 3 * TILE + 16), "进入", "exit_senbon", true)


func _add_point(label_text: String, pos: Vector2, prompt: String, tag: String, is_exit: bool) -> void:
	var area := Area2D.new()
	area.name = "Int_" + tag
	area.position = pos
	area.set_script(load("res://scripts/interactable.gd"))
	area.collision_layer = 2
	area.collision_mask = 0
	area.set("prompt_text", prompt)
	area.set("tag", tag)
	area.set("interact_priority", 1 if is_exit else 0)

	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(TILE, TILE)
	shape.shape = box
	area.add_child(shape)

	var vis := ColorRect.new()
	vis.color = Color(0.35, 0.55, 0.85, 0.35 if not is_exit else 0.6)
	vis.size = Vector2(TILE - 8, TILE - 8)
	vis.position = Vector2(-(TILE - 8) * 0.5, -(TILE - 8) * 0.5)
	vis.mouse_filter = Control.MOUSE_FILTER_IGNORE
	area.add_child(vis)

	var name_label := Label.new()
	name_label.text = label_text
	name_label.position = Vector2(-TILE, -TILE - 26)
	name_label.add_theme_font_size_override("font_size", 14)
	area.add_child(name_label)

	area.connect("interacted", _on_point.bind(tag))
	add_child(area)


func _on_point(_by: Node, tag: String) -> void:
	print("[map] 交互：", tag)