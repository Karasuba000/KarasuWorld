extends SceneTree

## 白穗血日关自检：正常 play 流程 + 禁止按键 + 血条
## 用法：Godot --path <工程> --script res://tools/shot_boss_hp.gd（非 headless）

var shot := "res://tools/"
var ps: Control

func _init() -> void:
	call_deferred("_run")

func _shot(name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png(shot + name)
	print("SHOT ", name, " ", img.get_width(), "x", img.get_height())

## 分步推进时间：每次 0.2s 一帧，让 Miss 扫描按真实节奏跑，不做大跳
func _warp(target: float, step_ms := 200.0) -> void:
	var guard := 0
	while ps.now < target and guard < 900:
		ps.start_ms -= step_ms
		await process_frame
		await process_frame
		guard += 1
	await process_frame

func _run() -> void:
	var game: Node = root.get_node("Game")
	var song: Dictionary = game.load_dir_song("res://songs/_boss_riyue")
	print("SONG id=", song.get("id"), " title=", song.get("title"), " dur=", song.get("duration"),
		" boss=", song.get("boss"), " boss_hp=", song.get("boss_hp"))
	if song.is_empty():
		quit()
		return
	game.last_play = {"song": song, "diff": "in"}
	ps = load("res://scenes/play.tscn").instantiate()
	root.add_child(ps)
	await process_frame
	await process_frame
	print("READY state=", ps.state, " notes=", ps.notes.size(), " forbidden=", ps.forbidden_total,
		" hp=%.1f" % ps.hp, " boss_hp=", ps.boss_hp)
	await create_timer(2.6).timeout
	print("PLAYING state=", ps.state, " now=%.2f" % ps.now, " duration=%.2f" % ps.duration)
	await _shot("shot_hp_intro.png")
	if ps.audio != null:
		ps.audio.stop()

	# 第一颗禁止音符
	var fi := -1
	for i in ps.notes.size():
		var n: Dictionary = ps.notes[i]
		if bool(n.get("forbidden", false)) and float(n["t"]) > 6.0:
			fi = i
			break
	if fi < 0:
		print("NO FORBIDDEN NOTE")
		quit()
		return
	var fn: Dictionary = ps.notes[fi]
	var ft: float = float(fn["t"]) + float(ps.offset)
	print("PICK forb t=%.2f lane=%d" % [ft, int(fn["lane"])])
	await _warp(ft - 0.85)
	print("FALL now=%.2f hp=%.1f" % [ps.now, ps.hp])
	await _shot("shot_hp_forbidden_fall.png")
	await _warp(ft - 0.35, 60.0)
	await _warp(ft - 0.05, 20.0)
	var hp_before: float = ps.hp
	var wrong_before: int = ps.forbidden_wrong
	ps._press_lane(int(fn["lane"]))
	print("WRONG PRESS hp %.1f -> %.1f wrong %d -> %d hit=%s" % [
		hp_before, ps.hp, wrong_before, ps.forbidden_wrong, bool(fn["hit"])])
	await _shot("shot_hp_forbidden_hit.png")

	# 下一颗禁止音符：不按，让它滑过去
	var fi2 := -1
	for i in range(fi + 1, ps.notes.size()):
		var n2: Dictionary = ps.notes[i]
		if bool(n2.get("forbidden", false)):
			fi2 = i
			break
	if fi2 >= 0:
		var f2: Dictionary = ps.notes[fi2]
		var t2: float = float(f2["t"]) + float(ps.offset)
		await _warp(t2 + 0.30)
		print("CLEAN PASS hit=%s grade=%s hp=%.1f" % [bool(f2["hit"]), str(f2["grade"]), ps.hp])

	# 血条打空
	print("DRAIN cfg drain=%.3f start=%.1f max=%.1f hit=%.2f miss=%.2f forb=%d/%d events=%d" % [
		ps.hp_drain, ps.hp_start, ps.hp_max, ps.hp_hit, ps.hp_miss,
		ps.hp_forb_press, ps.hp_forb_pass, ps.hp_events.size()])
	ps.hp = 0.05
	await create_timer(1.4).timeout
	print("DEAD state=", ps.state, " hp=%.1f dead=%s wrong=%d" % [ps.hp, ps.hp_dead, ps.forbidden_wrong])
	await _shot("shot_hp_dead.png")
	quit()

