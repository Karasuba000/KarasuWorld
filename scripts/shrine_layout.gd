class_name ShrineLayout
extends RefCounted
## 稻荷神社大地图：布局数据加载与摆放辅助。
##
## 布局写在 content/shrine_map/layout.json，地图美术由
## tools/build_shrine_map.py 生成。场景和工具共用同一份数据，避免"预览
## 一套坐标、游戏里另一套坐标"。每个物件的 (x, y) 是它 alpha 包围盒的
## 底边中点（脚底/地基），这样 y-sort 的遮挡关系和碰撞都从这里算。

const LAYOUT_PATH := "res://content/shrine_map/layout.json"


static func load_layout() -> Dictionary:
	var text := FileAccess.get_file_as_string(LAYOUT_PATH)
	if text.is_empty():
		push_error("ShrineLayout: 读不到 " + LAYOUT_PATH)
		return {}
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("ShrineLayout: layout.json 不是合法对象")
		return {}
	return parsed


static func world_size(layout: Dictionary) -> Vector2i:
	var w: Array = layout.get("world", [1600, 900])
	return Vector2i(int(w[0]), int(w[1]))


static func spawn_point(layout: Dictionary) -> Vector2:
	var s: Array = layout.get("spawn", [800, 852])
	return Vector2(float(s[0]), float(s[1]))


## 贴图里真正有像素的范围；用它而不是整张画布来定锚点，否则透明边距会把
## 物件"垫高"，脚底和 y-sort 都会错位。
static func used_rect(tex: Texture2D) -> Rect2:
	if tex == null:
		return Rect2()
	var img := tex.get_image()
	if img != null:
		return img.get_used_rect()
	return Rect2(0, 0, tex.get_width(), tex.get_height())


## 把整张贴图画在 (x, y) 的左上角位置，使 alpha 包围盒底边中点落在
## 物件的锚点 (x, y) 上。
static func sprite_offset(used: Rect2, scale: float) -> Vector2:
	var bx := (used.position.x + used.size.x * 0.5) * scale
	var by := (used.position.y + used.size.y) * scale
	return Vector2(-bx, -by)


static func shadow_path(tex_path: String) -> String:
	return tex_path.get_basename() + "_shadow." + tex_path.get_extension()
