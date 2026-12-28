extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var loc = root.get_node("Loc")
	loc.language = "en"
	loc.clear_missing()
	print("T=", loc.t("设置"))
	print("MISSING=", loc.missing())
	quit()
