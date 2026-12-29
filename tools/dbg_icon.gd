extends SceneTree
func _initialize() -> void:
	var t: Texture2D = load("res://assets/ui/icons/trophy.svg")
	print("TEX ", t, " size=", t.get_size() if t else "null")
	quit()
