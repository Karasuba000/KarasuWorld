extends Node

const SaveIO := preload("res://scripts/save_store.gd")
const AccountSyncAPI := preload("res://scripts/account_sync.gd")

## 全局状态：设置 / 成绩存档 / 曲库注册 / 场景导航 / karazip 导入

const SAVE_PATH := "user://save.json"
const SAVE_BAK_PATH := "user://save.json.bak"
const SAVE_PRE_MIGRATION_PATH := "user://save.pre_v2.json"
const SAVE_PRE_IMPORT_PATH := "user://save.pre_import.json"
const ACCOUNT_PATH := "user://account.json"
const ACCOUNT_PRE_IMPORT_PATH := "user://account.pre_import.json"
const ACCOUNT_AVATAR_PATH := "user://account/avatar.png"
const LEGACY_BOOT_FLAG := "user://boot_flag.json"
const SONGS_DIR := "res://songs"
const USER_SONGS_DIR := "user://songs"

const CONTENT_DIR := "res://content"

# ---------- 系统层 / 用户层 ----------
# 系统层 = 曲库、谱面、曲包。开发者版可写（真目录 content/），玩家版只读，永远不进存档。
# 用户层 = save.json（设置 / 成绩 / 成就 / 收集品 / 导入的曲包）。
# 开发者版靠导出特性 authoring 识别；源码运行（编辑器 / 启动.bat）也算开发者版。

func is_author() -> bool:
	# 开发者版：1) 导出特性 authoring；2) exe 旁有 authoring.flag；3) 源码直接跑（exe 旁没有同名 pck）
	if OS.has_feature("authoring"):
		return true
	if FileAccess.file_exists(OS.get_executable_path().get_base_dir().path_join("authoring.flag")):
		return true
	return not FileAccess.file_exists(OS.get_executable_path().get_basename() + ".pck")

## 系统层内容根：开发者版 exe 旁 content/（真目录、可写）；源码跑时是工程内 content/
func content_root() -> String:
	if OS.has_feature("authoring") or FileAccess.file_exists(OS.get_executable_path().get_base_dir().path_join("authoring.flag")):
		return OS.get_executable_path().get_base_dir().path_join("content")
	return ProjectSettings.globalize_path(CONTENT_DIR)

func content_songs_dir() -> String:
	return content_root().path_join("songs")


## 曲包：内置曲目按章分；官方单曲与自定义/导入曲目彻底分开
const PACK_CHAPTER := "chapter1"
const PACK_CHAPTER2 := "chapter2"
const PACK_CHAPTER3 := "chapter3"
const PACK_SINGLES := "singles"   # 官方单曲精选集：只读 content/songs/singles + res://songs/singles
const PACK_CUSTOM := "custom"     # 自定义/导入：只读 user://songs
const CHAPTER_PACKS := ["chapter1", "chapter2", "chapter3"]

## 0.9.2 隐藏彩蛋：凯尔特三角的六个节点，正好是全部六首魔王。
const STAR_BOSSES := [
	{"id": "black_wings", "name": "Black Wings", "short": "黑翼", "chapter": "I"},
	{"id": "snow_lament", "name": "Lament of the Majestic Snow Mountain", "short": "雪山", "chapter": "II"},
	{"id": "greenhouse", "name": "Buried in the Greenhouse Forest", "short": "温室", "chapter": "II"},
	{"id": "embrace_shadow", "name": "Embrace the Shadow / Eternal Sin", "short": "暗影", "chapter": "III"},
	{"id": "paradise_vanity", "name": "Paradise of Vanity", "short": "虚荣", "chapter": "III"},
	{"id": "the_blooming", "name": "The Blooming", "short": "绽放", "chapter": "III"},
]
## 主界面给 T，六个魔王依次给 H E S T A R；连起来是 THE STAR。
const STAR_CODE := "THESTAR"

## 键位：0..3 轨道 ← 主键 / 方向键
const LANE_KEYS := {
	0: [KEY_D, KEY_LEFT],
	1: [KEY_F, KEY_DOWN],
	2: [KEY_J, KEY_UP],
	3: [KEY_K, KEY_RIGHT],
}

const DEFAULT_SETTINGS := {
	"offset": 0.0,        # 判定偏移，毫秒
	"visual_offset": 0.0, # 画面偏移，毫秒（只移动音符显示，不改判定）
	"offset_profiles": {}, # 按设备保存的校准档案 {"Windows|Default": {...}}
	"calibrated": false,
	"muted": false,
	"volume": 0.8,        # 主音量 0..1
	"bgm_volume": 0.75,   # 剧情 BGM 轨音量 0..1
	"se_volume": 0.8,     # 剧情音效 / 打字音轨音量 0..1
	"hit_volume": 0.7,    # 打击音音量 0..1
	"speed": 1.0,         # 下落速度倍率 0.5..3.0
	"slant": true,        # 斜轨（透视）
	"hit_sound": true,    # 打击音开关
	"perfect_ms": 80.0,   # 完美判定窗口
	"good_ms": 140.0,     # 命中判定窗口
	"sfx_style": "wood",  # 打击音风格 wood / electronic / metal
	"editor_autosave": true,  # 谱面编辑器：自动保存草稿（关掉只认手动保存）
	"boss_avatar_anim": false,  # 白穗关头像：false=预渲染静态图（省性能），true=每帧重绘方块
	"note_lite": false,   # 音符样式：false=方块簇（带拖尾），true=节能长条（弱显卡用）
	"perf_low": false,    # 低配模式：关背景地形与拖尾，减少后台线程和绘制
	"language": "zh",     # 界面语言：zh / en（目前仅覆盖新界面）
	"bg_color": "#000000", # 界面底色，玩家自定义（十六进制）
}

var settings := DEFAULT_SETTINGS.duplicate(true)
## 存档保护状态：save_locked=true 时不写盘（例如读到更新版本的存档）
var save_locked := false
var save_notice := ""
var _save_after_load := false
var account := {"id": "", "name": "旅人", "avatar": "", "bio": ""}
var boot := {"seen": 0, "demo": 0, "guide": 0}   # 存档内：首启标记 + 演示覆盖 + 新手引导已完成
## 启动主流程：本次启动时本地是否已有存档 / 是否自动新建了存档
var had_local_save := false
var fresh_start := false
## 账号文件在本次启动前是否已存在（首次启动会自动生成一个本机账号）
var account_existed := false
## 最近一次账号同步（预埋端口）的结果；仅本机状态，不代表真实联网
var account_sync := {}
var dev := {"autoplay": 0, "boss_unlock": 0, "preview_tuning": {}}  # 存档内：本机调试位（全自动游玩 / 魔王曲解锁 / 预览参数）
var ach := {}                         # 存档内：已解锁成就 {id: {at, seen}}
var ach_prog := {}                    # 存档内：成就进度计数（内在，不给玩家看）
var pending_ach: Array = []           # 存档内：待播的成就提示队列
var days: Array = []                  # 存档内：有游玩的日期（YYYY-MM-DD）
var kcoin := 0                        # 存档内：Kcoin 余额（不跨存档）
var owned_singles := {}               # 存档内：已解锁的官方单曲 {id: {at}}
var gacha_pity := 0                   # 存档内：距上次金单曲的抽数（50 抽硬保底）
var fragments := 0                    # 存档内：残页（蓝/重复紫/重复金转化）
var collect := {}                     # 存档内：已收录收集品 {id: {at, paid}}
var collect_track := "longyun"        # 存档内：当前追读的卷宗 id
var story := {"boss_intro_seen": {}}   # 存档内：剧情一次性演出标记
var last_reward := {}                 # 本次结算的奖励结果（Kc / 收集品）
var scores := {}
var songs: Array = []
## 当前进入的曲包（boot 选择 → menu 按它过滤）
var current_pack := PACK_CHAPTER
## 章节地图的「返回原位」：离开时记录平移/缩放，回来按原样恢复，
## 以后加第二章也只是换一个 pack，不用再写死在第一章
var boot_cam := Vector2.ZERO
var boot_zoom := 1.0
var boot_pack := ""
var boot_restore := false
## 每个曲包上次停在的曲目 id（从结算返回选歌时不弹回第一首）
var menu_pick := {}
## 进入设置/图鉴/编辑器这类子界面时记下来源，返回按原路回，而不是一律回选曲页
var back_scene := ""

func go_back_scene(def := "res://scenes/menu.tscn") -> String:
	var p := back_scene
	back_scene = ""
	return p if p != "" else def
## 编辑器入口意图：""=弹选择向导 / "new"=直接开新建导入音频
var editor_entry := ""
## 编辑器要直接打开的曲目目录（空 = 正常弹选择向导）；用于白穗这类隐藏曲目
var editor_target := ""
var last_play := {}
var last_result := {}
## 抽卡：本次待播结果 / 演出结束回跳 / 最近一次结果（不写存档）
var gacha_pending_result := {}
var gacha_pending_results: Array = []
var gacha_return_scene := "res://scenes/gacha.tscn"
var gacha_last_results: Array = []
## 制作人员名单：seen=是否已经自动播过；return=看完回哪个界面
var credits := {"seen": 0}
var credits_return := "res://scenes/menu.tscn"
var credits_auto := false
## 本次结算是否要自动接片尾（由 play.gd 判定，result.gd 消费）
var credits_pending := false
## 切到结算时抓的这一帧（已被模糊层糊过的游戏画面），结算界面拿它当背景
var result_bg: Texture2D = null

