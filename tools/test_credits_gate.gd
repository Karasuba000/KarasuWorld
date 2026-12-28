extends SceneTree

## 无头自检：制作人员名单必须等六首魔王曲全部通关才解锁。

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game = root.get_node("Game")
	var ok := true
	game.scores.clear()
	game.credits["seen"] = false
	var ids := [
		"black_wings",
		"snow_lament",
		"greenhouse",
		"embrace_shadow",
		"paradise_vanity",
		"the_blooming",
	]
	# 只打通第一首：不能弹
	game.scores[str(ids[0]) + "_ez"] = {"grade": "A", "score": 1}
	if game.should_request_credits(ids[0], "A"):
		print("FAIL 单首魔王就请求片尾")
		ok = false
	else:
		print("PASS 单首魔王不触发片尾")
	# 五首通关，当前打第六首：应该弹
	for i in range(1, 5):
		game.scores[str(ids[i]) + "_ez"] = {"grade": "A", "score": 1}
	print("AFTER_FIVE cleared=", game.star_cleared_count(), " unlocked=", game.star_unlocked())
	if not game.star_unlocked_with_current(ids[5], "A") or not game.should_request_credits(ids[5], "A"):
		print("FAIL 六首齐后未请求片尾")
		ok = false
	else:
		print("PASS 当前第六首通关后请求片尾")
	# 非魔王 / 未通关 / 已看过 都不弹
	if game.should_request_credits("everything", "A"):
		print("FAIL 非魔王曲触发片尾")
		ok = false
	if game.should_request_credits(ids[5], "D"):
		print("FAIL D 评级触发片尾")
		ok = false
	game.credits["seen"] = true
	if game.should_request_credits(ids[5], "A"):
		print("FAIL 已看过仍触发片尾")
		ok = false
	game.credits["seen"] = false
	# 六首全部写入：总数与解锁状态
	game.scores[str(ids[5]) + "_ez"] = {"grade": "A", "score": 1}
	print("AFTER_SIX cleared=", game.star_cleared_count(), " unlocked=", game.star_unlocked())
	if game.star_cleared_count() != 6 or not game.star_unlocked():
		print("FAIL 六首统计 / 解锁")
		ok = false
	print("RESULT ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)
