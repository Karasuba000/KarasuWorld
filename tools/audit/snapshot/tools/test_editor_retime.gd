extends Node

## 编辑器 BPM 一键重排自检：改 BPM → 网格变化 → 重排全谱 → 撤销恢复。
## 用法：Godot --headless --path <工程> res://tools/test_editor_retime.tscn

var fails: Array[String] = []

func _ready() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String, detail := "") -> void:
	if ok:
		print("  PASS ", label)
	else:
		fails.append(label + (" | " + detail if detail != "" else ""))
		print("  FAIL ", label, " | ", detail)

func _run() -> void:
	var game: Node = get_node("/root/Game")
	game.editor_target = "res://songs/_boss_riyue"
	game.editor_entry = ""
	var ed: Control = load("res://scenes/editor.tscn").instantiate()
	add_child(ed)
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().create_timer(0.8).timeout

	var diff := str(ed.diff)
	var notes: Array = ed.notes_by_diff.get(diff, [])
	print("EDITOR diff=", diff, " notes=", notes.size(), " bpm=", ed.bpm_spin.value, " anchor=", ed.bpm_anchor)
	_check(notes.size() > 0, "曲目有音符")
	if notes.is_empty():
		_finish()
		return

	var old_bpm := float(ed.bpm_anchor)
	var new_bpm := old_bpm + 8.0
	var t0 := float(notes[0]["t"])
	var beat0 := float(ed._beat_len())
	ed.bpm_spin.value = new_bpm
	await get_tree().process_frame

	_check(absf(float(ed.song.get("bpm", 0.0)) - new_bpm) < 0.001,
		"改 BPM 同步到 song", "song.bpm=%s" % str(ed.song.get("bpm", null)))
	_check(absf(float(ed._beat_len()) - 60.0 / new_bpm) < 0.0001,
		"网格拍长随 BPM 变化", "beat=%s" % str(ed._beat_len()))
	_check(absf(float(ed._beat_len()) - beat0) > 0.001, "拍长确实变了")
	_check(not ed.bpm_retime_btn.disabled, "重排按钮可点", ed.bpm_retime_btn.text)

	ed._retime_all_by_bpm()
	await get_tree().process_frame
	var notes2: Array = ed.notes_by_diff.get(diff, [])
	var t1 := float(notes2[0]["t"])
	var expect := t0 * old_bpm / new_bpm
	_check(absf(t1 - expect) < 0.003, "音符按 BPM 比例重排",
		"t0=%.3f t1=%.3f expect=%.3f" % [t0, t1, expect])
	_check(absf(float(ed.bpm_anchor) - new_bpm) < 0.001, "anchor 更新到新 BPM")
	_check(ed.bpm_retime_btn.disabled, "重排后按钮置灰")

	ed._undo()
	await get_tree().process_frame
	var notes3: Array = ed.notes_by_diff.get(diff, [])
	var t2 := float(notes3[0]["t"])
	_check(absf(t2 - t0) < 0.003, "撤销恢复旧时间",
		"t2=%.3f t0=%.3f" % [t2, t0])
	_check(absf(float(ed.bpm_anchor) - old_bpm) < 0.001, "撤销恢复旧 anchor",
		"anchor=%s" % str(ed.bpm_anchor))

	# 改 BPM 但未重排时，保存必须被拦截，不能写出错位曲包。
	ed.bpm_spin.value = old_bpm + 5.0
	await get_tree().process_frame
	var res: Dictionary = ed.save_package("user://zz_should_not_exist.karazip")
	_check(str(res.get("error", "")) == "bpm_not_retimed",
		"未重排时保存被拦截", str(res))
	_check(not FileAccess.file_exists("user://zz_should_not_exist.karazip"),
		"拦截后没有写出文件")

	_finish()

func _finish() -> void:
	if fails.is_empty():
		print("EDITOR_RETIME_ALL_PASS")
		get_tree().quit(0)
	else:
		print("EDITOR_RETIME_FAIL ", fails.size())
		for f in fails:
			print("  - ", f)
		get_tree().quit(1)