## 界面音效：所有按钮统一“电子”，选歌列表切换“金属”。用多个播放器避免连续点击互相截断。
## 点击音不再复用打击音：打击音带低频实体与长尾，用来点按钮会闷、连点会糊；
## 这里改成更短（22ms）、更轻（峰值 0.30）、去掉低频的“嗒”，二十次连点也不累。
const PREVIEW_TUNING_DEFAULT := {"start": 10.0, "fade_in": 0.8, "fade_out": 1.2, "fade": true, "length": 7.0}
var _ui_sfx_stream: AudioStream
var _list_sfx_stream: AudioStream
var _ui_sfx_players: Array = []
var _list_sfx_players: Array = []
var _ui_sfx_i := 0
var _list_sfx_i := 0

func _ready() -> void:
	load_save()
	load_account()
	apply_audio()
	refresh_songs()
	_setup_ui_sfx()
	call_deferred("run_account_sync")
	# 全局接管按钮点击：不要求每个界面手动接，动态生成的按钮同样生效。
	get_tree().node_added.connect(_on_node_added)

## 启动主流程第二步：读账号 → 判断联网 / 账号 / 平台 → 走同步或跳过。
## Demo 阶段只走状态机并把结果写进 Game.account_sync，不会发起真实网络请求。
func run_account_sync() -> Dictionary:
	account_sync = AccountSyncAPI.evaluate(account_existed, AccountSyncAPI.platform_provider())
	if is_instance_valid(Telemetry):
		Telemetry.report_event("account_sync", {
			"state": str(account_sync.get("state", "")),
			"requested": bool(account_sync.get("requested", false)),
			"stub": bool(account_sync.get("stub", true)),
		})
	return account_sync

## 新玩家自动引导（新手教程）尚未开始/完成。
## 不再依赖 fresh_start：执行“清空存档”后存档文件会被删除；即使旧版清空曾留下
## 空白存档，只要 guide 仍为 0 也应继续进入教程。
func needs_onboarding() -> bool:
	return int(boot.get("guide", 0)) != 1

## 旧版序章标记（只读 inari_01_arrival，属于旧文本的进度）。
## 剧情入口已经独立成 scenes/story_hub.tscn，进度按章记在 story 字段里，
## 第 1 章重写后用 inari_01_arrival_v2；启动流程不再用这个函数做路由。
func needs_story_prologue() -> bool:
	return int(story.get("inari_01_arrival", 0)) != 1

# ---------- 存档 ----------

func load_save() -> void:
	save_locked = false
	save_notice = ""
	_save_after_load = false
	_reset_state()

	var source_path := SAVE_PATH
	var parsed = SaveIO.read_json(SAVE_PATH)
	var main_ok: bool = parsed is Dictionary
	if not main_ok:
		if FileAccess.file_exists(SAVE_PATH):
			_preserve_corrupt_save()
		parsed = SaveIO.read_json(SAVE_BAK_PATH)
		if parsed is Dictionary:
			source_path = SAVE_BAK_PATH
			_save_after_load = true
			save_notice = "主存档无法读取，已从最近备份恢复。"
		else:
			parsed = null
			save_notice = "没有可读取的存档，已使用默认设置。"

	# 启动主流程第一步：本地有无可用存档。没有就自动建档并走新手引导，不弹窗让玩家“新建”。
	had_local_save = parsed is Dictionary
	fresh_start = not had_local_save

	if parsed is Dictionary:
		var version := int(parsed.get("save_version", 1))
		if version > SaveIO.SAVE_VERSION:
			save_locked = true
			save_notice = "存档来自更新版本（v%d），已停止写入以保护原文件。" % version
			_apply_save(parsed)
			return
		if version < SaveIO.SAVE_VERSION:
			SaveIO.copy_file(source_path, SAVE_PRE_MIGRATION_PATH)
			parsed = SaveIO.migrate(parsed, version)
			_save_after_load = true
			save_notice = "存档已从 v%d 迁移到 v%d。" % [version, SaveIO.SAVE_VERSION]
		_apply_save(parsed)
	elif not main_ok:
		_save_after_load = true

	var boot_changed := _migrate_boot_flags()
	if not save_locked and (_save_after_load or boot_changed):
		save_game()

func _apply_save(parsed: Dictionary) -> void:
	if parsed.has("settings") and parsed["settings"] is Dictionary:
		var saved: Dictionary = parsed["settings"]
		for k in DEFAULT_SETTINGS.keys():
			settings[k] = saved.get(k, DEFAULT_SETTINGS[k])
	if parsed.has("scores") and parsed["scores"] is Dictionary:
		scores = parsed["scores"]
	if parsed.has("boot") and parsed["boot"] is Dictionary:
		var b: Dictionary = parsed["boot"]
		boot["seen"] = int(b.get("seen", 0))
		boot["demo"] = int(b.get("demo", 0))
		boot["guide"] = int(b.get("guide", 0))
	if parsed.has("dev") and parsed["dev"] is Dictionary:
		var dv: Dictionary = parsed["dev"]
		dev["autoplay"] = int(dv.get("autoplay", 0))
		dev["boss_unlock"] = int(dv.get("boss_unlock", 0))
		dev["preview_tuning"] = dv.get("preview_tuning", {}) if dv.get("preview_tuning", {}) is Dictionary else {}
	if parsed.has("ach") and parsed["ach"] is Dictionary:
		ach = parsed["ach"]
	if parsed.has("ach_prog") and parsed["ach_prog"] is Dictionary:
		ach_prog = parsed["ach_prog"]
	if parsed.has("pending_ach") and parsed["pending_ach"] is Array:
		pending_ach = parsed["pending_ach"]
	if parsed.has("days") and parsed["days"] is Array:
		days = parsed["days"]
	if parsed.has("kcoin"):
		kcoin = int(parsed["kcoin"])
	if parsed.has("owned_singles") and parsed["owned_singles"] is Dictionary:
		owned_singles = (parsed["owned_singles"] as Dictionary).duplicate(true)
	if parsed.has("gacha_pity"):
		gacha_pity = maxi(0, int(parsed["gacha_pity"]))
	if parsed.has("fragments"):
		fragments = maxi(0, int(parsed["fragments"]))
	if parsed.has("collect") and parsed["collect"] is Dictionary:
		collect = parsed["collect"]
	if parsed.has("collect_track"):
		collect_track = str(parsed["collect_track"])
	if parsed.has("story") and parsed["story"] is Dictionary:
		story = parsed["story"].duplicate(true)
		if not (story.get("boss_intro_seen", null) is Dictionary):
			story["boss_intro_seen"] = {}
	if parsed.has("credits") and parsed["credits"] is Dictionary:
		credits["seen"] = int((parsed["credits"] as Dictionary).get("seen", 0))
	apply_bg_color()

func _reset_state() -> void:
	settings = DEFAULT_SETTINGS.duplicate(true)
	apply_bg_color()
	scores = {}
	boot = {"seen": 0, "demo": 0, "guide": 0}
	dev = {"autoplay": 0, "boss_unlock": 0, "preview_tuning": {}}
	ach = {}
	ach_prog = {}
	pending_ach = []
	days = []
	kcoin = 0
	owned_singles = {}
	gacha_pity = 0
	fragments = 0
	collect = {}
	collect_track = "longyun"
	story = {"boss_intro_seen": {}}
	credits = {"seen": 0}

## 开机标记属于存档：旧版两处口径（settings 键 / 独立 boot_flag.json）在这里一次性收编
## 返回是否发生了变化，由 load_save 统一决定要不要落盘，避免每次启动都白写一次。
func _migrate_boot_flags() -> bool:
	if not FileAccess.file_exists(LEGACY_BOOT_FLAG):
		return false
	var parsed = SaveIO.read_json(LEGACY_BOOT_FLAG)
	if parsed is Dictionary:
		boot["seen"] = maxi(int(boot["seen"]), int((parsed as Dictionary).get("seen", 0)))
		boot["demo"] = int((parsed as Dictionary).get("demo", 0))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(LEGACY_BOOT_FLAG))
	boot["seen"] = maxi(boot["seen"], 1)
	boot["demo"] = 1
	return true

func _save_payload() -> Dictionary:
	return {
		"save_version": SaveIO.SAVE_VERSION,
		"app_version": str(ProjectSettings.get_setting("application/config/version", "")),
		"saved_at": int(Time.get_unix_time_from_system()),
		"settings": settings,
		"scores": scores,
		"boot": boot,
		"dev": dev,
		"ach": ach,
		"ach_prog": ach_prog,
		"pending_ach": pending_ach,
		"days": days,
		"kcoin": kcoin,
		"owned_singles": owned_singles,
		"gacha_pity": gacha_pity,
		"fragments": fragments,
		"collect": collect,
		"collect_track": collect_track,
		"story": story,
		"credits": credits,
	}

func save_game() -> bool:
	if save_locked:
		push_warning("存档已锁定，拒绝写入: " + save_notice)
		return false
	var ok := SaveIO.write_json_atomic(SAVE_PATH, _save_payload(), true)
	if not ok:
		save_notice = "存档写入失败，请检查磁盘空间或权限。"
		push_warning("无法写入存档: " + SAVE_PATH)
		return false
	save_notice = ""
	return true

