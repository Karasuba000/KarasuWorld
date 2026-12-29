extends Control

## 主线剧情档案页（剧情入口）。
## 章节标题、地点直接从 story/*.txt 头部读，代码里只存「编号 → 文件」这一层对应关系，
## 不复制第二份标题，改文本不用改代码。
##
## 进度写存档 Game.story[存档键] = 1；解锁规则：读完上一章才开放下一章。
## 剧情与新手教程已解绑——这个页面只负责读剧情，教程不再把人推进剧情，
## 启动流程也不再接管剧情入口。

## 章节表：id = 文本头部「编号」（也用来校对文件）；key = 存档里的进度键，省略等于 id。
## 第一章重写过（旧版《序章 · 星渡之客》已归档到 story/_archive/），旧存档里
## inari_01_arrival=1 记的是旧文本，不能当成新文本已读，所以新文本单独用 _v2 记。
## pack 只用于标注这一章对应的曲包，纯剧情章留空。
const CHAPTERS := [
	{"id": "inari_01_arrival", "key": "inari_01_arrival_v2", "path": "res://story/inari_01_arrival.txt", "pack": "chapter1"},
	{"id": "main_02_plugin", "path": "res://story/main_02_plugin.txt", "pack": "chapter2"},
	{"id": "main_03_disconnect", "path": "res://story/main_03_disconnect.txt", "pack": "chapter3"},
	{"id": "main_04_hakoniwa", "path": "res://story/main_04_hakoniwa.txt", "pack": ""},
	{"id": "main_05_log", "path": "res://story/main_05_log.txt", "pack": ""},
	{"id": "main_06_collapse", "path": "res://story/main_06_collapse.txt", "pack": ""},
	{"id": "main_07_negotiation", "path": "res://story/main_07_negotiation.txt", "pack": ""},
]

const PLAYER_SCRIPT := "res://scripts/story_player.gd"

var list_box: VBoxContainer
var progress_lbl: Label
var notice_lbl: Label
var hint_lbl: Label
var meta_cache := {}
## 播放器在本地实例化（不切场景），退出时直接回收并刷新列表
var player = null
var player_layer: CanvasLayer = null
var playing_id := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UIKit.bg_rect(self)
	UIKit.grid_bg(self, 96, 0.02)
	UIKit.frame_ticks(self, 26)
	_build_header()
	_build_body()
	_build_footer()
	_rebuild()


func _build_header() -> void:
	var head := UIKit.hbox(self, 12)
	head.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	head.offset_left = 40
	head.offset_right = -40
	head.offset_top = 28
	head.offset_bottom = 68
	UIKit.label(head, "story.title", 30, UIKit.TEXT)
	progress_lbl = UIKit.tag(head, "", 11, UIKit.ACCENT)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)

	var b_back := UIKit.button(head, "common.back", Vector2(96, 38), 14)
	b_back.focus_mode = Control.FOCUS_NONE
	b_back.pressed.connect(_on_back)

	var line := ColorRect.new()
	line.color = Color(UIKit.LINE, 0.9)
	line.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	line.offset_left = 40
	line.offset_right = -40
	line.offset_top = 78
	line.offset_bottom = 79
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(line)


func _build_body() -> void:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = 40
	scroll.offset_right = -40
	scroll.offset_top = 94
	scroll.offset_bottom = -56
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UIKit.style_scroll(scroll)
	add_child(scroll)

	list_box = UIKit.vbox(scroll, 8)
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _build_footer() -> void:
	hint_lbl = UIKit.label(self, "story.hint", 12, Color(UIKit.DIM, 0.9), HORIZONTAL_ALIGNMENT_CENTER)
	hint_lbl.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	hint_lbl.offset_left = 40
	hint_lbl.offset_right = -40
	hint_lbl.offset_top = -44
	hint_lbl.offset_bottom = -22
	hint_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE

	notice_lbl = UIKit.label(self, "", 12, UIKit.DANGER, HORIZONTAL_ALIGNMENT_CENTER)
	notice_lbl.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	notice_lbl.offset_left = 40
	notice_lbl.offset_right = -40
	notice_lbl.offset_top = -44
	notice_lbl.offset_bottom = -22
	notice_lbl.visible = false
	notice_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE


# ---------------- 进度与解锁 ----------------

