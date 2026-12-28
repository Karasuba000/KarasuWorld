extends SceneTree
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var loc = root.get_node("Loc")
	loc.language = "en"
	print("EN_N=", loc._table.get("en", {}).size())
	print("T=", loc.t("曲绘"))
	print("T2=", loc.t("本曲暂无曲绘，暂以占位图显示。"))
	quit()
