class_name Interactable
extends Area2D

## 可交互物基底：挂在带 CollisionShape2D 的 Area2D 上。
## 玩家的 InteractProbe 进入范围即聚焦，按交互键时调用 interact()。
## 子类可以覆盖 interact() 做自己的事，也可以只连 signal。

signal interacted(by: Node)

## 显示在屏幕下方的提示，例如「按 E 参拜」
@export var prompt_text := ""
## 走本地化时填 key，优先于 prompt_text
@export var prompt_key := ""
## 同时站在多个可交互物里时，数字大的优先
@export var interact_priority := 0
## 一次性：触发后不再响应（赛钱箱、开关这类）
@export var one_shot := false
## 填了就在交互时拉起剧情，留空则由场景自己处理
@export_file("*.txt") var dialogue_file := ""
## 留给场景识别的标记，比如 "exit_senbon_torii"
@export var tag := ""
@export var enabled := true

var _used := false

func can_interact() -> bool:
	return enabled and not (one_shot and _used)

func interact(by: Node) -> void:
	if not can_interact():
		return
	_used = true
	interacted.emit(by)

## 已经用过的一次性物件，可以手动复位（例如读档后重进场景）
func reset_usage() -> void:
	_used = false

func prompt() -> String:
	if not prompt_text.is_empty():
		return prompt_text
	if prompt_key.is_empty():
		return ""
	# 本地化是自动加载节点，这里不做强依赖：没有 Loc 就直接显示 key
	var loc := get_node_or_null("/root/Loc")
	if loc != null and loc.has_method("t"):
		return str(loc.call("t", prompt_key))
	return prompt_key