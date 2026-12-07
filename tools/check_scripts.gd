extends SceneTree

## 纯脚本编译检查：只 load 脚本，不建场景、不渲染
## 用法：Godot --headless --path <工程> --script res://tools/check_scripts.gd

func _init() -> void:
	var bad := 0
	for p in ["res://scripts/play.gd", "res://scripts/editor.gd", "res://scripts/settings.gd", "res://scripts/game.gd"]:
		var s = load(p)
		if s == null:
			print("FAIL ", p)
			bad += 1
		else:
			print("OK   ", p)
	print("RESULT bad=", bad)
	quit(1 if bad > 0 else 0)
