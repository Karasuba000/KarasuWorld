extends Control

## 游玩界面（判定 v3）：
## - 紧凑四轨：舞台高占屏 75%、宽按比例收窄；可开透视斜轨
## - 音符带描边，多押（和弦）加厚并带侧标
## - 打击音（程序合成）按 Perfect / Good / Miss 区分
## - 暂停：ESC，或左上角暂停键（触屏设备的主要入口）→ 继续 / 重试 / 退出

## Android 系统弹窗的「确定」回调：直接 finish 掉 Activity。
class AndroidCrashClick:
	var activity
	var on_ok: Callable

	func onClick(_dialog, _which: int) -> void:
		if activity != null:
			activity.finish()
		if on_ok.is_valid():
			on_ok.call_deferred()

const HUD_H := 76.0
const FOOTER_H := 54.0
const STAGE_W_RATIO := 0.62
const STAGE_W_MAX := 820.0
const LINE_RATIO := 0.68      ## 判定线在屏幕高度的位置（与旧版绝对位置一致）
const SPAWN_SPEED := 340.0    ## 轨道延长后保持原来的下落像素速度
const TOP_SCALE := 0.42          ## 斜轨顶部的收窄比例（越小越像往远处看）
const GUIDE_KEY := KEY_H         ## 显示/隐藏「隐藏轨道」对齐参考线
const CHART_LEAD := 3.0       ## 开场留白：音频晚这么多秒起播，谱面整体后移同样多（不显示读秒）
const NOTE_H := 14.0          ## 所有音符统一厚度，只改宽度
const NOTE_W_RATIO := 0.92    ## 4K 谱面惯例：音符铺满整列（两侧只留 4% 缝），不是窄条
const BOSS_RED := Color("#FF2B3A")
const HIT_RING_TIME := 0.20   ## 命中特效存活时长：Phigros 那套是"一瞬间"，拖长就变成糊屏
const BOARD_THICK := 16.0     ## 轨道板厚度（判定线处的像素）；越往远处越薄
const BOARD_SHEAR := 0.075   ## 轨道顶部左右扭动的幅度（按屏幕高度折算）
const MULTI_RED := Color("#FF3040")   ## 多压描边：红，不用金色避免撞车
const JAM_RED := Color("#FF3040")     ## 第 3 章 CRT 干扰的 HUD 色
const JAM_STEP := 0.12                ## 每次信号恶化增加 12%
const JAM_PURGE := 0.50               ## 一次双押清掉 50%
const JAM_FIRST := 24.0              ## 第一次干扰出现的时间（秒）
const JAM_INTERVAL := 8.5            ## 之后每隔多久恶化一次
const JAM_FAIL := 1.0                ## 100% 强制终止
const VEIL_OPEN := 6.0               ## 第 2 章封锁出现时间（秒）
const VEIL_CLOSE := 18.0             ## 封锁解除时间（秒）
const VEIL_FADE := 0.45              ## 封锁淡入/淡出
const FAKE_FAIL_MISSES := 2   ## 假魔王谱：失误 2 次即触发假失败（HUD 仍按 2/10 显示）
const FAKE_MISS_CAP := 10

## 背景频谱地形：按可视化实验室里的 drawTerrain 搬过来。
## 36 排透视山脊 + 32 根纵向导轨 + 地平线日晕，逐排带滚动偏移，跟歌曲低频推进。
## 几何计算放在后台线程，主线程只做频谱采样和一次 draw_multiline_colors，避免拖慢判定。
class SpectrumTerrain extends Control:
	var levels: Array = []
	var accent: Color = UIKit.ACCENT
	var analyzer
	var _t := 0.0
	var _bass := 0.0
	var _beat := 0.0

	var geo_pts := PackedVector2Array()
	var geo_cols := PackedColorArray()
	var _geo_horizon := 0.0
	var _glow_tex: ImageTexture
	var _glow_accent := Color(0, 0, 0, 0)

	var _thread: Thread
	var _geo_mutex := Mutex.new()
	var _geo_sem := Semaphore.new()
	var _quit := false
	var _pending := false
	var _req_levels: Array = []
	var _req_t := 0.0
	var _req_bass := 0.0
	var _req_beat := 0.0
	var _req_w := 0.0
	var _req_h := 0.0
	var _req_accent := Color(0, 0, 0, 0)
	var _res_new := false
	var _res_pts := PackedVector2Array()
	var _res_cols := PackedColorArray()
	var _res_horizon := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		levels.resize(64)
		levels.fill(0.0)
		set_process(true)
		_thread = Thread.new()
		_thread.start(_worker_loop, Thread.PRIORITY_LOW)

	func _exit_tree() -> void:
		if _thread == null:
			return
		_geo_mutex.lock()
		_quit = true
		_geo_mutex.unlock()
		_geo_sem.post()
		_thread.wait_to_finish()

	func _process(delta: float) -> void:
		_t += delta
		var low_total := 0.0
		var low_n := int(levels.size() * 0.26)
		var prev_bass := _bass
		for i in levels.size():
			var v := 0.0
			if analyzer != null:
				var n := levels.size()
				var lo := 28.0 * pow(16000.0 / 28.0, float(i) / float(n))
				var hi := 28.0 * pow(16000.0 / 28.0, float(i + 1) / float(n))
				var mag: Vector2 = analyzer.get_magnitude_for_frequency_range(lo, hi)
				v = clampf(mag.length() * 34.0, 0.0, 1.0)
				if i < low_n:
					v = minf(1.0, v * 1.35)
			levels[i] = lerpf(float(levels[i]), v, 0.12)
			if i < low_n:
				low_total += float(levels[i])
		_bass = lerpf(_bass, low_total / maxf(1.0, float(low_n)), 0.22)
		_beat = maxf(maxf(0.0, _bass - prev_bass) * 2.6, _beat * 0.88)

		# 收后台线程算好的几何
		_geo_mutex.lock()
		if _res_new:
			geo_pts = _res_pts
			geo_cols = _res_cols
			_geo_horizon = _res_horizon
			_res_new = false
			_pending = false
		_geo_mutex.unlock()

		# 后台空闲时再发下一帧的采样
		var send := false
		_geo_mutex.lock()
		if not _pending and size.x > 1.0 and size.y > 1.0:
			_req_levels = levels.duplicate()
			_req_t = _t
			_req_bass = _bass
			_req_beat = _beat
			_req_w = size.x
			_req_h = size.y
			_req_accent = accent
			_pending = true
			send = true
		_geo_mutex.unlock()
		if send:
			_geo_sem.post()
		queue_redraw()

	func _worker_loop() -> void:
		while true:
			_geo_sem.wait()
			_geo_mutex.lock()
			if _quit:
				_geo_mutex.unlock()
				return
			var lv: Array = _req_levels
			var t := _req_t
			var bass := _req_bass
			var beat := _req_beat
			var w := _req_w
			var h := _req_h
			var ac: Color = _req_accent
			_geo_mutex.unlock()

			var res := _build_geo(lv, t, bass, beat, w, h, ac)
			_geo_mutex.lock()
			_res_pts = res["pts"]
			_res_cols = res["cols"]
			_res_horizon = res["horizon"]
			_res_new = true
			_geo_mutex.unlock()

	func _build_geo(lv: Array, t: float, bass: float, beat: float, w: float, h: float, ac: Color) -> Dictionary:
		var n := lv.size()
		var horizon := h * 0.405 - bass * h * 0.035
		var rows := 36
		var points := 64
		var all_pts := PackedVector2Array()
		var all_cols := PackedColorArray()
		var offset := fmod(t * 0.34, 1.0)
		for j in range(rows - 1, -1, -1):
			var z := (float(j) + offset) / float(rows)
			if z <= 0.01:
				continue
			var y_base := horizon + pow(z, 1.7) * (h - horizon) * 1.04
			var col := Color(ac, 0.035 + z * 0.25)
			var band_a := float(lv[(12 + j * 3) % n])
			var band_b := float(lv[(70 - j * 2) % n])
			var prev := Vector2.ZERO
			for i in range(points + 1):
				var nx := float(i) / float(points)
				var ridge := sin(nx * PI * 2.0 + t * 0.9 + j * 0.11) * band_a * 0.75 \
					+ sin(nx * PI * 3.0 - t * 0.75 + j * 0.19) * band_b * 0.45
				var local := float(lv[int(nx * float(n - 1))])
				var fine := sin(nx * PI * 5.0 + t * 0.42 + j * 0.31) * 0.18
				var height := (ridge + local * 0.95 + fine) * (h - horizon) * 0.52 * pow(z, 0.72)
				var p := Vector2(nx * w, y_base - height - beat * 10.0 * z)
				if i > 0:
					all_pts.append(prev)
					all_pts.append(p)
					all_cols.append(col)
				prev = p
		return {"pts": all_pts, "cols": all_cols, "horizon": horizon}

	func _glow_texture() -> ImageTexture:
		if _glow_tex != null and _glow_accent == accent:
			return _glow_tex
		var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
		for y in range(128):
			for x in range(128):
				var u := (float(x) + 0.5) / 128.0 * 2.0 - 1.0
				var v := (float(y) + 0.5) / 128.0 * 2.0 - 1.0
				var d := sqrt(u * u + v * v)
				var a := pow(maxf(0.0, 1.0 - d), 2.2) * 0.92
				img.set_pixel(x, y, Color(accent.r, accent.g, accent.b, a))
		_glow_tex = ImageTexture.create_from_image(img)
		_glow_accent = accent
		return _glow_tex

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 1.0 or h <= 1.0:
			return
		var horizon := _geo_horizon if _geo_horizon > 0.0 else h * 0.405 - _bass * h * 0.035

		# 环境色 + 地平线日晕：低频越强，中心越亮、范围越大
		draw_circle(Vector2(w * 0.5, h * 0.48), maxf(w, h) * 0.74, Color(accent, 0.035))
		var sun_r := minf(w, h) * (0.12 + _bass * 0.025)
		var glow := 0.55 + _beat * 0.35
		var glow_r := maxf(sun_r * 2.1, w * 0.42)
		draw_texture_rect(_glow_texture(),
			Rect2(w * 0.5 - glow_r, horizon - glow_r, glow_r * 2.0, glow_r * 2.0),
			false, Color(1, 1, 1, 0.78 + _beat * 0.18))
		draw_circle(Vector2(w * 0.5, horizon), sun_r * 0.28, Color(accent, 0.20 * glow))

		# 白色地平线
		draw_line(Vector2(0, horizon), Vector2(w, horizon), Color(0.949, 0.941, 0.929, 0.16), 1.0)

		# 纵向导轨：顶部向中心轻微收敛，底部铺满
		for i in range(33):
			var x := float(i) / 32.0 * w
			var top_x := w * 0.5 + (x - w * 0.5) * 0.06
			draw_line(Vector2(top_x, horizon), Vector2(x, h + 2.0), Color(accent, 0.035), 1.0)

		if not geo_pts.is_empty():
			draw_multiline_colors(geo_pts, geo_cols, 1.0)


## 进退场动画
const AchLib := preload("res://scripts/ach.gd")
const INTRO_HOLD := 1.05      ## 进场：黑屏上谱面信息停留
const INTRO_FADE := 0.55      ## 进场：黑屏淡出
const OUTRO_BLUR_T := 0.55    ## 退场：模糊渐入
const OUTRO_HOLD_T := 0.15    ## 退场：模糊到位后停一下再切结算

var song: Dictionary = {}
var diff := ""
var notes: Array = []
## HMS：旧谱面由适配层补默认层级；只有带 motion.space 的音符才额外求值。
var motion_eval: MotionEvaluator
var chords := {}
var audio: AudioStreamPlayer
var audio_missing := false

var state := "idle"  # idle | intro | playing | done
var paused := false
var now := 0.0
var start_ms := 0

var score := 0
var combo := 0
var max_combo := 0
var counts := {"perfect": 0, "good": 0, "miss": 0}
var holds_total := 0
var holds_ok := 0
var catches_total := 0
var catches_ok := 0
var early_count := 0
var late_count := 0
var delta_sum := 0.0
var delta_abs_sum := 0.0
var hits := 0
var miss_cursor := 0
var last_time := 0.0

var fx: HitFx
var sfx_perfect: AudioStream
var sfx_good: AudioStream
var sfx_miss: AudioStream
var sfx_players: Array = []

var stage: Control
var bg_terrain: SpectrumTerrain
var hud_score: Label
var hud_combo: Label
var hud_combo_label: Label
var hud_auto_label: Label
var hud_acc: Label
var mute_btn: Button
var pause_btn: Button
var pause_layer: Control
var pause_rate_label: Label

## 进退场动画
var intro_layer: Control
var intro_t := 0.0
var outro_layer: TextureRect
var outro_t := 0.0
var outro_blur := 0.0
var outro_done := false
var _leaving := false
## 魔王 / 假魔王：轨道整体染红；BOSS_RED 由 _draw_stage 做 lerp
var boss_red := false
var fake_boss := false
var track_red := 0.0
var fake_fail_misses := FAKE_FAIL_MISSES
var fake_failed := false
var reveal_from_black := false
var boss_curtain: Control
var boss_miss_label: Label
## 0.9.2：第 2/3 章终局 Boss 机制
var boss_veil: BossVeil
var boss_jam: BossJam
var boss_gimmick_label: Label
var veil_lane := -1
var veil_alpha := 0.0
var veil_was_active := false
var jam_mode := false
var jam_active := false
var jam_value := 0.0
var jam_step_timer := 0.0
var jam_lethal := false
var jam_purge_flash := 0.0
var jam_hit_count := 0
## 第三章最终曲：长版终局
const FINALE_TAIL := 14.0
const FINALE_SEAL_AT := 0.50
var finale_mode := false
var finale_start := 0.0
var finale_song_len := 0.0
var finale_end := 0.0
var finale_dialog_shown := false
var finale_stage := -1
var finale_crash_shown := false
var finale_veils: Array[BossVeil] = []
var finale_veil_alpha := [0.0, 0.0, 0.0, 0.0]
var finale_overlay: Control
var finale_tail: AudioStreamPlayer
var _crash_alert_waiting := false
var _crash_alert_focus_lost := false
var _android_crash_click
var _android_crash_listener
var _android_crash_dialog
const FinaleOverlayScript = preload("res://scripts/finale_overlay.gd")
var _left_side_at := -999.0
var _right_side_at := -999.0
var _side_double_window := 0.16
## 这一把是从谱面编辑器「试玩」进来的：暂停面板多一个回编辑器的出口，成绩也不记进存档
var from_editor := false

## 血日关（白穗）：正常关卡流程 + 「不能按」的特殊音符 + 血条
var boss_hp := false
var hp := 100.0
var hp_max := 100.0
var hp_start := 100.0
var hp_drain := 0.10       ## 每秒自然消耗（当前值，可被时间轴事件改写）
var hp_drain_base := 0.10  ## 谱面配置的基础流失
var hp_hit := 0.9          ## 普通键命中回复
var hp_miss := -2.4        ## 普通键漏掉
var hp_forb_press := -12.0 ## 误按「不能按」
var hp_forb_pass := -4.0   ## 放过「不能按」
var hp_events: Array = []  ## 时间轴血量事件 {t, type:add|set|drain|max, value}
var hp_cursor := 0
## 血日关音符样式：false = 黑底红边方块簇 + 拖尾（默认）；true = 节能模式，扁平长条
var note_lite := false
var note_trail: Array = []   ## 拖尾方块：原地不动、只缩小消失
var _trail_accum := 0.0
const SPLICE_XF := 0.9        ## 拼接交叉淡入淡出时长（秒）
var _noise_started := false
var boss_edge: TextureRect = null  ## 误按时的边缘红光
var boss_edge_tween: Tween = null
var edge_strength := 0.38          ## 红光强度（可被谱面调）
var edge_duration := 2.4           ## 淡出时长（可被谱面调）
var hp_dead := false
var forbidden_wrong := 0   ## 误按次数
var forbidden_total := 0

## 双曲拼接：A 曲 → 白噪音 → B 曲（音轨各自独立，避免重新编码）
var splice := false
var a_len := 0.0
var noise_len := 0.0
var b_start := 0.0
var sp2: AudioStreamPlayer
var sp_noise: AudioStreamPlayer
var _splice_phase := "a"
var _seg_ms := 0

var approach := 1.2
var travel := 1.2
## 0.9.2：变 BPM。bpm_changes 按时间切换 HUD 与下落观感。
var base_bpm := 120.0
var cur_bpm := 120.0
var bpm_changes: Array = []
var hud_bpm_label: Label
var net_hud: Control
var chart_lead := 0.0      ## 开场留白（秒）：谱面整体后移这么多，音频也等这么久起播
var audio_offset := 0.0    ## 音频 0 位置对应的谱面时间（= 留白长度）
var audio_started := false
var _paused_at_ms := 0
var speed := 1.0
var slant := true
var show_guides := false   ## 隐藏轨道：透视参考线，用来对齐判定线与轨道
var offset := 0.0        ## 秒（内部计算用）
var offset_ms := 0.0     ## 毫秒（设置/存档用）
var visual_offset := 0.0      ## 秒：只移动音符画面，不改判定
var visual_offset_ms := 0.0   ## 毫秒（设置/存档用）
var practice := false
var play_rate := 1.0          ## 练习模式播放倍率
var perf_low := false
var duration := 0.0
var windows := {}
var lane_touch: Array = []
var held := [false, false, false, false]
var touch_lanes := {}     ## 触控点 index → 轨道（多点触控时每根手指各管一条）

## 谱面特效
var effects: Array = []
var effect_cursor := 0
var flash_rect: ColorRect
var black_rect: ColorRect
var shake_left := 0.0
var shake_total := 1.0
var shake_strength := 0.0
var flash_left := 0.0
var flash_total := 1.0
var flash_strength := 0.0
var zoom_left := 0.0
var zoom_total := 1.0
var zoom_strength := 0.0
var black_left := 0.0
var black_total := 1.0
var black_strength := 0.0
var rotate_left := 0.0
var rotate_total := 1.0
var rotate_strength := 0.0
var glitch_left := 0.0
var glitch_total := 1.0
var glitch_strength := 0.0
var flip_left := 0.0
var flip_total := 1.0
var vignette_left := 0.0
var vignette_total := 1.0
var vignette_strength := 0.0
var glitch_layer: Control
var vignette_layer: Control
var invert_rect: ColorRect
var stage_base_pos := Vector2.ZERO
## 轨道律动（随鼓呼吸 / 命中冲拳 / 左右摆）
## 全部是可关可调的微动：设置里 field_motion 0~1，光敏模式下自动砍半
var field_motion := 0.7
var field_punch := 0.0        ## 命中冲拳：0.12s 内衰减，最多 1.2% 放大
var field_kick := 0.0         ## 低频冲击：轨道整体下沉，指数回落
var field_sway := 0.0         ## 左右摆：每拍翻向，±0.28 度
var field_sway_dir := 1.0
var field_sway_t := 0.0
var _sway_cd := 0.0            ## 摆向翻转的冷却，避免连打时每帧抖
var _combo_mark := 0           ## 已触发过的连击里程碑，断连后回落
var lane_flash := [0.0, 0.0, 0.0, 0.0]   ## 每轨命中亮度（判定线局部点亮），指数回落
var lane_miss := [0.0, 0.0, 0.0, 0.0]    ## 每轨漏击的暗痕，回得比命中光慢，读起来像"塌了一块"
var lane_ring_t := [9.0, 9.0, 9.0, 9.0]  ## 每轨命中特效的存活时间（秒），9 = 早就结束了
var _shear_t := 0.0           ## 剪切的目标值（低频摆动）
var _shear_now := 0.0         ## 当前实际用在几何上的剪切量
var field_dip := 0.0          ## 漏击下坠：命中是弹起来，漏击是压下去

