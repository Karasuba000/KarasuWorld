extends SceneTree

## 宣传片素材采集脚本（只读截帧，不修改任何游戏数据/代码）。
## 用法示例：
##   Godot --path <工程> -s res://tools/promo_capture.gd --resolution 1920x1080 -- play everything in 2.0 9.0 30 play_everything
##   Godot --path <工程> -s res://tools/promo_capture.gd --resolution 1920x1080 -- gacha gold 0.5 8.6 30 gacha_gold
## 输出：res://tools/promo_frames/<tag>/f_00000.rgb（RGB8 原始帧）+ meta.txt

var _out_dir := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		print("PROMO: missing mode")
		quit()
		return
	var mode := String(args[0])
	if mode == "play":
		await _run_play(args)
	elif mode == "gacha":
		await _run_gacha(args)
	else:
		print("PROMO: unknown mode ", mode)
		quit()


func _prep_dir(tag: String) -> void:
	_out_dir = "res://tools/promo_frames/" + tag
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out_dir))


func _write_frame(img: Image, idx: int) -> void:
	img.convert(Image.FORMAT_RGB8)
	var bytes := img.get_data()
	var f := FileAccess.open(_out_dir + "/f_%05d.rgb" % idx, FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()


func _write_meta(size: Vector2i) -> void:
	var f := FileAccess.open(_out_dir + "/meta.txt", FileAccess.WRITE)
	f.store_string("%d %d\n" % [size.x, size.y])
	f.close()


func _run_play(args: Array) -> void:
	# play <song_id> <diff> <delay> <duration> <fps> <tag>
	var song_id := String(args[1])
	var diff := String(args[2])
	var delay := float(args[3])
	var duration := float(args[4])
	var fps := float(args[5])
	var tag := String(args[6]) if args.size() > 6 else "play"
	_prep_dir(tag)
	var game: Node = root.get_node("Game")
	game.set_autoplay(true)
	var song: Dictionary = game.find_song(song_id)
	if song.is_empty():
		print("PROMO: song not found ", song_id)
		quit()
		return
	game.last_play = {"song": song, "diff": diff, "fake_boss": false}
	var sc: Control = load("res://scenes/play.tscn").instantiate()
	root.add_child(sc)
	for i in 4:
		await process_frame
	sc.call("_begin_play")
	if sc.get("intro_layer") != null:
		sc.get("intro_layer").visible = false
	sc.call("_start_audio")
	var started := Time.get_ticks_msec()
	while (Time.get_ticks_msec() - started) < int(delay * 1000.0):
		await process_frame
	var t0 := Time.get_ticks_msec()
	var next_t := 0.0
	var idx := 0
	var size := root.get_texture().get_image().get_size()
	_write_meta(size)
	while true:
		var el := (Time.get_ticks_msec() - t0) / 1000.0
		if el >= duration:
			break
		await RenderingServer.frame_post_draw
		el = (Time.get_ticks_msec() - t0) / 1000.0
		if el >= next_t:
			var img := root.get_texture().get_image()
			_write_frame(img, idx)
			idx += 1
			next_t += 1.0 / fps
			if el > next_t + 0.5:
				next_t = el + 1.0 / fps
	print("PROMO_PLAY_DONE frames=", idx, " size=", size, " now=", sc.get("now"))
	quit()


func _run_gacha(args: Array) -> void:
	# gacha <rarity> <t0> <t1> <fps> <tag>
	var rarity := String(args[1])
	var t0 := float(args[2])
	var t1 := float(args[3])
	var fps := float(args[4])
	var tag := String(args[5]) if args.size() > 5 else "gacha"
	_prep_dir(tag)
	var scene: Control = load("res://scenes/gacha_test.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	var size := root.get_texture().get_image().get_size()
	_write_meta(size)
	var total := int(ceil((t1 - t0) * fps))
	var idx := 0
	for i in total:
		var t := t0 + float(i) / fps
		scene.debug_seek(t, rarity)
		await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		_write_frame(img, idx)
		idx += 1
	print("PROMO_GACHA_DONE frames=", idx, " size=", size)
	quit()
