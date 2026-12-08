extends SceneTree

const SaveIO = preload("res://scripts/save_store.gd")

## 真实 Game 链路的存档流程测试。运行前由 PowerShell 快照用户存档，结束后恢复。

func _initialize() -> void:
	await process_frame
	await process_frame
	var game = root.get_node_or_null("Game")
	if game == null:
		push_error("Game autoload not found")
		quit(1)
		return
	var ok := true

	game.clear_save()
	game.kcoin = 1234
	game.settings["language"] = "zh"
	if not game.save_game():
		push_error("initial save failed")
		ok = false

	var export_path := "user://test_export.karasave"
	var exported: Dictionary = game.export_save(export_path)
	if not bool(exported.get("ok", false)):
		push_error("export failed: %s" % str(exported.get("message", "")))
		ok = false

	game.kcoin = 9
	game.save_game()
	var imported: Dictionary = game.import_save(export_path)
	if not bool(imported.get("ok", false)):
		push_error("import failed: %s" % str(imported.get("message", "")))
		ok = false
	elif int(game.kcoin) != 1234:
		push_error("imported kcoin mismatch: %d" % int(game.kcoin))
		ok = false

	var written = SaveIO.read_json("user://save.json")
	if not (written is Dictionary) or int(written.get("save_version", 0)) != SaveIO.SAVE_VERSION:
		push_error("save_version not written: %s" % str(written))
		ok = false
	if not FileAccess.file_exists("user://save.pre_import.json"):
		push_error("pre-import backup missing")
		ok = false

	# 主存档损坏 → 回退 .bak
	game.kcoin = 777
	game.save_game()
	var f := FileAccess.open("user://save.json", FileAccess.WRITE)
	f.store_string("{bad json")
	f.close()
	game.load_save()
	if int(game.kcoin) != 1234:
		push_error("corrupt fallback mismatch: %d" % int(game.kcoin))
		ok = false
	if not FileAccess.file_exists("user://save.json.bak"):
		push_error("save backup missing")
		ok = false

	# 更新版本存档 → 锁定写入
	var future := {"save_version": SaveIO.SAVE_VERSION + 1, "kcoin": 5}
	var ff := FileAccess.open("user://save.json", FileAccess.WRITE)
	ff.store_string(JSON.stringify(future, "\t"))
	ff.close()
	game.load_save()
	if not bool(game.save_locked):
		push_error("future save did not lock")
		ok = false
	if bool(game.save_game()):
		push_error("locked save wrote anyway")
		ok = false

	if ok:
		print("GAME_SAVE_FLOW_TEST=PASS")
		quit(0)
	else:
		print("GAME_SAVE_FLOW_TEST=FAIL")
		quit(1)