func _preserve_corrupt_save() -> void:
	var stamp := Time.get_datetime_string_from_system(false, true).replace(":", "-").replace(" ", "_")
	var dest := "user://save.corrupt.%s.json" % stamp
	if SaveIO.copy_file(SAVE_PATH, dest):
		push_warning("已保留损坏存档: " + dest)

## 导出当前存档、账号与头像；不包含曲包 / 音频。
func export_save(path: String) -> Dictionary:
	if save_locked:
		return {"ok": false, "message": save_notice}
	var p := path.strip_edges()
	if p == "":
		return {"ok": false, "message": "没有选择导出路径。"}
	if not p.to_lower().ends_with(SaveIO.EXPORT_EXTENSION):
		p += SaveIO.EXPORT_EXTENSION
	var avatar_bytes := PackedByteArray()
	var avatar_path := str(account.get("avatar", ""))
	if avatar_path != "" and FileAccess.file_exists(avatar_path):
		avatar_bytes = FileAccess.get_file_as_bytes(avatar_path)
	var env := SaveIO.build_export(_save_payload(), account, avatar_bytes)
	if not SaveIO.write_json_atomic(p, env, false):
		return {"ok": false, "message": "写入导出文件失败。"}
	return {"ok": true, "message": "存档已导出。", "path": p}

## 导入 .karasave；先完整校验，再备份当前存档，最后替换。
func import_save(path: String) -> Dictionary:
	if save_locked:
		return {"ok": false, "message": save_notice}
	var parsed = SaveIO.read_json(path)
	var checked := SaveIO.validate_export(parsed)
	if not bool(checked.get("ok", false)):
		return {"ok": false, "message": str(checked.get("error", "存档校验失败。"))}
	var avatar_bytes: PackedByteArray = checked.get("avatar", PackedByteArray())
	var avatar_img: Image = null
	if avatar_bytes.size() > 0:
		avatar_img = Image.new()
		if avatar_img.load_png_from_buffer(avatar_bytes) != OK:
			return {"ok": false, "message": "头像数据不是有效的 PNG。"}
	var imported_save: Dictionary = checked.get("save", {})
	var imported_account: Dictionary = checked.get("account", {})
	SaveIO.copy_file(SAVE_PATH, SAVE_PRE_IMPORT_PATH)
	SaveIO.copy_file(ACCOUNT_PATH, ACCOUNT_PRE_IMPORT_PATH)

	var imported_id := str(imported_account.get("id", "")).strip_edges()
	account["id"] = imported_id if imported_id != "" else account_id()
	var imported_name := str(imported_account.get("name", "")).strip_edges().left(32)
	account["name"] = imported_name if imported_name != "" else "旅人"
	account["bio"] = str(imported_account.get("bio", "")).strip_edges().left(80)
	account["avatar"] = ""
	if avatar_img != null:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ACCOUNT_AVATAR_PATH.get_base_dir()))
		if avatar_img.save_png(ProjectSettings.globalize_path(ACCOUNT_AVATAR_PATH)) != OK:
			return {"ok": false, "message": "头像写入失败。"}
		account["avatar"] = ACCOUNT_AVATAR_PATH
	if not save_account():
		return {"ok": false, "message": "账号写入失败。"}

	_reset_state()
	_apply_save(imported_save)
	if not save_game():
		return {"ok": false, "message": "存档写入失败，当前存档已备份为 save.pre_import.json。"}
	apply_audio()
	if is_instance_valid(Loc):
		Loc.language = str(settings.get("language", "zh"))
		Loc.clear_missing()
	return {"ok": true, "message": "存档已导入。"}


# ---------- 账号 ----------

func load_account() -> void:
	var loaded_id := ""
	var loaded_name := ""
	var loaded_avatar := ""
	var loaded_bio := ""
	if FileAccess.file_exists(ACCOUNT_PATH):
		var f := FileAccess.open(ACCOUNT_PATH, FileAccess.READ)
		if f != null:
			var parsed = JSON.parse_string(f.get_as_text())
			f.close()
			if parsed is Dictionary:
				loaded_id = str((parsed as Dictionary).get("id", ""))
				loaded_name = str((parsed as Dictionary).get("name", ""))
				loaded_avatar = str((parsed as Dictionary).get("avatar", ""))
				loaded_bio = str((parsed as Dictionary).get("bio", ""))
	account["id"] = loaded_id if loaded_id != "" else _make_account_id()
	account_existed = loaded_id != ""
	account["name"] = loaded_name.strip_edges().left(32) if loaded_name.strip_edges() != "" else "旅人"
	account["avatar"] = loaded_avatar if loaded_avatar != "" and FileAccess.file_exists(loaded_avatar) else ""
	account["bio"] = loaded_bio.left(80)
	save_account()

func save_account() -> bool:
	var ok := SaveIO.write_json_atomic(ACCOUNT_PATH, account, true)
	if not ok:
		push_warning("无法写入账号: " + ACCOUNT_PATH)
	return ok

func _make_account_id() -> String:
	var seed_value: int = int(Time.get_unix_time_from_system() * 1000.0) ^ abs(hash(OS.get_unique_id()))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return "WY-%06X" % (rng.randi() & 0xFFFFFF)

func account_name() -> String:
	var n := str(account.get("name", "")).strip_edges().left(32)
	return n if n != "" else "旅人"

func account_id() -> String:
	if str(account.get("id", "")) == "":
		account["id"] = _make_account_id()
		save_account()
	return str(account.get("id", ""))

func set_account_name(value: String) -> void:
	var n := value.strip_edges().left(32)
	account["name"] = n if n != "" else "旅人"
	save_account()

func account_bio() -> String:
	return str(account.get("bio", "")).strip_edges().left(80)

func set_account_bio(value: String) -> void:
	account["bio"] = value.strip_edges().left(80)
	save_account()

func set_account_avatar_from_file(path: String) -> bool:
	var img: Image = Image.load_from_file(path)
	if img == null or img.get_width() <= 0 or img.get_height() <= 0:
		return false
	var side := mini(img.get_width(), img.get_height())
	var ox := (img.get_width() - side) / 2
	var oy := (img.get_height() - side) / 2
	var square := img.get_region(Rect2i(ox, oy, side, side))
	if square.get_width() > 512:
		square.resize(512, 512, Image.INTERPOLATE_LANCZOS)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ACCOUNT_AVATAR_PATH.get_base_dir()))
	if square.save_png(ProjectSettings.globalize_path(ACCOUNT_AVATAR_PATH)) != OK:
		return false
	account["avatar"] = ACCOUNT_AVATAR_PATH
	save_account()
	return true

func account_avatar_texture() -> Texture2D:
	var path := str(account.get("avatar", ""))
	if path == "" or not FileAccess.file_exists(path):
		return null
	var img: Image = Image.load_from_file(ProjectSettings.globalize_path(path))
	if img == null:
		return null
	return ImageTexture.create_from_image(img)

# ---------- 制作人员名单 ----------

func credits_seen() -> bool:
	return int(credits.get("seen", 0)) == 1

func mark_credits_seen() -> void:
	if credits_seen():
		return
	credits["seen"] = 1
	save_game()

## 打开片尾：return_path 决定看完回哪里；auto=true 时先播“通关”卡（并记为已看）
func open_credits(return_path := "res://scenes/menu.tscn", auto := false) -> void:
	credits_return = return_path
	credits_auto = auto
	credits_pending = false
	goto_scene("res://scenes/credits.tscn")


## 三个变量：seen 只在真首启跑完时置 1；demo 是演示/调试覆盖，不消耗 seen；
## guide 记录新玩家自动引导（新手教程）是否已经走过。
func boot_flags() -> Dictionary:
	return {"seen": int(boot["seen"]), "demo": int(boot["demo"]), "guide": int(boot.get("guide", 0))}

func set_boot_flag(key: String, value: int) -> void:
	if not boot.has(key):
		return
	boot[key] = int(value)
	save_game()


# ---------- 本机调试（隐藏功能，不进玩家界面） ----------

func autoplay_on() -> bool:
	return int(dev.get("autoplay", 0)) == 1

func set_autoplay(v: bool) -> void:
	dev["autoplay"] = 1 if v else 0
	save_game()

## 开发者工具：绕过章节 gate / 魔王难度链，直接开魔王曲（不写假成绩）
func dev_boss_unlocked() -> bool:
	return int(dev.get("boss_unlock", 0)) == 1

func set_dev_boss_unlock(v: bool) -> void:
	dev["boss_unlock"] = 1 if v else 0
	save_game()

# ---------- 界面音效 / 音频分析总线 ----------

func _setup_ui_sfx() -> void:
	_ui_sfx_stream = _make_ui_click_stream()
	_list_sfx_stream = _make_list_switch_stream()
	for i in 4:
		var p := AudioStreamPlayer.new()
		p.name = "UiClick%d" % i
		p.stream = _ui_sfx_stream
		p.volume_db = -12.0
		add_child(p)
		_ui_sfx_players.append(p)
	for i in 3:
		var p := AudioStreamPlayer.new()
		p.name = "ListSwitch%d" % i
		p.stream = _list_sfx_stream
		p.volume_db = -12.0
		add_child(p)
		_list_sfx_players.append(p)

