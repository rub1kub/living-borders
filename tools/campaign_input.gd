extends "nickname_input.gd"
## Full camera, identity and resource layout regression for the match feedback.
## Use --silent --shots with a real renderer to save frames in the temporary directory.
const Flag = preload("res://heraldry.gd")


func snap(label: String):
	if "--shots" not in OS.get_cmdline_user_args() or DisplayServer.get_name() == "headless":
		return
	await frame()
	await RenderingServer.frame_post_draw
	var folder := OS.get_environment("TEMP").path_join("Godot_Isles")
	DirAccess.make_dir_recursive_absolute(folder)
	check(root.get_texture().get_image().save_png(folder.path_join(label + ".png")) == OK, "Saved frame " + label)


func customize():
	await button("profile")
	controls_fit("Profile")
	var editor = app.profile
	if not check(app.page == "profile" and editor.field.visible, "Profile accessible directly on title"):
		return
	await click(editor.field.get_rect().get_center())
	await type_name("Север")
	await button("color_11")
	await button("flag_fill")
	await button("ink_3")
	var from: Vector2 = editor._canvas.position + Vector2(12,12)
	await click(from)
	check(editor._pixels.count(3) == Flag.SIZE, "Single fill reaches all neighbours")
	await button("flag_pen")
	await button("ink_4")
	await drag_path(PackedVector2Array([from,from + Vector2(456,264)]))
	check(editor._pixels.count(4) >= 20, "Fast diagonal strokes leave no gaps")
	await button("flag_undo")
	check(editor._pixels.count(3) == Flag.SIZE, "Undo reverts the whole stroke")
	await button("ink_1")
	check(editor._ink == 1, "Palette hit at first highlight")
	await drag_path(PackedVector2Array([from+Vector2(0,144),from+Vector2(456,144)]))
	check(editor._pixels.count(1) == 20, "Horizontal stroke before changing colour")
	await button("ink_4")
	check(editor._ink == 4, "Palette hit at second highlight")
	await drag_path(PackedVector2Array([from+Vector2(144,0),from+Vector2(144,264)]))
	await snap("flag")
	await button("profile_save")
	check(app.page == "title" and not editor.field.visible, "Saved, back to title")
	check(app.options.color == 11 and app.nickname == "Север" and persisted(), "Profile persists")
	var saved: PackedByteArray = Flag.decode(app.options.flag)
	check(saved.size() == 240 and saved.count(1) == 19 and saved.count(4) == 12, "Exact saved design")
	await snap("identity")
	await button("profile")
	await button("flag_restore")
	await button("color_auto")
	await key(KEY_ESCAPE)
	check(Flag.decode(app.options.flag) == saved and app.options.color == 11, "Esc discards changes")
	await button("settings")
	await button("reset_options")
	check(Flag.decode(app.options.flag) == saved and app.options.color == 11 and app.nickname == "Север",
		"Resetting interface preserves country")
	await button("toggle_compact")
	check(not app.options.compact, "Expanded layout selectable")
	await button("toggle_compact")
	await button("esc")


func far_claim():
	var sea = app.sea
	var game = app.game
	var home: Vector2 = game.positions[game.capital(app.me)]
	sea.zoom = game.map_data.scale / 6.
	sea.focus = home
	sea.change()
	await frame()
	check(sea.overview and roundi(sea.detail * 100) == 17, "17% camera")
	var path := PackedVector2Array()
	for n in range(16):
		var dir := Vector2.from_angle(TAU * n / 16.)
		var b := home + dir * 145.
		var c := home + dir * 255.
		var points := PackedVector2Array([home, b, c])
		var q = game.frontier.preview(game, app.me, points)
		if not q.err and q.cells.size() > 150 and not app.hit(sea.screen(home)):
			path = PackedVector2Array([sea.screen(home),sea.screen(b),sea.screen(c)])
			break
	if not check(path.size() == 3, "Valid strip next to the capital"):
		return
	var before: int = game.s.f[app.me].g
	await drag_path(path)
	if not check(app.quote and not app.quote.err and app.quote.cells.size() > 0 and sea.overview, "Affordable 17% preview, no zoom jump"):
		return
	var cells: PackedInt32Array = app.quote.cells.duplicate()
	var price: int = app.quote.g
	var seconds: int = app.quote.time
	await snap("outline17")
	await button("layers")
	await button("layer_3")
	check(app.quote and app.quote.cells == cells and app.layers.mode == 3, "Resource view preserves the pending outline")
	await button("layers")
	await button("layer_0")
	await button("claim_ok")
	check(game.s.claims and game.s.f[app.me].g == before-price, "One purchase at shown price")
	for i in seconds:
		game.tick([])
	for idx in cells:
		if game.s.land[idx] != app.me+1:
			check(false, "17% preview matched land")
			return
	check(true, "All %d cells transferred" % cells.size())
	var other: int = game.capital(1)
	sea.focus = game.positions[other]
	sea.change()
	await frame()
	var point: Vector2 = root.get_final_transform() * app.get_global_transform_with_canvas() * sea.screen(game.positions[other])
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_RIGHT
		e.position = point
		e.global_position = point
		e.pressed = down
		Input.parse_input_event(e)
		await frame()
	check(app.page == "" and app.popup == "country" and app.partner == 1, "Right-click inspects opponent")
	await snap("country")
	await key(KEY_ESCAPE)
	check(app.page == "" and not app.popup, "Esc closes the profile before the menu")


