extends SceneTree

## 英文模式文案审计：逐个实例化场景，打印当前可见文本与缺失 key。
## 运行: godot --headless --path . -s res://tools/loc_audit.gd

const SCENES := [
	"res://scenes/boot.tscn",
	"res://scenes/title.tscn",
	"res://scenes/menu.tscn",
	"res://scenes/settings.tscn",
	"res://scenes/calibrate.tscn",
	"res://scenes/play.tscn",
	"res://scenes/result.tscn",
	"res://scenes/editor.tscn",
	"res://scenes/achievements.tscn",
	"res://scenes/collectibles.tscn",
	"res://scenes/tutorial.tscn",
	"res://scenes/account.tscn",
	"res://scenes/gacha.tscn",
	"res://scenes/credits.tscn",
	"res://scenes/toolbox.tscn",
	"res://scenes/ending.tscn",
]

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game = root.get_node("Game")
	var loc = root.get_node("Loc")
	var old_lang := str(game.settings.get("language", "zh"))
	loc.language = "en"
	loc.clear_missing()
	game.last_play = {"song": game.find_song("everything"), "diff": "ez"}
	for path in SCENES:
		if not ResourceLoader.exists(path):
			continue
		var packed = load(path)
		if packed == null:
			continue
		var node = packed.instantiate()
		root.add_child(node)
		for i in 3:
			await process_frame
		print("=== ", path, " lang=", loc.language, " missing=", loc.missing().size())
		_walk(node)
		node.queue_free()
		await process_frame
	print("=== MISSING")
	for key in loc.missing():
		print(key)
	loc.language = old_lang
	quit()

func _walk(n: Node) -> void:
	if n is Label or n is Button or n is RichTextLabel:
		var txt: String = str(n.get("text"))
		if not txt.strip_edges().is_empty():
			print(txt)
	for c in n.get_children():
		_walk(c)
