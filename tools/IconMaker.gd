extends Control
## Renders the launcher icons. Run (needs a display, e.g. xvfb-run):
##   godot --path . --rendering-driver opengl3 --resolution 432x432 res://tools/IconMaker.tscn
var mode := 0   # 0 = full icon, 1 = adaptive foreground (transparent), 2 = adaptive background

func _ready() -> void:
	get_viewport().transparent_bg = true
	size = get_viewport_rect().size
	print("icon size ", size)
	for m in 3:
		mode = m
		queue_redraw()
		for i in 4:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.resize(432, 432, Image.INTERPOLATE_LANCZOS)
		match m:
			0:
				var small := img.duplicate()
				small.resize(192, 192, Image.INTERPOLATE_LANCZOS)
				small.save_png("res://assets/icon/icon_192.png")
				img.save_png("res://assets/icon/icon_512_preview.png")
			1:
				img.save_png("res://assets/icon/icon_fg_432.png")
			2:
				img.save_png("res://assets/icon/icon_bg_432.png")
	get_tree().quit()

func _bg(s: float) -> void:
	draw_rect(Rect2(0, 0, s, s), Color("#120C33"))
	for k in 10:
		draw_circle(Vector2(s / 2, s * 0.46), s * (0.62 - k * 0.055), Color("#6A1FB0").lerp(Color("#22D3EE"), k / 10.0) * Color(1, 1, 1, 0.16))

func _draw() -> void:
	var s := minf(size.x, size.y)
	if mode != 1:
		_bg(s)
	if mode == 2:
		return
	var sc := 1.0 if mode == 0 else 0.68
	var o := Vector2(s, s) * (1.0 - sc) / 2.0
	# two units fusing into one big glowing orb
	draw_set_transform(o + Vector2(s * 0.2, s * 0.1) * sc, 0.0, Vector2.ONE * s * sc * 0.6 / 100.0)
	UnitArt.paint_unit(self, "mage")
	draw_set_transform(o + Vector2(s * 0.03, s * 0.5) * sc, 0.0, Vector2.ONE * s * sc * 0.3 / 100.0)
	UnitArt.paint_unit(self, "archer")
	draw_set_transform(o + Vector2(s * 0.67, s * 0.5) * sc, 0.0, Vector2.ONE * s * sc * 0.3 / 100.0)
	UnitArt.paint_unit(self, "frost")
	draw_set_transform(o, 0.0, Vector2.ONE * sc)
	UnitArt.paint_stars(self, Vector2(s * 0.5, s * 0.83), 3, s * 0.13)