## 存档键：默认取编号；重写过的章节在表里单独给 key
func chapter_key(ch: Dictionary) -> String:
	var k := str(ch.get("key", ""))
	return k if k != "" else str(ch.get("id", ""))


func is_read(key: String) -> bool:
	return int(Game.story.get(key, 0)) == 1


func is_unlocked(index: int) -> bool:
	if index <= 0:
		return true
	if index >= CHAPTERS.size():
		return false
	return is_read(chapter_key(CHAPTERS[index - 1]))


## 断点：存档里 Game.story["_resume"][章节键] 就是"读到哪"的快照
func resume_info(key: String) -> Dictionary:
	var st: Variant = Game.story
	if not (st is Dictionary):
		return {}
	var r: Variant = (st as Dictionary).get("_resume")
	if not (r is Dictionary):
		return {}
	var d: Variant = (r as Dictionary).get(key)
	if d is Dictionary:
		return d as Dictionary
	return {}


func resume_line(key: String) -> int:
	var d := resume_info(key)
	return int(d.get("i", -1))


## 只用到头部参数；解析整份文本拿 meta，结果按编号缓存，重复进出页面不重复读盘
func chapter_meta(id: String, path: String) -> Dictionary:
	if meta_cache.has(id):
		return meta_cache[id]
	var out := {}
	if FileAccess.file_exists(path):
		var doc := StoryScript.load_file(path)
		if doc != null:
			out["title"] = str(doc.meta.get("标题", ""))
			out["location"] = str(doc.meta.get("地点", ""))
			out["lines"] = doc.entries.size()
			out["ok"] = doc.errors.is_empty()
	meta_cache[id] = out
	return out


# ---------------- 列表 ----------------

func _rebuild() -> void:
	if list_box == null:
		return
	for c in list_box.get_children():
		list_box.remove_child(c)
		c.queue_free()

	var read_count := 0
	for ch in CHAPTERS:
		if is_read(chapter_key(ch)):
			read_count += 1
	progress_lbl.text = (Loc.t("story.progress") % [read_count, CHAPTERS.size()]).to_upper()

	for i in CHAPTERS.size():
		_add_row(i)


func _add_row(index: int) -> void:
	var ch: Dictionary = CHAPTERS[index]
	var id := str(ch["id"])
	var read := is_read(chapter_key(ch))
	var unlocked := is_unlocked(index)
	var meta := chapter_meta(id, str(ch["path"]))
	var title_text := str(meta.get("title", ""))
	if title_text == "":
		title_text = id

	var row := UIKit.panel(list_box, UIKit.PANEL)
	row.custom_minimum_size = Vector2(0, 88)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 16)
	pad.add_theme_constant_override("margin_right", 16)
	pad.add_theme_constant_override("margin_top", 12)
	pad.add_theme_constant_override("margin_bottom", 12)
	row.add_child(pad)

	var line := UIKit.hbox(pad, 18)
	line.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var col := UIKit.vbox(line, 6)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var top := UIKit.hbox(col, 10)
	UIKit.tag(top, "CHAPTER %02d" % (index + 1), 11, UIKit.ACCENT if unlocked else Color(UIKit.ACCENT, 0.5))
	UIKit.label(top, title_text, 19, UIKit.TEXT if unlocked else Color(UIKit.DIM, 0.8))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	if read:
		UIKit.tag(top, "story.read", 11, UIKit.GOLD)
	elif unlocked:
		UIKit.tag(top, "story.unread", 11, UIKit.DIM)
	else:
		UIKit.tag(top, "story.locked", 11, Color(UIKit.DIM, 0.7))

	var bottom := UIKit.hbox(col, 10)
	var place := str(meta.get("location", ""))
	if place != "":
		UIKit.tag(bottom, place, 11, UIKit.DIM)
	var rline := resume_line(chapter_key(ch))
	if rline > 0 and not read:
		UIKit.tag(bottom, Loc.t("story.resume_at") % [rline + 1, int(meta.get("lines", 0))], 11, UIKit.GOLD)
	if str(ch.get("pack", "")) != "":
		UIKit.tag(bottom, "story.pack_kind", 11, Color(UIKit.DIM, 0.9))
	else:
		UIKit.tag(bottom, "story.pure_kind", 11, Color(UIKit.DIM, 0.9))
	if not bool(meta.get("ok", true)):
		UIKit.tag(bottom, "story.parse_warn", 11, UIKit.DANGER)

	if unlocked:
		var rl := resume_line(chapter_key(ch))
		if read or rl <= 0:
			var action_key := "story.action_reread" if read else "story.action_read"
			var b := UIKit.button(line, action_key, Vector2(112, 44), 15)
			b.focus_mode = Control.FOCUS_NONE
			b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			b.pressed.connect(_open_chapter.bind(index, true))
		else:
			# 有断点：主按钮续读，旁边留一个从头开始，别逼人先续读再暂停重来
			var cont := UIKit.button(line, "story.action_continue", Vector2(132, 44), 15)
			cont.focus_mode = Control.FOCUS_NONE
			cont.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			cont.pressed.connect(_open_chapter.bind(index, false))
			var fresh := UIKit.button(line, "story.restart_short", Vector2(76, 44), 13)
			fresh.focus_mode = Control.FOCUS_NONE
			fresh.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			fresh.pressed.connect(_open_chapter.bind(index, true))