## 按钮点击音：22ms 短“嗒”，只留中高频与一点空气声，没有低频，连点不糊。
func _make_ui_click_stream() -> AudioStreamWAV:
	var rate := 44100
	var frames := int(rate * 0.022)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x434C4943  # "CLIC"
	var fade_out := int(rate * 0.004)
	var raw := PackedFloat32Array()
	raw.resize(frames)
	var peak := 0.0
	for i in frames:
		var t := float(i) / float(rate)
		var s := sin(TAU * 1320.0 * t) * 0.52 * exp(-t / 0.0060)
		s += sin(TAU * 2210.0 * t) * 0.22 * exp(-t / 0.0032)
		s += rng.randf_range(-1.0, 1.0) * 0.16 * exp(-t / 0.0012)
		if i < 60:  # 1.4ms 起音，避免削出一声“啪”
			s *= float(i) / 60.0
		var tail := frames - 1 - i
		if tail < fade_out:
			s *= float(tail) / float(fade_out)
		raw[i] = s
		if absf(s) > peak:
			peak = absf(s)
	var g := 0.30 / maxf(peak, 0.0001)
	for i in frames:
		data.encode_s16(i * 2, clampi(int(raw[i] * g * 32767.0), -32768, 32767))
	var st := AudioStreamWAV.new()
	st.format = AudioStreamWAV.FORMAT_16_BITS
	st.mix_rate = rate
	st.stereo = false
	st.data = data
	return st

## 选歌列表切换音：程序化金属“哒”声，比复用打击音更清楚
func _make_list_switch_stream() -> AudioStreamWAV:
	var rate := 44100
	var frames := int(rate * 0.22)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x4D455441
	for i in frames:
		var t := float(i) / float(rate)
		var body := exp(-t * 17.0)
		var click := rng.randf_range(-1.0, 1.0) * exp(-t * 95.0)
		var s := (sin(TAU * 1460.0 * t) * 0.42
			+ sin(TAU * 2210.0 * t) * 0.24
			+ sin(TAU * 3170.0 * t) * 0.14) * body
		s += click * 0.32
		s = clampf(s * 0.55, -1.0, 1.0)
		data.encode_s16(i * 2, clampi(int(s * 32767.0), -32768, 32767))
	var st := AudioStreamWAV.new()
	st.format = AudioStreamWAV.FORMAT_16_BITS
	st.mix_rate = rate
	st.stereo = false
	st.data = data
	return st

func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		var cb := Callable(self, "_on_any_button_pressed")
		if not (node as BaseButton).pressed.is_connected(cb):
			(node as BaseButton).pressed.connect(cb)

func _on_any_button_pressed() -> void:
	play_ui_click()

## 全局 UI 点击音：电子。随机 ±4% 音高，连续点不会像复读机。
func play_ui_click(pitch := 1.0) -> void:
	if _ui_sfx_players.is_empty():
		return
	var p: AudioStreamPlayer = _ui_sfx_players[_ui_sfx_i]
	_ui_sfx_i = (_ui_sfx_i + 1) % _ui_sfx_players.size()
	p.pitch_scale = pitch * randf_range(0.96, 1.04)
	p.play()

## 选歌列表切换音：金属。和按钮点击分开，免得上下滑时全是同一声。
func play_list_switch() -> void:
	if _list_sfx_players.is_empty():
		return
	var p: AudioStreamPlayer = _list_sfx_players[_list_sfx_i]
	_list_sfx_i = (_list_sfx_i + 1) % _list_sfx_players.size()
	p.pitch_scale = randf_range(0.96, 1.04)
	p.play()

## 建一条独立分析总线（Preview / Music），返回总线索引。效果只挂一次。
func ensure_analyzer_bus(bus_name: String) -> int:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		AudioServer.add_bus()
		idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, bus_name)
	AudioServer.set_bus_send(idx, "Master")
	var found := false
	for i in AudioServer.get_bus_effect_count(idx):
		if AudioServer.get_bus_effect(idx, i) is AudioEffectSpectrumAnalyzer:
			found = true
			break
	if not found:
		var fx := AudioEffectSpectrumAnalyzer.new()
		fx.buffer_length = 0.12
		AudioServer.add_bus_effect(idx, fx)
	return idx

func analyzer_instance(bus_name: String):
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return null
	for i in AudioServer.get_bus_effect_count(idx):
		if AudioServer.get_bus_effect(idx, i) is AudioEffectSpectrumAnalyzer:
			return AudioServer.get_bus_effect_instance(idx, i)
	return null

# ---------- 歌曲预览参数（开发者 F11 面板） ----------

func preview_tuning(song_id: String) -> Dictionary:
	var out: Dictionary = PREVIEW_TUNING_DEFAULT.duplicate(true)
	var all = dev.get("preview_tuning", {})
	if all is Dictionary and all.has(song_id) and all[song_id] is Dictionary:
		var saved: Dictionary = all[song_id]
		for k in out.keys():
			out[k] = saved.get(k, out[k])
	return out

func set_preview_tuning(song_id: String, data: Dictionary) -> void:
	var all = dev.get("preview_tuning", {})
	if not (all is Dictionary):
		all = {}
	all[song_id] = data.duplicate(true)
	dev["preview_tuning"] = all
	save_game()

## 清空存档：设置回默认、成绩清空、开机标记与调试位复位。
## 关键：不再立刻写回一份空白 save.json，而是把存档文件真正移除，并把本次进程
## 重新标记为新存档状态（fresh_start=true），这样重新进入 boot 时才会完整重走
## “开机演示 → 新手教程 → 主线序章”的新玩家流程。
func clear_save() -> void:
	_reset_state()
	save_locked = false
	save_notice = ""
	had_local_save = false
	fresh_start = true
	for p in [SAVE_PATH, SAVE_BAK_PATH, SAVE_PRE_MIGRATION_PATH, SAVE_PRE_IMPORT_PATH, LEGACY_BOOT_FLAG]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	Engine.set_meta("wuyu_intro_played_session", false)
	Engine.set_meta("wuyu_sync_notice_shown_session", false)
	Engine.set_meta("wuyu_story_skipped_session", false)
	apply_audio()

## 一键满分：给曲库里每首歌的每档难度写入满成绩（判定窗口按当前设置）
func perfect_all() -> int:
	var written := 0
	for s in songs:
		for diff in ChartLoader.difficulty_list(s):
			var notes: Array = ChartLoader.load_chart(s, diff)
			var total := notes.size()
			if total <= 0:
				continue
			var rec := {
				"score": total * 100,
				"acc": 1.0,
				"combo": total,
				"counts": {"perfect": total, "good": 0, "miss": 0},
				"early": 0,
				"late": 0,
				"avg_delta": 0.0,
				"avg_abs_delta": 0.0,
				"fc": true,
				"ap": true,
				"total": total,
				"judge": {"perfect_ms": float(settings.get("perfect_ms", 80.0)), "good_ms": float(settings.get("good_ms", 140.0))},
				"grade": "AP",
			}
			scores[str(s.get("id", "")) + "_" + str(diff)] = rec
			written += 1
	if written > 0:
		save_game()
	return written

## 导出错误日志：系统信息 + 存档概况 + godot.log 尾部，同文本写剪贴板
func export_error_log() -> String:
	var now_stamp := Time.get_datetime_string_from_system(false, true)
	var safe := now_stamp.replace(":", "-").replace(" ", "_")
	var path := "user://logs/diag_%s.txt" % safe
	DirAccess.make_dir_recursive_absolute("user://logs")
	var L: Array = []
	L.append("=== 乌羽世界 · 诊断日志 ===")
	L.append("生成时间  " + now_stamp)
	L.append("引擎版本  " + str(Engine.get_version_info().get("string", "?")))
	L.append("运行系统  " + OS.get_name() + " / " + OS.get_version())
	L.append("设备型号  " + OS.get_model_name())
	L.append("窗口尺寸  %d x %d" % [int(DisplayServer.window_get_size().x), int(DisplayServer.window_get_size().y)])
	L.append("语言 / 区域  " + OS.get_locale())
	L.append("存档文件  " + ProjectSettings.globalize_path(SAVE_PATH))
	var save_meta = SaveIO.read_json(SAVE_PATH)
	var save_ver := int(save_meta.get("save_version", 1)) if save_meta is Dictionary else -1
	L.append("存档版式  v%d  ·  自动备份 %s" % [save_ver, "有" if FileAccess.file_exists(SAVE_BAK_PATH) else "无"])
	var sf := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if sf != null:
		L.append("存档大小  %d 字节" % sf.get_length())
		sf.close()
	L.append("成绩条数  %d" % scores.size())
	L.append("曲库数量  %d" % songs.size())
	L.append("开机标记  seen=%d demo=%d  ·  自动游玩=%d" % [int(boot["seen"]), int(boot["demo"]), int(dev.get("autoplay", 0))])
	L.append("")
	L.append("---- 运行日志尾部（最多 400 行） ----")
	var log_path := "user://logs/godot.log"
	if FileAccess.file_exists(log_path):
		var lf := FileAccess.open(log_path, FileAccess.READ)
		if lf != null:
			var all := lf.get_as_text().split("\n")
			lf.close()
			var from := maxi(0, all.size() - 400)
			for i in range(from, all.size()):
				L.append(str(all[i]))
	else:
		L.append("（未找到 godot.log，可能为首次启动或日志已清除。）")
	var text := "\n".join(L)
	var wf := FileAccess.open(path, FileAccess.WRITE)
	if wf != null:
		wf.store_string(text)
		wf.close()
	DisplayServer.clipboard_set(text)
	return ProjectSettings.globalize_path(path)

