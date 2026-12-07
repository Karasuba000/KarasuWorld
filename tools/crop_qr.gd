extends SceneTree

func _initialize() -> void:
    var src := "C:/Users/Administrator/DoubaoWork/chats/2026-12-08/new-chat-22/_afdian_full.webp"
    var dst := "E:/乌羽世界/乌羽世界-godot/assets/ui/afdian_qr.png"
    var img := Image.load_from_file(src)
    if img == null:
        push_error("load failed: " + src)
        quit(1)
        return
    print("SOURCE=", img.get_width(), "x", img.get_height())
    var rect := Rect2i(300, 550, 240, 240)
    var qr := img.get_region(rect)
    qr.convert(Image.FORMAT_RGBA8)
    # 加一圈白边当静区，避免扫码器贴着边缘识别失败
    var out := Image.create(288, 288, false, Image.FORMAT_RGBA8)
    out.fill(Color.WHITE)
    out.blit_rect(qr, Rect2i(0, 0, 240, 240), Vector2i(24, 24))
    var err := out.save_png(dst)
    print("SAVE=", err, " ", dst)
    quit(0)
