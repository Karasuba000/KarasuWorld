extends Node

## 极简本地化表：文案放 assets/i18n/ui.json。
## 老界面把中文原文直接当 key 用，en 表里按中文原文给译文；
## 新界面继续用点号 key。查不到时原样返回，英文模式会记录缺失项。

const PATH := "res://assets/i18n/ui.json"

var language := "zh"
var _table: Dictionary = {}
var _missing: Dictionary = {}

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
	# 中文模式：中文原文就是译文，直接返回
	if language == "zh":
		return key
	# 英文模式：先记缺失，再回退中文表 / 原文
	if _has_cjk(key) or (key.contains(".") and not key.contains(" ")):
		_missing[key] = true
	var zh: Dictionary = _table.get("zh", {})
	if zh.has(key):
		return str(zh[key])
	return key

func set_language(lang: String) -> void:
	language = lang
	_missing.clear()
	if is_instance_valid(Game):
		Game.set_setting("language", lang)

func missing() -> Array:
	return _missing.keys()

func clear_missing() -> void:
	_missing.clear()

func _has_cjk(s: String) -> bool:
	for i in s.length():
		var c := s.unicode_at(i)
		if c >= 0x4E00 and c <= 0x9FFF:
			return true
	return false