func set_offset(v: float) -> void:
	settings["offset"] = clampf(v, -250.0, 250.0)
	save_game()

func set_visual_offset(v: float) -> void:
	settings["visual_offset"] = clampf(v, -200.0, 200.0)
	save_game()

func device_key() -> String:
	return OS.get_name() + "|" + str(AudioServer.get_output_device())

## 把当前判定/画面偏移存成“这台设备”的档案。
func save_device_profile() -> void:
	var profiles: Dictionary = settings.get("offset_profiles", {})
	if not (profiles is Dictionary):
		profiles = {}
	profiles[device_key()] = {
		"offset": float(settings.get("offset", 0.0)),
		"visual_offset": float(settings.get("visual_offset", 0.0)),
		"at": int(Time.get_unix_time_from_system()),
	}
	settings["offset_profiles"] = profiles
	save_game()

## 切到一台有档案的设备时，自动套用那台设备的偏移。
func apply_device_profile() -> bool:
	var profiles = settings.get("offset_profiles", {})
	if not (profiles is Dictionary):
		return false
	var p = profiles.get(device_key(), null)
	if not (p is Dictionary):
		return false
	settings["offset"] = clampf(float(p.get("offset", 0.0)), -250.0, 250.0)
	settings["visual_offset"] = clampf(float(p.get("visual_offset", 0.0)), -200.0, 200.0)
	settings["calibrated"] = true
	return true

func set_calibrated(v: bool) -> void:
	settings["calibrated"] = v
	save_game()

func toggle_mute() -> bool:
	settings["muted"] = not bool(settings["muted"])
	apply_audio()
	save_game()
	return settings["muted"]

func apply_mute() -> void:
	apply_audio()

## 统一应用音量与静音（主总线 + 剧情分轨 BGM / SE）
func apply_audio() -> void:
	var muted := bool(settings.get("muted", false))
	AudioServer.set_bus_mute(0, muted)
	var vol := clampf(float(settings.get("volume", 0.8)), 0.0, 1.0)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(vol, 0.0001)))
	for pair in [["BGM", "bgm_volume", 0.75], ["SE", "se_volume", 0.8]]:
		var idx := _ensure_plain_bus(str(pair[0]))
		if idx < 0:
			continue
		var v := clampf(float(settings.get(str(pair[1]), float(pair[2]))), 0.0, 1.0)
		AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(v, 0.0001)))


## 一条只做音量、不挂分析器的总线（BGM / SE 用）
func _ensure_plain_bus(bus_name: String) -> int:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		AudioServer.add_bus()
		idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, bus_name)
	AudioServer.set_bus_send(idx, "Master")
	return idx

## 写一个设置项并即时生效
func set_setting(key: String, value) -> void:
	settings[key] = value
	if key == "bg_color":
		UIKit.BG = Color(str(value))
	apply_audio()
	save_game()

func apply_bg_color() -> void:
	var c := str(settings.get("bg_color", "#000000"))
	if Color.html_is_valid(c):
		UIKit.BG = Color(c)

func get_setting(key: String, fallback):
	return settings.get(key, fallback)

# ---------- 成绩 ----------

func best_score(song_id: String, diff: String) -> Dictionary:
	var key := song_id + "_" + diff
	if scores.has(key):
		return scores[key]
	return {}

func record_score(song_id: String, diff: String, rec: Dictionary) -> void:
	var key := song_id + "_" + diff
	var old: Dictionary = scores.get(key, {})
	if old.is_empty() or int(rec.get("score", 0)) > int(old.get("score", 0)):
		scores[key] = rec
		save_game()

# ---------- 曲库 ----------

## 扫描曲库：
##   res://songs/<曲目>/song.json   目录形态（开发中用）
##   res://songs/*.karazip          打包形态
##   user://songs/*.karazip         用户导入/编辑器保存的包（归 PACK_CUSTOM）
func refresh_songs() -> void:
	songs.clear()
	# 系统层在前：开发者版 content/ 覆盖内置曲，同 id 时先扫到的赢
	if is_author():
		_scan_root(content_songs_dir(), PACK_CHAPTER)
		_scan_root(content_songs_dir().path_join("chapter2"), PACK_CHAPTER2)
		_scan_root(content_songs_dir().path_join("chapter3"), PACK_CHAPTER3)
		_scan_root(content_songs_dir().path_join("singles"), PACK_SINGLES)
	_scan_root(SONGS_DIR, PACK_CHAPTER)
	_scan_root(SONGS_DIR.path_join("chapter2"), PACK_CHAPTER2)
	_scan_root(SONGS_DIR.path_join("chapter3"), PACK_CHAPTER3)
	_scan_root(SONGS_DIR.path_join("singles"), PACK_SINGLES)
	_scan_root(USER_SONGS_DIR, PACK_CUSTOM)
	var seen := {}
	var unique: Array = []
	for s in songs:
		var key := str(s.get("id", "")) + "|" + str(s.get("source", "dir"))
		if seen.has(key):
			continue
		seen[key] = true
		unique.append(s)
	songs = unique
	songs.sort_custom(_song_less)

func _song_less(a: Dictionary, b: Dictionary) -> bool:
	# order 小的在前；同 order 再按标题。魔王曲用 order 排在第一章末尾。
	var oa := int(a.get("order", 0))
	var ob := int(b.get("order", 0))
	if oa != ob:
		return oa < ob
	return str(a.get("title", "")).nocasecmp_to(str(b.get("title", ""))) < 0

func _scan_root(root: String, pack: String) -> void:
	var dir := DirAccess.open(root)
	if dir == null:
		return
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		# 跳过隐藏目录与 _source 之类的源工程目录
		if name.begins_with(".") or name.begins_with("_"):
			name = dir.get_next()
			continue
		if dir.current_is_dir():
			var meta_path := root.path_join(name).path_join("song.json")
			if FileAccess.file_exists(meta_path):
				var meta := _load_song_meta(meta_path, root.path_join(name))
				if not meta.is_empty():
					meta["pack"] = pack
					songs.append(meta)
		elif Karazip.is_karazip(name):
			var zpath := root.path_join(name)
			var song := Karazip.to_song_dict(zpath)
			if not song.is_empty():
				song["source"] = "karazip"
				song["karazip"] = zpath
				song["dir"] = zpath
				song["pack"] = pack
				songs.append(song)
		name = dir.get_next()
	dir.list_dir_end()

## 某个曲包里的曲目（按标题排序，refresh 时已排过一次，这里再排以防外部改动）
func songs_of_pack(pack: String) -> Array:
	var out: Array = []
	for s in songs:
		if str(s.get("pack", PACK_CHAPTER)) == pack:
			out.append(s)
	out.sort_custom(_song_less)
	return out

## 系统默认曲：第一章进入时优先选中它（没有就退回第一首）
func system_default_song(pack: String) -> Dictionary:
	for s in songs_of_pack(pack):
		if bool(s.get("system_default", false)):
			return s
	return {}

func pack_title(pack: String) -> String:
	if pack == PACK_SINGLES:
		return "单曲精选集"
	if pack == PACK_CUSTOM:
		return "自定义曲目"
	if pack == PACK_CHAPTER2:
		return "第二章 · 薄暮"
	if pack == PACK_CHAPTER3:
		return "第三章 · 长夜"
	return "第一章 · 残响"

func pack_subtitle(pack: String) -> String:
	if pack == PACK_SINGLES:
		return "SINGLES · 试运营抽卡"
	if pack == PACK_CUSTOM:
		return "CUSTOM · 导入与自建曲目"
	if pack == PACK_CHAPTER2:
		return "CHAPTER 02 · DUSK"
	if pack == PACK_CHAPTER3:
		return "CHAPTER 03 · LONG NIGHT"
	return "CHAPTER 01 · RESIDUAL ECHO"

## ---------- 抽卡 / 官方单曲解锁 ----------

func is_single_owned(song_id: String) -> bool:
	return owned_singles.has(song_id)

func own_single(song_id: String) -> bool:
	if song_id == "" or owned_singles.has(song_id):
		return false
	owned_singles[song_id] = {"at": int(Time.get_unix_time_from_system())}
	return true

func single_owned_count() -> int:
	var n := 0
	for id in gacha_pool_ids():
		if is_single_owned(str(id)):
			n += 1
	return n

func gacha_pool_config() -> Dictionary:
	var candidates := [
		content_root().path_join("gacha/trial_pool.json"),
		"res://content/gacha/trial_pool.json",
	]
	for path in candidates:
		if not FileAccess.file_exists(path):
			continue
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary:
			return parsed
	return {}

