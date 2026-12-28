class_name ExploreActor
extends CharacterBody2D

## 可操控角色基类：只管"怎么动、朝哪、放哪一帧"。
## 输入来自 ExploreInput，交互判定在 InteractProbe 子节点里，两边都不写在这里。
## 节点约定：子节点里有一个叫 Sprite 的 AnimatedSprite2D（可以没有，缺了就只移动不播动画）。

signal facing_changed(dir: Vector2)

@export var move_speed := 120.0
@export var accel := 1400.0
@export var brake := 2000.0
## 松手后保持朝向，避免待机时角色反复转身
@export var keep_facing_on_idle := true
@export var walk_prefix := "walk_"
@export var idle_prefix := "idle_"

var facing := Vector2.DOWN
## 对话、过场、菜单期间置 true，玩家原地不动但不受影响
var input_locked := false

var _sprite: AnimatedSprite2D = null

func _ready() -> void:
	_sprite = get_node_or_null("Sprite") as AnimatedSprite2D

func _physics_process(delta: float) -> void:
	var wish := Vector2.ZERO if input_locked else ExploreInput.move_vector()
	var target := wish * move_speed
	var rate := accel if wish.length_squared() > 0.0001 else brake
	velocity = velocity.move_toward(target, rate * delta)
	move_and_slide()
	_update_facing(wish)
	_update_anim(wish)

func _update_facing(wish: Vector2) -> void:
	if wish.length_squared() < 0.0001:
		if not keep_facing_on_idle:
			facing = Vector2.DOWN
		return
	var before := facing
	# 四向取主分量；斜按优先水平，比来回抖自然
	if absf(wish.x) >= absf(wish.y):
		facing = Vector2.RIGHT if wish.x > 0.0 else Vector2.LEFT
	else:
		facing = Vector2.DOWN if wish.y > 0.0 else Vector2.UP
	if before != facing:
		facing_changed.emit(facing)

func _update_anim(wish: Vector2) -> void:
	if _sprite == null or _sprite.sprite_frames == null:
		return
	var moving := wish.length_squared() > 0.0001
	var anim := (walk_prefix if moving else idle_prefix) + _dir_name(facing)
	# 只有不分方向的 walk / idle 时退化，早期占位素材也能跑
	if not _sprite.sprite_frames.has_animation(anim):
		anim = (walk_prefix if moving else idle_prefix).trim_suffix("_")
	if not _sprite.sprite_frames.has_animation(anim):
		return
	if _sprite.animation != anim:
		_sprite.play(anim)

func _dir_name(dir: Vector2) -> String:
	if dir == Vector2.UP:
		return "up"
	if dir == Vector2.DOWN:
		return "down"
	if dir == Vector2.LEFT:
		return "left"
	return "right"

## 传送落点后清掉残速，避免刚落地就滑出去
func snap_to(pos: Vector2) -> void:
	global_position = pos
	velocity = Vector2.ZERO