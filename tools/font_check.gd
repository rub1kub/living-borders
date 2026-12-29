extends SceneTree
## godot --headless --path prototype --script ../tools/font_check.gd
## To check rasterization, replace --headless with --windowed --resolution 1280x720 --audio-driver Dummy.

const Fonts = preload("res://fonts/typefaces.gd")
const SYMBOLS = "ЁёЙй№«»‹›–—’…·±×÷←↑→↓−★☆"
var errors := 0
var app


func check(ok: bool, message: String):
	if not ok:
		errors += 1
		printerr("FAIL fonts: ", message)


func _initialize():
	verify.call_deferred()


func verify():
	var characters := {}
	for cp in range(32, 127):
		characters[cp] = true
	for cp in range(0x410, 0x450):
		characters[cp] = true
	for glyph in SYMBOLS:
		characters[glyph.unicode_at(0)] = true
	for lang in ["ru", "en"]:
		for prefix in ["res://i18n/", "res://i18n/places/"]:
			var catalog = JSON.parse_string(FileAccess.get_file_as_string(prefix + lang + ".json"))
			check(catalog is Dictionary and not catalog.is_empty(), "missing " + prefix + lang)
			if not catalog is Dictionary:
				continue
			for value in catalog.values():
				for glyph in value:
					var cp: int = glyph.unicode_at(0)
					if cp >= 32:
						characters[cp] = true
				if prefix.ends_with("places/"):
					check(Fonts.bold.get_string_size(value, 0, -1, 21).x <= 157, "villager label " + value)
					check(Fonts.head.get_string_size(value, 0, -1, 33).x <= 248, "village header " + value)
	for face in [Fonts.body, Fonts.bold, Fonts.serif, Fonts.head]:
		check(not face.base_font.allow_system_fallback, "unexpected system fallback")
		for cp in characters:
			check(face.has_char(cp), "%s missing U+%04X" % [face.get_font_name(), cp])
		for px in [10, 14, 17, 21, 33]:
			var digits: float = face.get_string_size("00:00", 0, -1, px).x
			for time in ["11:11", "02:58", "19:47", "23:36"]:
				check(
					is_equal_approx(digits, face.get_string_size(time, 0, -1, px).x),
					"%s clock width at %d px %s" % [face.get_font_name(), px, time]
				)
	if DisplayServer.get_name() != "headless" and not errors:
		await verify_raster()
	if not errors:
		print("PASS fonts: %d code points, 4 styles, tabular digits, RU/EN village names" % characters.size())
	quit(1 if errors else 0)


# The same label shifted less than half a screen pixel must not lose any strokes.
func draw_rows():
	var inverse: Transform2D = app.get_viewport_transform().affine_inverse()
	app.draw_rect(Rect2(Vector2.ZERO, app.size), Color.BLACK)
	for n in 2:
		var offset := Vector2.ONE * (.35 if n else -.35)
		var p := inverse * (Vector2(12, 34 + n * 96) + offset)
		var q := inverse * (Vector2(12, 74 + n * 96) + offset)
		app.text_at(p.x, p.y, "Всё ещё идёт · 11/16   03:30   −5%   ★☆", 17, Color.WHITE, Fonts.body)
		app.text_at(q.x, q.y, "Йод  Ёлка  Tide  0123456789  →  +2…", 21, Color.WHITE, Fonts.head, 0, -1, 2)


func verify_raster():
	app = load("res://main.tscn").instantiate()
	app.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(app)
	app.page = ""
	app.hidden_hud = true
	app.draw.connect(draw_rows)
	for mode in [[65, 90], [80, 100], [110, 115]]:
		app.options.ui = mode[0]
		app.options.text = mode[1]
		app.apply_options()
		await process_frame
		app.queue_redraw()
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		var a := img.get_region(Rect2i(0, 0, 780, 96))
		var b := img.get_region(Rect2i(0, 96, 780, 96))
		var context := "UI %d%% / text %d%%" % mode
		check(a.get_data() == b.get_data(), "pixel drift " + context)
		a.convert(Image.FORMAT_L8)
		check(a.get_data().has(255), "empty sample " + context)
	app.queue_free()
	if not errors:
		print("PASS font raster: matching pixels at three UI scales")