func gacha_pool_ids() -> Array:
	var cfg := gacha_pool_config()
	var ids: Array = cfg.get("singles", []) if cfg.get("singles", []) is Array else []
	var out: Array = []
	for id in ids:
		var sid := str(id)
		if sid != "" and not out.has(sid):
			out.append(sid)
	if out.is_empty():
		for s in songs_of_pack(PACK_SINGLES):
			out.append(str(s.get("id", "")))
	return out

func gacha_pool_songs() -> Array:
	var official := songs_of_pack(PACK_SINGLES)
	var out: Array = []
	for id in gacha_pool_ids():
		for s in official:
			if str(s.get("id", "")) == str(id):
				out.append(s)
				break
	return out

func gacha_red_pool_ids() -> Array:
	var cfg := gacha_pool_config()
	var ids: Array = cfg.get("red_singles", []) if cfg.get("red_singles", []) is Array else []
	var out: Array = []
	for id in ids:
		var sid := str(id)
		if sid != "" and not out.has(sid):
			out.append(sid)
	return out

func is_red_single(song_id: String) -> bool:
	return gacha_red_pool_ids().has(song_id)

## 红档曲目（About death）专属红黑皮肤：只在选到它和游玩它时启用，不全局换肤
func song_red_skin(song) -> bool:
	var sid := str(song.get("id", "")) if song is Dictionary else str(song)
	return sid == "about_death" or (sid != "" and is_red_single(sid))

func gacha_red_pool_songs() -> Array:
	var official := songs_of_pack(PACK_SINGLES)
	var out: Array = []
	for id in gacha_red_pool_ids():
		for s in official:
			if str(s.get("id", "")) == str(id):
				out.append(s)
				break
	return out

func gacha_pity_max() -> int:
	var cfg := gacha_pool_config()
	var pity: Dictionary = cfg.get("pity", {}) if cfg.get("pity", {}) is Dictionary else {}
	return maxi(1, int(pity.get("gold", 50)))

func gacha_cost(count := 1) -> int:
	var cfg := gacha_pool_config()
	var price: Dictionary = cfg.get("price", {}) if cfg.get("price", {}) is Dictionary else {}
	if count >= 10:
		return int(price.get("ten", 9000))
	return int(price.get("single", 1000)) * maxi(1, count)

## 返回：{ok, cost, results, error}
## results 每项含 rarity / slot / title / display / duplicate / fragments
func gacha_pull(count := 1) -> Dictionary:
	count = 10 if count >= 10 else 1
	var pool := gacha_pool_songs()
	if pool.is_empty():
		return {"ok": false, "error": "卡池中没有可抽取的官方单曲。", "cost": 0, "results": []}
	var cost := gacha_cost(count)
	if kcoin < cost:
		return {"ok": false, "error": "Kcoin 不足，尚缺 %d。" % (cost - kcoin), "cost": cost, "results": []}

	kcoin -= cost
	var cfg := gacha_pool_config()
	var rates: Dictionary = cfg.get("rates", {}) if cfg.get("rates", {}) is Dictionary else {}
	var pity_cfg: Dictionary = cfg.get("pity", {}) if cfg.get("pity", {}) is Dictionary else {}
	var ten_guarantee := bool(pity_cfg.get("ten_pull_purple", true))
	var results: Array = []
	var has_purple_or_gold := false

	for i in count:
		var rarity := _roll_gacha_rarity(rates)
		# 十连至少一紫或金：前九抽全蓝时，把第十抽抬成紫。
		if count == 10 and ten_guarantee and i == 9 and not has_purple_or_gold and rarity == "blue":
			rarity = "purple"
		var res := _resolve_gacha_result(rarity, pool)
		results.append(res)
		if rarity == "gold" or rarity == "purple" or rarity == "red":
			has_purple_or_gold = true

	gacha_last_results = results
	save_game()
	return {"ok": true, "cost": cost, "results": results, "kcoin": kcoin, "pity": gacha_pity}

func gacha_exchange_fragment() -> Dictionary:
	if fragments < 100:
		return {"ok": false, "error": "残页不足，尚缺 %d。" % (100 - fragments)}
	var unowned := _gacha_unowned_collectibles()
	if unowned.is_empty():
		return {"ok": false, "error": "收集品已全部集齐，残页将予以保留。"}
	var entry: Dictionary = unowned[randi_range(0, unowned.size() - 1)]
	var cid := str(entry.get("id", ""))
	var title := str(entry.get("title", cid))
	fragments -= 100
	Collect.unlock(cid)
	save_game()
	return {
		"ok": true,
		"rarity": "purple",
		"slot": "收集品",
		"collect_id": cid,
		"title": title,
		"duplicate": false,
		"display": "兑换收集品《%s》" % title,
	}

func _roll_gacha_rarity(rates: Dictionary) -> String:	# 50 抽硬保底：第 50 抽之前若仍是 0 金，直接给金
	if gacha_pity >= gacha_pity_max() - 1:
		gacha_pity = 0
		return "gold"
	var red_rate := clampf(float(rates.get("red", 0.01)), 0.0, 1.0)
	var gold_rate := clampf(float(rates.get("gold", 0.03)), 0.0, 1.0 - red_rate)
	var purple_rate := clampf(float(rates.get("purple", 0.15)), 0.0, maxf(0.0, 1.0 - red_rate - gold_rate))
	var x := randf()
	var r := "blue"
	if x < red_rate:
		r = "red"
	elif x < red_rate + gold_rate:
		r = "gold"
	elif x < red_rate + gold_rate + purple_rate:
		r = "purple"
	if r == "gold" or r == "red":
		gacha_pity = 0
	else:
		gacha_pity += 1
	return r

func _resolve_gacha_result(rarity: String, pool: Array) -> Dictionary:
	var out := {"rarity": rarity}
	if rarity == "red" or rarity == "gold":
		var single_pool: Array = []
		if rarity == "red":
			single_pool = gacha_red_pool_songs()
		else:
			for s in pool:
				if not is_red_single(str(s.get("id", ""))):
					single_pool.append(s)
		if single_pool.is_empty() and rarity == "red":
			# 卡池尚未配置红色曲目时，红色保底回落到普通金色单曲池，避免抽出空结果。
			if not pool.is_empty():
				var fallback := _resolve_gacha_result("gold", pool)
				fallback["rarity"] = "red"
				return fallback
		if single_pool.is_empty():
			single_pool = pool
		if single_pool.is_empty():
			fragments += 100
			out["duplicate"] = true
			out["fragments"] = 100
			out["slot"] = "单曲"
			out["display"] = "获得单曲（卡池为空 · 残页 ×100）"
			return out
		var unowned: Array = []
		for s in single_pool:
			var sid := str(s.get("id", ""))
			if sid != "" and not is_single_owned(sid):
				unowned.append(s)
		if unowned.is_empty():
			var dup: Dictionary = single_pool[randi_range(0, single_pool.size() - 1)]
			var dup_title := str(dup.get("title", "未知曲目"))
			fragments += 100
			out["song_id"] = str(dup.get("id", ""))
			out["title"] = dup_title
			out["duplicate"] = true
			out["fragments"] = 100
			out["slot"] = "单曲"
			out["display"] = "获得单曲《%s》（重复获得 · 残页 ×100）" % dup_title
		else:
			var pick: Dictionary = unowned[randi_range(0, unowned.size() - 1)]
			var sid := str(pick.get("id", ""))
			var title := str(pick.get("title", "未知曲目"))
			own_single(sid)
			out["song_id"] = sid
			out["title"] = title
			out["duplicate"] = false
			out["slot"] = "单曲"
			out["display"] = "获得单曲《%s》" % title
	elif rarity == "purple":
		var unowned_entries := _gacha_unowned_collectibles()
		if unowned_entries.is_empty():
			# 收集品已集齐：仍然按紫=收集品展示，但重复转残页
			var all_entries := _gacha_all_collectibles()
			fragments += 20
			out["duplicate"] = true
			out["fragments"] = 20
			out["slot"] = "收集品"
			if all_entries.is_empty():
				out["display"] = "获得残页 ×20（收集品已集齐）"
			else:
				var dup_entry: Dictionary = all_entries[randi_range(0, all_entries.size() - 1)]
				var dup_title := str(dup_entry.get("title", dup_entry.get("id", "收集品")))
				out["collect_id"] = str(dup_entry.get("id", ""))
				out["title"] = dup_title
				out["display"] = "获得收集品《%s》（重复获得 · 残页 ×20）" % dup_title
		else:
			var entry: Dictionary = unowned_entries[randi_range(0, unowned_entries.size() - 1)]
			var cid := str(entry.get("id", ""))
			var title := str(entry.get("title", cid))
			Collect.unlock(cid)
			out["collect_id"] = cid
			out["title"] = title
			out["duplicate"] = false
			out["slot"] = "收集品"
			out["display"] = "获得收集品《%s》" % title
	else:
		fragments += 5
		out["fragments"] = 5
		out["slot"] = "残页"
		out["display"] = "获得残页 ×5"
	return out

func _gacha_unowned_collectibles() -> Array:
	var out: Array = []
	for entry in Collect.entries():
		var cid := str(entry.get("id", ""))
		if cid == "" or collect.has(cid) or Collect.is_void_entry(cid):
			continue
		out.append(entry)
	return out

