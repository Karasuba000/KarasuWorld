extends SceneTree

func _initialize() -> void:
    await process_frame
    var loc = root.get_node_or_null("Loc")
    print("LOC_NODE=", loc != null)
    if loc == null:
        quit(1)
        return
    print("LOC_ZH=", loc.call("t", "mystery.title"))
    loc.language = "en"
    print("LOC_EN=", loc.call("t", "mystery.title"))
    loc.language = "zh"

    var scene: Control = load("res://scenes/settings.tscn").instantiate()
    root.add_child(scene)
    await process_frame
    await process_frame

    scene.call("_open_mystery")
    await process_frame
    print("MENU_TEXTS=", _texts(scene))
    scene.call("_show_sponsor_confirm")
    await process_frame
    print("CONFIRM_TEXTS=", _texts(scene))
    scene.call("_show_qr")
    await process_frame
    var qr := _find_texture_rect(scene)
    print("QR_OK=", qr != null and qr.texture != null, " SIZE=", qr.custom_minimum_size if qr != null else Vector2.ZERO)
    for c in scene.find_children("*", "TextureRect", true, false):
        print("TR=", (c as TextureRect).texture, " MIN=", (c as TextureRect).custom_minimum_size, " VIS=", (c as TextureRect).visible)
    print("QR_TEXTS=", _texts(scene))
    scene.call("_show_message", loc.call("t", "mystery.feedback_todo"))
    await process_frame
    print("MSG_TEXTS=", _texts(scene))
    quit(0)

func _texts(n: Node) -> Array:
    var out: Array = []
    for c in n.find_children("*", "Label", true, false):
        out.append((c as Label).text)
    return out

func _find_texture_rect(n: Node) -> TextureRect:
    for c in n.find_children("*", "TextureRect", true, false):
        if (c as TextureRect).texture != null:
            return c
    return null
