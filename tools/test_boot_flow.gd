extends SceneTree

## 启动主流程自检：存档存在性标记 / 账号同步端口四分支 / Demo 不联网。
## 运行: Godot --headless --path <工程> -s res://tools/test_boot_flow.gd

const AccountSyncAPI := preload("res://scripts/account_sync.gd")

var _fail := 0
var _pass := 0

func _init() -> void:
	call_deferred("_run")

func _ok(cond: bool, name: String) -> void:
	if cond:
		_pass += 1
		print("PASS  ", name)
	else:
		_fail += 1
		print("FAIL  ", name)

func _run() -> void:
	# ---- 1. 端口默认关闭，不联网、不接 Steam ----
	_ok(AccountSyncAPI.NETWORK_ENABLED == false, "NETWORK_ENABLED=false")
	_ok(AccountSyncAPI.ENDPOINT == "", "ENDPOINT 为空")
	_ok(AccountSyncAPI.STEAM_ENABLED == false, "STEAM_ENABLED=false")
	_ok(AccountSyncAPI.platform_provider() == "", "Demo 不探测到 Steam 账号")
	_ok(AccountSyncAPI._request_sync() == false, "_request_sync 不发包")

	# ---- 2. 四个状态分支 ----
	var steam: Dictionary = AccountSyncAPI.evaluate(true, "steam", 1)
	_ok(str(steam["state"]) == "steam" and not bool(steam["sent"]), "Steam 账号 → steam（未接入）")
	_ok(str(steam["notice"]).find("Steam") >= 0, "Steam 分支有明确提示")

	var no_acc: Dictionary = AccountSyncAPI.evaluate(false, "", 1)
	_ok(str(no_acc["state"]) == "no_account" and not bool(no_acc["requested"]), "无账号 → 跳过同步")

	var offline: Dictionary = AccountSyncAPI.evaluate(true, "", 0)
	_ok(str(offline["state"]) == "offline" and not bool(offline["requested"]), "无网络 → 不同步")
	_ok(str(offline["notice"]).find("不同步") >= 0, "无网络有通知文案")

	var online: Dictionary = AccountSyncAPI.evaluate(true, "", 1)
	_ok(str(online["state"]) == "stub_sync" and bool(online["requested"]), "有网有账号 → 调用同步端口")
	_ok(bool(online["sent"]) == false and bool(online["stub"]) == true, "Demo 只记录端口，不真发")

	# ---- 3. Game 启动标记 ----
	var game: Node = root.get_node("Game")
	await process_frame
	await process_frame
	var bf: Dictionary = game.boot_flags()
	_ok(bf.has("guide"), "boot_flags 含 guide")
	_ok(typeof(game.had_local_save) == TYPE_BOOL and typeof(game.fresh_start) == TYPE_BOOL, "存档存在性标记存在")
	_ok(bool(game.fresh_start) == (not bool(game.had_local_save)), "fresh_start 与 had_local_save 互斥")
	_ok(not game.account_sync.is_empty(), "启动后已生成 account_sync 结果")
	_ok(str(game.account_sync.get("state", "")) != "", "account_sync 带 state")
	_ok(str(game.account_sync.get("stub", false)) == "true" or bool(game.account_sync.get("stub", false)), "account_sync 标记为 stub")
	_ok(bool(game.needs_onboarding()) == (bool(game.fresh_start) and int(bf["guide"]) != 1), "needs_onboarding 逻辑")

	print("----")
	print("PASS %d  FAIL %d" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)