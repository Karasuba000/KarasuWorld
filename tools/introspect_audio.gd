extends SceneTree

## 临时内省：列出音频相关类的脚本可见方法（跑完即删）

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	for cn in ["AudioStreamMP3", "AudioStreamOggVorbis", "AudioStreamWAV",
			"AudioEffectCapture", "AudioStreamPlayer", "AudioStreamGeneratorPlayback",
			"AudioServer"]:
		if not ClassDB.class_exists(cn):
			print(cn, " :: (not found)")
			continue
		var methods: Array = []
		for m in ClassDB.class_get_method_list(cn):
			methods.append(str(m.name))
		print(cn, " :: ", ", ".join(methods))
	quit()
