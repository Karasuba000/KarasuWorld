extends Node

func _ready() -> void:
	var b = load("res://scenes/boot.tscn").instantiate()
	for i in range(5):
		var down := InputEventMouseButton.new()
		down.button_index = MOUSE_BUTTON_LEFT
		down.pressed = true
		b._on_secret_input(down)
		var up := InputEventMouseButton.new()
		up.button_index = MOUSE_BUTTON_LEFT
		up.pressed = false
		b._on_secret_input(up)
	print("TAP_CHECK taps=", b.get("secret_tap_count"), " panel=", b.get("dev_panel") != null)
	get_tree().quit(0)
