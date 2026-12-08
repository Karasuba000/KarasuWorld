extends SceneTree

const SaveIO = preload("res://scripts/save_store.gd")

## headless 存档核心测试：不加载游戏场景，只验证 SaveIO 的迁移、原子写入和导出校验。

func _initialize() -> void:
	var base := "user://save_store_test_%d" % Time.get_ticks_msec()
	var path := base + "/save.json"
	var ok := true

	# 1) 原子写入 + 有效旧档轮换为 .bak
	if not SaveIO.write_json_atomic(path, {"save_version": 1, "x": 1}, false):
		push_error("atomic write failed")
		ok = false
	var first = SaveIO.read_json(path)
	if not (first is Dictionary) or int(first.get("x", 0)) != 1:
		push_error("first read failed: %s" % str(first))
		ok = false
	if not SaveIO.write_json_atomic(path, {"save_version": 2, "x": 2}, true):
		push_error("atomic overwrite failed")
		ok = false
	var second = SaveIO.read_json(path)
	if not (second is Dictionary) or int(second.get("x", 0)) != 2:
		push_error("second read failed: %s" % str(second))
		ok = false
	var bak = SaveIO.read_json(path + ".bak")
	if not (bak is Dictionary) or int(bak.get("x", 0)) != 1:
		push_error("backup failed: %s" % str(bak))
		ok = false

	# 2) v1 → v2 迁移
	var migrated := SaveIO.migrate({"settings": {"volume": 0.5}, "kcoin": 9}, 1)
	if int(migrated.get("save_version", 0)) != SaveIO.SAVE_VERSION or int(migrated.get("kcoin", 0)) != 9:
		push_error("migration failed: %s" % str(migrated))
		ok = false

	# 3) 导出 / 校验 / 篡改检测
	var env := SaveIO.build_export(
		{"save_version": SaveIO.SAVE_VERSION, "kcoin": 7, "settings": {"language": "zh"}},
		{"id": "WY-TEST", "name": "测试", "bio": "", "avatar": "user://local.png"},
		PackedByteArray([1, 2, 3])
	)
	var validated := SaveIO.validate_export(env)
	if not bool(validated.get("ok", false)):
		push_error("export validate failed: %s" % str(validated.get("error", "")))
		ok = false
	elif int(validated.get("save", {}).get("kcoin", 0)) != 7:
		push_error("export save payload wrong")
		ok = false
	elif str(validated.get("account", {}).get("avatar", "x")) != "":
		push_error("export leaked local avatar path")
		ok = false

	var tampered := env.duplicate(true)
	tampered["save"]["kcoin"] = 999
	if bool(SaveIO.validate_export(tampered).get("ok", true)):
		push_error("tampered export passed validation")
		ok = false

	# 4) 新版本存档必须拒绝，不能静默降级
	var future := env.duplicate(true)
	future["save"]["save_version"] = SaveIO.SAVE_VERSION + 1
	future["checksum"] = SaveIO.save_checksum(future["save"], future["account"])
	var future_result := SaveIO.validate_export(future)
	if bool(future_result.get("ok", true)):
		push_error("future save version was accepted")
		ok = false

	# 清理测试文件
	for p in [path, path + ".bak", path + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(base))

	if ok:
		print("SAVE_STORE_TEST=PASS")
		quit(0)
	else:
		print("SAVE_STORE_TEST=FAIL")
		quit(1)

