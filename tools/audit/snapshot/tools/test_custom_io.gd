extends Node

## 自定义曲包导入 / 导出守卫测试（无头场景运行）
## godot --headless --path <project> res://tools/test_custom_io.tscn

var fails: Array[String] = []

func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		print("  PASS  ", label)
	else:
		fails.append(label + ("" if detail == "" else " :: " + detail))
		print("  FAIL  ", label, "  ", detail)

func _ready() -> void:
	var dir := Game.writable_songs_dir()
	DirAccess.make_dir_recursive_absolute(dir)
	var test_id := "zz_io_test"
	var src := dir.path_join(test_id + ".karazip")
	# 清理上次残留
	for f in [src, dir.path_join(test_id + "_2.karazip"), dir.path_join(test_id + "_3.karazip")]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	var exp_dir := "user://_io_test"
	DirAccess.make_dir_recursive_absolute(exp_dir)
	var exp := exp_dir.path_join(test_id + ".karazip")
	if FileAccess.file_exists(exp):
		DirAccess.remove_absolute(exp)

	var manifest := {
		"format": Karazip.FORMAT,
		"version": Karazip.VERSION,
		"created_by": "io-test",
		"song": {
			"id": test_id,
			"title": "IO 测试曲",
			"artist": "IO",
			"bpm": 120,
			"duration": 10.0,
			"audio": "audio/test.wav",
			"difficulties": {"ez": {"chart": "charts/ez.json", "level": 1}},
		},
	}
	var chart := JSON.stringify({
		"format": Karazip.CHART_FORMAT,
		"version": 1,
		"bpm": 120,
		"offset": 0.0,
		"notes": [{"t": 1.0, "lane": 0, "type": "tap"}],
	})
	var wav := PackedByteArray()
	wav.resize(44)
	wav.encode_u32(0, 0x46464952)
	wav.encode_u32(4, 36)
	wav.encode_u32(8, 0x45564157)
	wav.encode_u32(12, 0x20746D66)
	wav.encode_u32(16, 16)
	wav.encode_u16(20, 1)
	wav.encode_u16(22, 2)
	wav.encode_u32(24, 44100)
	wav.encode_u32(28, 176400)
	wav.encode_u16(32, 4)
	wav.encode_u16(34, 16)
	wav.encode_u32(36, 0x61746164)
	wav.encode_u32(40, 0)
	var save_res := Karazip.save(src, manifest, {
		"audio/test.wav": wav,
		"charts/ez.json": chart.to_utf8_buffer(),
	})
	_check(bool(save_res.get("ok", false)), "生成测试曲包", str(save_res))

	var v := Karazip.validate(src)
	_check(bool(v["ok"]), "测试曲包校验", str(v))

	Game.refresh_songs()
	var custom := Game.songs_of_pack(Game.PACK_CUSTOM)
	var song := {}
	for s in custom:
		if str(s.get("id", "")) == test_id:
			song = s
			break
	_check(not song.is_empty(), "测试曲目进入自定义曲库", "count=%d" % custom.size())
	if song.is_empty():
		_finish(src, exp)
		return

	var guard := Game.custom_export_guard(song)
	_check(bool(guard["ok"]), "自定义曲目允许导出", str(guard))

	var ex := Game.export_custom_karazip(song, exp)
	_check(bool(ex["ok"]), "导出到 user:// 外部目录", str(ex))
	_check(FileAccess.file_exists(exp), "导出文件存在")
	_check(bool(Karazip.validate(exp)["ok"]), "导出文件可再校验")

	# 同名导入：必须自动加序号，不能覆盖原包
	var before := FileAccess.get_file_as_bytes(src)
	var imp := Game.import_karazip(exp)
	_check(bool(imp["ok"]), "导入导出的包", str(imp))
	_check(str(imp.get("path", "")) != src, "同名导入不覆盖原包", str(imp.get("path", "")))
	_check(bool(imp.get("renamed", false)), "同名导入标记为改名")
	_check(FileAccess.get_file_as_bytes(src) == before, "原包字节未变化")

	# 批量导入
	var batch := Game.import_karazips([exp, exp])
	_check(bool(batch["ok"]), "批量导入返回成功", str(batch))
	_check((batch.get("imported", []) as Array).size() == 2, "批量导入两个文件")
	# FileDialog 实际传入 PackedStringArray
	var packed := PackedStringArray([exp])
	var batch_packed := Game.import_karazips(packed)
	_check(bool(batch_packed["ok"]), "PackedStringArray 批量导入", str(batch_packed))
	# 已位于曲库的同文件再次导入：不复制、不报错
	var same := Game.import_karazip(str(imp["path"]))
	_check(bool(same["ok"]) and str(same["path"]) == str(imp["path"]), "曲库内文件重复导入不复制", str(same))

	# 官方曲目守卫
	var official := {}
	for pack in Game.CHAPTER_PACKS + [Game.PACK_SINGLES]:
		var arr := Game.songs_of_pack(str(pack))
		if not arr.is_empty():
			official = arr[0]
			break
	_check(not official.is_empty(), "找到官方曲目用于反向测试")
	if not official.is_empty():
		var og := Game.custom_export_guard(official)
		_check(not bool(og["ok"]), "官方曲目拒绝导出", str(og))
		# 导入侧：官方同 ID 的包也不允许进自定义曲库
		var cm := manifest.duplicate(true)
		(cm["song"] as Dictionary)["id"] = str(official.get("id", "collide"))
		var cpath := "user://_io_test/zz_io_test_collision.karazip"
		Karazip.save(cpath, cm, {
			"audio/test.wav": wav,
			"charts/ez.json": chart.to_utf8_buffer(),
		})
		var ci := Game.import_karazip(cpath)
		_check(not bool(ci["ok"]), "官方同 ID 拒绝导入", str(ci))
		_check(not FileAccess.file_exists(dir.path_join("zz_io_test_collision.karazip")), "碰撞包未进入曲库")

	# 非 karazip 的自定义目录曲目：伪造 source=dir
	var fake := {"pack": Game.PACK_CUSTOM, "source": "dir", "id": "x", "karazip": src}
	_check(not bool(Game.custom_export_guard(fake)["ok"]), "非 karazip 来源拒绝导出")
	# 与官方同 ID 的自定义包：拒绝
	var collide := song.duplicate(true)
	collide["id"] = str(official.get("id", "collide"))
	_check(not bool(Game.custom_export_guard(collide)["ok"]), "官方同 ID 拒绝导出")
	# 路径逃逸：karazip 指向 res://
	var outside := song.duplicate(true)
	outside["karazip"] = "res://songs/x.karazip"
	_check(not bool(Game.custom_export_guard(outside)["ok"]), "res:// 路径拒绝导出")

	_finish(src, exp, [dir.path_join(test_id + "_2.karazip"), dir.path_join(test_id + "_3.karazip")])

func _finish(src: String, exp: String, extra: Array = []) -> void:
	for f in [src, exp] + extra:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	var cf := "user://_io_test/zz_io_test_collision.karazip"
	if FileAccess.file_exists(cf):
		DirAccess.remove_absolute(cf)
	var dir := Game.writable_songs_dir()
	if DirAccess.dir_exists_absolute(dir):
		for n in DirAccess.get_files_at(dir):
			if str(n).begins_with("zz_io_test") and str(n).ends_with(".karazip"):
				DirAccess.remove_absolute(dir.path_join(str(n)))
	var d := "user://_io_test"
	if DirAccess.dir_exists_absolute(d):
		DirAccess.remove_absolute(d)
	if fails.is_empty():
		print("CUSTOM_IO_ALL_PASS")
	else:
		print("CUSTOM_IO_FAIL ", fails)
	get_tree().quit(0 if fails.is_empty() else 1)