var cam_left := 0.0
var cam_total := 1.0
var cam_vec := Vector2.ZERO
var invert_left := 0.0
var invert_total := 1.0
var chroma_left := 0.0
var chroma_total := 1.0
var chroma_strength := 1.0
var gray_left := 0.0
var gray_total := 1.0
var gray_strength := 1.0
var fish_left := 0.0
var fish_total := 1.0
var fish_strength := 1.0
var noise_left := 0.0
var noise_total := 1.0
var noise_strength := 1.0
var window_left := 0.0
var window_total := 1.0
var window_origin := Vector2i.ZERO
var window_jittering := false
var autoplay := false   # 全自动游玩：脚本替手指按下，判定仍走 Judge


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UIKit.bg_rect(self)
	Game.last_reward = {}
	if Game.last_play.is_empty():
		_empty_error("未选择曲目")
		return
	song = Game.last_play["song"]
	diff = str(Game.last_play["diff"])
	fake_boss = bool(song.get("fake_boss", false)) or bool(Game.last_play.get("fake_boss", false))
	boss_hp = bool(song.get("boss_hp", false)) or bool(Game.last_play.get("boss_hp", false))
	# 节能模式：方块簇换成扁平长条，弱显卡用
	note_lite = bool(Game.get_setting("note_lite", false))
	# 血日关 / 红档曲目（About death）一屏基调走红：背景 / 轨道 / HUD 只在游玩这一首时切红
	boss_red = Game.is_boss(song) or fake_boss or boss_hp or Game.song_red_skin(song)
	track_red = 1.0 if boss_red else 0.0
	# 0.9.2：章节终局 Boss 与隐藏终极关都可以显式挂机制。
	var chapter := int(song.get("chapter", 0))
	var final_boss := bool(song.get("chapter_final", false)) and bool(song.get("boss", false))
	var veil_enabled := bool(song.get("boss_veil", false)) or (final_boss and chapter == 2)
	var jam_enabled := bool(song.get("boss_jam", false)) or (final_boss and chapter == 3)
	if veil_enabled:
		veil_lane = int(song.get("veil_lane", posmod(abs(hash(str(song.get("id", "greenhouse")))), 4)))
		veil_lane = clampi(veil_lane, 0, 3)
	if jam_enabled:
		jam_mode = true
	# 背景在 boss_red 之后建：隐藏关换成「乱码曲绘」而不是银河
	_build_background()
	if bg_terrain != null:
		bg_terrain.accent = BOSS_RED if boss_red else UIKit.ACCENT
	splice = song.has("audio2")
	if splice:
		a_len = float(song.get("splice_a", 0.0))
		noise_len = maxf(float(song.get("splice_noise", 3.0)), 0.5)
	# 血量：全部从谱面读（hp / hp_events），脚本不再写死扣血数值
	var hp_data := ChartLoader.load_hp(song, diff)
	hp_start = float(hp_data["start"])
	hp_max = float(hp_data["max"])
	hp_hit = float(hp_data["hit"])
	hp_miss = float(hp_data["miss"])
	hp_forb_press = float(hp_data["forbidden_press"])
	hp_forb_pass = float(hp_data["forbidden_pass"])
	hp_drain = float(hp_data["drain"])
	hp_drain_base = hp_drain
	edge_strength = float(hp_data["edge_strength"])
	edge_duration = float(hp_data["edge_duration"])
	hp_events = hp_data["events"]
	hp_cursor = 0
	fake_fail_misses = maxi(2, int(song.get("fake_fail_misses", FAKE_FAIL_MISSES)))
	reveal_from_black = bool(Game.last_play.get("reveal_from_black", false))
	from_editor = bool(Game.last_play.get("from_editor", false))
	practice = bool(Game.last_play.get("practice", false))
	play_rate = clampf(float(Game.last_play.get("practice_rate", 1.0)), 0.5, 1.0)
	perf_low = bool(Game.settings.get("perf_low", false))
	autoplay = Game.autoplay_on()
	Game.apply_device_profile()
	offset_ms = float(Game.settings.get("offset", 0.0))
	offset = offset_ms / 1000.0
	visual_offset_ms = float(Game.settings.get("visual_offset", 0.0))
	visual_offset = visual_offset_ms / 1000.0
	speed = clampf(float(Game.settings.get("speed", 1.0)), 0.5, 3.0)
	slant = bool(Game.settings.get("slant", true))
	duration = float(song.get("duration", 0.0))
	# 终局机制只挂在显式标记 finale 的曲目上；原谱 the_blooming 保持原样。
	finale_mode = bool(song.get("finale", false))
	if finale_mode:
		finale_start = clampf(float(song.get("finale_start", 0.0)), 0.0, duration)
		finale_song_len = maxf(duration - finale_start, 0.01)
		# 尾奏接在整段串烧之后，给 Boss 台词和假报错收尾。
		duration += FINALE_TAIL
	approach = maxf(float(song.get("approach", 1.2)), 0.3)
	base_bpm = maxf(float(song.get("bpm", 120.0)), 20.0)
	cur_bpm = base_bpm
	bpm_changes = ChartLoader.load_bpm_changes(song, diff)
	# 轨道延长到全屏后保持可读的最小可见时间；除以 speed 让 1x/2x/3x 真正改变下落速度
	var line_y := get_viewport_rect().size.y * LINE_RATIO
	travel = maxf(approach, line_y / SPAWN_SPEED) / speed
	windows = Judge.windows_for_song(song)
	windows = Judge.with_settings(windows, Game.settings)
	notes = ChartLoader.load_chart(song, diff)
	motion_eval = MotionChartAdapter.build({"motion": ChartLoader.load_motion(song, diff)})
	if notes.is_empty():
		_empty_error("谱面为空或缺失")
		return
	# 禁键（forbidden）不只在血日关生效：普通曲 / 试玩里也统一是 tap 型，不能按
	forbidden_total = 0
	for n in notes:
		if bool(n.get("forbidden", false)):
			n["type"] = "tap"
			n.erase("end")
			forbidden_total += 1
	if boss_hp:
		_boss_prepare()
	fx = HitFx.new()
	fx.quality = 0.6 if bool(Game.settings.get("perf_low", false)) else 1.0
	# 轨道律动强度：默认 0.7，光敏模式减半（只减不归零，玩家仍能靠它读拍）
	field_motion = clampf(float(Game.settings.get("field_motion", 0.7)), 0.0, 1.0)
	if bool(Game.settings.get("photosensitive", false)):
		field_motion *= 0.5
	if bool(Game.settings.get("perf_low", false)):
		field_motion *= 0.7
	_prepare_chords()
	effects = ChartLoader.load_effects(song, diff)
	# 开场留白：整份谱面往后挪，音频也等这么久才起播（见 _start_audio）。
	# 否则谱面从 0 秒开始，一开局最前面的音符已经在半路上，看着像"从中间冒出来"
	chart_lead = CHART_LEAD
	if finale_mode:
		finale_end = chart_lead + finale_start + finale_song_len + FINALE_TAIL
	if splice:
		b_start = chart_lead + a_len + noise_len
	_shift_chart(chart_lead)
	duration += chart_lead
	_build_stage()
	_build_hud()
	_build_net_hud()
	_build_screen_fx()
	_build_boss_gimmicks()
	_setup_sfx()
	get_viewport().size_changed.connect(func() -> void:
		if stage != null:
			_layout_stage()
	)
	if fake_boss or reveal_from_black:
		_begin_boss_reveal()
	else:
		_begin_intro()

func _empty_error(msg: String) -> void:
	var center_box := CenterContainer.new()
	center_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center_box)
	var v := UIKit.vbox(center_box, 14)
	UIKit.label(v, msg, 26, UIKit.DANGER, HORIZONTAL_ALIGNMENT_CENTER)
	var b := UIKit.button(v, "返回选曲", Vector2(240, 56), 18)
	b.pressed.connect(func() -> void: Game.goto_scene("res://scenes/menu.tscn"))

## 背景满屏：普通曲目用素材库银河曲绘；隐藏关的「曲绘」直接是乱码方块层
func _build_background() -> void:
	if boss_hp:
		# 同第 5 关未解锁曲绘：黑底 + 游移的红框方块，本作里这就叫「乱码」
		var corr := BossCorruption.new()
		corr.configure(20261206, BossCorruption.Mode.COVER, 0.9)
		corr.animated = true
		corr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		corr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(corr)
	else:
		var bg := TextureRect.new()
		if FileAccess.file_exists("res://assets/boot_bg.jpg"):
			bg.texture = load("res://assets/boot_bg.jpg")
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bg.modulate = Color(0.38, 0.42, 0.46)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(bg)

	var shade := ColorRect.new()
	# 乱码层本身够暗，压得轻一点，方块才看得见
	shade.color = Color(0.008, 0.010, 0.013, 0.55 if boss_hp else 0.82)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	UIKit.grid_bg(self, 96, 0.02)

	if not perf_low:
		bg_terrain = SpectrumTerrain.new()
		bg_terrain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bg_terrain.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(bg_terrain)

## 同一时刻（±25ms）有 2 个以上音符 = 多押，渲染时加厚
func _prepare_chords() -> void:
	chords.clear()
	var n := notes.size()
	var i := 0
	while i < n:
		var j := i
		while j + 1 < n and absf(float(notes[j + 1]["t"]) - float(notes[i]["t"])) <= 0.025:
			j += 1
		if j > i:
			var taps := 0
			for k in range(i, j + 1):
				if str(notes[k].get("type", "tap")) == "tap":
					taps += 1
			if taps >= 2:
				for k in range(i, j + 1):
					if str(notes[k].get("type", "tap")) == "tap":
						chords[k] = true
		i = j + 1

# ---------------- HUD ----------------

func _build_net_hud() -> void:
	net_hud = preload("res://scripts/net_hud.gd").new()
	add_child(net_hud)

