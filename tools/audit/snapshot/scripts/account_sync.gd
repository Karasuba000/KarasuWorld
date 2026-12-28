extends RefCounted

class_name AccountSync

## 账号联网同步的「预埋端口」。
##
## 当前 Demo 阶段：**不发起任何真实网络请求，也不连接 Steam**。
## 本文件只做两件事：
##   1. 把「启动 → 读存档 → 读账号 → 判断联网/账号/平台 → 同步或跳过」的状态机走完；
##   2. 把真正要联网的那个调用点单独留成 _request_sync()，以后接网站或 Steam 只改这里。
##
## 以后接网站：
##   NETWORK_ENABLED = true，ENDPOINT = "https://你的域名/api/wuyu/account"
##   _request_sync() 里换成 HTTPRequest 即可，调用方（Game / boot.gd）不用动。
## 以后接 Steam：
##   platform_provider() 检测到 Steamworks 后返回 "steam"，STEAM_ENABLED 打开。
##
## 注意：network_available() 只读本机网卡地址表，不 ping、不建连接、不发包。

const NETWORK_ENABLED := false   ## 预埋开关：Demo 保持关闭
const ENDPOINT := ""             ## 预留同步地址；留空即不发
const STEAM_ENABLED := false     ## 尚未接入 Steamworks
const TIMEOUT := 6.0

## 同步状态
const STATE_NO_ACCOUNT := "no_account"   ## 未创建账号 → 跳过
const STATE_OFFLINE := "offline"         ## 有账号但无网络 → 通知不同步
const STATE_STEAM := "steam"             ## Steam 账号 → 走 Steam（Demo 未接入）
const STATE_STUB_SYNC := "stub_sync"     ## 有网有账号 → 发起同步（Demo 只留端口）

## 平台账号探测端口。Demo 没有接入任何平台，恒返回 ""。
## 接入 Steamworks 后：检测到已登录 Steam 账号时返回 "steam"。
static func platform_provider() -> String:
	return ""

## 是否有可用网络：只看本机有没有非回环地址，不做任何外部连接。
static func network_available() -> bool:
	for addr in IP.get_local_addresses():
		var a := str(addr)
		if a == "" or a.begins_with("127.") or a == "::1":
			continue
		if a.begins_with("fe80"):   # 链路本地地址不能说明能出网
			continue
		return true
	return false

## 核心判断。返回的字典既是 UI 提示来源，也是以后接真同步时的入参记录。
## net_override：-1 自动检测，0 强制无网，1 强制有网（自检用）。
static func evaluate(has_account: bool, provider: String = "", net_override: int = -1) -> Dictionary:
	var now := int(Time.get_unix_time_from_system())
	if provider == "steam":
		return {
			"state": STATE_STEAM,
			"notice": "检测到 Steam 账号：Demo 版尚未接入 Steam，本次不同步",
			"detail": "Steam 接入端口已预留，当前不会连接 Steam 服务。",
			"requested": false,
			"sent": false,
			"stub": true,
			"at": now,
		}
	if not has_account:
		return {
			"state": STATE_NO_ACCOUNT,
			"notice": "未创建账号，跳过同步",
			"detail": "没有可同步的账号，本次不发起任何网络请求。",
			"requested": false,
			"sent": false,
			"stub": true,
			"at": now,
		}
	var online := network_available() if net_override < 0 else (net_override == 1)
	if not online:
		return {
			"state": STATE_OFFLINE,
			"notice": "当前无网络，本次不同步",
			"detail": "检测不到可用网络，已跳过账号同步，游戏可离线游玩。",
			"requested": false,
			"sent": false,
			"stub": true,
			"at": now,
		}
	var sent := _request_sync()
	return {
		"state": STATE_STUB_SYNC,
		"notice": "账号同步已就绪（Demo 版不联网，仅记录端口）" if not sent else "账号已同步",
		"detail": "联网端口已调用，但 Demo 未开放真实连接。",
		"requested": true,
		"sent": sent,
		"stub": not sent,
		"at": now,
	}

## 真正的联网调用点 —— 唯一需要以后改的地方。
## 现在：开关关闭 / 地址为空 → 直接返回 false，不创建 HTTPRequest、不发包。
static func _request_sync() -> bool:
	if not NETWORK_ENABLED or ENDPOINT == "":
		return false
	# 以后接网站时在这里发 HTTPRequest（POST ENDPOINT，带 Game.account_id() 与存档摘要）。
	return false