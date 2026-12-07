extends Node

func _ready() -> void:
	var packed: PackedScene = load("res://scenes/boot.tscn")
	var b: Node = packed.instantiate()
	add_child(b)
	await get_tree().create_timer(1.2).timeout
	for i in 5:
		b._register_secret_tap()
	await get_tree().create_timer(0.2).timeout
	print("DEV_PANEL=", b.dev_panel != null, " TAPS=", b.get("secret_tap_count"))
	get_tree().quit()
