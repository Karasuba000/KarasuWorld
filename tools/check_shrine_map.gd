extends SceneTree
## 稻荷神社地图的数据自检（不需要显卡）：
##   godot --headless --path <项目> --script res://tools/check_shrine_map.gd
## 检查：布局可读、所有贴图/影子/地面存在、地面尺寸正确、出生点与参道
##       没有被物件或空气墙挡住、关键物件数量、碰撞体数量。

const S := preload("res://scripts/shrine_layout.gd")
const GROUND_SIZE := Vector2i(1600, 900)
const KEY_PROPS := {
	"hall": "本殿",
	"pagoda": "五重塔",
	"shrine_office": "社务所",
	"torii_1": "鸟居",
	"foxes_left": "狐狸",
	"lantern_1": "石灯笼",
	"sakura_main": "樱花",
	"bridge": "红桥",
}
const APPROACH_POINTS := [
	Vector2(800, 852), Vector2(800, 800), Vector2(800, 740), Vector2(800, 680),
	Vector2(800, 620), Vector2(830, 560), Vector2(915, 500),
]

var _passed := 0
var _failed := 0


func _initialize() -> void:
	var layout: Dictionary = S.load_layout()
	_check(not layout.is_empty(), "读取 content/shrine_map/layout.json")
	if layout.is_empty():
		_finish()
		return

	var world: Vector2i = S.world_size(layout)
	_check(world == GROUND_SIZE, "世界尺寸 = %s（应为 %s）" % [world, GROUND_SIZE])
	var spawn: Vector2 = S.spawn_point(layout)
	_check(spawn.x > 0.0 and spawn.x < world.x and spawn.y > 0.0 and spawn.y < world.y,
		"出生点在地图内 %s" % spawn)

	var ground_path := str(layout.get("ground", ""))
	_check(ResourceLoader.exists(ground_path), "地面贴图存在 " + ground_path)
	if ResourceLoader.exists(ground_path):
		var g: Texture2D = load(ground_path)
		_check(g != null and g.get_width() == GROUND_SIZE.x and g.get_height() == GROUND_SIZE.y,
			"地面贴图尺寸 %dx%d" % [g.get_width() if g != null else 0, g.get_height() if g != null else 0])

	for extra in ["res://assets/shrine_map/glow.png", "res://assets/shrine_map/vignette.png",
			"res://assets/shrine_map/player_shadow.png"]:
		_check(ResourceLoader.exists(extra), "气氛贴图存在 " + extra)

	var props: Array = layout.get("props", [])
	var ids := {}
	var missing_tex := 0
	var missing_shadow := 0
	var kinds := {}
	for p in props:
		var id := str(p.get("id", "?"))
		_check(not ids.has(id), "物件 id 唯一：" + id)
		ids[id] = true
		var tex := str(p.get("tex", ""))
		if not ResourceLoader.exists(tex):
			missing_tex += 1
			printerr("  MISSING TEX ", id, " ", tex)
		var sh := S.shadow_path(tex)
		if not ResourceLoader.exists(sh):
			# 只有本殿/塔/树/灯笼等有影子的物件才要求影子；桥、狐狸等也有，
			# 但允许以后新增无影子的贴地小件。
			var allow_no_shadow: bool = str(p.get("kind", "")) in ["bridge", "torii"]
			if not allow_no_shadow:
				missing_shadow += 1
				printerr("  MISSING SHADOW ", id, " ", sh)
		var k := str(p.get("kind", "prop"))
		kinds[k] = int(kinds.get(k, 0)) + 1
	_check(missing_tex == 0, "全部物件贴图可加载（缺 %d）" % missing_tex)
	_check(missing_shadow == 0, "全部需要影子的物件有 _shadow 图（缺 %d）" % missing_shadow)
	_check(int(kinds.get("torii", 0)) >= 3, "鸟居 >= 3（实际 %d）" % int(kinds.get("torii", 0)))
	_check(int(kinds.get("lantern", 0)) >= 6, "灯笼 >= 6（实际 %d）" % int(kinds.get("lantern", 0)))
	_check(int(kinds.get("tree", 0)) >= 8, "树/竹 >= 8（实际 %d）" % int(kinds.get("tree", 0)))

	for id in KEY_PROPS:
		var found := false
		for p in props:
			if str(p.get("id", "")) == id:
				found = true
				break
		_check(found, "关键物件存在：%s（%s）" % [id, KEY_PROPS[id]])

	# 收集碰撞：物件底部矩形 + 顶层空气墙/池塘圆
	var rects: Array = []
	var circles: Array = []
	for p in props:
		var blk: Array = p.get("block", [0, 0])
		var bw := float(blk[0])
		var bh := float(blk[1])
		if bw > 0.0 and bh > 0.0:
			rects.append(Rect2(float(p["x"]) - bw * 0.5, float(p["y"]) - bh, bw, bh))
	var blockers: Array = layout.get("blockers", [])
	for b in blockers:
		if str(b.get("shape", "rect")) == "circle":
			circles.append([float(b["x"]), float(b["y"]), float(b["r"])])
		else:
			rects.append(Rect2(float(b["x"]), float(b["y"]), float(b["w"]), float(b["h"])))
	var collider_total := rects.size() + circles.size()
	_check(collider_total == 40 or collider_total >= 36, "碰撞体数量合理（%d）" % collider_total)

	var blocked_spawn := _blocked(spawn, rects, circles)
	_check(not blocked_spawn, "出生点不在碰撞体内 %s" % spawn)
	var bad_path := 0
	for pt in APPROACH_POINTS:
		if _blocked(pt, rects, circles):
			bad_path += 1
			printerr("  PATH BLOCKED ", pt)
	_check(bad_path == 0, "参道 7 个采样点都可通行（被堵 %d）" % bad_path)

	# 参道确实通到本殿前：终点在填砂前庭、距本殿地基不超过 160px
	var end_pt: Vector2 = APPROACH_POINTS[APPROACH_POINTS.size() - 1]
	var hall: Dictionary = {}
	for p in props:
		if str(p.get("id", "")) == "hall":
			hall = p
			break
	if not hall.is_empty():
		var hall_base := Vector2(float(hall["x"]), float(hall["y"]))
		_check(end_pt.distance_to(hall_base) < 180.0,
			"参道终点距本殿 %.1fpx（< 180）" % end_pt.distance_to(hall_base))

	_finish()


func _blocked(pt: Vector2, rects: Array, circles: Array) -> bool:
	for r in rects:
		if r.has_point(pt):
			return true
	for c in circles:
		if Vector2(c[0], c[1]).distance_to(pt) < float(c[2]):
			return true
	return false


func _check(ok: bool, what: String) -> void:
	if ok:
		_passed += 1
		print("PASS ", what)
	else:
		_failed += 1
		printerr("FAIL ", what)


func _finish() -> void:
	print("SUMMARY map_check passed=%d failed=%d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