func _gacha_all_collectibles() -> Array:
	var out: Array = []
	for entry in Collect.entries():
		var cid := str(entry.get("id", ""))
		if cid == "" or Collect.is_void_entry(cid):
			continue
		out.append(entry)
	return out

## 直接载入一个目录形态曲目（编辑器/工具用，不要求它在曲库扫描范围内）
func load_dir_song(dir_path: String) -> Dictionary:
	var meta_path := dir_path.path_join("song.json")
	if not FileAccess.file_exists(meta_path):
		return {}
	return _load_song_meta(meta_path, dir_path)

func _load_song_meta(path: String, dir_path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var txt := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(txt)
	if not parsed is Dictionary:
		push_warning("song.json 解析失败: " + path)
		return {}
	var meta: Dictionary = parsed
	if not meta.has("id"):
		meta["id"] = dir_path.get_file()
	meta["dir"] = dir_path
	meta["source"] = "dir"
	return meta

## 自定义曲目统一写 user://songs（= PACK_CUSTOM），和内置第一章/官方单曲分开
## 内置曲目只读，编辑内置曲目另存时会落到这里，不会污染第一章
func writable_songs_dir() -> String:
	DirAccess.make_dir_recursive_absolute(USER_SONGS_DIR)
	return USER_SONGS_DIR

## 导入外部 karazip：复制进曲库并刷新，返回 {ok, path, error}
func import_karazip(src_path: String) -> Dictionary:
	if not Karazip.is_karazip(src_path) or not FileAccess.file_exists(src_path):
		return {"ok": false, "path": "", "error": "不是有效的 karazip 文件。"}
	var check := Karazip.validate(src_path)
	if not bool(check["ok"]):
		var errs: Array = check["errors"]
		return {"ok": false, "path": "", "error": "曲包校验失败：" + "；".join(errs.slice(0, 3))}
	var man_res := Karazip.read_manifest(src_path)
	if bool(man_res["ok"]):
		var man: Dictionary = man_res["manifest"]
		var meta = man.get("song", null)
		if meta is Dictionary:
			var sid := str(meta.get("id", "")).strip_edges()
			if sid != "" and _official_song_ids().has(sid):
				return {"ok": false, "path": "", "error": "该曲包 ID「%s」与官方曲目相同，禁止导入，避免覆盖官方曲库。" % sid}
	var dst_dir := writable_songs_dir()
	DirAccess.make_dir_recursive_absolute(dst_dir)
	var src_abs := ProjectSettings.globalize_path(src_path)
	var dst_dir_abs := ProjectSettings.globalize_path(dst_dir)
	# 已经是从曲库选中的文件：不重复复制
	if src_abs.get_base_dir() == dst_dir_abs:
		return {"ok": true, "path": src_path, "error": "", "renamed": false}
	var dst := _unique_custom_path(dst_dir, src_path.get_file())
	var bytes := FileAccess.get_file_as_bytes(src_path)
	var f := FileAccess.open(dst, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "path": "", "error": "无法写入曲库目录。"}
	f.store_buffer(bytes)
	f.close()
	refresh_songs()
	return {"ok": true, "path": dst, "error": "", "renamed": dst.get_file() != src_path.get_file()}

## 批量导入；返回 {ok, imported: [path], errors: [text], renamed: int}
func import_karazips(paths) -> Dictionary:
	var imported: Array = []
	var errors: Array = []
	var renamed := 0
	for p in paths:
		var res := import_karazip(str(p))
		if bool(res["ok"]):
			imported.append(str(res["path"]))
			if bool(res.get("renamed", false)):
				renamed += 1
		else:
			errors.append("%s：%s" % [str(p).get_file(), str(res["error"])])
	return {"ok": not imported.is_empty(), "imported": imported, "errors": errors, "renamed": renamed}

func _unique_custom_path(dir: String, filename: String) -> String:
	var base := filename.get_basename()
	var ext := filename.get_extension()
	if base == "":
		base = "custom_song"
	if ext == "":
		ext = Karazip.EXT
	var n := 1
	var candidate := dir.path_join(filename)
	while FileAccess.file_exists(candidate):
		n += 1
		candidate = dir.path_join("%s_%d.%s" % [base, n, ext])
	return candidate

## 导出前守卫：只允许自定义曲库里的 .karazip；官方曲目 / 目录曲 / 官方同 ID 全部拒绝。
func custom_export_guard(song: Dictionary) -> Dictionary:
	if song.is_empty():
		return {"ok": false, "path": "", "error": "没有选中曲目。"}
	if str(song.get("pack", "")) != PACK_CUSTOM:
		return {"ok": false, "path": "", "error": "只能导出自定义曲目，官方曲目不可导出。"}
	if str(song.get("source", "")) != "karazip":
		return {"ok": false, "path": "", "error": "只能导出 .karazip 自定义曲包。"}
	var src := str(song.get("karazip", ""))
	if not src.begins_with(USER_SONGS_DIR + "/"):
		return {"ok": false, "path": "", "error": "源文件不在自定义曲库，拒绝导出。"}
	if not FileAccess.file_exists(src):
		return {"ok": false, "path": "", "error": "源曲包文件不存在。"}
	var sid := str(song.get("id", "")).strip_edges()
	if sid == "":
		return {"ok": false, "path": "", "error": "曲目缺少 ID，无法导出。"}
	if _official_song_ids().has(sid):
		return {"ok": false, "path": "", "error": "该曲目 ID 与官方曲目相同，禁止导出官方内容。"}
	var check := Karazip.validate(src)
	if not bool(check["ok"]):
		var errs: Array = check["errors"]
		return {"ok": false, "path": "", "error": "源曲包校验失败：" + "；".join(errs.slice(0, 2))}
	return {"ok": true, "path": src, "error": ""}

## 导出一个非官方曲包到玩家选择的位置；返回 {ok, path, error}
func export_custom_karazip(song: Dictionary, dst_path: String) -> Dictionary:
	var guard := custom_export_guard(song)
	if not bool(guard["ok"]):
		return {"ok": false, "path": "", "error": str(guard["error"])}
	var out := dst_path.strip_edges()
	if out == "":
		return {"ok": false, "path": "", "error": "导出路径为空。"}
	if not Karazip.is_karazip(out):
		out += "." + Karazip.EXT
	var src_abs := ProjectSettings.globalize_path(str(guard["path"]))
	var dst_abs := ProjectSettings.globalize_path(out)
	if src_abs == dst_abs:
		return {"ok": false, "path": "", "error": "导出路径不能是曲库内的原文件。"}
	# 不允许覆盖游戏安装目录里的资源（官方包通常就在这里）
	var install_root := ProjectSettings.globalize_path("res://")
	if install_root != "" and dst_abs.begins_with(install_root):
		return {"ok": false, "path": "", "error": "不要导出到游戏安装目录，请选择下载/文档目录。"}
	var dir := dst_abs.get_base_dir()
	if dir != "" and not DirAccess.dir_exists_absolute(dir):
		var mk := DirAccess.make_dir_recursive_absolute(dir)
		if mk != OK:
			return {"ok": false, "path": "", "error": "无法创建导出目录。"}
	if FileAccess.file_exists(dst_abs):
		var rm := DirAccess.remove_absolute(dst_abs)
		if rm != OK:
			return {"ok": false, "path": "", "error": "目标文件已存在且无法覆盖。"}
	var err := DirAccess.copy_absolute(src_abs, dst_abs)
	if err != OK:
		return {"ok": false, "path": "", "error": "复制失败（错误码 %d）。" % err}
	var check := Karazip.validate(out)
	if not bool(check["ok"]):
		DirAccess.remove_absolute(dst_abs)
		var errs2: Array = check["errors"]
		return {"ok": false, "path": "", "error": "导出后校验失败：" + "；".join(errs2.slice(0, 2))}
	return {"ok": true, "path": out, "error": ""}

func _official_song_ids() -> Dictionary:
	var ids := {}
	for pack in CHAPTER_PACKS + [PACK_SINGLES]:
		for s in songs_of_pack(str(pack)):
			ids[str(s.get("id", ""))] = true
	return ids


## 找一首歌（id 可重名时优先 karazip）
func find_song(song_id: String) -> Dictionary:
	for s in songs:
		if str(s.get("id", "")) == song_id:
			return s
	return {}

# ---------- 魔王曲 / 章节解锁 ----------

func is_boss(song: Dictionary) -> bool:
	return bool(song.get("boss", false))

func grade_rank(grade: String) -> int:
	match grade:
		"AP": return 6
		"SS": return 5
		"S": return 4
		"A": return 3
		"B": return 2
		"C": return 1
		"D": return 0
	return -1

func grade_is_clear(grade: String) -> bool:
	return grade_rank(grade) >= 3

## 一首歌的任意难度是否通关（A / S / SS）
func song_cleared(song_id: String, min_grade := "A") -> bool:
	var s := find_song(song_id)
	if s.is_empty():
		return false
	var need := grade_rank(str(min_grade).to_upper())
	for diff in ChartLoader.difficulty_list(s):
		var rec := best_score(song_id, diff)
		if rec.is_empty():
			continue
		if grade_rank(str(rec.get("grade", ""))) >= need:
			return true
	return false

## 章节 gate 曲通关后才放行魔王曲低/中难度
func boss_gate_open(song: Dictionary) -> bool:
	if dev_boss_unlocked():
		return true
	var gate = song.get("gate", {})
	if not (gate is Dictionary):
		return true
	var ids: Array = gate.get("songs", [])
	if ids.is_empty():
		return true
	var min_grade := str(gate.get("grade", "A"))
	for id in ids:
		if not song_cleared(str(id), min_grade):
			return false
	return true

func boss_diff_cleared(song: Dictionary, diff: String) -> bool:
	var sid := str(song.get("id", ""))
	var rec := best_score(sid, diff)
	return grade_is_clear(str(rec.get("grade", "")))

## 低/中由章节 gate 放行；高需要通关中；特殊需要通关高
func boss_diff_unlocked(song: Dictionary, diff: String) -> bool:
	if not is_boss(song):
		return true
	if dev_boss_unlocked():
		return true
	var chain = song.get("unlock_chain", {})
	var req := "gate"
	if chain is Dictionary:
		req = str(chain.get(diff, "gate"))
	if req == "" or req == "gate":
		return boss_gate_open(song)
	if req == "hd":
		return boss_diff_cleared(song, "hd")
	if req == "in":
		return boss_diff_cleared(song, "in")
	if req == "ex":
		return boss_diff_cleared(song, "ex")
	return boss_diff_cleared(song, req)

func boss_any_cleared(song: Dictionary) -> bool:
	for diff in ChartLoader.difficulty_list(song):
		if boss_diff_cleared(song, diff):
			return true
	return false

## ---------- 0.9.2 隐藏彩蛋：凯尔特三角 / 六魔王 ----------

func star_bosses() -> Array:
	return STAR_BOSSES.duplicate(true)

func is_star_boss(song_id: String) -> bool:
	for b in STAR_BOSSES:
		if str(b.get("id", "")) == song_id:
			return true
	return false

func star_boss_cleared(boss_id: String) -> bool:
	var s := find_song(boss_id)
	if s.is_empty():
		return false
	return boss_any_cleared(s)

func star_boss_letter(boss_id: String) -> String:
	for i in STAR_BOSSES.size():
		if str(STAR_BOSSES[i].get("id", "")) == boss_id:
			return STAR_CODE.substr(i + 1, 1)
	return ""

func star_cleared_count() -> int:
	var n := 0
	for b in STAR_BOSSES:
		if star_boss_cleared(str(b.get("id", ""))):
			n += 1
	return n

func star_unlocked() -> bool:
	return star_cleared_count() >= STAR_BOSSES.size()

## 结算当下用：当前这首按本次成绩算通关，其余五首按存档成绩算。
## 不依赖 record_score 是否刷新最高分，避免旧高分低评级卡住最后一只魔王。
func star_unlocked_with_current(song_id: String, grade: String) -> bool:
	if not grade_is_clear(grade):
		return false
	for b in STAR_BOSSES:
		var id := str(b.get("id", ""))
		if id != song_id and not star_boss_cleared(id):
			return false
	return true

## 结算页是否要接制作名单：六首魔王全部通关 + 本局通关 + 没播过。
func should_request_credits(song_id: String, grade: String) -> bool:
	return is_star_boss(song_id) and grade_is_clear(grade) \
		and star_unlocked_with_current(song_id, grade) and not credits_seen()

## 魔王曲 UI 在通关前保持红色；通关任意难度后恢复原色
func boss_ui_red(song: Dictionary) -> bool:
	return is_boss(song) and not boss_any_cleared(song)

## 假魔王开场只演一次：按真实魔王的 song id 记账。
func boss_intro_seen(song: Dictionary) -> bool:
	var sid := str(song.get("id", ""))
	return int((story.get("boss_intro_seen", {}) as Dictionary).get(sid, 0)) > 0

func mark_boss_intro_seen(song: Dictionary) -> void:
	var sid := str(song.get("id", ""))
	if sid == "":
		return
	var seen: Dictionary = story.get("boss_intro_seen", {})
	seen[sid] = 1
	story["boss_intro_seen"] = seen
	save_game()

## 隐藏假谱：文件名以 _ 开头，不进入曲库；缺失时返回空字典，调用方回落到真魔王。
func fake_boss_song(song: Dictionary, diff: String) -> Dictionary:
	var sid := str(song.get("id", ""))
	var fake_id := str(song.get("fake_song_id", ""))
	# 假魔王开场只有第一章黑翼有；其它魔王没有显式指定 fake_song_id 就直接进真谱
	if fake_id == "" and sid == "black_wings":
		fake_id = "rude_scorpion"
	if fake_id == "":
		return {}
	var path := ""
	var editor_path := "res://content".path_join("songs").path_join("_%s.karazip" % fake_id)
	for candidate in [editor_path, "res://songs/_%s.karazip" % fake_id]:
		if FileAccess.file_exists(candidate):
			path = candidate
			break
	if sid == "" or path == "":
		return {}
	var out := Karazip.to_song_dict(path)
	if out.is_empty():
		return {}
	out["pack"] = "隐藏章节"
	out["fake_boss"] = true
	out["next_song_id"] = sid
	out["fake_fail_misses"] = int(song.get("fake_fail_misses", 2))
	out["fake_entry_diff"] = diff
	return out


# ---------- 导航 ----------

## 同一瞬间被多处触发（例如两根手指同时点「设置」和「开始」）时只认第一次，
## 避免两个场景互相顶掉、或者「开始」被后到的「设置」覆盖
var _nav_ms := -100000
const NAV_LOCK_MS := 350

## 全仓导航的唯一入口。加了过场之后它变成协程：先合拢、再换场景、再张开。
## 其它地方照常 `Game.goto_scene(...)` 就行，不用 await。
var _nav_fx: Control = null
var _nav_busy := false
var _nav_busy_since := 0

func _ensure_nav_fx() -> Control:
	if _nav_fx != null and is_instance_valid(_nav_fx):
		return _nav_fx
	var layer := CanvasLayer.new()
	layer.layer = 100
	# 过场要能在 get_tree().paused 时照常跑完，否则一暂停就把 _nav_busy 卡死，
	# 之后所有导航都会被静默吞掉。
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)
	var fx: Control = preload("res://scripts/nav_fx.gd").new()
	fx.process_mode = Node.PROCESS_MODE_ALWAYS
	layer.add_child(fx)
	fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_nav_fx = fx
	return fx