# ---------------- 播放 ----------------

func _open_chapter(index: int, from_scratch := true) -> void:
	if player != null:
		return
	if index < 0 or index >= CHAPTERS.size():
		return
	if not is_unlocked(index):
		_flash_notice(Loc.t("story.locked_hint"))
		return
	var ch: Dictionary = CHAPTERS[index]
	var path := str(ch["path"])
	if not FileAccess.file_exists(path):
		_flash_notice(Loc.t("story.missing_file") % path)
		return
	var script_res := load(PLAYER_SCRIPT) as Script
	if script_res == null:
		_flash_notice(Loc.t("story.no_player"))
		return

	player_layer = CanvasLayer.new()
	player_layer.layer = 40
	add_child(player_layer)
	player = script_res.new()
	player.set("story_file", path)
	player.set("auto_start", false)
	player.set("exit_button_text", "story.back_to_list")
	player.set("resume_key", chapter_key(ch))
	player_layer.add_child(player)
	playing_id = chapter_key(ch)
	if player.has_signal("story_finished"):
		player.connect("story_finished", _on_story_finished)
	if player.has_signal("exit_requested"):
		player.connect("exit_requested", _on_story_exit)

	if not bool(player.load_file(path)):
		var bad_id := playing_id
		_close_player()
		_flash_notice(Loc.t("story.parse_failed") % [bad_id, path])
		return
	if from_scratch and player.has_method("clear_resume"):
		player.call("clear_resume")
	player.start()
	# 播放器是盖在列表上的整层：淡进来，否则点进去像被硬切了一下
	if player is Control:
		Game.page_in(player, 0.22)


func _on_story_finished() -> void:
	var finished_id := playing_id
	_close_player()
	if finished_id != "" and int(Game.story.get(finished_id, 0)) != 1:
		Game.story[finished_id] = 1
		Game.save_game()
	_rebuild()


func _on_story_exit() -> void:
	# 暂停菜单手动退出：不标记已读，只回到列表
	_close_player()
	_rebuild()


func _close_player() -> void:
	# 先把引用换下来再淡出：闭包只认这一层的 lay，不会误杀之后新开的播放器
	var lay := player_layer
	player = null
	playing_id = ""
	player_layer = null
	if lay == null or not is_instance_valid(lay):
		return
	var body: Node = lay.get_child(0) if lay.get_child_count() > 0 else null
	if body is Control:
		var t := (body as Control).create_tween()
		t.tween_property(body, "modulate:a", 0.0, 0.14)
		t.tween_callback(Callable(lay, "queue_free"))
	else:
		lay.queue_free()


# ---------------- 返回 / 提示 ----------------

func _on_back() -> void:
	if player != null:
		return
	Game.goto_scene(Game.go_back_scene())


func _flash_notice(text: String) -> void:
	if notice_lbl == null:
		return
	notice_lbl.text = text
	notice_lbl.visible = true
	if hint_lbl != null:
		hint_lbl.visible = false
	var t := get_tree().create_timer(4.0)
	t.timeout.connect(func() -> void:
		if is_instance_valid(notice_lbl):
			notice_lbl.visible = false
		if is_instance_valid(hint_lbl):
			hint_lbl.visible = true
	)


func _unhandled_input(event: InputEvent) -> void:
	if player != null:
		return
	if event.is_action_pressed("ui_cancel"):
		_on_back()
		accept_event()
