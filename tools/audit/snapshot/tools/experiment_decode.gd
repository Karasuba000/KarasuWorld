extends SceneTree

## 临时实验：验证三种格式能否离线取到 PCM 样本

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	# 方法签名
	for m in ClassDB.class_get_method_list("AudioStream"):
		if str(m.name) in ["can_be_sampled", "generate_sample", "is_meta_stream"]:
			print("META ", m)

	var files := [
		"res://songs/_boss_riyue/audio.mp3",
		"res://songs/_boss_riyue/audio2.ogg",
		"res://songs/_source/test_beat/audio.wav",
	]
	for f in files:
		if not FileAccess.file_exists(f):
			print("MISS ", f)
			continue
		var bytes := FileAccess.get_file_as_bytes(f)
		var st: AudioStream = Karazip.audio_from_bytes(bytes, f)
		print("---- ", f, " bytes=", bytes.size())
		if st == null:
			print("  stream=null")
			continue
		print("  class=", st.get_class(), " len=", st.get_length(), " mono=", st.is_monophonic())
		print("  can_sample=", st.can_be_sampled(), " meta=", st.is_meta_stream())
		if st.can_be_sampled():
			var ret: Variant
			var err: Variant = st.call("generate_sample", 0.0)
			print("  generate_sample(0) type=", typeof(err), " class=", err.get_class() if err is Object else "-")
			if err is PackedVector2Array:
				print("  frames=", err.size(), " first=", err[0] if err.size() > 0 else "empty")
			elif err is Array:
				print("  arr size=", err.size(), " first=", err[0] if err.size() > 0 else "empty")
			else:
				print("  value=", str(err).substr(0, 120))
	quit()
