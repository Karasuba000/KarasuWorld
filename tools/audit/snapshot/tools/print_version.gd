extends SceneTree

func _initialize() -> void:
	print("PROJECT_VERSION=", ProjectSettings.get_setting("application/config/version"))
	quit()