## 保险丝：过场若因为暂停/切后台/被强拆而没走完，1.5 秒后强制解锁，
## 宁可少一次动画，也不能让「点了没反应」持续下去
func _nav_watchdog() -> void:
	if _nav_busy and Time.get_ticks_msec() - _nav_busy_since > 1500:
		_nav_busy = false

func goto_scene(path: String) -> void:
	_nav_watchdog()
	var now_ms := Time.get_ticks_msec()
	if now_ms - _nav_ms < NAV_LOCK_MS or _nav_busy:
		return
	_nav_ms = now_ms
	# 无头环境（自检脚本、截图工具）不需要动画，别拖慢也不影响断言
	if DisplayServer.get_name() == "headless" or not nav_transition_on():
		get_tree().change_scene_to_file(path)
		return
	_nav_busy = true
	_nav_busy_since = now_ms
	var fx := _ensure_nav_fx()
	fx.play_close(0.13)
	await fx.covered
	get_tree().change_scene_to_file(path)
	await get_tree().process_frame
	fx.play_open(0.15)
	await fx.revealed
	_nav_busy = false

## 过场开关：设置里关掉动效时整段跳过（低配/省电模式）
func nav_transition_on() -> bool:
	return true

## 不换场景、但同样"整页重来"的切换（换曲包、重开一首、改完语言重载）
## 统一走同一套过场，不然只有 goto_scene 有动画、这些入口还是硬切。
func reload_scene_fx() -> void:
	_nav_watchdog()
	var now_ms := Time.get_ticks_msec()
	if now_ms - _nav_ms < NAV_LOCK_MS or _nav_busy:
		return
	_nav_ms = now_ms
	if DisplayServer.get_name() == "headless" or not nav_transition_on():
		get_tree().reload_current_scene()
		return
	_nav_busy = true
	_nav_busy_since = now_ms
	var fx := _ensure_nav_fx()
	fx.play_close(0.13)
	await fx.covered
	get_tree().reload_current_scene()
	await get_tree().process_frame
	fx.play_open(0.15)
	await fx.revealed
	_nav_busy = false

## 页内区块切换（设置分页、收集品柜子/详情、抽卡步骤这类不换场景的换页）：
## 新块淡入 + 从 98.5% 轻微撑开，0.16 秒。旧块由调用处先隐藏。
## 只改 modulate 和 scale（不动 position），所以塞在 Container 里也不会跟排版打架。
func page_in(node: Control, dur := 0.16) -> void:
	if node == null or not is_instance_valid(node):
		return
	if DisplayServer.get_name() == "headless":
		node.modulate = Color.WHITE
		node.scale = Vector2.ONE
		return
	node.modulate = Color(1, 1, 1, 0)
	node.pivot_offset = node.size * 0.5
	node.scale = Vector2(0.985, 0.985)
	var t := node.create_tween()
	t.set_parallel(true)
	t.tween_property(node, "modulate:a", 1.0, dur)
	t.tween_property(node, "scale", Vector2.ONE, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
