extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game = root.get_node("Game")
	game.set_account_name("一二三四五六七八九十一二三四五六七八九十一二三四五六七八九十甲乙")
	print("NAME_LEN ", game.account_name().length(), " NAME ", game.account_name())
	var ok: bool = game.set_account_avatar_from_file("res://assets/cover_hanshuang.png")
	print("AVATAR_OK ", ok, " PATH ", game.account.get("avatar", ""))
	if ok:
		var img: Image = Image.load_from_file(ProjectSettings.globalize_path(str(game.account["avatar"])))
		print("AVATAR_SIZE ", img.get_size())
	game.set_account_name("旅人")
	game.account["avatar"] = ""
	game.save_account()
	if FileAccess.file_exists("user://account/avatar.png"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://account/avatar.png"))
	print("RESET ", game.account_name(), " / ", game.account_id())
	quit()
