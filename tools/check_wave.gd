extends SceneTree

## 波形缓存自检：不启动游戏流程，直接给编辑器注入曲目信息并读缓存。

func _initialize() -> void:
	var ed = load("res://scripts/editor.gd").new()
	root.add_child(ed)
	await process_frame
	ed.song = {"id": "hanshuang"}
	ed.duration = 107.717
	ed._load_wave_cache()
	print("WAVE peaks=%d duration=%.2f flag=%s" % [
		ed.wave_peaks.size(), ed.wave_duration, str(ed.wave_loaded)])
	quit(0 if ed.wave_peaks.size() == 2048 else 1)