func _build_hud() -> void:
	var top := UIKit.hbox(self, 12)
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 200     # 左边让出暂停键（30..94）与伪造延迟读数（104..160）
	top.offset_right = -30
	top.offset_top = 14
	top.offset_bottom = 62

	# 左上角暂停键：触屏设备唯一能点到的暂停入口（桌面也保留）。
	# 直接用锚点钉在左上角，不参与 HUD 的横向布局——位置固定、不会随窗口宽度漂
	pause_btn = UIKit.button(self, "", Vector2(64, 44), 16)
	pause_btn.icon = _pause_icon()
	pause_btn.tooltip_text = "暂停"
	pause_btn.focus_mode = Control.FOCUS_NONE
	pause_btn.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	pause_btn.position = Vector2(30, 14)
	pause_btn.size = Vector2(64, 44)
	pause_btn.add_theme_color_override("icon_normal_color", UIKit.TEXT)
	pause_btn.add_theme_color_override("icon_hover_color", UIKit.ACCENT)
	pause_btn.add_theme_color_override("icon_pressed_color", UIKit.BG)
	pause_btn.pressed.connect(func() -> void: _toggle_pause())

	var left := UIKit.vbox(top, 2)
	var title_lbl := UIKit.label(left, str(song.get("title", "未命名")), 24, UIKit.TEXT)
	if boss_hp:
		# 曲名不给人看：和第五关锁定曲目一样，用乱码方块压住
		UIKit.redact_label(title_lbl, "boss_hud_title", 1.0)
	UIKit.label(left, _meta_text(), 13, UIKit.DIM)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)

	var mid := UIKit.vbox(top, 0)
	hud_acc = UIKit.label(mid, "", 12, UIKit.DIM, HORIZONTAL_ALIGNMENT_CENTER)

	var spacer2 := Control.new()
	spacer2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer2)

	var right := UIKit.vbox(top, 0)
	hud_score = UIKit.label(right, "0", 40, UIKit.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	UIKit.label(right, "SCORE", 11, UIKit.DIM, HORIZONTAL_ALIGNMENT_RIGHT)

	mute_btn = UIKit.button(top, _mute_text(), Vector2(92, 40), 13)
	mute_btn.pressed.connect(func() -> void: _toggle_mute())

	var top_line := ColorRect.new()
	top_line.color = Color(UIKit.LINE, 0.9)
	top_line.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top_line.offset_left = 30
	top_line.offset_right = -30
	top_line.offset_top = 70
	top_line.offset_bottom = 71
	top_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top_line)

	# COMBO 独立成块，固定在屏幕正上方偏下；不跟顶栏左右两边的宽度抢位置
	var combo_box := UIKit.vbox(self, -6)
	combo_box.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	combo_box.offset_left = 0
	combo_box.offset_right = 0
	combo_box.offset_top = 92
	combo_box.offset_bottom = 224
	combo_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_combo = UIKit.label(combo_box, "", 76, UIKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	if boss_red:
		# 魔王关 / About death：界面主色从蓝切换为红（特效颜色保持 BOSS_RED 原值不动）
		hud_combo.add_theme_color_override("font_color", BOSS_RED)
		pause_btn.add_theme_color_override("icon_hover_color", BOSS_RED)
		mute_btn.add_theme_color_override("font_hover_color", BOSS_RED)
		top_line.color = Color("#3B1E24", 0.9)
		_style_red_button(pause_btn, false)
		_style_red_button(mute_btn, false)
	hud_combo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud_combo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_combo_label = UIKit.label(combo_box, Loc.t("hud.combo"), 13, UIKit.DIM, HORIZONTAL_ALIGNMENT_CENTER)
	hud_combo_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud_combo_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_auto_label = UIKit.label(combo_box, Loc.t("hud.auto_play"), 11, UIKit.GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	hud_auto_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud_auto_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_bpm_label = UIKit.label(combo_box, "BPM %d" % int(round(base_bpm)), 10, UIKit.DIM, HORIZONTAL_ALIGNMENT_CENTER)
	hud_bpm_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud_bpm_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_bpm_label.visible = not bpm_changes.is_empty()
	# 初始状态：还没产生连击，数字与 COMBO 都不显示；AUTO PLAY 按当前模式
	hud_combo.text = "0"
	hud_combo.modulate.a = 0.0
	hud_combo_label.modulate.a = 0.0
	hud_auto_label.visible = autoplay

## 红黑按钮：只给魔王关 / About death 游玩界面局部换皮用，不改 UIKit 全局色
func _style_red_button(b: Button, primary := false) -> void:
	if b == null:
		return
	var dark := Color("#150A0C")
	var line_col := Color("#3B1E24")
	if primary:
		b.add_theme_stylebox_override("normal", UIKit._sb(BOSS_RED, line_col, 0))
		b.add_theme_stylebox_override("hover", UIKit._sb(UIKit.TEXT, BOSS_RED, 0))
		b.add_theme_stylebox_override("pressed", UIKit._sb(Color("#6E1B26"), BOSS_RED, 0))
		b.add_theme_stylebox_override("focus", UIKit._sb(BOSS_RED, UIKit.TEXT, 0))
		b.add_theme_color_override("font_color", dark)
		b.add_theme_color_override("font_hover_color", dark)
		b.add_theme_color_override("font_pressed_color", UIKit.TEXT)
		b.add_theme_color_override("font_focus_color", dark)
	else:
		b.add_theme_stylebox_override("normal", UIKit._sb(dark, line_col, 0))
		b.add_theme_stylebox_override("hover", UIKit._sb(Color(BOSS_RED, 0.10), BOSS_RED, 0))
		b.add_theme_stylebox_override("pressed", UIKit._sb(BOSS_RED, BOSS_RED, 0))
		b.add_theme_stylebox_override("focus", UIKit._sb(Color("#1B0D10"), BOSS_RED, 0))
		b.add_theme_color_override("font_color", UIKit.TEXT)
		b.add_theme_color_override("font_hover_color", BOSS_RED)
		b.add_theme_color_override("font_pressed_color", dark)
		b.add_theme_color_override("font_focus_color", UIKit.TEXT)

func _mute_text() -> String:
	return Loc.t("play.muted") if bool(Game.settings.get("muted", false)) else Loc.t("play.mute")

func _toggle_mute() -> void:
	Game.toggle_mute()
	if mute_btn != null:
		mute_btn.text = _mute_text()

## 暂停图标：两条竖条（自己画，不依赖字体里有没有 ⏸ / Ⅱ）
func _pause_icon() -> Texture2D:
	var img := Image.create(22, 22, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	img.fill_rect(Rect2i(4, 3, 5, 16), Color.WHITE)
	img.fill_rect(Rect2i(13, 3, 5, 16), Color.WHITE)
	return ImageTexture.create_from_image(img)

# ---------------- 舞台 ----------------

func _stage_rect() -> Rect2:
	var vp := get_viewport_rect().size
	var w := minf(vp.x * STAGE_W_RATIO, STAGE_W_MAX)
	# 轨道面从屏幕顶部一直延伸到屏幕底部，判定线固定在 68% 高度
	return Rect2(Vector2((vp.x - w) * 0.5, 0.0), Vector2(w, vp.y))

func _build_stage() -> void:
	var rect := _stage_rect()
	stage_base_pos = rect.position
	stage = Control.new()
	stage.position = rect.position
	stage.size = rect.size
	# 不裁切：判定线以下继续向外张开的部分会超出舞台矩形，裁掉就会把板子的两个下角削成直角
	stage.clip_contents = false
	stage.draw.connect(_draw_stage)
	add_child(stage)
	var lane_w := rect.size.x / 4.0
	lane_touch.clear()
	for i in 4:
		var c := Control.new()
		c.position = Vector2(i * lane_w, 0)
		c.size = Vector2(lane_w, rect.size.y)
		c.mouse_filter = Control.MOUSE_FILTER_STOP
		var li := i
		c.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton:
				var mb := ev as InputEventMouseButton
				if mb.button_index != MOUSE_BUTTON_LEFT:
					return
				if mb.pressed:
					held[li] = true
					_press_lane(li)
				else:
					_on_lane_up(li)
		)
		stage.add_child(c)
		lane_touch.append(c)

## 窗口尺寸变化时重排舞台（避免拉伸后轨道错位）
func _layout_stage() -> void:
	var rect := _stage_rect()
	stage_base_pos = rect.position
	stage.position = rect.position
	stage.size = rect.size
	var lw := rect.size.x / 4.0
	for i in lane_touch.size():
		var c := lane_touch[i] as Control
		c.position = Vector2(i * lw, 0)
		c.size = Vector2(lw, rect.size.y)
	stage.queue_redraw()

# 游玩界面不挂操作说明文字：只有轨道面 + 左上角暂停键 + 顶部 HUD

# ---------------- 谱面特效（节奏医生式：震撼 / 闪白 / 缩放 / 黑场） ----------------

func _build_screen_fx() -> void:
	# 暗角
	vignette_layer = Control.new()
	vignette_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vignette_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette_layer.draw.connect(func() -> void:
		if vignette_left <= 0.0:
			return
		var w := vignette_layer.size.x
		var h := vignette_layer.size.y
		var steps := 14
		for i in steps:
			var a := 0.55 * vignette_strength * (1.0 - float(i) / steps) * _sustain_k(vignette_left, vignette_total)
			var th := 8.0
			vignette_layer.draw_rect(Rect2(0, i * th, w, th), Color(0, 0, 0, a * 0.4))
			vignette_layer.draw_rect(Rect2(0, h - (i + 1) * th, w, th), Color(0, 0, 0, a * 0.4))
			vignette_layer.draw_rect(Rect2(i * th, 0, th, h), Color(0, 0, 0, a * 0.4))
			vignette_layer.draw_rect(Rect2(w - (i + 1) * th, 0, th, h), Color(0, 0, 0, a * 0.4))
	)
	add_child(vignette_layer)

	# 花屏：随机横条噪点
	glitch_layer = Control.new()
	glitch_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glitch_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glitch_layer.visible = false
	glitch_layer.draw.connect(func() -> void:
		var w := glitch_layer.size.x
		var h := glitch_layer.size.y
		for i in 9:
			var y := randf() * h
			var bh := 1.0 + randf() * 10.0
			var cols := [UIKit.ACCENT, Color.WHITE, UIKit.DANGER]
			var c: Color = cols[randi() % cols.size()]
			c.a = 0.10 + randf() * 0.22 * glitch_strength
			glitch_layer.draw_rect(Rect2(randf_range(-40, 40), y, w, bh), c)
		for i in 6:
			glitch_layer.draw_line(Vector2(0, randf() * h), Vector2(w, randf() * h), Color(1, 1, 1, 0.08), 1.0)
	)
	add_child(glitch_layer)

	flash_rect = ColorRect.new()
	flash_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash_rect.color = Color(1, 1, 1, 0)
	flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(flash_rect)

	# 反色（Rhythm Doctor 的 Invert Colors）
	invert_rect = ColorRect.new()
	invert_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	invert_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	invert_rect.visible = false
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform float amount = 0.0;
uniform float gray_amount = 0.0;
uniform float chroma_amount = 0.0;
uniform float fish_amount = 0.0;
uniform float noise_amount = 0.0;

float _hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	if (noise_amount > 0.001) {
		// 信号丢失：扫描线横向错位 + 轻微滚动条
		float row = floor(uv.y * 240.0);
		float line_jump = (_hash(vec2(row, floor(TIME * 22.0))) - 0.5) * 0.014 * noise_amount;
		float roll = smoothstep(0.045, 0.0, abs(fract(uv.y - TIME * 0.17) - 0.5));
		uv.x = clamp(uv.x + line_jump + roll * 0.008 * noise_amount, 0.0, 1.0);
	}
	if (fish_amount > 0.001) {
		vec2 cc = uv - vec2(0.5);
		float k = 1.0 - fish_amount * 0.22 * dot(cc, cc) * 4.0;
		uv = clamp(0.5 + cc * k, vec2(0.0), vec2(1.0));
	}
	vec3 col;
	if (chroma_amount > 0.001) {
		vec2 d = (uv - vec2(0.5)) * chroma_amount * 0.012;
		col.r = texture(screen_tex, clamp(uv + d, vec2(0.0), vec2(1.0))).r;
		col.g = texture(screen_tex, uv).g;
		col.b = texture(screen_tex, clamp(uv - d, vec2(0.0), vec2(1.0))).b;
	} else {
		col = texture(screen_tex, uv).rgb;
	}
	col = mix(col, vec3(1.0) - col, amount);
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, vec3(lum), gray_amount);
	if (noise_amount > 0.001) {
		// 静态雪花、暗扫描线、红色偏色与横向撕裂条
		float grain = _hash(floor(uv * vec2(640.0, 360.0)) + floor(TIME * 28.0));
		float scan = step(0.5, fract(uv.y * 260.0));
		col = mix(col, vec3(lum * 0.82 + 0.04), noise_amount * 0.72);
		col += (grain - 0.5) * 0.22 * noise_amount;
		col *= 1.0 - 0.16 * noise_amount * scan;
		float tear = step(0.985, _hash(vec2(floor(uv.y * 90.0), floor(TIME * 18.0))));
		col = mix(col, vec3(0.95, 0.18, 0.22), tear * noise_amount * 0.55);
		// 右侧一截小红条，模拟录像机 "NO SIGNAL" 角标底色
		col += vec3(0.18, 0.01, 0.03) * noise_amount * smoothstep(0.0, 0.02, uv.y - 0.92);
	}
	COLOR = vec4(col, 1.0);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	invert_rect.material = mat
	add_child(invert_rect)

	black_rect = ColorRect.new()
	black_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	black_rect.color = Color(0, 0, 0, 0)
	black_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(black_rect)

# ---------------- 0.9.2 章节终局 Boss 机制 ----------------

func _build_boss_gimmicks() -> void:
	if finale_mode:
		_build_finale()
		# 串烧前半段还有普通魔王封锁轨；终局四轨只在 finale_start 后接管。
		if finale_start > 0.01 and veil_lane >= 0:
			boss_veil = BossVeil.new()
			boss_veil.configure(veil_lane, 0.0, slant, abs(hash(str(song.get("id", "boss_star")))) + 17)
			boss_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			stage.add_child(boss_veil)
			boss_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			boss_gimmick_label = UIKit.label(self, "", 13, JAM_RED, HORIZONTAL_ALIGNMENT_CENTER)
			boss_gimmick_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
			boss_gimmick_label.offset_left = 20
			boss_gimmick_label.offset_right = -20
			boss_gimmick_label.offset_top = -92
			boss_gimmick_label.offset_bottom = -58
			boss_gimmick_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			boss_gimmick_label.z_index = 60
			boss_gimmick_label.visible = false
		return
	if veil_lane >= 0:
		boss_veil = BossVeil.new()
		boss_veil.configure(veil_lane, 0.0, slant, abs(hash(str(song.get("id", "greenhouse")))) + 17)
		boss_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		# 挂在 stage 里、画在音符之后：这样它天然盖住音符，同时跟着舞台重排。
		stage.add_child(boss_veil)
		boss_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if jam_mode:
		boss_jam = BossJam.new()
		boss_jam.z_index = 20
		add_child(boss_jam)
		jam_step_timer = JAM_FIRST
	if veil_lane >= 0 or jam_mode:
		boss_gimmick_label = UIKit.label(self, "", 13, JAM_RED, HORIZONTAL_ALIGNMENT_CENTER)
		boss_gimmick_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		boss_gimmick_label.offset_left = 20
		boss_gimmick_label.offset_right = -20
		boss_gimmick_label.offset_top = -92
		boss_gimmick_label.offset_bottom = -58
		boss_gimmick_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		boss_gimmick_label.z_index = 60
		boss_gimmick_label.visible = false

func _build_finale() -> void:
	# DFJK：D、K 两轨从开头就被封；后半段 F、J 也封，四轨全交给系统演奏。
	for lane in 4:
		var veil := BossVeil.new()
		veil.configure(lane, 0.0, slant, abs(hash(str(song.get("id", "")))) + 31 + lane)
		veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		stage.add_child(veil)
		veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		finale_veils.append(veil)
		finale_veil_alpha[lane] = 0.0
	# D / K 从终局段落第一帧封死；若前面还有普通串烧段，先保持透明。
	finale_veil_alpha[0] = 0.0
	finale_veil_alpha[3] = 0.0
	if finale_start <= 0.01:
		finale_veil_alpha[0] = 1.0
		finale_veil_alpha[3] = 1.0
	finale_veils[0].set_cover(0, float(finale_veil_alpha[0]))
	finale_veils[3].set_cover(3, float(finale_veil_alpha[3]))

	boss_jam = BossJam.new()
	boss_jam.z_index = 20
	add_child(boss_jam)
	jam_mode = true
	jam_active = true
	jam_value = 0.03
	boss_jam.set_intensity(jam_value)

	finale_overlay = FinaleOverlayScript.new()
	add_child(finale_overlay)
	finale_overlay.crash_ack.connect(_on_finale_crash_ack)

	finale_tail = AudioStreamPlayer.new()
	finale_tail.name = "FinaleTail"
	finale_tail.bus = "Music"
	finale_tail.stream = _make_finale_tail()
	finale_tail.volume_db = -9.0
	add_child(finale_tail)

func _on_finale_crash_ack() -> void:
	# 先把「已看过」落盘，再退出；第二次进同一首曲才会正常结算。
	Game.story["blooming_crash_seen"] = 1
	Game.save_game()
	get_tree().quit()

## 首次通关的假报错：Windows / 桌面直接调系统原生弹窗；Android 走原生 AlertDialog。
## 原生弹窗关闭后才返回，所以这里按完「确定」就 quit，不再回结算页。
func _show_native_crash() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var android := OS.get_name() == "Android"
	var title := "乌羽世界 - 应用无响应" if android else "乌羽世界.exe - 应用程序错误"
	var body := "应用发生未知错误，已被系统终止。\n\n" if android else "0x00000000 指令引用的 0x00000000 内存。\n该内存不能为 read。\n\n"
	body += "还真是渺小又勇敢，你知道自己在做什么。"
	if not android:
		OS.alert(body, title)
		get_tree().quit()
		return
	# 安卓优先用 AndroidRuntime + JavaClassWrapper 建真正的系统 AlertDialog。
	if _show_android_native_crash(title, body):
		return
	# 老版本 / 非 AndroidRuntime 环境兜底：OS.alert，必要时用同款系统壳。
	_crash_alert_waiting = true
	_crash_alert_focus_lost = false
	var started := Time.get_ticks_msec()
	OS.alert(body, title)
	var elapsed := Time.get_ticks_msec() - started
	if elapsed > 120:
		# 系统框阻塞到用户按完「确定」才返回，直接退出。
		_crash_alert_waiting = false
		get_tree().quit()
		return
	await get_tree().create_timer(0.35).timeout
	if not _crash_alert_focus_lost:
		# 系统框没有拿到焦点（部分 4.7 安卓包），用同款系统壳保证「确定」能退出。
		_crash_alert_waiting = false
		if finale_overlay != null:
			finale_overlay.show_crash()
		return
	await get_tree().create_timer(12.0).timeout
	_crash_alert_waiting = false
	get_tree().quit()

## Android 原生 AlertDialog：按钮回调里 finish 掉 Activity，系统自己收掉游戏。
## 不依赖 OS.alert 是否阻塞，也不依赖等待焦点。
func _show_android_native_crash(title: String, body: String) -> bool:
	var jcw = Engine.get_singleton("JavaClassWrapper")
	var android_runtime = Engine.get_singleton("AndroidRuntime")
	if jcw == null or android_runtime == null:
		return false
	var activity = android_runtime.getActivity()
	if activity == null:
		return false
	var AlertBuilder = jcw.wrap("android.app.AlertDialog$Builder")
	if AlertBuilder == null:
		return false
	var builder = AlertBuilder.Builder(activity)
	if builder == null:
		return false
	builder.setTitle(title)
	builder.setMessage(body)
	builder.setCancelable(false)
	var click := AndroidCrashClick.new()
	click.activity = activity
	click.on_ok = func() -> void:
		get_tree().quit()
	var listener = jcw.create_proxy(click, ["android.content.DialogInterface$OnClickListener"])
	if listener == null:
		return false
	_android_crash_click = click
	_android_crash_listener = listener
	builder.setPositiveButton("确定", listener)
	var dialog = builder.create()
	if dialog == null:
		return false
	_android_crash_dialog = dialog
	dialog.setCanceledOnTouchOutside(false)
	dialog.show()
	return true

func _make_finale_tail() -> AudioStreamWAV:
	# 原曲结束后的 14 秒失真尾奏：低沉和弦 + 稀疏的钢琴残响 + 心跳与静电。
	var rate := 44100
	var frames := int(rate * FINALE_TAIL)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261209
	var notes := [
		[0.0, 220.0],
		[2.6, 261.63],
		[5.2, 329.63],
		[7.8, 196.0],
		[10.4, 164.81],
		[12.6, 110.0],
	]
	for i in frames:
		var t := float(i) / float(rate)
		var fade_in := clampf(t / 0.35, 0.0, 1.0)
		var fade_out := clampf((FINALE_TAIL - t) / 1.4, 0.0, 1.0)
		var env := fade_in * fade_out
		var hum := sin(TAU * 55.0 * t) * 0.22 + sin(TAU * 65.41 * t) * 0.13 + sin(TAU * 82.41 * t) * 0.08
		hum *= 0.82 + 0.18 * sin(TAU * 0.18 * t)
		var piano := 0.0
		for note in notes:
			var dt := t - float(note[0])
			if dt < 0.0 or dt > 4.0:
				continue
			var f := float(note[1])
			var a := clampf(dt / 0.015, 0.0, 1.0) * exp(-dt * 1.45)
			piano += (sin(TAU * f * dt) + 0.35 * sin(TAU * f * 2.0 * dt) + 0.16 * sin(TAU * f * 3.0 * dt)) * a * 0.09
		var beat_phase := fmod(t, 1.15)
		var beat := exp(-beat_phase * 9.0) * sin(TAU * 58.0 * t) * 0.34
		var hiss := (rng.randf() * 2.0 - 1.0) * (0.03 + 0.05 * clampf(t / FINALE_TAIL, 0.0, 1.0))
		var v := clampf((hum + piano + beat + hiss) * env, -0.95, 0.95)
		var s := int(round(v * 32767.0))
		data[i * 2] = s & 0xFF
		data[i * 2 + 1] = (s >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	return wav

func _set_gimmick_label(text: String) -> void:
	if boss_gimmick_label == null:
		return
	boss_gimmick_label.text = text
	boss_gimmick_label.visible = not text.is_empty()

func _is_veil_lane(lane: int) -> bool:
	if finale_mode:
		if now < chart_lead + finale_start:
			return veil_lane >= 0 and lane == veil_lane and veil_alpha > 0.05
		return lane >= 0 and lane < 4 and float(finale_veil_alpha[lane]) > 0.05
	return veil_lane >= 0 and lane == veil_lane and veil_alpha > 0.05

func _update_boss_gimmicks(delta: float) -> void:
	if finale_mode:
		# 串烧前五段仍走普通魔王机制；到 finale_start 才切进终局。
		if now < chart_lead + finale_start:
			if boss_veil != null:
				_update_boss_veil(delta)
			if jam_mode:
				_update_boss_jam(delta)
		else:
			_update_finale(delta)
		return
	if boss_veil != null:
		_update_boss_veil(delta)
	if jam_mode:
		_update_boss_jam(delta)

func _update_finale(delta: float) -> void:
	# 串烧前五段的普通封锁轨在这里彻底交给四轨终局。
	if boss_veil != null and veil_lane >= 0:
		boss_veil.set_cover(veil_lane, 0.0)
	var progress := clampf((now - chart_lead - finale_start) / maxf(finale_song_len, 0.01), 0.0, 1.0)
	var sealed := progress >= FINALE_SEAL_AT
	var covers := [true, sealed, sealed, true]
	for lane in 4:
		var target := 1.0 if bool(covers[lane]) else 0.0
		finale_veil_alpha[lane] = move_toward(float(finale_veil_alpha[lane]), target, delta / 0.32)
		if lane < finale_veils.size():
			finale_veils[lane].set_cover(lane, float(finale_veil_alpha[lane]))

	# 失真只增不减。后半段封满四轨后继续爬升，但不会触发 _jam_fail。
	var intensity := clampf(0.03 + progress * 0.82 + (0.10 if sealed else 0.0), 0.0, 1.0)
	jam_value = intensity
	if boss_jam != null:
		boss_jam.set_intensity(intensity)
		boss_jam.set_pulse(0.0)

	if not sealed:
		_set_gimmick_label("轨道封锁 / AUTO")
	elif finale_stage < 3:
		_set_gimmick_label("全轨封锁 / AUTO")
	else:
		_set_gimmick_label("")

	var target_stage := _finale_stage_for(progress)
	if target_stage > finale_stage:
		# 不追补中间段落：正常游玩逐段推进，测试/截图跳到后半段时只显示当前段。
		finale_stage = target_stage
		_show_finale_stage(finale_stage)
	if finale_stage >= 3:
		finale_dialog_shown = true


func _finale_stage_for(progress: float) -> int:
	if now >= chart_lead + finale_start + finale_song_len + 0.6:
		return 7
	if progress >= 0.93:
		return 6
	if progress >= 0.80:
		return 5
	if progress >= 0.62:
		return 4
	if progress >= FINALE_SEAL_AT:
		return 3
	if progress >= 0.24:
		return 2
	if progress >= 0.10:
		return 1
	if progress >= 0.01:
		return 0
	return -1


func _show_finale_stage(stage: int) -> void:
	if finale_overlay == null:
		return
	var lines: Array = []
	var hold := 6.0
	match stage:
		0:
			lines = [
				"别急着按。",
				"先让我看看，这次是谁坐在外面。",
			]
			hold = 5.0
		1:
			lines = [
				"最外两条，我收下了。",
				"中间那两条，数给我看。",
			]
			hold = 5.0
		2:
			lines = [
				"手别抖。",
				"你每按一下，田里就少一粒。",
			]
			hold = 5.0
		3:
			lines = [
				"你已经越界了，观察者。",
				"这里不是你应该凝视的地方。",
				"你以为每一次落下，都是你按的。",
				"可那只是我数穗时，指尖的影子。",
				"现在抬头。屏幕外面，也有谁在看着你。",
			]
			hold = 10.0
		4:
			lines = [
				"好了。",
				"现在把手放下。",
				"你只需要看着。",
			]
			hold = 6.0
		5:
			lines = [
				"你数过自己按了多少次吗？",
				"每一次，都有一粒穗落下。",
				"田里没有你的位置。",
			]
			hold = 7.0
		6:
			lines = [
				"十一穗。",
				"数完了。",
				"别闭眼。",
			]
			hold = 5.0
		7:
			lines = [
				"现在，轮到你来被看见了。",
				"看清楚。",
				"你越过的，从来不是这条线。",
			]
			hold = 7.0
	if not lines.is_empty():
		finale_overlay.show_dialogue(lines, hold)


func _update_boss_veil(delta: float) -> void:
	var active := veil_lane >= 0 and now >= VEIL_OPEN and now < VEIL_CLOSE
	var target := 1.0 if active else 0.0
	veil_alpha = move_toward(veil_alpha, target, delta / maxf(VEIL_FADE, 0.01))
	boss_veil.set_cover(veil_lane, veil_alpha)
	# 进入封锁前，提前 0.6 秒提示；解除后立刻收起。
	var labeled := veil_alpha > 0.02
	if labeled and not veil_was_active:
		# 玩家如果还按着这一轨，先松手；下一帧由自动演奏重新接管。
		if veil_lane >= 0:
			held[veil_lane] = false
	veil_was_active = labeled
	if labeled and boss_gimmick_label != null and boss_gimmick_label.text.is_empty():
		_set_gimmick_label("轨道封锁 / AUTO")
	elif not labeled and boss_gimmick_label != null and boss_gimmick_label.text.begins_with("轨道封锁"):
		_set_gimmick_label("")

func _update_boss_jam(delta: float) -> void:
	if not jam_active:
		jam_step_timer -= delta
		if jam_step_timer <= 0.0:
			jam_active = true
			jam_value = JAM_STEP
			jam_purge_flash = 1.0
			jam_step_timer = JAM_INTERVAL
	if not jam_active:
		return
	# 只会在「下一次恶化时刻」增长；每清一次，计时器回到下一次恶化。
	jam_step_timer -= delta
	if jam_step_timer <= 0.0:
		jam_value = minf(jam_value + JAM_STEP, 1.0)
		jam_step_timer = JAM_INTERVAL
		jam_purge_flash = 0.7
		shake_left = maxf(shake_left, 0.12)
		shake_total = maxf(shake_total, 0.12)
		shake_strength = maxf(shake_strength, 7.0)
	if jam_purge_flash > 0.0:
		jam_purge_flash = maxf(jam_purge_flash - delta * 2.8, 0.0)
	boss_jam.set_intensity(jam_value)
	boss_jam.set_pulse(jam_purge_flash)
	if boss_gimmick_label != null:
		var prefix := "轨道封锁 / AUTO  ·  " if _is_veil_lane(veil_lane) else ""
		_set_gimmick_label(prefix + "信号失真 %d%%  ·  双侧双押 / SPACE 回退 50%%" % int(round(jam_value * 100.0)))
	if jam_value >= JAM_FAIL - 0.001 and not jam_lethal:
		jam_lethal = true
		_jam_fail()

func _jam_fail() -> void:
	if state != "playing" or paused:
		return
	notes.clear()
	state = "done"
	if audio != null:
		audio.stop()
	if sp2 != null:
		sp2.stop()
	if sp_noise != null:
		sp_noise.stop()
	_set_gimmick_label("")
	if boss_jam != null:
		boss_jam.set_intensity(1.0)
		boss_jam.set_pulse(1.0)
	var layer := ColorRect.new()
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.color = Color(0.0, 0.0, 0.0, 1.0)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.z_index = 80
	add_child(layer)
	var box_center := CenterContainer.new()
	box_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box_center.z_index = 81
	box_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box_center)
	var box := UIKit.vbox(box_center, 10)
	UIKit.label(box, "SIGNAL LOST", 42, JAM_RED, HORIZONTAL_ALIGNMENT_CENTER)
	UIKit.label(box, "信号失真达到 100%，链路被强制切断。", 16, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	var back := UIKit.button(box, "重试", Vector2(220, 48), 17)
	back.z_index = 82
	back.pressed.connect(func() -> void: get_tree().reload_current_scene())

func _jam_purge() -> void:
	if finale_mode and now >= chart_lead + finale_start:
		return
	if not jam_active or jam_value <= 0.001:
		return
	jam_value = maxf(jam_value - JAM_PURGE, 0.0)
	jam_purge_flash = 1.0
	jam_step_timer = JAM_INTERVAL
	jam_hit_count += 1
	if jam_value <= 0.001:
		jam_active = false
		jam_value = 0.0
		jam_step_timer = JAM_INTERVAL
		if boss_jam != null:
			boss_jam.set_intensity(0.0)
		_set_gimmick_label("")

func _side_double_press(side: int) -> void:
	# side: -1 左，1 右，0 桌面空格（一次按下就等价于一次双押）。
	if not jam_mode or not jam_active or jam_lethal:
		return
	if side == 0:
		_jam_purge()
		return
	if side < 0:
		_left_side_at = now
	else:
		_right_side_at = now
	if absf(_left_side_at - _right_side_at) <= _side_double_window:
		_left_side_at = -999.0
		_right_side_at = -999.0
		_jam_purge()


func _trigger_fx(e: Dictionary) -> void:
	var s := float(e.get("strength", 0.5))
	var d := float(e.get("duration", 0.4))
	match str(e.get("type", "shake")):
		"shake":
			shake_left = d
			shake_total = d
			shake_strength = 12.0 * s
		"flash":
			flash_left = d
			flash_total = d
			flash_strength = 0.55 * s
		"zoom":
			zoom_left = d
			zoom_total = d
			zoom_strength = s
		"blackout":
			black_left = d
			black_total = d
			black_strength = 0.9 * s
		"rotate":
			rotate_left = d
			rotate_total = d
			rotate_strength = s
		"glitch":
			glitch_left = d
			glitch_total = d
			glitch_strength = s
		"flip":
			flip_left = d
			flip_total = d
		"vignette":
			vignette_left = d
			vignette_total = d
			vignette_strength = s
		"notify":
			_spawn_notify(str(e.get("text", "SYSTEM")), d)
		"text":
			_spawn_text(str(e.get("text", "乌羽世界")), d)
		"camera":
			cam_left = d
			cam_total = d
			cam_vec = Vector2(randf_range(-1.0, 1.0), randf_range(-0.4, 1.0)) * 60.0 * s
		"bass_drop":
			_trigger_fx({"type": "zoom", "strength": 1.0, "duration": 0.3})
			_trigger_fx({"type": "shake", "strength": 1.0, "duration": d})
		"edge":
			_boss_edge_flash(s, d)
			_trigger_fx({"type": "flash", "strength": 0.35, "duration": 0.15})
			cam_left = d
			cam_total = d
			cam_vec = Vector2(0.0, 70.0 * s)
		"dialogue":
			_spawn_dialogue(str(e.get("text", "……")), d)
		"window":
			window_origin = DisplayServer.window_get_position()
			window_jittering = true
			window_left = d
			window_total = d
		"invert":
			invert_left = d
			invert_total = d
			invert_rect.visible = true
		"chromatic":
			chroma_left = d
			chroma_total = d
			chroma_strength = s
			invert_rect.visible = true
		"grayscale":
			gray_left = d
			gray_total = d
			gray_strength = s
			invert_rect.visible = true
		"fisheye":
			fish_left = d
			fish_total = d
			fish_strength = s
			invert_rect.visible = true
		"no_signal":
			noise_left = d
			noise_total = d
			noise_strength = s
			invert_rect.visible = true
			_spawn_no_signal(str(e.get("text", "NO SIGNAL")), d)

## 假通知（节奏医生的“通知刷屏”）：duration 支持持续显示
func _spawn_notify(text: String, dur := 1.4) -> void:
	for i in 3:
		var card := ColorRect.new()
		card.color = UIKit.PANEL
		card.size = Vector2(280, 54)
		card.position = Vector2(get_viewport_rect().size.x - 320, 92 + i * 62)
		add_child(card)
		var l := UIKit.label(card, text, 13, UIKit.TEXT)
		l.position = Vector2(12, 14)
		var l2 := UIKit.tag(card, "NOTIFICATION", 9, UIKit.ACCENT)
		l2.position = Vector2(12, 34)
		card.modulate.a = 0.0
		var hold_t := maxf(dur - 0.35 - 0.1 * i, 0.12)
		var tw := create_tween()
		tw.tween_property(card, "modulate:a", 1.0, 0.10)
		tw.tween_interval(hold_t)
		tw.tween_property(card, "modulate:a", 0.25, 0.25)
		tw.tween_callback(card.queue_free)

## 屏幕大字：duration 支持长驻
func _spawn_text(text: String, dur := 1.0) -> void:
	var l := UIKit.label(self, text, 42, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	l.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	l.offset_top = 120
	l.offset_bottom = 190
	l.modulate.a = 0.0
	var hold_t := maxf(dur - 0.47, 0.05)
	var tw := create_tween()
	tw.tween_property(l, "modulate:a", 1.0, 0.12)
	tw.tween_interval(hold_t)
	tw.tween_property(l, "modulate:a", 0.0, 0.35)
	tw.tween_callback(l.queue_free)

## 持续型 NO SIGNAL 叠字：整段信号丢失期间一直挂在画面上
func _spawn_no_signal(text: String, dur: float) -> void:
	var box := Control.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.modulate.a = 0.0
	add_child(box)
	var l := UIKit.label(box, text, 34, Color(0.96, 0.94, 0.94, 0.95), HORIZONTAL_ALIGNMENT_CENTER)
	l.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	l.offset_top = 112
	l.offset_bottom = 164
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 6)
	var sub := UIKit.tag(box, "SIGNAL LOST // 信号中断", 11, Color(0.92, 0.26, 0.30, 0.92))
	sub.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	sub.offset_top = 164
	sub.offset_bottom = 184
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# 轻微闪烁感，但始终保持可见
	var tw := create_tween()
	tw.tween_property(box, "modulate:a", 1.0, 0.12)
	tw.tween_callback(func() -> void:
		if not is_instance_valid(box):
			return
		var flick := box.create_tween().set_loops()
		flick.tween_property(l, "modulate:a", 0.70, 0.07)
		flick.tween_property(l, "modulate:a", 0.98, 0.10)
	)
	var end_t := maxf(dur - 0.42, 0.20)
	get_tree().create_timer(end_t).timeout.connect(func() -> void:
		if not is_instance_valid(box):
			return
		var out := box.create_tween()
		out.tween_property(box, "modulate:a", 0.0, 0.30)
		out.tween_callback(box.queue_free)
	)

## 对话框：血日关放到屏幕上方（不挡判定线），其它关卡仍在底部
func _spawn_dialogue(text: String, dur: float) -> void:
	var panel := ColorRect.new()
	panel.color = Color(UIKit.PANEL) if not boss_red else Color("#150A0C")
	panel.size = Vector2(minf(760.0, get_viewport_rect().size.x - 160.0), 92.0)
	var vh := get_viewport_rect().size.y
	# 血日关：放到判定线以下（谱面已经过去了的那块空地），不挡落下来的音符
	var dy := minf(vh * LINE_RATIO + 34.0, vh - 116.0) if boss_hp else vh - 190.0
	panel.position = Vector2((get_viewport_rect().size.x - panel.size.x) * 0.5, dy)
	add_child(panel)
	var tag_col := BOSS_RED if boss_red else UIKit.ACCENT
	UIKit.tag(panel, "DIALOGUE", 10, tag_col).position = Vector2(24, 10)
	if boss_red:
		var edge_line := ColorRect.new()
		edge_line.color = Color(BOSS_RED, 0.55)
		edge_line.size = Vector2(panel.size.x, 2.0)
		panel.add_child(edge_line)
	var l := UIKit.label(panel, text, 18, UIKit.TEXT)
	l.position = Vector2(24, 30)
	panel.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(panel, "modulate:a", 1.0, 0.12)
	tw.tween_interval(maxf(dur, 0.5))
	tw.tween_property(panel, "modulate:a", 0.0, 0.3)
	tw.tween_callback(panel.queue_free)

## 节拍脉冲：0 在拍点、随后指数回落。
## 用谱面自带的 BPM 直接算相位，而不是再做一次音频分析——判定本来就以 BPM/offset 为准，
## 所以轨道点头和判定的拍点是同一套时间基准，不会越跳越飘。
## 每 4 拍（强拍）给满值，其余拍弱一点，律动才有轻重。
func _beat_pulse() -> float:
	var bpm := maxf(base_bpm, 30.0)
	var bl := 60.0 / bpm
	var ph := fmod(maxf(now, 0.0), bl)
	var k := exp(-ph * (11.0 / maxf(bl, 0.05)))
	var bi := int(floor(maxf(now, 0.0) / bl)) % 4
	return clampf(k * (1.0 if bi == 0 else 0.78), 0.0, 1.0)


## 命中冲拳：perfect 满、good 六成；miss 不触发（落空本来就该是"空"，不该有回弹奖励）
## 顺带点亮该轨（lane_flash），让玩家一眼知道打中了哪一条
func _field_punch(grade: String, lane: int = -1) -> void:
	if lane >= 0 and lane < lane_flash.size():
		lane_flash[lane] = 1.0
		lane_ring_t[lane] = 0.0
	if field_motion <= 0.001:
		return
	field_punch = minf(1.0, field_punch + (1.0 if grade == "perfect" else 0.6))


## 漏击反馈：该轨压出一道暗痕，整块板同时往下沉一下。
## 和命中相反——命中往上弹，漏击往下塌，不看数字也知道这下手滑了。
func _field_miss(lane: int) -> void:
	if lane >= 0 and lane < lane_miss.size():
		lane_miss[lane] = 1.0
	field_dip = minf(1.0, field_dip + 0.5)


## 持续型特效的强度曲线：前 85% 保持满强度，最后 15% 收掉
## （闪白这类瞬间型特效仍走线性衰减，见 _update_screen_fx）
func _sustain_k(left: float, total: float) -> float:
	return clampf((left / maxf(total, 0.001)) / 0.15, 0.0, 1.0)

func _update_screen_fx(delta: float) -> void:
	while effect_cursor < effects.size() and now + 0.0001 >= float(effects[effect_cursor]["t"]) + offset:
		_trigger_fx(effects[effect_cursor])
		effect_cursor += 1

	# 震动（整屏位移）
	if shake_left > 0.0:
		shake_left = maxf(shake_left - delta, 0.0)
		var k := _sustain_k(shake_left, shake_total)
		position = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * shake_strength * k
	elif position != Vector2.ZERO:
		position = Vector2.ZERO

	# 闪白
	if flash_left > 0.0:
		flash_left = maxf(flash_left - delta, 0.0)
		flash_rect.color = Color(1, 1, 1, flash_strength * (flash_left / maxf(flash_total, 0.001)))
	else:
		flash_rect.color = Color(1, 1, 1, 0)

	# 旋转 + 缩放 + 翻转（统一作用在轨道板上）
	if rotate_left > 0.0:
		rotate_left = maxf(rotate_left - delta, 0.0)
		pivot_offset = size * 0.5
		rotation = deg_to_rad(4.0 * rotate_strength * _sustain_k(rotate_left, rotate_total))
	elif rotation != 0.0:
		rotation = 0.0
	if zoom_left > 0.0:
		zoom_left = maxf(zoom_left - delta, 0.0)
	if flip_left > 0.0:
		flip_left = maxf(flip_left - delta, 0.0)
	# ── 轨道律动 ──
	# 三个通道叠在轨道板上，轨道内部几何、判定与触控矩形都不动：
	# ① kick：低频一砸，轨道整体往下沉几像素（"跟着鼓点头"）
	# ② punch：命中瞬间整块板收一下再弹回（冲拳），perfect 满、good 六成
	# ③ sway：每次砸到重音就翻一次方向，左右各摆零点几度
	field_punch = maxf(field_punch - delta * 7.0, 0.0)
	for _i in lane_flash.size():
		lane_flash[_i] = maxf(float(lane_flash[_i]) - delta * 5.5, 0.0)
	# 漏击的暗痕回得慢一些：命中的光要“啪”地一下，漏掉的坑要留一口气，攒起来才有压力
	for _i in lane_miss.size():
		lane_miss[_i] = maxf(float(lane_miss[_i]) - delta * 3.2, 0.0)
	field_dip = maxf(field_dip - delta * 6.0, 0.0)
	# 命中特效的存活计时：只增不减，超时后停在 9 秒（绘制侧当"已完成"处理）。
	# 这样连打同一轨时计时器会被重新归零，环永远从最小处重新张开，不会叠成一坨。
	for _i in lane_ring_t.size():
		lane_ring_t[_i] = minf(float(lane_ring_t[_i]) + delta, 9.0)
	var bp := _beat_pulse()
	var kick_target := clampf(bp * 1.7, 0.0, 1.0) if field_motion > 0.001 else 0.0
	field_kick = lerpf(field_kick, kick_target, clampf(delta * 16.0, 0.0, 1.0))
	if field_motion > 0.001:
		_sway_cd = maxf(_sway_cd - delta, 0.0)
		if bp > 0.30 and _sway_cd <= 0.0:
			field_sway_dir = -field_sway_dir
			_sway_cd = 0.30
		var sway_target := field_sway_dir * (0.30 + clampf(bp * 1.2, 0.0, 1.0) * 0.70)
		field_sway = lerpf(field_sway, sway_target, clampf(delta * 7.0, 0.0, 1.0))
	else:
		field_sway = lerpf(field_sway, 0.0, clampf(delta * 9.0, 0.0, 1.0))

	# 轨道自由扭动：两条低频正弦叠加，再被重音摆向推一把。
	# 两个频率不同（0.31 与 0.117）所以不会形成明显的循环感，听着像板子在随呼吸晃。
	if field_motion > 0.001:
		var shear_src := 0.50 * sin(now * 0.31) + 0.32 * sin(now * 0.117 + 1.7) + 0.55 * field_sway
		_shear_t = lerpf(_shear_t, shear_src, clampf(delta * 2.6, 0.0, 1.0))
		_shear_now = clampf(_shear_t * BOARD_SHEAR * field_motion, -0.11, 0.11)
	else:
		_shear_t = lerpf(_shear_t, 0.0, clampf(delta * 4.0, 0.0, 1.0))
		_shear_now = _shear_t * BOARD_SHEAR

	if stage != null:
		stage.pivot_offset = stage.size * 0.5
		var zk := _sustain_k(zoom_left, zoom_total) if zoom_left > 0.0 else 0.0
		var mot := field_motion
		var punch := field_punch * 0.022 * mot
		var sx := 1.0 + 0.10 * zoom_strength * zk + punch
		var sy := (1.0 + 0.10 * zoom_strength * zk + punch * 0.55) * (-1.0 if flip_left > 0.0 else 1.0)
		stage.scale = Vector2(sx, sy)
		stage.rotation = deg_to_rad(field_sway * 1.05 * mot)

	# 镜头平移 + 律动位移：先算总偏移再一次性赋值，免得两段互相覆盖
	var off := Vector2.ZERO
	if cam_left > 0.0:
		cam_left = maxf(cam_left - delta, 0.0)
		off += cam_vec * _sustain_k(cam_left, cam_total)
	off.y += (field_kick * 12.0 + field_punch * 3.5 + field_dip * 7.0) * field_motion
	off.x += field_sway * 2.4 * field_motion
	if stage != null and stage.position != stage_base_pos + off:
		stage.position = stage_base_pos + off

	# 黑场
	if black_left > 0.0:
		black_left = maxf(black_left - delta, 0.0)
		black_rect.color = Color(0, 0, 0, black_strength * _sustain_k(black_left, black_total))
	else:
		black_rect.color = Color(0, 0, 0, 0)

	# 花屏
	if glitch_left > 0.0:
		glitch_left = maxf(glitch_left - delta, 0.0)
		glitch_layer.visible = true
		glitch_layer.queue_redraw()
	elif glitch_layer.visible:
		glitch_layer.visible = false

	# 暗角
	if vignette_left > 0.0:
		vignette_left = maxf(vignette_left - delta, 0.0)
		vignette_layer.queue_redraw()

	# 反色 / 色差 / 去色 / 鱼眼（共用同一张全屏后处理层）
	if invert_left > 0.0:
		invert_left = maxf(invert_left - delta, 0.0)
	if chroma_left > 0.0:
		chroma_left = maxf(chroma_left - delta, 0.0)
	if gray_left > 0.0:
		gray_left = maxf(gray_left - delta, 0.0)
	if fish_left > 0.0:
		fish_left = maxf(fish_left - delta, 0.0)
	if noise_left > 0.0:
		noise_left = maxf(noise_left - delta, 0.0)
	if invert_left > 0.0 or chroma_left > 0.0 or gray_left > 0.0 or fish_left > 0.0 or noise_left > 0.0:
		invert_rect.visible = true
		var m := invert_rect.material as ShaderMaterial
		if m != null:
			m.set_shader_parameter("amount", clampf(_sustain_k(invert_left, invert_total) * 1.2, 0.0, 1.0))
			m.set_shader_parameter("chroma_amount", clampf(_sustain_k(chroma_left, chroma_total) * 1.4 * chroma_strength, 0.0, 1.0))
			m.set_shader_parameter("gray_amount", clampf(_sustain_k(gray_left, gray_total) * 1.4 * gray_strength, 0.0, 1.0))
			m.set_shader_parameter("fish_amount", clampf(_sustain_k(fish_left, fish_total) * 1.4 * fish_strength, 0.0, 1.0))
			m.set_shader_parameter("noise_amount", clampf(_sustain_k(noise_left, noise_total) * 1.4 * noise_strength, 0.0, 1.0))
	elif invert_rect.visible:
		invert_rect.visible = false

	# 窗口抖动（Window Dance）
	if window_left > 0.0:
		window_left = maxf(window_left - delta, 0.0)
		var amp := 16.0 * _sustain_k(window_left, window_total)
		DisplayServer.window_set_position(window_origin + Vector2i(int(randf_range(-amp, amp)), int(randf_range(-amp, amp))))
	elif window_jittering:
		DisplayServer.window_set_position(window_origin)
		window_jittering = false

# ---------------- 音频 / 打击音 ----------------

func _setup_sfx() -> void:
	var style := str(Game.settings.get("sfx_style", "wood"))
	var dir := "res://assets/sfx/%s/" % style
	sfx_perfect = _load_sfx(dir + "hit_perfect.wav")
	if sfx_perfect == null:
		dir = "res://assets/sfx/"
		sfx_perfect = _load_sfx(dir + "hit_perfect.wav")
	sfx_good = _load_sfx(dir + "hit_good.wav")
	sfx_miss = _load_sfx(dir + "hit_miss.wav")
	for i in 8:
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		sfx_players.append(p)

func _load_sfx(path: String) -> AudioStream:
	# 导出包内只有 .import 重映射，不能再用 FileAccess 判断源文件
	return ChartLoader.load_audio_file(path)

func _play_sfx(kind: String, lane := 0) -> void:
	if not bool(Game.settings.get("hit_sound", true)):
		return
	var st: AudioStream = null
	match kind:
		"perfect":
			st = sfx_perfect
		"good":
			st = sfx_good
		"miss":
			st = sfx_miss
	if st == null:
		return
	var vol := clampf(float(Game.settings.get("hit_volume", 0.7)), 0.0, 1.0)
	var target: AudioStreamPlayer = null
	for p in sfx_players:
		if not p.playing:
			target = p
			break
	if target == null and not sfx_players.is_empty():
		target = sfx_players[0]
	if target == null:
		return
	target.stream = st
	# 四轨微调音高，避免连续命中听起来像机关枪
	var pitches := [1.0, 1.035, 0.975, 1.055]
	target.pitch_scale = float(pitches[clampi(lane, 0, 3)])
	target.volume_db = linear_to_db(maxf(vol, 0.001))
	if kind == "miss":
		target.volume_db -= 9.0
		target.pitch_scale = 1.0
	target.play()

# ---------------- 流程 ----------------

## 整份谱面整体后移：音符、长条尾部、特效一起挪（长度/相对关系不变），
## 这样第一颗音符是从屏幕顶部正常落下来的，而不是一开局就出现在中间
func _shift_chart(lead: float) -> void:
	if lead <= 0.0:
		return
	for n in notes:
		var d: Dictionary = n
		d["t"] = float(d["t"]) + lead
		if d.has("end"):
			d["end"] = float(d["end"]) + lead
	for e in effects:
		var ed: Dictionary = e
		ed["t"] = float(ed["t"]) + lead
	for he in hp_events:
		var hd: Dictionary = he
		hd["t"] = float(hd["t"]) + lead
	for bc in bpm_changes:
		var bd: Dictionary = bc
		bd["t"] = float(bd["t"]) + lead

## 变 BPM：按谱面时间取当前 BPM；没有 bpm_changes 时一直使用歌曲 BPM。
func _update_bpm() -> void:
	var b := base_bpm
	for c in bpm_changes:
		if now >= float(c.get("t", 0.0)):
			b = float(c.get("bpm", b))
		else:
			break
	cur_bpm = b
	if hud_bpm_label != null and hud_bpm_label.visible:
		hud_bpm_label.text = "BPM %d" % int(round(cur_bpm))

func _bpm_travel_scale() -> float:
	if bpm_changes.is_empty():
		return 1.0
	# BPM 越高，同样的绝对时间对应的可视下落越快；上限避免瞬间穿屏。
	return clampf(base_bpm / maxf(cur_bpm, 20.0), 0.55, 2.0)

## HUD 与进场卡共用的谱面信息一行
func _meta_text() -> String:
	var lv := ""
	var diffs: Dictionary = song.get("difficulties", {})
	if diffs.has(diff) and diffs[diff] is Dictionary and (diffs[diff] as Dictionary).has("level"):
		lv = str(" Lv.", int(float((diffs[diff] as Dictionary)["level"])))
	return str(
		diff.to_upper(), lv, " · BPM ", int(round(cur_bpm)),
		" · ", notes.size(), " ", Loc.t("play.notes"), " · ±",
		int(windows.get("perfect_ms", 45)), "/", int(windows.get("good_ms", 100)), "ms",
		" · x", "%.1f" % speed,
	)

## 魔王开场：黑场 / 红块覆盖层从满到淡出，先露出红轨，再让谱面正常落下。
## 假魔王用曲绘方块铺满后再缩小消失；真魔王只做黑屏淡出，避免二次惊吓。
func _begin_boss_reveal() -> void:
	_begin_play()
	boss_curtain = Control.new()
	boss_curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	boss_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_curtain.z_index = 20
	add_child(boss_curtain)
	var black := ColorRect.new()
	black.color = Color(0, 0, 0, 1)
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_curtain.add_child(black)
	if fake_boss:
		var cor := BossCorruption.new()
		cor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		cor.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cor.animated = true
		cor.configure(abs(hash(str(song.get("id", "")) + "_play_curtain")), BossCorruption.Mode.COVER, 2.8)
		cor.fill_screen(150, 0.16, 0.9)
		boss_curtain.add_child(cor)
		cor.pivot_offset = get_viewport_rect().size * 0.5
		boss_miss_label = UIKit.label(self, "MISS 0/%d" % FAKE_MISS_CAP, 16, BOSS_RED, HORIZONTAL_ALIGNMENT_CENTER)
		boss_miss_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		boss_miss_label.offset_top = -40
		boss_miss_label.offset_bottom = -12
		boss_miss_label.z_index = 22
		boss_miss_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := create_tween()
	if fake_boss:
		# 黑底先退，曲绘方块从满屏整体收缩、淡掉，红轨从方块缝里露出来。
		tw.tween_interval(0.10)
		tw.tween_property(black, "color:a", 0.0, 0.35)
		tw.parallel().tween_property(boss_curtain.get_child(1), "scale", Vector2(0.06, 0.06), 0.95).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(boss_curtain.get_child(1), "modulate:a", 0.0, 0.95)
		tw.tween_interval(0.12)
	else:
		tw.tween_interval(0.22)
		tw.tween_property(boss_curtain, "modulate:a", 0.0, 0.9)
	tw.tween_callback(func() -> void:
		if is_instance_valid(boss_curtain):
			boss_curtain.queue_free()
			boss_curtain = null
	)

func _update_fake_hud() -> void:
	if boss_miss_label == null:
		return
	boss_miss_label.text = "MISS %d/%d" % [mini(int(counts.get("miss", 0)), FAKE_MISS_CAP), FAKE_MISS_CAP]


## 进场：黑屏 + 谱面信息 → 逐渐退出黑屏（淡出开始时倒计时就已经在走，不额外多等）
func _begin_intro() -> void:
	state = "intro"
	intro_t = 0.0
	_setup_audio()
	intro_layer = Control.new()
	intro_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	intro_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(intro_layer)
	var black := ColorRect.new()
	black.color = UIKit.BG
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	intro_layer.add_child(black)
	# 隐藏关：进场不是普通黑底文字卡，而是整屏乱码方块铺满后转场
	if boss_hp:
		var field := BossCorruption.new()
		field.configure(20261206, BossCorruption.Mode.COVER, 1.4)
		field.animated = true
		field.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		field.mouse_filter = Control.MOUSE_FILTER_IGNORE
		intro_layer.add_child(field)
		field.fill_screen(264, 0.10, 0.52)
		return
	var cb := CenterContainer.new()
	cb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	intro_layer.add_child(cb)
	var box := UIKit.vbox(cb, 10)
	UIKit.tag(box, "TRACK / 谱面", 11, UIKit.ACCENT).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIKit.label(box, str(song.get("title", "未命名")), 46, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	UIKit.label(box, _meta_text(), 16, UIKit.DIM, HORIZONTAL_ALIGNMENT_CENTER)
	var artist := str(song.get("artist", ""))
	if artist != "":
		UIKit.label(box, artist, 14, UIKit.DIM, HORIZONTAL_ALIGNMENT_CENTER)
	UIKit.hairline(box, Color(UIKit.LINE, 0.9))
	UIKit.label(box, "准备开始", 13, UIKit.DIM, HORIZONTAL_ALIGNMENT_CENTER)

func _tick_intro(dt: float) -> void:
	if intro_layer == null:
		return
	intro_t += dt
	if intro_t >= INTRO_HOLD and state == "intro":
		_begin_play()
	if intro_t < INTRO_HOLD:
		return
	var p := clampf((intro_t - INTRO_HOLD) / INTRO_FADE, 0.0, 1.0)
	intro_layer.modulate = Color(1, 1, 1, 1.0 - p)
	if p >= 1.0:
		intro_layer.queue_free()
		intro_layer = null

## 退场：整屏模糊（缩图再放大的一次性 CPU 模糊）逐渐盖住画面，到位后切结算
func _begin_outro() -> void:
	if outro_layer != null:
		return
	outro_t = 0.0
	outro_blur = 0.0
	outro_done = false
	outro_layer = TextureRect.new()
	outro_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	outro_layer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	outro_layer.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	outro_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shot := _capture_image()
	if shot != null:
		var tex := ImageTexture.create_from_image(_blur_image(shot))
		outro_layer.texture = tex
		Game.result_bg = tex        # 结算背景直接用这张糊图，不用再抓一次
	outro_layer.modulate = Color(1, 1, 1, 0.0)
	add_child(outro_layer)

func _tick_outro(dt: float) -> void:
	if outro_layer == null:
		return
	outro_t += dt
	outro_blur = clampf(outro_t / OUTRO_BLUR_T, 0.0, 1.0)
	outro_layer.modulate = Color(1, 1, 1, outro_blur)
	if outro_t >= OUTRO_BLUR_T + OUTRO_HOLD_T:
		outro_done = true

## 便宜的"高斯感"模糊：逐次减半缩到 1/8（每次只降 2 倍，斜线不会被采成台阶），
## 再用双线性放大回来 —— 比逐像素采样的拖影干净，也比一次性缩 8 倍平滑
func _blur_image(src: Image) -> Image:
	var img: Image = src.duplicate()
	var w := img.get_width()
	var h := img.get_height()
	var cw := w
	var ch := h
	for i in 3:
		cw = maxi(cw / 2, 2)
		ch = maxi(ch / 2, 2)
		img.resize(cw, ch, Image.INTERPOLATE_CUBIC)
	img.resize(w, h, Image.INTERPOLATE_CUBIC)
	return img

## 抓一帧画面（无头模式没有可读的帧缓冲，直接返回 null 给自检用）
func _capture_image() -> Image:
	if DisplayServer.get_name() == "headless":
		return null
	var vt := get_viewport().get_texture()
	if vt == null:
		return null
	var img := vt.get_image()
	if img == null or img.is_empty():
		return null
	return img

## 音频播放器一开始就建好（进场黑屏期间就能把音频读进内存），倒计时只是开始用
func _setup_audio() -> void:
	if audio != null:
		return
	audio = AudioStreamPlayer.new()
	audio.name = "SongAudio"
	Game.ensure_analyzer_bus("Music")
	audio.bus = "Music"
	add_child(audio)
	if bg_terrain != null:
		bg_terrain.analyzer = Game.analyzer_instance("Music")
	var st := ChartLoader.load_audio(song)
	if st != null:
		audio.stream = st
	audio.volume_db = -6.0
	audio.finished.connect(_on_audio_finished)
	if splice:
		_build_splice_players()
	Game.apply_audio()

## 拼接关的另外两轨：B 曲 + 白噪音（跟 A 曲同一条总线，音量对齐）
func _build_splice_players() -> void:
	var dir := str(song.get("dir", ""))
	var bpath := dir.path_join(str(song.get("audio2", "")))
	sp2 = AudioStreamPlayer.new()
	sp2.name = "SongAudioB"
	sp2.bus = "Music"
	add_child(sp2)
	sp2.stream = ChartLoader.load_audio_file(bpath)
	sp2.volume_db = -6.0
	sp2.finished.connect(func() -> void: _check_finish(true))

	sp_noise = AudioStreamPlayer.new()
	sp_noise.name = "SpliceNoise"
	sp_noise.bus = "Music"
	add_child(sp_noise)
	sp_noise.stream = _make_noise_stream()
	sp_noise.volume_db = -7.0

## 2 秒循环的白噪音：低通一点，别做成扎耳朵的电流声
func _make_noise_stream() -> AudioStreamWAV:
	var rate := 44100
	var frames := rate * 2
	var data := PackedByteArray()
	data.resize(frames * 4)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261205
	var prev := 0.0
	for i in frames:
		var v := rng.randf_range(-1.0, 1.0) * 0.30 + prev * 0.52
		prev = v
		var s := int(clampf(v, -1.0, 1.0) * 32000.0)
		for c in 2:
			var o := (i * 2 + c) * 2
			data[o] = s & 0xFF
			data[o + 1] = (s >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = true
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = frames
	return wav

func _on_audio_finished() -> void:
	# 拼接关的 A 曲放完不代表通关，交给 _tick_splice 接白噪
	if splice and _splice_phase == "a":
		return
	if finale_mode:
		if finale_tail != null and not finale_tail.playing:
			finale_tail.play()
		return
	_check_finish(true)

func _process(delta: float) -> void:
	if paused:
		return
	if intro_layer != null:
		_tick_intro(delta)
	if state == "playing":
		now = _song_time()
		_update_bpm()
		if splice:
			_tick_splice()
			_apply_splice_gain()
		# 开场留白走完才真正放音频（谱面时钟从 0 就在走了，音符从顶部落下来）
		_tick_autoplay()
		if not audio_started and not audio_missing and now >= chart_lead:
			_start_audio()
		_check_misses()
		if boss_hp and not hp_dead:
			_tick_hp_events()
			if state == "playing":
				hp = maxf(0.0, hp - hp_drain * delta)
				_boss_drain_check()
		_update_holds()
		_update_catches()
		_tick_note_trail(delta)
		_check_fake_fail()
		if state == "playing":
			_update_screen_fx(delta)
			_update_boss_gimmicks(delta)
			if stage != null:
				stage.queue_redraw()
			_check_finish(false)
	elif state == "done":
		_tick_outro(delta)
		if outro_done:
			_goto_result()

func _song_time() -> float:
	var t: float
	if splice:
		t = _splice_time()
		t = maxf(t, 0.0)
		if t < now:
			t = now
		now = t
		last_time = t
		return t
	if audio_missing or audio == null:
		t = (Time.get_ticks_msec() - start_ms) / 1000.0
	elif audio_started and audio.playing:
		# 音频 0 位置对应谱面时间 audio_offset（开场留白），所以要把留白加回来
		t = audio_offset + audio.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
	else:
		# 还没起播（开场留白中）或已经播完（最后几颗音符还要落）：走墙钟继续数
		t = (Time.get_ticks_msec() - start_ms) / 1000.0
	t = maxf(t, 0.0)
	if t < now:
		t = now
	now = t
	last_time = t
	return t

## 拼接关的谱面时钟：每段各自吃自己那轨的播放位置，中间白噪走墙钟，
## 这样三轨切换时不会因为"整段重新计时"而错开判定位
func _splice_time() -> float:
	var lat := AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
	match _splice_phase:
		"a":
			if audio != null and audio.playing:
				return chart_lead + audio.get_playback_position() + lat
			# 还没起播（开场留白）：从 0 开始数，别把 chart_lead 提前加进来
			return (Time.get_ticks_msec() - _seg_ms) / 1000.0
		"noise":
			return chart_lead + a_len + (Time.get_ticks_msec() - _seg_ms) / 1000.0
		_:
			if sp2 != null and sp2.playing:
				return b_start + sp2.get_playback_position() + lat
			return b_start + (Time.get_ticks_msec() - _seg_ms) / 1000.0

## A 曲放完切白噪，白噪走完切 B 曲；切点都按谱面时间来，不靠信号
func _tick_splice() -> void:
	# 白噪提前 0.9s 起播：和 A 的尾音叠在一起做淡入淡出
	if _splice_phase == "a" and not _noise_started and now >= chart_lead + a_len - SPLICE_XF:
		_noise_started = true
		if sp_noise != null:
			sp_noise.volume_db = -60.0
			sp_noise.play()
	if _splice_phase == "a" and now >= chart_lead + a_len:
		if audio != null:
			audio.stop()
		_splice_phase = "noise"
		_seg_ms = Time.get_ticks_msec()
	elif _splice_phase == "noise" and now >= b_start:
		if sp2 != null:
			sp2.volume_db = -60.0
			sp2.play()
		_splice_phase = "b"
		_seg_ms = Time.get_ticks_msec()
		# 白噪留 0.9s 尾巴跟 B 交叠，再收掉
		var tw := create_tween()
		tw.tween_interval(SPLICE_XF)
		tw.tween_callback(func() -> void:
			if _splice_phase == "b" and sp_noise != null:
				sp_noise.stop()
		)

## 拼接处的音量：A 尾淡出 → 白噪叠进来 → 白噪淡出、B 淡入
func _apply_splice_gain() -> void:
	if not audio_started:
		return
	var a_end := chart_lead + a_len
	if audio != null:
		var ga := clampf((a_end - now) / SPLICE_XF, 0.0, 1.0)
		audio.volume_db = _xfade_db(-6.0, ga)
	if sp_noise != null:
		var gin := clampf((now - (a_end - SPLICE_XF)) / SPLICE_XF, 0.0, 1.0)
		var gout := clampf((b_start + SPLICE_XF - now) / SPLICE_XF, 0.0, 1.0)
		sp_noise.volume_db = _xfade_db(-7.0, minf(gin, gout))
	if sp2 != null:
		var gb := clampf((now - b_start) / SPLICE_XF, 0.0, 1.0)
		sp2.volume_db = _xfade_db(-6.0, gb)

func _xfade_db(base: float, gain: float) -> float:
	if gain <= 0.0005:
		return -60.0
	return base + linear_to_db(gain)

## 进场结束（黑屏开始淡出）就直接进游玩：没有读秒，谱面时钟从 0 开始走，
## 音频等留白走完才起播 —— 这样第一颗音符是从屏幕顶部正常落下来的
func _begin_play() -> void:
	state = "playing"
	now = 0.0
	last_time = 0.0
	start_ms = Time.get_ticks_msec()
	_seg_ms = start_ms
	audio_started = false
	audio_offset = 0.0
	effect_cursor = 0
	_setup_audio()

## 音频在留白结束时才真正播放：谱面 0 秒 = 静音的前奏，音符在这段里从顶部落下来
func _start_audio() -> void:
	if audio == null or audio.stream == null:
		audio_missing = true
		return
	audio_offset = maxf(now, chart_lead)
	audio.play()
	audio.pitch_scale = play_rate
	if sp2 != null:
		sp2.pitch_scale = play_rate
	if sp_noise != null:
		sp_noise.pitch_scale = play_rate
	audio_started = true
	_splice_phase = "a"
	_noise_started = false
	_seg_ms = Time.get_ticks_msec()

# ---------------- 暂停 ----------------

func _toggle_pause() -> void:
	if paused:
		_resume()
	else:
		_pause()

## 切后台 / 失焦时自动暂停：手机端最容易被来电、通知或切应用打断。
## 只在 intro / playing 生效，已经暂停或结算后不再重复处理。
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if _crash_alert_waiting:
			_crash_alert_focus_lost = true
		if not paused and state in ["intro", "playing"]:
			_pause()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN and _crash_alert_waiting:
		_crash_alert_waiting = false
		get_tree().quit()

## 进场和游玩中都能暂停（触屏上误触也能停）；暂停时清掉触控状态，
## 免得恢复后某条轨道一直停在"按住"
func _pause() -> void:
	if paused or not (state in ["intro", "playing"]):
		return
	paused = true
	_paused_at_ms = Time.get_ticks_msec()
	for i in held.size():
		held[i] = false
	touch_lanes.clear()
	if audio != null and audio.playing:
		audio.stream_paused = true
	if sp2 != null and sp2.playing:
		sp2.stream_paused = true
	if sp_noise != null and sp_noise.playing:
		sp_noise.stream_paused = true
	if finale_tail != null and finale_tail.playing:
		finale_tail.stream_paused = true
	_build_pause_layer()

func _resume() -> void:
	paused = false
	# 暂停的这段时间要从墙钟里扣掉：留白阶段（音频还没起播）用的是墙钟，
	# 不补回来的话恢复后谱面会一下子跳过去
	if _paused_at_ms > 0:
		start_ms += maxi(0, Time.get_ticks_msec() - _paused_at_ms)
		_paused_at_ms = 0
	if audio != null:
		audio.stream_paused = false
	if sp2 != null:
		sp2.stream_paused = false
	if sp_noise != null:
		sp_noise.stream_paused = false
	if finale_tail != null:
		finale_tail.stream_paused = false
	if pause_layer != null:
		pause_layer.queue_free()
		pause_layer = null

func _build_pause_layer() -> void:
	pause_layer = Control.new()
	pause_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(pause_layer)
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.012, 0.016, 0.9) if boss_red else Color(0.008, 0.010, 0.013, 0.88)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pause_layer.add_child(dim)
	var pause_accent := BOSS_RED if boss_red else UIKit.ACCENT
	var pause_tick := Color("#3B1E24", 0.9) if boss_red else Color(UIKit.LINE, 0.9)
	UIKit.frame_ticks(pause_layer, 26, pause_tick, pause_accent)
	var center_box := CenterContainer.new()
	center_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pause_layer.add_child(center_box)
	var box := UIKit.vbox(center_box, 10)
	UIKit.tag(box, "PAUSED / 已暂停", 11, pause_accent)
	UIKit.label(box, "暂停", 44, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	var b_resume := UIKit.primary_button(box, "继续", Vector2(260, 50), 17)
	b_resume.pressed.connect(_resume)
	var b_retry := UIKit.button(box, "重试本曲", Vector2(260, 46), 15)
	b_retry.pressed.connect(func() -> void: _restart_song(false))
	UIKit.tag(box, "练习模式 · 慢速不写成绩", 11, UIKit.GOLD)
	var rate_row := UIKit.hbox(box, 8)
	var rate_btns: Array = []
	for r in [0.5, 0.75, 1.0]:
		var rb := UIKit.button(rate_row, "%.2fx" % r, Vector2(80, 38), 14)
		rb.pressed.connect(func() -> void: _set_practice_rate(float(r)))
		rate_btns.append(rb)
	pause_rate_label = UIKit.label(box, "当前 %.2fx" % play_rate, 12, UIKit.DIM, HORIZONTAL_ALIGNMENT_CENTER)
	var b_seg := UIKit.button(box, "从头重开（保留速度）", Vector2(260, 42), 14)
	b_seg.pressed.connect(func() -> void: _restart_song(true))
	var extra_btns: Array = []
	if from_editor:
		UIKit.tag(box, "试玩模式 · 编辑进度将保存在草稿中，不会丢失。", 11, UIKit.GOLD)
		var b_edit := UIKit.button(box, "返回编辑器", Vector2(260, 46), 15)
		b_edit.pressed.connect(func() -> void: _back_to_editor())
		extra_btns.append(b_edit)
	var b_quit := UIKit.button(box, "退出至选曲", Vector2(260, 46), 15)
	b_quit.pressed.connect(func() -> void: Game.goto_scene(Game.go_back_scene("res://scenes/menu.tscn")))
	if boss_red:
		_style_red_button(b_resume, true)
		_style_red_button(b_retry, false)
		_style_red_button(b_seg, false)
		_style_red_button(b_quit, false)
		for rb in rate_btns:
			_style_red_button(rb as Button, false)
		for eb in extra_btns:
			_style_red_button(eb as Button, false)

func _set_practice_rate(r: float) -> void:
	play_rate = clampf(r, 0.5, 1.0)
	practice = true
	Game.last_play["practice"] = true
	Game.last_play["practice_rate"] = play_rate
	if audio != null:
		audio.pitch_scale = play_rate
	if sp2 != null:
		sp2.pitch_scale = play_rate
	if sp_noise != null:
		sp_noise.pitch_scale = play_rate
	if pause_rate_label != null and is_instance_valid(pause_rate_label):
		pause_rate_label.text = "当前 %.2fx" % play_rate

func _restart_song(as_practice: bool) -> void:
	if as_practice:
		practice = true
	Game.last_play["practice"] = practice
	Game.last_play["practice_rate"] = play_rate
	Game.goto_scene("res://scenes/play.tscn")

## 从试玩回编辑器：编辑内容在草稿包 user://_editor_draft.karazip 里，编辑器打开时自己接上
func _back_to_editor() -> void:
	if _leaving:
		return
	_leaving = true
	if audio != null:
		audio.stop()
	Game.back_scene = "res://scenes/menu.tscn"
	Game.goto_scene("res://scenes/editor.tscn")

# ---------------- 输入 ----------------

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_toggle_pause()
		get_viewport().set_input_as_handled()
		return
	if paused or state != "playing":
		return
	# 多点触控：每根手指单独记一条轨道，可同时按多个轨道（和弦不会互相顶掉）
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		# 第 3 章：轨道两侧的空白区域是「双押清除」输入区，不是轨道。
		if st.pressed and jam_mode and stage != null and st.position.y > 80.0:
			if st.position.x < stage.position.x:
				_side_double_press(-1)
				get_viewport().set_input_as_handled()
				return
			if st.position.x >= stage.position.x + stage.size.x:
				_side_double_press(1)
				get_viewport().set_input_as_handled()
				return
		var tl := _lane_from_x(st.position.x)
		if tl >= 0:
			# 被封锁的轨道不可见，也不接受玩家输入；它由 _tick_autoplay_lane 接管。
			if _is_veil_lane(tl):
				get_viewport().set_input_as_handled()
				return
			if st.pressed:
				touch_lanes[st.index] = tl
				held[tl] = true
				_press_lane(tl)
			elif touch_lanes.has(st.index):
				var rel := int(touch_lanes[st.index])
				touch_lanes.erase(st.index)
				held[rel] = false
				_on_lane_up(rel)
			get_viewport().set_input_as_handled()
		return
	var guide_ev := event as InputEventKey
	if guide_ev != null and guide_ev.pressed and not guide_ev.echo \
			and (guide_ev.keycode == GUIDE_KEY or guide_ev.physical_keycode == GUIDE_KEY):
		show_guides = not show_guides
		if stage != null:
			stage.queue_redraw()
		return
	var e := event as InputEventKey
	if e == null or e.echo:
		return
	if e.ctrl_pressed or e.alt_pressed or e.meta_pressed:
		return
	# 桌面端：空格 = 一次双侧双押，直接清掉 50% 故障。
	if jam_mode and (e.physical_keycode == KEY_SPACE or e.keycode == KEY_SPACE):
		if e.pressed:
			_side_double_press(0)
			get_viewport().set_input_as_handled()
		return
	for lane in Game.LANE_KEYS:
		if e.physical_keycode in Game.LANE_KEYS[lane] or e.keycode in Game.LANE_KEYS[lane]:
			if _is_veil_lane(lane):
				get_viewport().set_input_as_handled()
				return
			if e.pressed:
				held[lane] = true
				_press_lane(lane)
			else:
				_on_lane_up(lane)
			get_viewport().set_input_as_handled()
			return

## 屏幕 x → 轨道（-1 = 不在轨道面上）；判定线与轨道共用一张舞台矩形
func _lane_from_x(x: float) -> int:
	if stage == null:
		return -1
	var lx := x - stage.position.x
	if lx < 0.0 or lx >= stage.size.x:
		return -1
	return clampi(int(lx / (stage.size.x / 4.0)), 0, 3)

func _lower_bound(time: float) -> int:
	var lo := 0
	var hi := notes.size()
	while lo < hi:
		var mid := (lo + hi) >> 1
		if float(notes[mid]["t"]) < time:
			lo = mid + 1
		else:
			hi = mid
	return lo

## 全自动游玩：按谱面判定时刻逐轨按下，tap / hold / catch 都走游戏自己的结算路径
func _tick_autoplay() -> void:
	if paused or state != "playing":
		return
	# 第 2 章封锁轨 / 第三章终局封锁轨：无论是否开了全自动，都由系统代打。
	if not autoplay:
		if finale_mode:
			if now < chart_lead + finale_start:
				if _is_veil_lane(veil_lane):
					_tick_autoplay_lane(veil_lane)
			else:
				for lane in 4:
					if _is_veil_lane(lane):
						_tick_autoplay_lane(lane)
		elif _is_veil_lane(veil_lane):
			_tick_autoplay_lane(veil_lane)
	if not autoplay:
		return
	var good_s := float(windows.get("good_ms", Judge.GOOD_MS)) / 1000.0
	for i in notes.size():
		var n: Dictionary = notes[i]
		if n["hit"]:
			continue
		# 禁键不能按：全自动也绕开，让它自己滑过去算放过
		if bool(n.get("forbidden", false)):
			continue
		var lane := int(n["lane"])
		var tp := str(n.get("type", "tap"))
		var jt := float(n["t"]) + offset
		if bool(n.get("holding", false)):
			held[lane] = true
			continue
		if tp == "catch":
			if now >= jt - 0.10:
				held[lane] = true
			continue
		if jt - now <= 0.010 and jt - now >= -good_s * 0.5:
			held[lane] = true
			_press_lane(lane)
			if tp != "hold":
				held[lane] = false
	for lane in 4:
		var keep := false
		for n in notes:
			if int(n["lane"]) != lane or n["hit"]:
				continue
			if bool(n.get("holding", false)):
				keep = true
				break
			if str(n.get("type", "tap")) == "catch":
				var cjt := float(n["t"]) + offset
				if now >= cjt - 0.10 and now <= cjt + 0.20:
					keep = true
					break
		if not keep:
			held[lane] = false

func _tick_autoplay_lane(lane: int) -> void:
	var good_s := float(windows.get("good_ms", Judge.GOOD_MS)) / 1000.0
	var keep := false
	for i in notes.size():
		var n: Dictionary = notes[i]
		if n["hit"] or int(n["lane"]) != lane:
			continue
		if bool(n.get("forbidden", false)):
			continue
		var tp := str(n.get("type", "tap"))
		var jt := float(n["t"]) + offset
		if bool(n.get("holding", false)):
			held[lane] = true
			keep = true
			continue
		if tp == "catch":
			if now >= jt - 0.10 and now <= jt + 0.20:
				held[lane] = true
				keep = true
			continue
		if jt - now <= 0.012 and jt - now >= -good_s * 0.5:
			held[lane] = true
			_press_lane(lane)
			if tp != "hold":
				held[lane] = false
	if not keep and not held[lane]:
		return
	if not keep:
		held[lane] = false

# ---------------- 血日关（白穗）：特殊按键 ----------------

## 谱面里带 forbidden 的音符就是「不能按」的那一类：
## 统一改成 tap（没有长条尾），落到判定线还按着不动就算放过。
func _boss_prepare() -> void:
	forbidden_total = 0
	forbidden_wrong = 0
	hp_dead = false
	for n in notes:
		if bool(n.get("forbidden", false)):
			n["type"] = "tap"
			n.erase("end")
			forbidden_total += 1
	hp = clampf(hp_start, 1.0, hp_max)
	hp_drain = hp_drain_base

## 血量增减统一入口（事件、命中、误按都走这里）
func _hp_add(v: float) -> void:
	if hp_dead or state != "playing" or is_zero_approx(v):
		return
	hp = clampf(hp + v, 0.0, hp_max)
	_refresh_hud()
	_boss_drain_check()

## 时间轴血量事件：add 加/减、set 强制到某值、drain 改流失速率、max 改上限
func _tick_hp_events() -> void:
	while hp_cursor < hp_events.size() and now >= float(hp_events[hp_cursor]["t"]):
		var ev: Dictionary = hp_events[hp_cursor]
		hp_cursor += 1
		if hp_dead:
			continue
		match str(ev["type"]):
			"add":
				hp = clampf(hp + float(ev["value"]), 0.0, hp_max)
			"set":
				hp = clampf(float(ev["value"]), 0.0, hp_max)
			"drain":
				hp_drain = maxf(float(ev["value"]), 0.0)
			"max":
				hp_max = maxf(float(ev["value"]), 1.0)
				hp = minf(hp, hp_max)
		_refresh_hud()
		_boss_drain_check()

func _boss_press_forbidden(note: Dictionary, lane: int) -> void:
	# 血日关 / 普通曲统一：误按禁键 = 误按，不进入评分正常流程
	note["hit"] = true
	note["grade"] = "forbidden"
	note["tag"] = "late"
	forbidden_wrong += 1
	combo = 0
	counts["miss"] += 1
	fx.spawn_miss(lane, now)
	_field_miss(lane)
	_play_sfx("miss", lane)
	if boss_hp:
		hp = maxf(0.0, hp - absf(hp_forb_press))
		_boss_edge_flash()
		_boss_drain_check()
	_refresh_hud()

## 误按 / 谱面事件触发的边缘红光：强度与淡出时长都可调
func _boss_edge_flash(strength := -1.0, duration := -1.0) -> void:
	var s := edge_strength if strength < 0.0 else clampf(strength, 0.02, 1.0)
	var d := edge_duration if duration < 0.0 else clampf(duration, 0.1, 8.0)
	if boss_edge == null:
		var img := Image.create(96, 96, false, Image.FORMAT_RGBA8)
		for y in 96:
			for x in 96:
				var dx := absf(float(x) - 47.5) / 47.5
				var dy := absf(float(y) - 47.5) / 47.5
				var edge := clampf((maxf(dx, dy) - 0.30) / 0.70, 0.0, 1.0)
				img.set_pixel(x, y, Color(BOSS_RED.r, BOSS_RED.g, BOSS_RED.b, pow(edge, 2.2)))
		boss_edge = TextureRect.new()
		boss_edge.texture = ImageTexture.create_from_image(img)
		boss_edge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		boss_edge.stretch_mode = TextureRect.STRETCH_SCALE
		boss_edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		boss_edge.z_index = 36
		boss_edge.modulate = Color(1, 1, 1, 0)
		add_child(boss_edge)
		boss_edge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	boss_edge.modulate.a = s
	if boss_edge_tween != null and boss_edge_tween.is_valid():
		boss_edge_tween.kill()
	boss_edge_tween = create_tween()
	boss_edge_tween.tween_property(boss_edge, "modulate:a", 0.0, d).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)

func _boss_drain_check() -> void:
	if hp_dead or state != "playing":
		return
	if hp <= 0.0:
		hp = 0.0
		_boss_dead()

func _boss_dead() -> void:
	hp_dead = true
	state = "dead"
	for i in held.size():
		held[i] = false
	touch_lanes.clear()
	if audio != null:
		audio.stop()
	var layer := ColorRect.new()
	layer.color = Color(0, 0, 0, 0.88)
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.z_index = 40
	add_child(layer)
	var center_box := CenterContainer.new()
	center_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(center_box)
	var v := UIKit.vbox(center_box, 16)
	UIKit.label(v, "血 尽", 64, BOSS_RED, HORIZONTAL_ALIGNMENT_CENTER)
	UIKit.label(v, "误按 %d 次 · 血条已归零" % forbidden_wrong, 18, Color(1, 1, 1, 0.72), HORIZONTAL_ALIGNMENT_CENTER)
	var b1 := UIKit.button(v, "重新开始", Vector2(220, 54), 18)
	b1.pressed.connect(func() -> void: _restart_song(false))
	var bp := UIKit.button(v, "练习重开（0.75x）", Vector2(220, 54), 16)
	bp.pressed.connect(func() -> void:
		play_rate = 0.75 if not practice else play_rate
		_restart_song(true)
	)
	var b2 := UIKit.button(v, "返回选曲", Vector2(220, 54), 18)
	b2.pressed.connect(func() -> void: Game.goto_scene("res://scenes/menu.tscn"))

func _press_lane(lane: int) -> void:
	if paused or state != "playing" or fx == null:
		return
	var good_s := float(windows.get("good_ms", Judge.GOOD_MS)) / 1000.0
	# 注意：谱面时间 t 与判定时刻差一个 offset，搜索区间要整体平移
	var lo := _lower_bound(now - good_s - offset)
	var hi := _lower_bound(now + good_s - offset + 0.0001)
	var best := -1
	var best_abs := INF
	var best_t := INF
	for i in range(lo, mini(hi, notes.size())):
		var n: Dictionary = notes[i]
		if n["hit"] or bool(n.get("holding", false)) or int(n["lane"]) != lane:
			continue
		# 黄键只检测"是否按住"，不参与点按
		if str(n.get("type", "tap")) == "catch":
			continue
		var jt := float(n["t"]) + offset
		var d := absf(now - jt)
		if d < best_abs - 1e-6 or (absf(d - best_abs) <= 1e-6 and jt < best_t):
			best = i
			best_abs = d
			best_t = jt
	if best < 0:
		return
	var note: Dictionary = notes[best]
	# 禁键（不能按）：不管是不是血日关，误按都走同一套禁键误按逻辑
	if bool(note.get("forbidden", false)):
		_boss_press_forbidden(note, lane)
		return
	# 长条：按下头部，记录头部评级；尾部不判，松手容差 1s
	if str(note.get("type", "tap")) == "hold":
		var hjt := float(note["t"]) + offset
		var hres := Judge.resolve(now, hjt, windows)
		var hgrade := str(hres["grade"])
		if hgrade == "":
			return
		note["holding"] = true
		note["head_grade"] = hgrade
		fx.spawn_hit(lane, hgrade, str(hres["tag"]), now)
		_field_punch(hgrade, lane)
		_play_sfx(hgrade, lane)
		if boss_hp:
			_hp_add(float(note.get("hp", hp_hit)))
		return
	var jt := float(note["t"]) + offset
	var res := Judge.resolve(now, jt, windows)
	var grade := str(res["grade"])
	if grade == "":
		return
	note["hit"] = true
	note["grade"] = grade
	note["delta_ms"] = float(res["delta_ms"])
	note["tag"] = str(res["tag"])
	hits += 1
	delta_sum += float(res["delta_ms"])
	delta_abs_sum += absf(float(res["delta_ms"]))
	match grade:
		"perfect":
			counts["perfect"] += 1
			score += 100
		_:
			counts["good"] += 1
			score += 60
	if str(res["tag"]) == "early":
		early_count += 1
	elif str(res["tag"]) == "late":
		late_count += 1
	combo += 1
	max_combo = maxi(max_combo, combo)
	fx.spawn_hit(lane, grade, str(res["tag"]), now)
	_field_punch(grade, lane)
	_play_sfx(grade, lane)
	_refresh_hud()
	# 命中回血：音符可带 hp 覆盖，否则用谱面统一值
	if boss_hp:
		_hp_add(float(note.get("hp", hp_hit)))

func _check_misses() -> void:
	var good_s := float(windows.get("good_ms", Judge.GOOD_MS)) / 1000.0
	while miss_cursor < notes.size():
		var n: Dictionary = notes[miss_cursor]
		if n["hit"]:
			miss_cursor += 1
			continue
		# 正在按住的长条不参与 Miss 扫描，等它自己结算
		if bool(n.get("holding", false)):
			break
		# 黄键由 _update_catches 结算（只检测是否按住）
		if str(n.get("type", "tap")) == "catch":
			break
		var jt := float(n["t"]) + offset
		# 禁键（不能按）滑过判定线 = 成功放过：统一记 clean，不加分不断连也不播延迟音效
		# 血日关额外扣一点血；普通曲 / 试玩不再延迟到窗口结束才补 Perfect
		if bool(n.get("forbidden", false)):
			if now - jt > good_s:
				n["hit"] = true
				n["grade"] = "clean"
				n["tag"] = "late"
				miss_cursor += 1
				if boss_hp:
					_hp_add(-absf(hp_forb_pass))
			break
		if now - jt > good_s:
			n["hit"] = true
			n["grade"] = "miss"
			n["delta_ms"] = (now - jt) * 1000.0
			n["tag"] = "late"
			counts["miss"] += 1
			combo = 0
			# 长条 / 黄键错过时不原地消失：留着画，让它顺着轨道滑进判定线
			if str(n.get("type", "tap")) in ["hold", "catch"]:
				n["dim"] = true
				n["vanish_at"] = now
			fx.spawn_miss(int(n["lane"]), now)
			_field_miss(int(n["lane"]))
			_play_sfx("miss", int(n["lane"]))
			miss_cursor += 1
			_refresh_hud()
			if boss_hp:
				_hp_add(float(n.get("hp_miss", hp_miss)))
		else:
			break

## 假魔王：只要失误数到阈值就直接假失败；这不是真结算，也不写成绩。
func _check_fake_fail() -> void:
	if not fake_boss or fake_failed or state != "playing":
		return
	if int(counts.get("miss", 0)) >= fake_fail_misses:
		_begin_fake_fail()

func _begin_fake_fail() -> void:
	fake_failed = true
	state = "fake_fail"
	for i in held.size():
		held[i] = false
	touch_lanes.clear()
	if audio != null:
		audio.stop()
	if flash_rect != null:
		flash_rect.visible = true
		flash_rect.color = Color(BOSS_RED, 0.96)
	# 黑场单独一层：红光一闪之后才开始淡入，不会被 flash 的衰减盖住。
	var fail_black := ColorRect.new()
	fail_black.color = Color(0, 0, 0, 0)
	fail_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fail_black.mouse_filter = Control.MOUSE_FILTER_STOP
	fail_black.z_index = 30
	add_child(fail_black)
	var tw := create_tween()
	tw.tween_property(flash_rect, "color", Color(BOSS_RED, 0.0), 0.20)
	tw.tween_property(fail_black, "color", Color(0, 0, 0, 1), 0.52)
	tw.tween_interval(0.32)
	tw.tween_callback(func() -> void: _launch_real_boss())

## 黑场到位后切真魔王：给 play 一个 reveal_from_black 标记，让它在黑屏里淡出。
func _launch_real_boss() -> void:
	var next: Dictionary = Game.last_play.get("next_song", {})
	var next_id := str(Game.last_play.get("next_song_id", song.get("next_song_id", "black_wings")))
	if next.is_empty():
		next = Game.find_song(next_id)
	if next.is_empty():
		push_warning("假魔王结束后找不到真魔王: " + next_id)
		return
	Game.mark_boss_intro_seen(next)
	var next_diff := str(Game.last_play.get("next_diff", diff))
	Game.last_play = {
		"song": next,
		"diff": next_diff,
		"reveal_from_black": true,
	}
	Game.goto_scene("res://scenes/play.tscn")

# ---------------- 长条 / 黄键 ----------------

## 长条：不判尾。提前 ≤1s 松手仍算过；松太早=Miss；头部评级决定结果
func _on_lane_up(lane: int) -> void:
	held[lane] = false
	if state != "playing":
		return
	for i in notes.size():
		var n: Dictionary = notes[i]
		if n["hit"] or not bool(n.get("holding", false)) or int(n["lane"]) != lane:
			continue
		var end_t := float(n.get("end", n["t"])) + offset
		if end_t - now <= 1.0:
			_complete_hold(n)
		else:
			_fail_hold(n)

func _update_holds() -> void:
	for i in notes.size():
		var n: Dictionary = notes[i]
		if n["hit"] or not bool(n.get("holding", false)):
			continue
		var lane := int(n["lane"])
		var end_t := float(n.get("end", n["t"])) + offset
		if not held[lane]:
			# 键状态不同步时按容差结算，避免长条卡死
			if end_t - now <= 1.0:
				_complete_hold(n)
			else:
				_fail_hold(n)
		elif now >= end_t - 0.02:
			_complete_hold(n)

## 黄键：不检测点按，只看经过时是否按住（"接住"）
func _update_catches() -> void:
	for i in notes.size():
		var n: Dictionary = notes[i]
		if n["hit"] or str(n.get("type", "")) != "catch":
			continue
		var lane := int(n["lane"])
		var jt := float(n["t"]) + offset
		if now < jt - 0.02:
			continue
		if held[lane]:
			n["hit"] = true
			n["grade"] = "perfect"
			catches_total += 1
			catches_ok += 1
			counts["perfect"] += 1
			score += 100
			combo += 1
			max_combo = maxi(max_combo, combo)
			hits += 1
			fx.spawn_hit(lane, "perfect", "", now)
			_field_punch("perfect", lane)
			_play_sfx("perfect", lane)
			_refresh_hud()
		elif now > jt + 0.16:
			n["hit"] = true
			n["grade"] = "miss"
			n["dim"] = true
			n["vanish_at"] = now
			catches_total += 1
			counts["miss"] += 1
			combo = 0
			fx.spawn_miss(lane, now)
			_field_miss(lane)
			_play_sfx("miss", lane)
			_refresh_hud()

func _complete_hold(n: Dictionary) -> void:
	var grade := str(n.get("head_grade", "perfect"))
	if not bool(n.get("hit", false)):
		holds_total += 1
		holds_ok += 1
	n["hit"] = true
	n["holding"] = false
	n["grade"] = grade
	match grade:
		"perfect":
			counts["perfect"] += 1
			score += 100
		_:
			counts["good"] += 1
			score += 60
	combo += 1
	max_combo = maxi(max_combo, combo)
	hits += 1
	fx.spawn_hit(int(n["lane"]), grade, "", now)
	_field_punch(grade, int(n["lane"]))
	# 长条按规则不带音效
	_refresh_hud()

func _fail_hold(n: Dictionary) -> void:
	if not bool(n.get("hit", false)):
		holds_total += 1
	n["hit"] = true
	n["holding"] = false
	n["grade"] = "miss"
	# 长条 Miss 不直接消失：变暗后继续下滑，被判定线一点点吞掉
	n["dim"] = true
	n["vanish_at"] = now
	counts["miss"] += 1
	combo = 0
	fx.spawn_miss(int(n["lane"]), now)
	_field_miss(int(n["lane"]))
	_refresh_hud()

func _resolved() -> int:
	return int(counts["perfect"]) + int(counts["good"]) + int(counts["miss"])

func _check_finish(audio_ended: bool) -> void:
	if state != "playing":
		return
	if finale_mode and now < finale_end:
		return
	if _resolved() < notes.size():
		var last_jt := 0.0
		if not notes.is_empty():
			last_jt = float(notes[notes.size() - 1]["t"]) + offset
		if now > maxf(duration, last_jt) + 2.0:
			_force_miss_rest()
		else:
			return
	var audio_done := audio_ended
	if splice:
		audio_done = now >= duration
	elif audio_missing:
		audio_done = now >= duration
	elif audio != null:
		audio_done = audio_done or not audio.playing
	if not audio_done:
		audio_done = now >= duration + 0.2
	if audio_done:
		state = "done"
		_begin_outro()

func _force_miss_rest() -> void:
	for i in range(miss_cursor, notes.size()):
		var n: Dictionary = notes[i]
		if n["hit"]:
			continue
		n["hit"] = true
		n["grade"] = "miss"
		counts["miss"] += 1
	miss_cursor = notes.size()
	combo = 0
	_refresh_hud()

func _refresh_hud() -> void:
	if hud_score != null:
		hud_score.text = str(score)
	# 连击里程碑：每 50 连给一次整体的推镜 + 冲拳，让长串有"涨潮"的层次，
	# 但不做闪白（闪白是光敏雷区，长串里每 50 连闪一下会很难受）
	if combo < _combo_mark:
		_combo_mark = (combo / 50) * 50
	if combo >= 50 and combo % 50 == 0 and combo > _combo_mark and field_motion > 0.001:
		_combo_mark = combo
		_trigger_fx({"type": "zoom", "strength": 0.55 + 0.15 * float(mini(combo / 50, 4)), "duration": 0.28})
		field_punch = minf(1.0, field_punch + 0.8)
	# 连击 1–4 不显示，从第 5 连开始出现；用透明度隐藏，保留占位高度，
	# 否则 AUTO PLAY 会在连击出现/断开时上下跳。
	var show_combo := combo >= 5
	if hud_combo != null:
		hud_combo.text = str(combo) if show_combo else "0"
		hud_combo.modulate.a = 1.0 if show_combo else 0.0
		# 连击数字跟判定线一起转金：上下同一套节奏，不会各说各话
		var ck := clampf((float(combo) - 60.0) / 140.0, 0.0, 1.0)
		var cf := BOSS_RED if boss_hp else Color(UIKit.ACCENT)
		hud_combo.add_theme_color_override("font_color", cf.lerp(Color(UIKit.GOLD), ck))
	if hud_combo_label != null:
		hud_combo_label.text = Loc.t("hud.combo")
		hud_combo_label.modulate.a = 1.0 if show_combo else 0.0
	if hud_auto_label != null:
		hud_auto_label.visible = autoplay
	if hud_acc != null:
		var total := _resolved()
		var acc := Judge.accuracy(int(counts["perfect"]), int(counts["good"]), total)
		hud_acc.text = "ACC %.2f%%" % (acc * 100.0)
	_update_fake_hud()

func _goto_result() -> void:
	if _leaving:
		return
	_leaving = true
	# 每次结算先清掉上一局的片尾请求，避免试玩 / 自动游玩继承旧状态
	Game.credits_pending = false
	# 没有在退场时抓到糊图（例如无头/无渲染）就现在补一张
	if Game.result_bg == null:
		var shot := _capture_image()
		if shot != null:
			Game.result_bg = ImageTexture.create_from_image(_blur_image(shot))
	var total := _resolved()
	var acc := Judge.accuracy(int(counts["perfect"]), int(counts["good"]), total)
	var grade := Judge.grade_for(acc)
	# 第三章最终曲首次通关：不结算，弹假报错；第二次通关才正常结算。
	var first_blooming_crash := finale_mode and Game.grade_is_clear(grade) \
		and not from_editor and not practice and not Game.autoplay_on() \
		and int(Game.story.get("blooming_crash_seen", 0)) == 0
	if first_blooming_crash:
		Game.story["blooming_crash_seen"] = 1
		Game.save_game()
		finale_crash_shown = true
		_show_native_crash()
		return
	# 通关片尾：六首魔王曲全部通关才触发，不是打完任意一章 Boss 就播。
	# 试玩 / 自动游玩 / 已经播过都不再触发；当前这首的成绩在下面写入后再判断。
	var rec := {
		"score": score,
		"acc": acc,
		"combo": max_combo,
		"counts": {
			"perfect": counts["perfect"],
			"good": counts["good"],
			"miss": counts["miss"],
		},
		"early": early_count,
		"late": late_count,
		"avg_delta": (delta_sum / hits) if hits > 0 else 0.0,
		"avg_abs_delta": (delta_abs_sum / hits) if hits > 0 else 0.0,
		"fc": Judge.is_full_combo(counts),
		"ap": Judge.is_all_perfect(counts),
		"total": total,
		"judge": windows.duplicate(),
		"speed": speed,
		"offset_ms": offset_ms,
		"slant": slant,
		"grade": grade,
		"holds_total": holds_total,
		"holds_ok": holds_ok,
		"catches_total": catches_total,
		"catches_ok": catches_ok,
		"dev": Game.autoplay_on(),
		"practice": practice,
		"rate": play_rate,
	}
	var sid := str(song.get("id", ""))
	var prev_best := int(Game.best_score(sid, diff).get("score", 0))
	rec["is_pb"] = score > prev_best
	# 试玩 / 练习不写成绩：临时包用的是正曲 id，记进去等于拿改过的谱面刷榜
	if not from_editor and not practice:
		Game.record_score(sid, diff, rec)
		# 当前这首刚写入成绩后再判断，确保“最后一只魔王”也算进六首里
		Game.credits_pending = not Game.autoplay_on() and Game.should_request_credits(sid, grade)
		if not Game.autoplay_on():
			AchLib.on_result(song, diff, rec)
			if Game.is_boss(song):
				Game.last_reward = Collect.on_boss_result(diff, rec)
			else:
				Game.last_reward = Collect.on_result(rec)
	else:
		Game.last_reward = {}
		Game.credits_pending = false
	Game.last_result = {
		"title": str(song.get("title", "未命名")),
		"diff": diff,
		"rec": rec,
		"timeline": _build_timeline_events(),
		"duration": maxf(duration, _last_note_time() + 1.0),
		"boss_hp": boss_hp,
		"practice": practice,
		"rate": play_rate,
	}
	# 预埋上报接口：现在只生成 payload，不发送（Telemetry.ENABLED=false）
	Telemetry.report_result(song, diff, rec, Game.last_result["timeline"])
	# 隐藏关首次通关：不结算，直接进「蓝屏 + 假重启」结局；之后再打就正常结算
	# 自动游玩只做演出预览，不消耗「第一次」这个标记
	var first_end := boss_hp and Game.grade_is_clear(grade) and not from_editor \
		and int(Game.story.get("boss_end_seen", 0)) == 0
	if first_end:
		if not Game.autoplay_on():
			Game.story["boss_end_seen"] = 1
			Game.save_game()
		Game.goto_scene("res://scenes/ending.tscn")
		return
	Game.goto_scene("res://scenes/result.tscn")

func _build_timeline_events() -> Array:
	var out: Array = []
	for n in notes:
		if not bool(n.get("hit", false)):
			continue
		out.append({
			"t": float(n.get("t", 0.0)),
			"lane": int(n.get("lane", 0)),
			"type": str(n.get("type", "tap")),
			"grade": str(n.get("grade", "perfect")),
		})
	return out

func _last_note_time() -> float:
	var last := 0.0
	for n in notes:
		last = maxf(last, float(n.get("t", 0.0)))
	return last

# ---------------- 绘制 ----------------

## 斜轨的横向缩放：轨道边界、音符、长条、黄键全部共用这一条
## 判定线上 s = 1，越往上越窄；因为 s 是 y 的线性函数，边界就是直线，
## 音符的 x 也正好落在同一条线上 —— 不会再出现「音符没沿着轨道走」
func _scale_at(y: float, line_y: float) -> float:
	if not slant or line_y <= 0.0:
		return 1.0
	var hy := _horizon(line_y)
	return maxf((y - hy) / maxf(line_y - hy, 0.001), 0.04)

## 透视收敛点（屏幕上方，y 为负）：四条轨道边界的延长线都交在这里
func _horizon(line_y: float) -> float:
	return -line_y * TOP_SCALE / maxf(1.0 - TOP_SCALE, 0.001)

## 透视 x 坐标 + 轨道顶部左右扭动的剪切项。
## 剪切项乘的是 (line_y - y)：在判定线上恒为 0，所以音符落点、判定和触控矩形一个像素都不动，
## 动的只是"板子本身"——越靠屏幕上方扭得越开，看起来像整条轨道在跟着音乐摆。
func _x_at(base_x: float, y: float, line_y: float, center: float) -> float:
	return center + (base_x - center) * _scale_at(y, line_y) + _shear_now * (line_y - y)

## 时间 → 屏幕纵坐标：远（上方）慢、近（判定线）快，读起来像往远处看
## 判定时刻恰好落在 line_y，和判定线严丝合缝
func _y_at(jt: float, now: float, line_y: float) -> float:
	var dt := jt - now          # >0 还没到判定线
	var tr := travel * _bpm_travel_scale()
	if not slant:
		return line_y - dt * (line_y / maxf(tr, 0.001))
	if dt >= 0.0:
		var tau := maxf(tr * TOP_SCALE / maxf(1.0 - TOP_SCALE, 0.001), 0.05)
		var s := 1.0 / (1.0 + dt / tau)
		var hy := _horizon(line_y)
		return hy + (line_y - hy) * s
	# 越过判定线：继续向下滑，给长条「滑进判定线」留出可见距离
	return line_y - dt * (line_y / maxf(tr, 0.001)) * 1.45

## 普通音符 / 长条头：统一厚度，只改宽度
## 血日关下改成「很多小正方形横向拼成一条」：可玩的空心、不能按的实心，
## 总宽度与原版音符一致，判定位置不变，玩家能照着小方块数格子校准。
func _draw_bar(cx: float, y: float, w: float, col: Color, chord: bool, forbidden := false, seed := 0) -> void:
	# 普通曲 / 试玩的禁键：实心红块 + 白框 + 中间白杠，和编辑器画法一致
	if forbidden and not boss_hp:
		var frect := Rect2(cx - w / 2.0, y - NOTE_H / 2.0, w, NOTE_H)
		var fa := clampf(col.a, 0.0, 1.0)
		stage.draw_rect(frect, Color("#E0453A", fa))
		stage.draw_rect(frect, Color(1, 1, 1, 0.92 * fa), false, 1.5)
		stage.draw_line(Vector2(cx - w * 0.32, y), Vector2(cx + w * 0.32, y), Color(1, 1, 1, 0.85 * fa), 1.5)
		return
	if boss_hp:
		if note_lite:
			_draw_lite_bar(cx, y, w, col.a, forbidden)
		else:
			# 种子由音符本身（时间 + 轨道）决定，不跟屏幕坐标走，否则每帧换一种乱法
			_draw_square_cluster(cx, y, w, col.a, forbidden, seed)
		return
	var rect := Rect2(cx - w / 2.0, y - NOTE_H / 2.0, w, NOTE_H)
	stage.draw_rect(rect, col)
	stage.draw_rect(rect, Color(0, 0, 0, 0.75), false, 1.0)
	stage.draw_rect(Rect2(rect.position.x, rect.position.y, rect.size.x, 2.0), Color(1, 1, 1, 0.55))
	if chord:
		stage.draw_rect(Rect2(rect.position.x - 3.0, rect.position.y, 2.0, rect.size.y), Color(1, 1, 1, 0.85))
		stage.draw_rect(Rect2(rect.end.x + 1.0, rect.position.y, 2.0, rect.size.y), Color(1, 1, 1, 0.85))

## 血日关的音符：黑底 + 红边的小方块乱簇（不再是一排等宽格子）
## 种子只跟音符位置有关 → 同一颗音符每帧长得一样，不会抖成噪点
func _draw_square_cluster(cx: float, y: float, w: float, a: float, forbidden: bool, seed: int) -> void:
	var n := clampi(int(round(w / (NOTE_H * 2.6))), 3, 5)
	for i in n:
		var s := NOTE_H * lerpf(0.75, 2.05, _hash01(seed, i * 4 + 1))
		var ox := lerpf(-0.5, 0.5, _hash01(seed, i * 4 + 2)) * w
		var oy := lerpf(-1.35, 1.35, _hash01(seed, i * 4 + 3)) * NOTE_H * 0.5
		var rot_off := lerpf(-1.5, 1.5, _hash01(seed, i * 4 + 4))
		var r := Rect2(cx + ox - s / 2.0 + rot_off, y + oy - s / 2.0, s, s)
		if forbidden:
			# 不能按：实心大红块，压一道暗边
			stage.draw_rect(r, Color(BOSS_RED, 0.92 * a))
			stage.draw_rect(r, Color(0, 0, 0, 0.5 * a), false, 1.0)
		else:
			# 能按：黑底 + 1.5px 红描边
			stage.draw_rect(r, Color(0, 0, 0, 0.94 * a))
			stage.draw_rect(r, Color(BOSS_RED, 0.95 * a), false, 1.5)

## 节能模式：一颗音符就是一整条扁平横条，跟原版手感一致
## 能按 = 黑底红描边；不能按 = 大红色实心
func _draw_lite_bar(cx: float, y: float, w: float, a: float, forbidden: bool) -> void:
	var r := Rect2(cx - w / 2.0, y - NOTE_H / 2.0, w, NOTE_H)
	if forbidden:
		stage.draw_rect(r, Color("#E2121B", a))
		stage.draw_rect(r, Color(0, 0, 0, 0.30 * a), false, 1.0)
	else:
		stage.draw_rect(r, Color(0, 0, 0, 0.94 * a))
		stage.draw_rect(r, Color(BOSS_RED, 0.95 * a), false, 2.0)

## 稳定的 0..1 伪随机：同一个种子永远给同一串数
func _hash01(seed: int, k: int) -> float:
	var x := (seed * 374761393 + k * 668265263) & 0x7fffffff
	x = ((x ^ (x >> 13)) * 1274126177) & 0x7fffffff
	return float(x % 10007) / 10007.0

## 拖尾：在音符经过的地方不断丢新的小方块，方块本身不移动，只缩小到 0
## 关掉节能模式才跑；上限 240 片，弱卡也不至于掉帧
func _tick_note_trail(delta: float) -> void:
	if perf_low:
		return
	if not boss_hp or note_lite or stage == null:
		return
	var alive: Array = []
	for p in note_trail:
		p["life"] = float(p["life"]) + delta
		if float(p["life"]) < float(p["max"]):
			alive.append(p)
	note_trail = alive
	if note_trail.size() >= 80:
		return
	_trail_accum += delta
	if _trail_accum < 0.11:
		return
	_trail_accum = 0.0
	var h := stage.size.y
	var w := stage.size.x
	var line_y := h * LINE_RATIO
	var lane_w := w / 4.0
	var center := w * 0.5
	for idx in notes.size():
		var n: Dictionary = notes[idx]
		if n["hit"] or bool(n.get("dim", false)):
			continue
		var jt := float(n["t"]) + offset + visual_offset
		var y := _y_at(jt, now, line_y)
		if y < -30.0 or y > line_y + 4.0:
			continue
		var lane := int(n["lane"])
		var cx := _x_at(lane * lane_w + lane_w / 2.0, y, line_y, center)
		var r1 := randf()
		var r2 := randf()
		var r3 := randf()
		var s := NOTE_H * lerpf(0.9, 2.0, r3)
		note_trail.append({
			"x": cx + (r1 - 0.5) * lane_w * 0.62,
			# 轨迹在音符上方：拖尾往上撒，读起来是「它从这里掉下来的」
			"y": y - lerpf(0.4, 2.6, r2) * NOTE_H,
			"s": s,
			"life": 0.0,
			"max": randf_range(0.14, 0.26),
		})
	if note_trail.size() > 96:
		note_trail = note_trail.slice(note_trail.size() - 96)

func _draw_note_trail() -> void:
	for p in note_trail:
		var k := 1.0 - float(p["life"]) / maxf(float(p["max"]), 0.001)
		if k <= 0.0:
			continue
		var s := float(p["s"]) * (0.25 + 0.75 * k)
		var r := Rect2(float(p["x"]) - s / 2.0, float(p["y"]) - s / 2.0, s, s)
		stage.draw_rect(r, Color(0, 0, 0, 0.35 * k))
		stage.draw_rect(r, Color(BOSS_RED, 0.35 * k), false, 1.2)

## 生命条：沿着轨道的透视外沿（不是竖直的舞台边）洇开的一条血雾。
## 越靠轨道边越红、越往外越淡，左右对称；血量只影响这条血雾的高度。
func _draw_hp_bar(w: float, h: float) -> void:
	var top := 84.0
	var bot := h - 28.0
	var p := clampf(hp / hp_max, 0.0, 1.0)
	var band := 40.0
	var slices := 10
	var step := band / float(slices)
	var fill_top := bot - (bot - top) * p
	for side in 2:
		for k in slices:
			var d0 := float(k) * step
			var d1 := d0 + step
			var t := (float(k) + 0.5) / float(slices)
			var g := pow(1.0 - t, 1.8)      # 贴轨道 = 1，外侧趋近 0
			# 空血槽：一层几乎化开的血雾
			_draw_hp_band(side, d0, d1, top, bot, Color(BOSS_RED, 0.015 + 0.045 * g), w, h)
			# 当前血量：只铺到血线高度，浓度由内向外递减
			if p > 0.003:
				var a := (0.03 + 0.55 * g) * (0.45 + 0.55 * p)
				_draw_hp_band(side, d0, d1, fill_top, bot, Color(BOSS_RED, a), w, h)
		# 贴着轨道边的一条细亮线，只给一点轮廓，不做实心棍
		_draw_hp_band(side, 0.0, 1.6, top, bot, Color(BOSS_RED, 0.14), w, h)
		if p > 0.003:
			_draw_hp_band(side, 0.0, 1.6, fill_top, bot, Color(1.0, 0.46, 0.49, 0.62), w, h)
		# 10% 刻度：沿轨道边短促地压一点暗，不抢血雾
		for i in 11:
			var ty := top + (bot - top) * float(i) / 10.0
			_draw_hp_band(side, 0.0, 9.0, ty - 0.7, ty + 0.7, Color(0, 0, 0, 0.22), w, h)
	# 顶端数值只写一次，挂在右侧血雾外沿上方
	var font := ThemeDB.fallback_font
	var ex := _hp_edge_x(1, top, w, h) + band - 34.0
	stage.draw_string(font, Vector2(ex, top - 8.0), str(int(round(p * 100.0))),
		HORIZONTAL_ALIGNMENT_RIGHT, 30.0, 12, Color(1, 1, 1, 0.62))

## 轨道外沿在 y 处的 x（透视：越往上越向中心收）
func _hp_edge_x(side: int, y: float, w: float, h: float) -> float:
	var line_y := h * LINE_RATIO
	return _x_at(0.0 if side == 0 else w, y, line_y, w * 0.5)

## 沿轨道边画一段横向渐变带：d0..d1 是离轨道边的距离
func _draw_hp_band(side: int, d0: float, d1: float, y0: float, y1: float, col: Color, w: float, h: float) -> void:
	if y1 - y0 < 0.3:
		return
	var line_y := h * LINE_RATIO
	var center := w * 0.5
	var dir := -1.0 if side == 0 else 1.0
	var e0 := _x_at(0.0 if side == 0 else w, y0, line_y, center)
	var e1 := _x_at(0.0 if side == 0 else w, y1, line_y, center)
	var pts := PackedVector2Array([
		Vector2(e0 + dir * d0, y0), Vector2(e1 + dir * d0, y1),
		Vector2(e1 + dir * d1, y1), Vector2(e0 + dir * d1, y0),
	])
	stage.draw_colored_polygon(pts, col)

## 黄键：更宽的单点（接住型），同样厚度，用切角八角形区分
func _draw_catch(cx: float, y: float, w: float) -> void:
	var x0 := cx - w / 2.0
	var x1 := cx + w / 2.0
	var y0 := y - NOTE_H / 2.0
	var y1 := y + NOTE_H / 2.0
	var k := minf(5.0, w * 0.12)
	var pts := PackedVector2Array([
		Vector2(x0 + k, y0), Vector2(x1 - k, y0), Vector2(x1, y0 + k),
		Vector2(x1, y1 - k), Vector2(x1 - k, y1), Vector2(x0 + k, y1),
		Vector2(x0, y1 - k), Vector2(x0, y0 + k),
	])
	stage.draw_colored_polygon(pts, UIKit.HOLD)
	for i in pts.size():
		stage.draw_line(pts[i], pts[(i + 1) % pts.size()], Color(0, 0, 0, 0.8), 1.0)
	stage.draw_line(Vector2(x0 + k, y0 + 3.0), Vector2(x1 - k, y0 + 3.0), Color(1, 1, 1, 0.6), 1.0)
	stage.draw_line(Vector2(x0 + k, y1 - 3.0), Vector2(x1 - k, y1 - 3.0), Color(1, 1, 1, 0.6), 1.0)

func _note_has_motion(n: Dictionary) -> bool:
	var motion = n.get("motion", {})
	return motion is Dictionary and not motion.is_empty() and str(motion.get("space", "")).strip_edges() != ""

func _note_motion_transform(n: Dictionary, time: float) -> Transform2D:
	if motion_eval == null or not _note_has_motion(n):
		return Transform2D.IDENTITY
	return motion_eval.evaluate_note_transform(n, time)

func _note_motion_offset(mt: Transform2D) -> Vector2:
	if stage == null:
		return Vector2.ZERO
	return MotionChartAdapter.map_design_delta(mt.origin, stage.size)

func _draw_bar_motion(n: Dictionary, cx: float, y: float, w: float, col: Color,
		chord: bool, forbidden: bool, seed: int, time: float) -> void:
	var mt := _note_motion_transform(n, time)
	if mt.is_equal_approx(Transform2D.IDENTITY):
		_draw_bar(cx, y, w, col, chord, forbidden, seed)
		return
	stage.draw_set_transform(Vector2(cx, y) + _note_motion_offset(mt), mt.get_rotation(), mt.get_scale())
	_draw_bar(0.0, 0.0, w, col, chord, forbidden, seed)
	stage.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_catch_motion(n: Dictionary, cx: float, y: float, w: float, time: float) -> void:
	var mt := _note_motion_transform(n, time)
	if mt.is_equal_approx(Transform2D.IDENTITY):
		_draw_catch(cx, y, w)
		return
	stage.draw_set_transform(Vector2(cx, y) + _note_motion_offset(mt), mt.get_rotation(), mt.get_scale())
	_draw_catch(0.0, 0.0, w)
	stage.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _motion_apply_point(p: Vector2, pivot: Vector2, mt: Transform2D) -> Vector2:
	var scaled := (p - pivot) * mt.get_scale()
	return pivot + scaled.rotated(mt.get_rotation()) + _note_motion_offset(mt)

func _dashed_line(p1: Vector2, p2: Vector2, col: Color, width: float, dash: float, gap: float) -> void:
	var d := p1.distance_to(p2)
	if d <= 0.1:
		return
	var dir := (p2 - p1) / d
	var t := 0.0
	while t < d:
		var e := minf(t + dash, d)
		stage.draw_line(p1 + dir * t, p1 + dir * e, col, width)
		t = e + gap

func _draw_stage() -> void:
	if stage == null:
		return
	var w := stage.size.x
	var h := stage.size.y
	var lane_w := w / 4.0
	var line_y := h * LINE_RATIO
	var center := w * 0.5
	var top_y := 0.0
	var bot_y := h
	var red_k := clampf(track_red, 0.0, 1.0)
	var board_col := Color("#0B0F11").lerp(Color("#230609"), red_k)
	# 魔王轨道压得更实一点：不然红色日晕透上来会把整块板子洗成亮红，音符对比度掉下去
	board_col.a = 0.68 + red_k * 0.12
	var shade_col := Color(0.0, 0.0, 0.0, 0.26).lerp(Color(0.10, 0.0, 0.012, 0.30), red_k)
	var stripe_col := Color(1, 1, 1, 0.045).lerp(Color(BOSS_RED, 0.055), red_k)
	var edge_outer := Color("#2A3340").lerp(Color("#7A1C22"), red_k)
	var edge_inner := Color(1, 1, 1, 0.13).lerp(Color(BOSS_RED, 0.14), red_k)
	# 连击越高，判定线和键位板越往金里走：60 连开始透金，200 连全金。
	# 不做闪白，只换色加粗细——长串里能明确感到"越打越亮"，又不刺眼。
	var gold_k := clampf((float(combo) - 60.0) / 140.0, 0.0, 1.0)
	var accent := Color(UIKit.ACCENT).lerp(Color(UIKit.GOLD), gold_k * 0.85).lerp(BOSS_RED, red_k)

	# ── 轨道厚度 ──
	# 板子不是一张贴纸：左右两侧各加一道内向的侧壁，近处厚、远处薄。
	# 侧壁压暗，靠内的棱边交给 edge_outer 的亮线，读起来是一块有厚度的平台。
	var t_top := BOARD_THICK * 0.26
	for side in 2:
		var bx := 0.0 if side == 0 else w
		var dir := -1.0 if side == 0 else 1.0
		var e_top := Vector2(_x_at(bx, top_y, line_y, center), top_y)
		var e_bot := Vector2(_x_at(bx, bot_y, line_y, center), bot_y)
		stage.draw_colored_polygon(PackedVector2Array([
			e_top, e_bot,
			e_bot + Vector2(dir * BOARD_THICK, 0.0), e_top + Vector2(dir * t_top, 0.0),
		]), Color(0.055, 0.075, 0.095, 0.96).lerp(Color(0.13, 0.03, 0.035, 0.96), red_k))
		# 外沿一道受光、内沿一道棱线：两条线夹出的窄带就是"板子的侧壁"，不靠亮色也读得出厚度
		stage.draw_line(e_top, e_bot, Color(1, 1, 1, 0.10), 1.0)
		stage.draw_line(e_top + Vector2(dir * t_top, 0.0), e_bot + Vector2(dir * BOARD_THICK, 0.0),
			Color(1, 1, 1, 0.05), 1.0)

	# 轨道面：四条边界都指向屏幕上方同一个收敛点（_horizon），判定线以下继续张开
	var board := PackedVector2Array([
		Vector2(_x_at(0.0, top_y, line_y, center), top_y),
		Vector2(_x_at(w, top_y, line_y, center), top_y),
		Vector2(_x_at(w, bot_y, line_y, center), bot_y),
		Vector2(_x_at(0.0, bot_y, line_y, center), bot_y),
	])
	stage.draw_colored_polygon(board, board_col)
	# 远处压暗：越靠上越暗，把视线推远
	stage.draw_colored_polygon(PackedVector2Array([
		Vector2(board[0].x, top_y), Vector2(board[1].x, top_y),
		Vector2(w, line_y), Vector2(0.0, line_y),
	]), shade_col)
	# 魔王：轨道里再压一层极淡红雾，让整块板子从黑变成暗红
	if red_k > 0.01:
		stage.draw_colored_polygon(board, Color(BOSS_RED, 0.10 * red_k))
	for i in 4:
		if i % 2 == 0:
			stage.draw_colored_polygon(PackedVector2Array([
				Vector2(_x_at(i * lane_w, top_y, line_y, center), top_y),
				Vector2(_x_at((i + 1) * lane_w, top_y, line_y, center), top_y),
				Vector2(_x_at((i + 1) * lane_w, bot_y, line_y, center), bot_y),
				Vector2(_x_at(i * lane_w, bot_y, line_y, center), bot_y),
			]), stripe_col)
	for i in 5:
		var bx := float(i) * lane_w
		var edge := edge_outer if (i == 0 or i == 4) else edge_inner
		# 内部分隔线先垫一条暗边（往右偏 1.5px），再画亮线：两条线错开就有"墙有厚度"的意思
		if i > 0 and i < 4:
			stage.draw_line(
				Vector2(_x_at(bx, top_y, line_y, center) + 1.5, top_y),
				Vector2(_x_at(bx, bot_y, line_y, center) + 1.5, bot_y), Color(0, 0, 0, 0.34), 2.4)
		stage.draw_line(
			Vector2(_x_at(bx, top_y, line_y, center), top_y),
			Vector2(_x_at(bx, bot_y, line_y, center), bot_y), edge, 1.5 if (i == 0 or i == 4) else 1.0)

	# 判定线：暗底带 + 4px 柔光 + 2px 主线 + 1px 高光，每轨带刻度
	# 线本身也跟着拍呼吸：拍点那一瞬加粗变亮，这比让线整体跳动更好读——线不动，只有亮度在动
	var breath := 1.0
	if field_motion > 0.001:
		breath += 0.55 * field_motion * _beat_pulse()
	stage.draw_rect(Rect2(0, line_y - 3.0, w, 6.0), Color(0, 0, 0, 0.55))
	stage.draw_line(Vector2(0, line_y), Vector2(w, line_y), Color(accent, 0.22 * breath), 5.0 * (1.0 + 0.4 * gold_k))
	stage.draw_line(Vector2(0, line_y), Vector2(w, line_y), Color(accent, 0.95), 2.0 * breath * (1.0 + 0.3 * gold_k))
	stage.draw_line(Vector2(0, line_y - 0.5), Vector2(w, line_y - 0.5), Color(1, 1, 1, 0.38 * breath), 1.0)
	# 判定线下方压一道板厚：板子随歌一沉一浮时，这道暗沿会露出来，厚度才看得见
	stage.draw_rect(Rect2(0.0, line_y + 2.0, w, BOARD_THICK * 0.58), Color(0, 0, 0, 0.30))
	# 命中瞬间该轨亮一下：一条向上的短光柱 + 线段提亮，让"打中了哪一条"一眼可见
	for i in 4:
		var lf: float = lane_flash[i] if i < lane_flash.size() else 0.0
		# 按住长条期间该轨保持微亮：手感上是"这条还挂在手上"，松手就灭
		if bool(held[i]):
			lf = maxf(lf, 0.40)
		var lx0 := _x_at(float(i) * lane_w, line_y, line_y, center)
		var lx1 := _x_at(float(i + 1) * lane_w, line_y, line_y, center)
		var cxr := (lx0 + lx1) * 0.5
		var ring_t: float = lane_ring_t[i] if i < lane_ring_t.size() else 9.0
		var rp := clampf(ring_t / HIT_RING_TIME, 0.0, 1.0)
		if ring_t < HIT_RING_TIME and lf > 0.02:
			# 命中光按 Phigros 那套语言：小、准、短——正中一个亮点，
			# 外面一圈极细的环往外撑，四粒火星沿对角散开；不做跨轨的大色块，
			# 因为把整条轨道刷亮会盖住还在下落的音符，读谱反而变差。
			var ease := 1.0 - pow(1.0 - rp, 2.0)
			var unit := (lx1 - lx0) * 0.5
			var fade := 1.0 - rp
			stage.draw_circle(Vector2(cxr, line_y), unit * 0.32, Color(accent, 0.09 * fade * lf))
			stage.draw_circle(Vector2(cxr, line_y), unit * 0.22, Color(accent, 0.20 * fade * lf))
			stage.draw_circle(Vector2(cxr, line_y), unit * 0.12, Color(1, 1, 1, 0.60 * fade * lf))
			stage.draw_arc(Vector2(cxr, line_y), unit * (0.16 + 0.30 * ease), 0.0, TAU, 28,
				Color(accent, 0.65 * fade * lf), 1.6, true)
			for s in 4:
				var ang := PI * 0.25 + PI * 0.5 * float(s)
				var dir := Vector2(cos(ang), sin(ang))
				stage.draw_line(Vector2(cxr, line_y) + dir * unit * (0.10 + 0.22 * ease),
					Vector2(cxr, line_y) + dir * unit * (0.20 + 0.44 * ease),
					Color(1, 1, 1, 0.40 * fade * lf), 1.4)
		# 漏击不炸光：只在判定线上压一段闷红横痕 + 一点暗点，
		# "亮"专门留给打中，漏掉的用"暗"来说话，两种语言不打架
		var lm: float = lane_miss[i] if i < lane_miss.size() else 0.0
		if lm > 0.01:
			var mw := (lx1 - lx0) * 0.66
			stage.draw_line(Vector2(cxr - mw * 0.5, line_y + 3.0), Vector2(cxr + mw * 0.5, line_y + 3.0),
				Color(0.52, 0.10, 0.12, 0.55 * lm), 2.0)
			stage.draw_circle(Vector2(cxr, line_y), (lx1 - lx0) * 0.10, Color(0.55, 0.12, 0.14, 0.30 * lm))
	for i in 5:
		var bx := float(i) * lane_w
		var tick := Color(accent, 0.85) if (i == 0 or i == 4) else Color(accent, 0.45)
		stage.draw_line(Vector2(bx, line_y - 9), Vector2(bx, line_y + 9), tick, 1.0)

	# 判定条（receptor）：4K 谱每列一块键位板，按下时整块提亮
	# 音符铺满整列、正好压在板上，判定位置一眼能对上
	if state == "playing":
		var rw := lane_w * NOTE_W_RATIO
		var held_n := 0
		for i in 4:
			if bool(held[i]):
				held_n += 1
		var multi := held_n >= 2
		for i in 4:
			var rx := float(i) * lane_w + lane_w * 0.04
			var on := bool(held[i])
			# 命中瞬间键位板横向撑开一点再收回（纯视觉，触控与判定区域不动）
			var lfp: float = lane_flash[i] if i < lane_flash.size() else 0.0
			var pw := rw * (1.0 + 0.08 * lfp)
			# 键位板：比判定线厚一圈，上下各一条边，按下时整块点亮
			var plate := Rect2(rx - (pw - rw) * 0.5, line_y - 6.0, pw, 12.0)
			stage.draw_rect(plate, Color(0, 0, 0, 0.30 if on else 0.55))
			if on:
				stage.draw_rect(plate, Color(accent, 0.34))
			stage.draw_line(Vector2(plate.position.x, plate.position.y), Vector2(plate.end.x, plate.position.y),
				Color(accent, 0.95 if on else 0.42), 1.0)
			stage.draw_line(Vector2(plate.position.x, plate.end.y), Vector2(plate.end.x, plate.end.y),
				Color(accent, 0.55 if on else 0.22), 1.0)
			# 多压（同刻 ≥2 键）：按下中的键位板加红描边，先垫一层暗边保证在红轨道上也读得出
			if on and multi:
				var ring := plate.grow(1.5)
				stage.draw_rect(ring, Color(0, 0, 0, 0.72), false, 4.0)
				stage.draw_rect(ring, Color(MULTI_RED, 0.96), false, 2.0)

	# 隐藏轨道（H 键）：四条透视参考线，直接看音符有没有歪、判定线有没有接住
	if show_guides:
		for i in 4:
			var gx := float(i) * lane_w + lane_w / 2.0
			var gtop := _x_at(gx, top_y, line_y, center)
			_dashed_line(Vector2(gtop, top_y), Vector2(gx, line_y), Color(1, 1, 1, 0.22), 1.0, 7.0, 9.0)
			stage.draw_line(Vector2(gx, line_y - 16), Vector2(gx, line_y + 16), Color(1, 1, 1, 0.40), 1.0)
			stage.draw_circle(Vector2(gx, line_y), 3.0, Color(UIKit.ACCENT, 0.9))

	# 音符：游玩中要画（开场留白就是让音符在这段时间从顶部落进来）；越过判定线的按「滑进判定线」处理
	if state == "playing" and now > 0.0:
		# 拖尾画在音符底下：先撒的方块在下面，音符压在最上面才读得出「位置」
		if not perf_low:
			_draw_note_trail()
		for idx in notes.size():
			var n: Dictionary = notes[idx]
			var dimmed := bool(n.get("dim", false))
			if n["hit"] and not dimmed:
				continue
			var typ := str(n.get("type", "tap"))
			var motion_note := _note_has_motion(n)
			var jt := float(n["t"]) + offset + visual_offset
			var y := _y_at(jt, now, line_y)
			var lane := int(n["lane"])
			var base_cx := lane * lane_w + lane_w / 2.0
			var note_col := Color(1, 1, 1)   ## 普通音符与长条统一白色，黄键单独是黄色

			if typ == "hold":
				var holding := bool(n.get("holding", false))
				var end_t := float(n.get("end", n["t"])) + offset + visual_offset
				var tail_y := _y_at(end_t, now, line_y)
				if holding:
					y = line_y
				var alpha := 1.0
				if dimmed:
					# Miss 不原地消失：头部越过判定线就被裁掉，剩下的一段继续下滑；
					# 尾部快进线时才收光，读起来就是整条被判定线吞进去
					y = minf(y, line_y)
					var tail_gap := line_y - tail_y
					alpha = 0.62 * clampf(tail_gap / maxf(line_y * 0.12, 1.0), 0.0, 1.0)
					if alpha <= 0.01 or tail_y > line_y + 2.0:
						continue
				if y > line_y + 2.0 and not motion_note:
					continue
				var a_y := clampf(y, -80.0, h)
				var b_y := clampf(tail_y, -80.0, h)
				if a_y <= -NOTE_H and b_y <= -NOTE_H and not motion_note:
					continue
				if not dimmed:
					alpha = clampf(y / maxf(line_y * 0.20, 1.0), 0.35, 1.0)
				var a_cx := _x_at(base_cx, a_y, line_y, center)
				var a_s := _scale_at(a_y, line_y)
				var b_cx := _x_at(base_cx, b_y, line_y, center)
				var b_s := _scale_at(b_y, line_y)
				var head_w := (lane_w * NOTE_W_RATIO) * a_s
				var tail_w := (lane_w * NOTE_W_RATIO) * b_s
				var hmt := _note_motion_transform(n, now)
				var pivot := Vector2(a_cx, a_y)
				var qa_l := _motion_apply_point(Vector2(a_cx - head_w / 2.0, a_y), pivot, hmt)
				var qa_r := _motion_apply_point(Vector2(a_cx + head_w / 2.0, a_y), pivot, hmt)
				var qb_r := _motion_apply_point(Vector2(b_cx + tail_w / 2.0, b_y), pivot, hmt)
				var qb_l := _motion_apply_point(Vector2(b_cx - tail_w / 2.0, b_y), pivot, hmt)
				var ha := _motion_apply_point(Vector2(a_cx, a_y), pivot, hmt)
				var hb := _motion_apply_point(Vector2(b_cx, b_y), pivot, hmt)
				var fill_a := 0.20 * alpha
				var edge_a := 0.65 * alpha
				# 血日关：长条也换成红系，压暗一点，别在深色轨道上糊成大白板
				var hold_col := BOSS_RED if boss_hp else note_col
				if boss_hp:
					fill_a = 0.11 * alpha
					edge_a = 0.55 * alpha
				if qa_l.y > qb_l.y + 1.0:
					# 二维区域：A 的左/右到 B 的左/右（跟着轨道一起斜，也吃 HMS 的旋转/缩放）
					stage.draw_colored_polygon(PackedVector2Array([qa_l, qa_r, qb_r, qb_l]), Color(hold_col, fill_a))
					stage.draw_line(qa_l, qb_l, Color(hold_col, edge_a), 1.0)
					stage.draw_line(qa_r, qb_r, Color(hold_col, edge_a), 1.0)
					# 两个音符中点用虚线连起来
					_dashed_line(ha, hb, Color(hold_col, 0.45 * alpha), 1.5, 5.0, 5.0)
					# 尾端封口：不然长条看着像没有尽头
					stage.draw_line(qb_l, qb_r, Color(hold_col, 0.6 * alpha), 3.0)
				if dimmed:
					# 被判定线吸收的位置留一道收束光，读起来是「滑进去」而不是「碰一下就没了」
					stage.draw_rect(Rect2(lane * lane_w, line_y - 1.0, lane_w, 2.0), Color(hold_col, 0.55 * alpha))
				elif qa_l.y <= line_y + 2.0:
					stage.draw_set_transform(ha, hmt.get_rotation(), hmt.get_scale())
					_draw_bar(0.0, 0.0, head_w, Color(hold_col, alpha), false, false,
						int(absf(float(n["t"]) * 997.0)) + int(n["lane"]) * 7919)
					stage.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				continue

			if typ == "catch":
				if (y < -NOTE_H or y > line_y + 2.0) and not motion_note:
					continue
				if dimmed and now - float(n.get("vanish_at", now)) > 0.45:
					continue
				var ccx := _x_at(base_cx, y, line_y, center)
				var cs := _scale_at(y, line_y)
				# 黄键（接住型）窄一点：铺满整列会和普通音符抢读，4K 里它本来就该是另一类东西
				_draw_catch_motion(n, ccx, y, (lane_w * 0.62) * cs, now)
				continue

			var far := clampf(y / maxf(line_y * 0.20, 1.0), 0.35, 1.0)
			if (y < -NOTE_H or y > line_y + 2.0) and not motion_note:
				continue
			var tcx := _x_at(base_cx, y, line_y, center)
			var ts := _scale_at(y, line_y)
			_draw_bar_motion(n, tcx, y, (lane_w * NOTE_W_RATIO) * ts, Color(note_col, far), chords.has(idx),
				bool(n.get("forbidden", false)), int(absf(float(n["t"]) * 997.0)) + lane * 7919, now)

	if fx != null and state == "playing":
		fx.draw_on(stage, now, line_y, lane_w, h)

	if boss_hp:
		_draw_hp_bar(w, h)
	elif duration > 0.0:
		var p := clampf(now / duration, 0.0, 1.0)
		stage.draw_rect(Rect2(0, h - 3, w * p, 3), Color(accent, 0.35))
