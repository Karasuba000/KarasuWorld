extends Node

## 极简本地化表：文案放 assets/i18n/ui.json，代码只认 key
## 目前只覆盖“神秘小按钮”等新界面；老界面仍是硬编码中文，后续逐步迁移。

const PATH := "res://assets/i18n/ui.json"

var language := "zh"
var _table: Dictionary = {}

func _ready() -> void:
	_load()
	if is_instance_valid(Game):
		language = str(Game.settings.get("language", "zh"))
		if language == "":
			language = "zh"

func _load() -> void:
	_table.clear()
	if not FileAccess.file_exists(PATH):
		return
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Dictionary:
		_table = parsed

func t(key: String) -> String:
	var lang_table: Dictionary = _table.get(language, {})
	if lang_table.has(key):
		return str(lang_table[key])
	var zh: Dictionary = _table.get("zh", {})
	if zh.has(key):
		return str(zh[key])
	return key

func set_language(lang: String) -> void:
	language = lang
	if is_instance_valid(Game):
		Game.set_setting("language", lang)
