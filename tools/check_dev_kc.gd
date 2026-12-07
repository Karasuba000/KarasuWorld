extends Node

var _save_path := ""
var _backup_path := ""

func _ready() -> void:
	_save_path = ProjectSettings.globalize_path(Game.SAVE_PATH)
	_backup_path = _save_path + ".dev_kc_backup"
	if FileAccess.file_exists(_save_path):
		DirAccess.copy_absolute(_save_path, _backup_path)

	var before := Game.kcoin
	var scene: Control = load("res://scenes/boot.tscn").instantiate()
	add_child(scene)
	await get_tree().process_frame
	await get_tree().process_frame
	scene._open_dev_panel()
	await get_tree().process_frame
	var label := str(scene.dev_kc_btn.text) if scene.dev_kc_btn != null else ""
	scene._on_dev_kc()
	print("KC_BEFORE=", before)
	print("KC_AFTER=", Game.kcoin)
	print("DEV_KC_BUTTON=", label)
	print("DEV_KC_OK=", Game.kcoin == before + 10000)
	_restore()
	get_tree().quit()

func _exit_tree() -> void:
	_restore()

func _restore() -> void:
	if _backup_path != "" and FileAccess.file_exists(_backup_path):
		DirAccess.copy_absolute(_backup_path, _save_path)
		DirAccess.remove_absolute(_backup_path)