func layouts():
	await button("normal")
	await click(Vector2(app.size.x - 219, app.size.y - 49))
	await click(Vector2(app.size.x - 269, 47))
	check(app.sea.zoom == 1. and app.page == "", "Clicks on clock and map panel stay inside")
	var p = app.game.s.f[app.me]
	p.g = 545
	p.w = 452
	p.gold = 132
	p.u = 11
	app.notice = ""
	await frame()
	await snap("hud")
	var saved: Dictionary = app.options.duplicate()
	for ui in [65, 80, 110]:
		app.options.ui = ui
		app.options.text = 115
		app.apply_options()
		await frame()
		controls_fit("HUD %d" % ui)
		inspect_overlaps()
		var box: Rect2 = app.ledger.bounds
		check(app.hit(box.position + Vector2(30,32)) == "home" and app.hit(box.position + Vector2(80,32)) == "stock"
				and app.hit(box.end - Vector2(32,32)) == "army", "Three distinct resource targets")
		await snap("hud_" + str(ui))
		await button("stock")
		check(app.popup == "stock","Exact values")
		await snap("stock_" + str(ui))
		await button("close")
	app.options = saved
	app.apply_options()
	p.g = 126789
	p.w = 10000000
	p.gold = 9876
	await frame()
	await snap("large")
	await button("progress")
	await snap("progress")
	await button("close")
	for i in app.layers.LABELS.size():
		await button("layers")
		if i == 0:
			await snap("layers")
			await button("weather")
			check(not app.options.weather, "Weather off without changing the clock")
			await button("weather")
		await button("layer_" + str(i))
		check(app.layers.mode == i and app.popup == "", "Map mode " + str(i))
		await snap("mode_" + str(i))
	await key(KEY_L)
	await button("layer_0")
	await button("home")
	await snap("capital")
	await button("close")
	await button("construct")
	await click(app.sea.screen(app.game.positions[0]) + Vector2(75,45))
	var pending: Vector2 = app.builder.point
	await button("layers")
	await button("layer_3")
	check(pending.is_finite() and app.builder.active and pending == app.builder.point, "Layer preserves pinned town")
	await button("plan_cancel")
	await button("layers")
	await button("layer_0")
	while app.game.s.t < app.game.FIRST:
		app.game.tick([])
	await frame()
	check(app.popup == "" and app.game.s.f[app.me].hand.size() == 3,"New cards attract attention without taking input")
	await snap("offer")
	await button("cards")
	await snap("cards")
	# Simulate two successive drafts that happen to show the same card in
	# the same position. Releasing the pointer must not spend the new hand.
	var old_hand: Array = p.hand.duplicate()
	var old_picks: int = p.choices
	var pick: String = "take" + str(old_hand[1])
	for item in app.buttons:
		if item[1] != pick:
			continue
		var pos: Vector2 = root.get_final_transform() * app.get_global_transform_with_canvas() * item[0].get_center()
		for down in [true, false]:
			var e := InputEventMouseButton.new()
			e.position = pos
			e.global_position = pos
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = down
			Input.parse_input_event(e)
			await frame()
			if down:
				var next: int = app.game.s.next
				while app.game.s.t < next:
					app.game.tick([])
				p.hand = old_hand.duplicate()
				p.auto = old_hand[1]
				await frame()
		break
	check(p.choices == old_picks + 1 and p.hand == old_hand and app.popup == "draft", "One gesture never consumes two deals")
	await button("book")
	await snap("collection")
	await key(KEY_ESCAPE)


func run():
	var clean := OS.get_environment("TIDE_QA_USER").replace("\\", "/")
	var isolated := clean != "" and ProjectSettings.globalize_path("user://").replace("\\","/").begins_with(clean + "/")
	if isolated:
		profile = ProjectSettings.globalize_path("user://")
	elif not isolate_profile():
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	root.mode = Window.MODE_WINDOWED
	var target := Vector2i(960,540) if "--small" in args else Vector2i(1906,968)
	root.size = target
	await frame()
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	if DisplayServer.get_name() != "headless":
		await frame()
		await RenderingServer.frame_post_draw
		var actual := root.get_texture().get_image().get_size()
		check(actual == target, "Physical viewport %s matches %s" % [actual, target])
	if "--english" in args:
		app.set_option("language","en")
	await frame()
	await customize()
	if "--english" in args:
		app.set_option("language","en")
	await button("solo")
	if not await launch_match("play_solo"):
		return finish()
	await button("pause")
	check(app.game.s.colors[0] == 11 and app.game.s.flags[0] == Flag.decode(app.options.flag) and app.game.country(0) == "Север",
		"Country belongs to profile")
	check(app.C[0] == Flag.PALETTE[11] and app.sea.banners[0] != null,"Map palette and flags assigned")
	await far_claim()
	await layouts()
	if isolated:
		profile = ""
	finish()
