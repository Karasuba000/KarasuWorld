extends Node

## 极简本地化表：文案放 assets/i18n/ui.json。
## 新界面一律用稳定点号 key（规则见 docs/i18n-keys.md）；
## 中文原文当 key 仅作为旧 karazip 内容 / 第三方曲目 / 动态文本的兼容兜底，
## UI 代码不得再依赖它。查不到时原样返回，英文模式会记录缺失项。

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
	# 兼容兜底：仅旧 karazip / 第三方曲目 / 运行时动态文本可能走这里；UI 文案不靠这条。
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
