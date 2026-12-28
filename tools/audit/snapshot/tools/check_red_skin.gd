extends SceneTree

func _initialize() -> void:
	call_deferred("_check")


func _check() -> void:
	var game = root.get_node("Game")
	game.refresh_songs()
	game.current_pack = game.PACK_SINGLES
	game.owned_singles["about_death"] = {"at": 0}
	var singles: Array = game.songs_of_pack(game.PACK_SINGLES)
	var normal_song: Dictionary = {}
	for s in singles:
		if str(s.get("id", "")) != "about_death":
			normal_song = s
			break
	if normal_song.is_empty():
		print("NO_NORMAL_SONG")
		quit()
		return
	game.owned_singles[str(normal_song["id"])] = {"at": 0}
	game.menu_pick[game.PACK_SINGLES] = "about_death"

	# ---- 选歌菜单：About death 红皮 ----
	var menu: Control = load("res://scenes/menu.tscn").instantiate()
	root.add_child(menu)
	for i in 6:
		await process_frame
	var bars = menu.get("preview_bars")
	var red_menu: bool = bool(menu.get("boss_red"))
	var bars_red: Color = bars.color
	await create_timer(1.8).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tools/shot_menu_about_death.png")
	print("MENU_ABOUT red=", red_menu, " bars=", bars_red, " row_accent=", menu.get("rows")[menu.get("sel")].get("accent") if menu.get("rows") != null else "n/a")

	# ---- 切到普通曲：恢复蓝皮 ----
	var normal_i := -1
	for i in singles.size():
		if str(singles[i].get("id", "")) == str(normal_song["id"]):
			normal_i = i
			break
	menu.get("song_list").go(normal_i, false)
	for i in 6:
		await process_frame
	await create_timer(1.4).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tools/shot_menu_blue.png")
	print("MENU_NORMAL id=", normal_song["id"], " red=", bool(menu.get("boss_red")), " bars=", bars.color)
	menu.queue_free()
	await process_frame

	# ---- 游玩：About death 红皮 + 红色频谱 ----
	game.last_play = {"song": game.find_song("about_death"), "diff": "ez", "practice": true}
	var pa: Control = load("res://scenes/play.tscn").instantiate()
	root.add_child(pa)
	for i in 4:
		await process_frame
	pa.call("_begin_play")
	var intro_a = pa.get("intro_layer")
	if intro_a != null:
		intro_a.visible = false
	pa.call("_start_audio")
	await create_timer(1.6).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tools/shot_play_about_death_red.png")
	print("PLAY_ABOUT boss_red=", bool(pa.get("boss_red")), " track_red=", pa.get("track_red"), " accent=", pa.get("bg_terrain").accent)
	pa.queue_free()
	await process_frame

	# ---- 游玩：普通曲保持蓝皮 ----
	game.last_play = {"song": normal_song, "diff": "ez", "practice": true}
	var pn: Control = load("res://scenes/play.tscn").instantiate()
	root.add_child(pn)
	for i in 4:
		await process_frame
	pn.call("_begin_play")
	var intro_n = pn.get("intro_layer")
	if intro_n != null:
		intro_n.visible = false
	pn.call("_start_audio")
	await create_timer(1.2).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tools/shot_play_normal_blue.png")
	print("PLAY_NORMAL boss_red=", bool(pn.get("boss_red")), " track_red=", pn.get("track_red"), " accent=", pn.get("bg_terrain").accent)
	pn.queue_free()
	await process_frame

	print("RED_SKIN_CHECK=OK")
	quit()