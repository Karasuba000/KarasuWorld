extends StoryPlayer

## 主线序章入口：加载稻荷神社序章文本，播完后记录进度并回到章节地图。
const STORY_KEY := "inari_01_arrival"
const STORY_PATH := "res://story/inari_01_arrival.txt"

func _ready() -> void:
	if story_file == "":
		story_file = STORY_PATH
	story_finished.connect(_on_story_finished)
	exit_requested.connect(_on_exit_requested)
	super._ready()

func _on_story_finished() -> void:
	Engine.set_meta("wuyu_story_skipped_session", false)
	if int(Game.story.get(STORY_KEY, 0)) != 1:
		Game.story[STORY_KEY] = 1
		Game.save_game()
	Game.goto_scene("res://scenes/boot.tscn")

func _on_exit_requested() -> void:
	# 暂停菜单手动退出：本次会话先回到章节页，不把未播完的序章当成已完成；下次启动仍会接回序章
	Engine.set_meta("wuyu_story_skipped_session", true)
	Game.goto_scene("res://scenes/boot.tscn")