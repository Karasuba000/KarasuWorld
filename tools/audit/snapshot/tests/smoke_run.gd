extends SceneTree

## 无头自检（脚本模式）：
## 判定口径 / 判定窗口 / 曲库（目录+karazip）/ 谱面管道 / 包读写校验 / 场景实例化 / 编辑器闭环
## 运行: godot --headless --path <工程> -s res://tests/smoke_run.gd

const TMP_PACK := "user://tmp_editor.karazip"
const TMP_SONGS := "user://songs"

var errors := 0
var meta: Dictionary = {}
var _started := false

func _initialize() -> void:
	print("[SMOKE] begin")

## 等第一帧再跑：此时 autoload 与场景的 _ready 已就绪，节点属性才可读
func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run()
	return false

func _run() -> void:
	# -s 脚本模式下自动加载全局标识符不绑定，从 root 取节点
	var Game := root.get_node("Game")
	_cleanup()

	# ---------- 1. 判定口径（与 Web 版一致） ----------
	_check("perfect 边界 45ms", Judge.hit_grade(0.0, 0.045) == "perfect")
	_check("perfect 44ms", Judge.hit_grade(0.0, 0.044) == "perfect")
	_check("good 60ms", Judge.hit_grade(0.0, 0.060) == "good")
	_check("good 边界 100ms", Judge.hit_grade(0.0, 0.100) == "good")
	_check("窗口外 150ms", Judge.hit_grade(0.0, 0.150) == "")
	_check("acc 全Perfect=1.0", absf(Judge.accuracy(10, 0, 10) - 1.0) < 1e-9)
	_check("acc 5P5G=0.8", absf(Judge.accuracy(5, 5, 10) - 0.8) < 1e-9)
	_check("acc 空谱=1.0", absf(Judge.accuracy(0, 0, 0) - 1.0) < 1e-9)
	_check("grade SS@0.98", Judge.grade_for(0.98) == "SS")
	_check("grade S@0.94", Judge.grade_for(0.94) == "S")
	_check("grade A@0.88", Judge.grade_for(0.88) == "A")
	_check("grade D@0.50", Judge.grade_for(0.50) == "D")
	_check("grade F@0.49", Judge.grade_for(0.49) == "F")

	# ---------- 2. 判定 v2：窗口 / 早晚 / 摘要 ----------
	var w0 := Judge.windows_for_song({})
	_check("默认窗口 45/100", is_equal_approx(float(w0["perfect_ms"]), 45.0) and is_equal_approx(float(w0["good_ms"]), 100.0))
	var w1 := Judge.windows_for_song({"judge": {"perfect_ms": 60, "good_ms": 120}})
	_check("自定义窗口 60/120", is_equal_approx(float(w1["perfect_ms"]), 60.0) and is_equal_approx(float(w1["good_ms"]), 120.0))
	var w2 := Judge.windows_for_song({"judge": {"perfect_ms": 500, "good_ms": 10}})
	_check("窗口越界被钳制", float(w2["perfect_ms"]) <= 120.0 and float(w2["good_ms"]) > float(w2["perfect_ms"]))
	var w3 := Judge.with_settings({"perfect_ms": 45.0, "good_ms": 100.0}, {"perfect_ms": 80.0, "good_ms": 140.0})
	_check("设置覆盖判定窗口 80/140", is_equal_approx(float(w3["perfect_ms"]), 80.0) and is_equal_approx(float(w3["good_ms"]), 140.0))
	var r_late := Judge.resolve(0.80, 0.75, w0)
	_check("晚击 50ms → good/late", str(r_late["grade"]) == "good" and str(r_late["tag"]) == "late")
	_check("晚击偏差 +50ms", is_equal_approx(float(r_late["delta_ms"]), 50.0))
	var r_early := Judge.resolve(0.72, 0.75, w0)
	_check("早击 30ms → perfect/early", str(r_early["grade"]) == "perfect" and str(r_early["tag"]) == "early")
	_check("正中无早晚标签", str(Judge.resolve(0.75, 0.75, w0)["tag"]) == "")
	_check("窗口外返回空评级", str(Judge.resolve(0.90, 0.75, w0)["grade"]) == "")
	var s_fc := Judge.summary({"perfect": 10, "good": 2, "miss": 0})
	_check("摘要 全连", bool(s_fc["fc"]) and not bool(s_fc["ap"]))
	var s_ap := Judge.summary({"perfect": 12, "good": 0, "miss": 0})
	_check("摘要 全P", bool(s_ap["ap"]))
	_check("摘要 断连", not bool(Judge.summary({"perfect": 3, "good": 0, "miss": 1})["fc"]))

	# ---------- 3. 曲库（karazip 关卡 + 源目录）与谱面管道 ----------
	Game.refresh_songs()
	var lib_zip: Dictionary = {}
	for s in Game.songs:
		if str(s.get("id", "")) == "hanshuang" and str(s.get("source", "")) == "karazip":
			lib_zip = s
	_check("曲库注册 karazip 关卡", not lib_zip.is_empty())
	_check("源工程目录不重复进曲库", not Game.songs.any(func(s): return str(s.get("source", "")) == "dir" and str(s.get("id", "")) == "test_beat"))
	_check("内置曲包归第一章", not lib_zip.is_empty() and str(lib_zip.get("pack", "")) == Game.PACK_CHAPTER)
	_check("测试节拍已从第一章移除", not Game.songs_of_pack(Game.PACK_CHAPTER).any(func(s): return str(s.get("id", "")) == "test_beat"))

	meta = Game.load_dir_song("res://songs/_source/test_beat")
	_check("目录源工程可载入（编辑器用）", not meta.is_empty())
	if not meta.is_empty():
		var ez := ChartLoader.load_chart(meta, "ez")
		var hd := ChartLoader.load_chart(meta, "hd")
		_check("EZ 谱面非空", not ez.is_empty())
		_check("HD 谱面非空且更多", hd.size() > ez.size())
		var sorted_ok := true
		for i in range(1, ez.size()):
			if ez[i]["t"] < ez[i - 1]["t"]:
				sorted_ok = false
		_check("谱面按时间升序", sorted_ok)
		var wav := str(meta.get("dir", "")).path_join("audio.wav")
		_check("测试曲音频存在", FileAccess.file_exists(wav))
		_check("测试曲音频可加载", load(wav) != null)

	# 曲库里的 karazip 关卡同样能加载谱面与音频
	if not lib_zip.is_empty():
		_check("曲库 karazip 谱面可加载", not ChartLoader.load_chart(lib_zip, "ez").is_empty())

	# ---------- 4. karazip：打包 / 读取 / 校验 ----------
	DirAccess.make_dir_recursive_absolute(TMP_SONGS)
	var packed := Karazip.pack_song_dir("res://songs/_source/test_beat", TMP_SONGS.path_join("test_beat.karazip"))
	_check("karazip 打包目录曲目", bool(packed["ok"]))
	var zpath := str(packed["path"])
	_check("karazip 文件存在", FileAccess.file_exists(zpath))
	var v := Karazip.validate(zpath)
	_check("karazip 校验通过", bool(v["ok"]))
	var st: Dictionary = v["stats"]
	_check("karazip 统计：2 难度 + 音符>0", int(st.get("diffs", 0)) == 2 and int(st.get("notes", 0)) > 0)
	_check("karazip 文件数≥4", int(st.get("files", 0)) >= 4)

	var man_res := Karazip.read_manifest(zpath)
	_check("karazip manifest 可读", bool(man_res["ok"]) and (man_res["manifest"] as Dictionary).has("song"))
	var zsong := Karazip.to_song_dict(zpath)
	_check("karazip → 曲库条目", not zsong.is_empty() and str(zsong.get("source", "")) == "karazip")
	var znotes := ChartLoader.load_chart(zsong, "ez")
	_check("karazip 谱面可加载", not znotes.is_empty())
	var zaudio := Karazip.load_audio(zpath, str(zsong.get("audio", "")))
	_check("karazip 内嵌 wav 解码", zaudio != null and zaudio.get_length() > 1.0)
	_check("karazip 内嵌音频时长≈32s", zaudio != null and absf(zaudio.get_length() - 32.0) < 0.5)

	var bad := Karazip.validate("user://not_exists.karazip")
	_check("缺失包校验失败", not bool(bad["ok"]) and (bad["errors"] as Array).size() > 0)

	# 注册进曲库（user://songs 会被扫描）
	Game.refresh_songs()
	var zfound := false
	for s in Game.songs:
		if str(s.get("source", "")) == "karazip" and str(s.get("id", "")) == "test_beat":
			zfound = true
	_check("曲库同时识别 karazip 与目录源", zfound and not meta.is_empty())

	# ---------- 5. 谱面工具函数 ----------
	var dirty_notes := [
		{"t": 1.0, "lane": 0},
		{"t": 1.0, "lane": 0},
		{"t": 0.5, "lane": 9},
		{"t": -3.0, "lane": 2},
		{"lane": 1},
	]
	var clean := ChartLoader.normalize_notes(dirty_notes)
	_check("谱面清洗：去重/钳制/丢弃非法", clean.size() == 3
		and int(clean[0]["lane"]) == 2 and float(clean[0]["t"]) == 0.0
		and int(clean[1]["lane"]) == 3 and float(clean[1]["t"]) == 0.5
		and int(clean[2]["lane"]) == 0 and float(clean[2]["t"]) == 1.0)
	var text := ChartLoader.chart_to_text(clean, 128.0)
	var parsed = JSON.parse_string(text)
	_check("谱面序列化含 format", parsed is Dictionary and str(parsed.get("format", "")) == Karazip.CHART_FORMAT)

	# 长条（黄键）数据
	var hold_raw := [{"t": 2.0, "lane": 1, "type": "hold", "end": 3.0}]
	var hold_norm := ChartLoader.normalize_notes(hold_raw)
	_check("长条保留 end 与类型", hold_norm.size() == 1 and str(hold_norm[0]["type"]) == "hold" and is_equal_approx(float(hold_norm[0]["end"]), 3.0))
	var short_hold := ChartLoader.normalize_notes([{"t": 5.0, "lane": 0, "type": "hold", "end": 5.01}])
	_check("长条过短被拉长", float(short_hold[0]["end"]) >= 5.12)

	# 谱面特效清洗
	var fx_norm := ChartLoader.normalize_effects([
		{"t": 1.0, "type": "shake", "strength": 5.0, "duration": 9.0},
		{"t": 2.0, "type": "unknown"},
		{"t": -1.0, "type": "flash", "strength": 0.4},
	])
	_check("特效清洗/钳制", fx_norm.size() == 2 and float(fx_norm[0]["strength"]) <= 1.0 and float(fx_norm[0]["duration"]) <= 12.0)

	# ---------- 6. 场景实例化 ----------
	for p in ["res://scenes/boot.tscn", "res://scenes/menu.tscn", "res://scenes/calibrate.tscn",
			"res://scenes/result.tscn", "res://scenes/editor.tscn", "res://scenes/settings.tscn", "res://scenes/tutorial.tscn", "res://scenes/achievements.tscn", "res://scenes/collectibles.tscn"]:
		var inst = load(p).instantiate()
		root.add_child(inst)
		_check("场景实例化 " + p, inst != null and inst.get_script() != null)
		inst.queue_free()

	# ---------- 6b. 设置 / 打击音资源 ----------
	_check("设置含速度项", Game.settings.has("speed") and Game.settings.has("hit_volume") and Game.settings.has("slant"))
	for sfx in ["res://assets/sfx/hit_perfect.wav", "res://assets/sfx/hit_good.wav", "res://assets/sfx/hit_miss.wav"]:
		_check("打击音存在 " + sfx.get_file(), FileAccess.file_exists(sfx))
	for style in ["wood", "electronic", "metal"]:
		var ok := true
		for n in ["hit_perfect.wav", "hit_good.wav", "hit_miss.wav"]:
			if not FileAccess.file_exists("res://assets/sfx/%s/%s" % [style, n]):
				ok = false
		_check("打击音风格 " + style, ok)

	# ---------- 7. 游玩场景：空选曲 / 目录曲目 / karazip 曲目 ----------
	Game.last_play = {}
	var play0 = load("res://scenes/play.tscn").instantiate()
	root.add_child(play0)
	_check("play 空选曲保护不崩溃", play0 != null and play0.get_script() != null)
	play0.queue_free()

	if not meta.is_empty():
		Game.last_play = {"song": meta, "diff": "ez"}
		var play1 = load("res://scenes/play.tscn").instantiate()
		root.add_child(play1)
		_check("play 目录曲目实例化", play1.get_script() != null and (play1.get("notes") as Array).size() > 0)
		var hc := play1.get("hud_combo") as Label
		var hcl := play1.get("hud_combo_label") as Label
		var ha := play1.get("hud_auto_label") as Label
		_check("HUD 连击节点存在", hc != null and hcl != null and ha != null)
		if hc != null and hcl != null and ha != null:
			play1.set("combo", 4)
			play1.call("_refresh_hud")
			_check("HUD 连击 4 不显示数字", absf(hc.modulate.a) < 0.01)
			_check("HUD 连击 4 不显示 COMBO", absf(hcl.modulate.a) < 0.01)
			play1.set("combo", 5)
			play1.call("_refresh_hud")
			_check("HUD 连击 5 显示数字", hc.text == "5" and absf(hc.modulate.a - 1.0) < 0.01)
			_check("HUD 连击 5 显示 COMBO", hcl.text == "COMBO" and absf(hcl.modulate.a - 1.0) < 0.01)
			_check("HUD 数字字号最大", hc.get_theme_font_size("font_size") > hcl.get_theme_font_size("font_size"))
			_check("HUD 数字在 COMBO 上方", hc.get_index() < hcl.get_index())
			_check("HUD COMBO 在 AUTO PLAY 上方", hcl.get_index() < ha.get_index())
			var cb := hc.get_parent() as Control
			_check("HUD 连击块水平居中",
				cb != null and is_zero_approx(cb.anchor_left) and is_equal_approx(cb.anchor_right, 1.0)
				and is_zero_approx(cb.offset_left) and is_zero_approx(cb.offset_right)
				and hc.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER)
			play1.set("autoplay", true)
			play1.call("_refresh_hud")
			_check("HUD 自动游玩显示 AUTO PLAY", ha.visible)
		play1.queue_free()

	if not zsong.is_empty():
		Game.last_play = {"song": zsong, "diff": "hd"}
		var play2 = load("res://scenes/play.tscn").instantiate()
		root.add_child(play2)
		_check("play karazip 曲目实例化", play2.get_script() != null and (play2.get("notes") as Array).size() > 0)
		_check("play 使用包内音频", play2.get("audio") != null and (play2.get("audio") as AudioStreamPlayer).stream != null)
		play2.queue_free()

	# ---------- 7b. 偏移单位 & 多押识别（回归：校准后全曲瞬间判完） ----------
	# 真实存档里可能已有当前设备的校准档案；测试要验证“设置值 → play 内部单位”，
	# 先临时清空档案，避免 apply_device_profile() 把 -120 覆盖回 0。
	var saved_profiles = Game.settings.get("offset_profiles", {})
	Game.settings["offset_profiles"] = {}
	Game.settings["offset"] = -120.0
	if not zsong.is_empty():
		Game.last_play = {"song": zsong, "diff": "hd"}
		var poff = load("res://scenes/play.tscn").instantiate()
		root.add_child(poff)
		_check("偏移 -120ms 换算为 -0.12s", absf(float(poff.get("offset")) + 0.12) < 1e-6)
		_check("偏移毫秒值保留", absf(float(poff.get("offset_ms")) + 120.0) < 1e-6)
		poff.set("now", 0.5)
		poff.call("_check_misses")
		_check("偏移后不会全曲瞬间判 Miss", int((poff.get("counts") as Dictionary)["miss"]) < 5)
		_check("多押识别（HD 含和弦）", (poff.get("chords") as Dictionary).size() > 0)
		poff.queue_free()
	Game.settings["offset"] = 0.0
	Game.settings["offset_profiles"] = saved_profiles

	# ---------- 7c. 长条（黄键）判定 ----------
	var hs := Karazip.to_song_dict("res://songs/heishan.karazip")
	if not hs.is_empty():
		Game.last_play = {"song": hs, "diff": "hd"}
		var ph = load("res://scenes/play.tscn").instantiate()
		root.add_child(ph)
		var hnotes: Array = ph.get("notes")
		var hold_i := -1
		for i in hnotes.size():
			if str(hnotes[i].get("type", "")) == "hold":
				hold_i = i
				break
		_check("heishan HD 含长条", hold_i >= 0)
		if hold_i >= 0:
			var hn: Dictionary = hnotes[hold_i]
			ph.set("state", "playing")
			ph.set("now", float(hn["t"]))
			ph.call("_press_lane", int(hn["lane"]))
			_check("长条按下进入 holding", bool(hn.get("holding", false)))
			(ph.get("held") as Array)[int(hn["lane"])] = true
			ph.set("now", float(hn["end"]) + 0.05)
			ph.call("_update_holds")
			_check("长条按到尾判 Perfect", bool(hn["hit"]) and str(hn["grade"]) == "perfect")
		# 黄键：只要按住就算接住
		var cn_i := -1
		for i in hnotes.size():
			if str(hnotes[i].get("type", "")) == "catch":
				cn_i = i
				break
		_check("heishan HD 含黄键", cn_i >= 0)
		if cn_i >= 0:
			var cn: Dictionary = hnotes[cn_i]
			ph.set("state", "playing")
			ph.set("now", float(cn["t"]))
			(ph.get("held") as Array)[int(cn["lane"])] = true
			ph.call("_update_catches")
			_check("黄键按住即接住", bool(cn["hit"]) and str(cn["grade"]) == "perfect")
		# 长条 Miss 后保留变暗标记
		var dim_probe := {"t": 1.0, "lane": 1, "type": "hold", "end": 1.5, "hit": false, "holding": true}
		ph.call("_fail_hold", dim_probe)
		_check("长条 Miss 后变暗而不是消失", bool(dim_probe.get("dim", false)))
		# 轨道几何：判定时刻落在判定线上、判定线上的横向比例必须是 1
		var geo_line := 720.0 * 0.68
		var geo_w := minf(1280.0 * 0.62, 820.0)
		var geo_cx := geo_w * 0.5
		_check("判定时刻正好落在判定线", absf(float(ph.call("_y_at", 1.0, 1.0, geo_line)) - geo_line) < 0.05)
		_check("判定线上横向不缩放", absf(float(ph.call("_x_at", 123.0, geo_line, geo_line, geo_cx)) - 123.0) < 0.05)
		var geo_s := float(ph.call("_scale_at", geo_line * 0.4, geo_line))
		var geo_dx := float(ph.call("_x_at", geo_cx + 200.0, geo_line * 0.4, geo_line, geo_cx)) - geo_cx
		_check("音符与轨道边界共用同一透视比例", absf(geo_dx - 200.0 * geo_s) < 0.5 and geo_s > 0.05 and geo_s < 1.0)
		# 完全错过的长条也要走「被判定线吞掉」的动画，而不是原地消失
		var missed_hold := {"t": 2.0, "lane": 0, "type": "hold", "end": 3.2, "hit": false, "holding": false}
		(ph.get("notes") as Array).clear()
		(ph.get("notes") as Array).append(missed_hold)
		ph.set("miss_cursor", 0)
		ph.set("now", 2.6)
		ph.call("_check_misses")
		_check("错过的长条保留吞线动画标记", bool(missed_hold.get("dim", false)) and missed_hold.has("vanish_at"))
		# 播放端特效触发
		ph.set("effects", [{"t": 0.0, "type": "shake", "strength": 0.8, "duration": 0.4}])
		ph.set("effect_cursor", 0)
		ph.set("now", 0.0)
		ph.call("_update_screen_fx", 0.016)
		_check("播放端触发震撼特效", float(ph.get("shake_left")) > 0.0)
		ph.set("effects", [{"t": 0.0, "type": "camera", "strength": 0.8, "duration": 0.4}])
		ph.set("effect_cursor", 0)
		ph.set("now", 0.0)
		ph.call("_update_screen_fx", 0.016)
		_check("镜头平移触发", float(ph.get("cam_left")) > 0.0)
		ph.set("effects", [{"t": 0.0, "type": "glitch", "strength": 0.8, "duration": 0.4}])
		ph.set("effect_cursor", 0)
		ph.set("now", 0.0)
		ph.call("_update_screen_fx", 0.016)
		_check("花屏触发", float(ph.get("glitch_left")) > 0.0)
		# 多点触控：两根手指同时按两条轨道，互不顶掉
		ph.set("now", 2.6)
		var touch_a := InputEventScreenTouch.new()
		touch_a.index = 0
		touch_a.position = Vector2(540.0, 300.0)
		touch_a.pressed = true
		ph.call("_input", touch_a)
		var touch_b := InputEventScreenTouch.new()
		touch_b.index = 1
		touch_b.position = Vector2(740.0, 300.0)
		touch_b.pressed = true
		ph.call("_input", touch_b)
		var held_now: Array = ph.get("held")
		_check("多点触控同时按下两条轨道", bool(held_now[1]) and bool(held_now[2]))
		touch_a.pressed = false
		ph.call("_input", touch_a)
		held_now = ph.get("held")
		_check("松开一根手指不影响另一根", (not bool(held_now[1])) and bool(held_now[2]))
		# 暂停键：钉在左上角、不压轨道面、触屏点它不会误按音符、暂停/恢复闭环
		ph.set("state", "playing")
		for i in 4:
			(ph.get("held") as Array)[i] = false
		(ph.get("touch_lanes") as Dictionary).clear()
		var pb: Button = ph.get("pause_btn")
		_check("暂停键存在", pb != null)
		if pb != null:
			var pr := Rect2(pb.position, pb.size)
			var sr: Rect2 = ph.call("_stage_rect")
			var stage_left := sr.position.x
			_check("暂停键在左上角", pr.position.x <= 60.0 and pr.position.y <= 40.0)
			_check("暂停键够大（触屏目标）", pr.size.x >= 44.0 and pr.size.y >= 36.0)
			_check("暂停键不压轨道面", pr.position.x + pr.size.x <= stage_left)
			_check("暂停键区域不映射到轨道", int(ph.call("_lane_from_x", pr.get_center().x)) == -1)
			var tap_btn := InputEventScreenTouch.new()
			tap_btn.index = 2
			tap_btn.position = pr.get_center()
			tap_btn.pressed = true
			ph.call("_input", tap_btn)
			var held_btn: Array = ph.get("held")
			_check("点暂停键不会按下轨道", not bool(held_btn[0]) and not bool(held_btn[1]) and not bool(held_btn[2]) and not bool(held_btn[3]))
			pb.emit_signal("pressed")
			_check("按下暂停键进入暂停", bool(ph.get("paused")) and ph.get("pause_layer") != null)
			var tap_lane := InputEventScreenTouch.new()
			tap_lane.index = 3
			tap_lane.position = Vector2(540.0, 300.0)
			tap_lane.pressed = true
			ph.call("_input", tap_lane)
			_check("暂停时轨道输入被忽略", not bool((ph.get("held") as Array)[1]))
			ph.call("_resume")
			_check("继续后恢复游玩", not bool(ph.get("paused")))
			ph.set("state", "intro")
			ph.call("_pause")
			_check("进场卡期间可暂停", bool(ph.get("paused")))
			ph.call("_resume")
			ph.set("state", "playing")
		ph.queue_free()

	# ---------- 7c2. 开场留白：整份谱面推迟 3 秒（不读秒），音频跟着推迟 ----------
	var lead_song: Dictionary = hs if not hs.is_empty() else zsong
	if not lead_song.is_empty():
		Game.last_play = {"song": lead_song, "diff": "hd"}
		var pl = load("res://scenes/play.tscn").instantiate()
		root.add_child(pl)
		pl.set_process(false)
		var raw_notes2: Array = ChartLoader.load_chart(lead_song, "hd")
		var lead := float(pl.get("chart_lead"))
		var moved: Array = pl.get("notes")
		_check("开场留白 = 3 秒", lead > 2.9 and lead < 3.1)
		_check("第一颗音符在留白之后（从顶部落下）", float(moved[0]["t"]) >= lead - 0.001)
		_check("后移量与留白一致", absf(float(moved[0]["t"]) - (float(raw_notes2[0]["t"]) + lead)) < 0.001)
		var raw_hold: Dictionary = {}
		var moved_hold: Dictionary = {}
		for n in raw_notes2:
			if str(n.get("type", "tap")) == "hold":
				raw_hold = n
				break
		for n in moved:
			if str(n.get("type", "tap")) == "hold":
				moved_hold = n
				break
		if not raw_hold.is_empty() and not moved_hold.is_empty():
			_check("长条尾部跟着一起推迟（长度不变）", absf(
				(float(moved_hold["end"]) - float(moved_hold["t"]))
				- (float(raw_hold["end"]) - float(raw_hold["t"]))
			) < 0.001)
		var raw_fx2: Array = ChartLoader.load_effects(lead_song, "hd")
		if not raw_fx2.is_empty():
			var moved_fx: Array = pl.get("effects")
			_check("特效跟着谱面一起推迟", absf(
				float((moved_fx[0] as Dictionary)["t"]) - (float((raw_fx2[0] as Dictionary)["t"]) + lead)
			) < 0.001)
		_check("判定时长跟着延长", absf(float(pl.get("duration")) - (float(lead_song.get("duration", 0.0)) + lead)) < 0.001)
		pl.set("now", lead)
		pl.call("_start_audio")
		_check("音频在留白结束才起播", absf(float(pl.get("audio_offset")) - lead) < 0.001)
		pl.queue_free()

	# ---------- 7d. 进退场动画：进场黑屏+谱面信息 → 淡出；结束模糊 → 边框 → 灰色填充 → 成绩 ----------
	if not zsong.is_empty():
		Game.last_play = {"song": zsong, "diff": "hd"}
		var pa = load("res://scenes/play.tscn").instantiate()
		root.add_child(pa)
		pa.set_process(false)   # 动画由测试手动推进
		_check("进场先是黑屏", str(pa.get("state")) == "intro" and pa.get("intro_layer") != null)
		var meta_txt := str(pa.call("_meta_text"))
		_check("黑屏上有谱面信息", meta_txt.contains("BPM") and meta_txt.contains("键"))
		pa.call("_tick_intro", 0.5)
		_check("停留期黑屏仍然不透明", is_equal_approx(float((pa.get("intro_layer") as Control).modulate.a), 1.0))
		pa.call("_tick_intro", 0.6)
		var fade_a := float((pa.get("intro_layer") as Control).modulate.a)
		_check("黑屏逐渐退出（透明度在降）", fade_a > 0.0 and fade_a < 1.0)
		_check("淡出时已经进游玩（没有读秒）", str(pa.get("state")) == "playing")
		pa.call("_tick_intro", 0.8)
		_check("淡出结束后黑屏移除", pa.get("intro_layer") == null)

		var pb2 = load("res://scenes/play.tscn").instantiate()
		root.add_child(pb2)
		pb2.set_process(false)
		pb2.set("audio_missing", true)
		pb2.set("duration", 0.0)
		pb2.set("now", 5.0)
		pb2.set("state", "playing")
		for nn in (pb2.get("notes") as Array):
			nn["hit"] = true
		(pb2.get("counts") as Dictionary)["perfect"] = (pb2.get("notes") as Array).size()
		pb2.call("_check_finish", false)
		_check("结束后先进入模糊", str(pb2.get("state")) == "done" and pb2.get("outro_layer") != null)
		pb2.call("_tick_outro", 0.25)
		var ob := float(pb2.get("outro_blur"))
		_check("模糊强度随时间上升", ob > 0.0 and ob < 1.0)
		pb2.call("_tick_outro", 1.0)
		_check("模糊到位后准备切结算", bool(pb2.get("outro_done")))

		# 结算三段：边框 → 灰色填充 → 成绩
		Game.last_result = {"title": "测试曲", "diff": "hd", "rec": {
			"score": 1234, "acc": 0.9, "combo": 30,
			"counts": {"perfect": 20, "good": 3, "miss": 1}, "grade": "A",
			"total": 24, "judge": {"perfect_ms": 80, "good_ms": 140},
			"early": 4, "late": 2, "avg_delta": 3.0}}
		Game.result_bg = null
		var rs = load("res://scenes/result.tscn").instantiate()
		root.add_child(rs)
		rs.set_process(false)
		_check("结算开头只有边框在亮", float(rs.get("border_alpha")) == 0.0 and float(rs.get("fill_ratio")) == 0.0 and float(rs.get("content_alpha")) == 0.0)
		rs.call("_tick_reveal", 0.34)
		_check("先亮边框、还没填充", float(rs.get("border_alpha")) > 0.9 and float(rs.get("fill_ratio")) == 0.0 and float(rs.get("content_alpha")) == 0.0)
		rs.call("_tick_reveal", 0.20)
		_check("接着灰色填充", float(rs.get("fill_ratio")) > 0.3 and float(rs.get("fill_ratio")) < 1.0 and float(rs.get("content_alpha")) == 0.0)
		rs.call("_tick_reveal", 0.60)
		_check("最后成绩淡入", float(rs.get("content_alpha")) >= 1.0 and bool(rs.get("reveal_done")))
		var fill_node: ColorRect = rs.get("fill")
		_check("填充是灰色", fill_node != null and absf(fill_node.color.r - fill_node.color.g) < 0.05 and absf(fill_node.color.g - fill_node.color.b) < 0.05)
		var probe_img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
		probe_img.fill(Color(0.2, 0.3, 0.4))
		Game.result_bg = ImageTexture.create_from_image(probe_img)
		var rs2 = load("res://scenes/result.tscn").instantiate()
		root.add_child(rs2)
		_check("结算用上一帧糊图当背景", rs2.get("bg_rect") != null)
		rs2.queue_free()
		Game.result_bg = null
		pa.queue_free()
		pb2.queue_free()
		rs.queue_free()

	# ---------- 8. 编辑器闭环：载入 → 放置 → 保存 → 复读 ----------
	var ed = load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	_check("编辑器场景实例化", ed.get_script() != null)
	if not meta.is_empty():
		_check("编辑器载入目录曲目", bool(ed.call("load_song", meta)))
		var ed_notes: Dictionary = ed.get("notes_by_diff")
		_check("编辑器读到 EZ 谱面", (ed_notes["ez"] as Array).size() > 0)
		var before: int = (ed_notes["ez"] as Array).size()
		var added: bool = bool(ed.call("add_note", 1.2345, 2))
		_check("编辑器放置音符", added)
		ed_notes = ed.get("notes_by_diff")
		_check("编辑器音符数 +1", (ed_notes["ez"] as Array).size() == before + 1)
		_check("编辑器重复放置被拒绝", not bool(ed.call("add_note", 1.2345, 2)))
		ed_notes = ed.get("notes_by_diff")
		_check("拒绝后音符数不变", (ed_notes["ez"] as Array).size() == before + 1)
		var man: Dictionary = ed.call("build_manifest")
		_check("编辑器 manifest 结构", (man["song"] as Dictionary).has("judge") and (man["song"] as Dictionary)["difficulties"].has("hd"))
		var saved: Dictionary = ed.call("save_package", TMP_PACK)
		_check("编辑器保存 karazip", bool(saved["ok"]))
		var vs := Karazip.validate(TMP_PACK)
		_check("编辑器产物校验通过", bool(vs["ok"]))
		var zsong2 := Karazip.to_song_dict(TMP_PACK)
		var notes2 := ChartLoader.load_chart(zsong2, "ez")
		_check("编辑器产物可复读", notes2.size() == before + 1)
		_check("编辑器判断窗口写入包", (zsong2.get("judge", {}) as Dictionary).has("perfect_ms"))
		# 编辑器支持长条 / 黄键
		_check("编辑器新增长条", bool(ed.call("add_note", 9.0, 0, "hold", 10.0)))
		_check("编辑器新增黄键", bool(ed.call("add_note", 9.5, 2, "catch")))
		var saved2: Dictionary = ed.call("save_package", "user://tmp_editor2.karazip")
		_check("编辑器保存含新类型", bool(saved2["ok"]))
		var z2 := Karazip.to_song_dict("user://tmp_editor2.karazip")
		var n2 := ChartLoader.load_chart(z2, "ez")
		var has_hold := n2.any(func(n): return str(n.get("type", "")) == "hold")
		var has_catch := n2.any(func(n): return str(n.get("type", "")) == "catch")
		_check("保存后长条/黄键类型保留", has_hold and has_catch)
		# 编辑器特效保存/读回
		ed.call("_add_effect", 3.0)
		ed.call("_add_effect", 5.0, 4.2)
		var saved3: Dictionary = ed.call("save_package", "user://tmp_editor3.karazip")
		_check("编辑器保存含特效", bool(saved3["ok"]))
		var z3 := Karazip.to_song_dict("user://tmp_editor3.karazip")
		var raw3 := ChartLoader.load_chart_raw(z3, "ez")
		_check("编辑器特效保存/读回", (raw3.get("effects", []) as Array).size() > 0)
		var dur_ok := false
		for e in (raw3.get("effects", []) as Array):
			if absf(float(e["t"]) - 5.0) < 0.01 and absf(float(e["duration"]) - 4.2) < 0.2:
				dur_ok = true
		_check("持续特效时长保存/读回", dur_ok)
		_check("编辑器特效时长控件", ed.get("fx_dur_spin") != null)
		# 竖屏预览 + 手动输入
		ed.call("_toggle_portrait")
		_check("编辑器可切竖屏", bool(ed.get("portrait")))
		var vy: float = float(ed.call("_v_y_at", 3.0))
		_check("竖屏时间↔像素可逆", absf(float(ed.call("_v_time_at", vy)) - 3.0) < 0.001)
		ed.call("_toggle_recording")
		ed.set("cursor_time", 5.0)
		ed.call("_rec_down", 0)
		ed.set("cursor_time", 6.0)
		ed.call("_rec_up", 0)
		var rec_notes: Array = (ed.get("notes_by_diff") as Dictionary)["ez"]
		var rec_hold := false
		for n in rec_notes:
			if int(n["lane"]) == 0 and str(n.get("type", "")) == "hold" \
					and absf(float(n["t"]) - 5.0) < 0.2 and float(n.get("end", 0.0)) > 5.6:
				rec_hold = true
		_check("手动输入长按生成长条", rec_hold)
		ed.set("cursor_time", 8.0)
		ed.call("_rec_down", 3)
		ed.set("cursor_time", 8.05)
		ed.call("_rec_up", 3)
		var rec_tap := false
		for n in (ed.get("notes_by_diff") as Dictionary)["ez"]:
			if int(n["lane"]) == 3 and absf(float(n["t"]) - 8.0) < 0.2 and str(n.get("type", "tap")) == "tap":
				rec_tap = true
		_check("手动输入短按放置点按", rec_tap)
	ed.queue_free()

	_cleanup()
	if errors == 0:
		print("[SMOKE] ALL PASS")
	else:
		print("[SMOKE] FAILED count=", errors)
	quit(0 if errors == 0 else 1)

func _cleanup() -> void:
	for p in [TMP_PACK, "user://tmp_editor2.karazip", "user://tmp_editor3.karazip", TMP_SONGS.path_join("test_beat.karazip")]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

func _check(name: String, ok: bool) -> void:
	if ok:
		print("[PASS] " + name)
	else:
		print("[FAIL] " + name)
		errors += 1
