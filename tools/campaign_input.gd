extends "nickname_input.gd"
## Full camera, identity and resource layout regression for the match feedback.
## Use --silent --shots with a real renderer to save frames in the temporary directory.
const Flag = preload("res://heraldry.gd")


func customize():
	await button("profile")
	controls_fit("Profile")
	var editor = app.profile
	if not check(app.page == "profile" and editor.field.visible, "Profile accessible directly on title"):
		return
	await click(editor.field.get_rect().get_center())
	await type_name("Север")
	await button("more_color")
	await button("color_143")
	check(editor._color == 143, "Choose an extended country tint")
	await button("more_ink")
	await capture_frame("custom_palette")
	await button("ink_92")
	check(editor._ink == 92 and not editor._expanded, "Choose an extended paint")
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
	await capture_frame("flag")
	await button("profile_save")
	check(app.page == "title" and not editor.field.visible, "Saved, back to title")
	check(app.options.color == 11 and app.nickname == "Север" and persisted(), "Profile persists")
	var saved: PackedByteArray = Flag.decode(app.options.flag)
	check(saved.size() == 240 and saved.count(1) == 19 and saved.count(4) == 12, "Exact saved design")
	await capture_frame("identity")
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
	await capture_frame("outline17")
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
	await capture_frame("country")
	await key(KEY_ESCAPE)
	check(app.page == "" and not app.popup, "Esc closes the profile before the menu")


func development():
	var g = app.game
	var f: int = app.me
	var p: Dictionary = g.s.f[f]
	var before := p.duplicate(true)
	var settings: Dictionary = app.options.duplicate()
	# Read the actual hit rectangles, independently of the layout transform.
	var side := func() -> Rect2:
		var panel := Rect2()
		for item in app.buttons:
			if item[1] == "block" and item[0].get_area() > panel.get_area():
				panel = item[0]
		check(panel.has_area() and panel.position.y >= app.ledger.bounds.end.y
				and panel.end.y <= app.size.y - 87 and panel.end.x < app.size.x * .5,
			"%s between the wallet and the draw, left of centre" % app.popup)
		for corner in [Vector2(4, 4), Vector2(app.size.x - 4, 4), Vector2(4, app.size.y - 4), app.size - Vector2(4, 4)]:
			check(app.hit(corner) == "", "%s leaves map corner %s free" % [app.popup, corner])
		controls_fit(app.popup)
		return panel
	p.era = 0
	p.tech = 0
	p.civic = 0
	p.skills = [0, 0, 0]
	p.gold = 8
	p.g = 9
	p.w = 9
	p.u = 3
	await frame()
	await button("progress")
	check(app.popup == "progress", "Development opens from HUD")
	var initial: Rect2 = side.call()
	await capture_frame("progress")
	var cap: int = g.cap(f)
	var recruits: int = g.recruits(f)
	await button("train_0")
	check(p.skills[0] == 1 and p.gold == 2 and g.cap(f) == cap + 2 and g.recruits(f) == recruits,
		"First supply rank expands reserve, no free squad yet")
	check(not app.buttons.any(func(item): return str(item[1]).begins_with("train_")),
		"No unaffordable upgrade can be clicked")
	await click(app.pointer)
	await key(KEY_1)
	check(p.skills[0] == 1 and p.gold == 2 and app.popup == "progress", "Disabled price ignores click and key")
	await capture_frame("progress_short")
	await button("stock")
	check(app.popup == "stock" and initial.is_equal_approx(side.call()), "Review gold production in place")
	await capture_frame("stock_early")
	var switch: Vector2 = app.pointer
	var zoom: float = app.sea.zoom
	var focus: Vector2 = app.sea.focus
	var corner: Vector2 = app.size - Vector2(6, 6)
	var position: Vector2 = root.get_final_transform() * app.get_global_transform_with_canvas() * corner
	for down in [true, false]:
		var wheel := InputEventMouseButton.new()
		wheel.position = position
		wheel.global_position = position
		wheel.button_index = MOUSE_BUTTON_WHEEL_UP
		wheel.pressed = down
		Input.parse_input_event(wheel)
		await frame()
	check(app.popup == "stock" and app.sea.zoom > zoom, "Mouse wheel reaches the exposed map corner")
	app.sea.focus = focus
	app.sea.zoom = zoom
	app.sea.change()
	await click(switch)
	check(app.popup == "progress", "Same switch returns to upgrades")
	p.gold = g.Chronicle.cost(p, 0)
	await frame()
	await button("train_0")
	check(p.skills[0] == 2 and p.gold == 0 and g.cap(f) == cap + 4 and g.recruits(f) == recruits + 1,
		"Supply upgrade at exact price grants the displayed extra recruit")
	p.skills = [99, 50, 143]
	p.gold = 10001
	p.era = 27
	p.tech = 743
	p.civic = 35
	p.g = 126789
	p.w = 10000000
	for ui in [65, 110]:
		for text_size in [90, 115]:
			app.options.ui = ui
			app.options.text = text_size
			app.apply_options()
			await frame()
			var label := str(ui) + ("_90" if text_size == 90 else "")
			var panel: Rect2 = side.call()
			check(app.popup == "progress", "Long eras and prices at UI %d, text %d" % [ui, text_size])
			await capture_frame("progress_" + label)
			await button("stock")
			check(app.popup == "stock" and panel.is_equal_approx(side.call()), "Exact amounts in the same panel")
			await capture_frame("stock_large_" + label)
			await button("progress")
			check(app.popup == "progress" and app.hit(app.pointer) == "stock", "Fixed position for both links")
	var price: int = g.Chronicle.cost(p, 1)
	await button("train_1")
	check(p.skills[1] == 51 and p.gold == 10001 - price, "Affordable high rank still reachable at exact cost")
	await key(KEY_O)
	check(app.popup == "stock", "O switches to stock")
	await key(KEY_P)
	check(app.popup == "progress", "P switches to development")
	for branch in 3:
		var level: int = p.skills[branch]
		p.gold = g.Chronicle.cost(p, branch)
		await frame()
		await key([KEY_1, KEY_2, KEY_3][branch])
		check(p.skills[branch] == level + 1 and p.gold == 0, "Keyboard purchase %d" % branch)
	await button("close")
	check(app.popup == "", "Close leaves the map open")
	await key(KEY_O)
	await button("home")
	check(app.popup == "" and app.selected == g.capital(f), "Find capital selects the home town")
	await key(KEY_P)
	var home: Vector2 = app.sea.screen(g.positions[g.capital(f)])
	check(app.popup == "progress" and app.hit(home) == "", "Home town stays accessible next to development")
	await click(home)
	check(app.popup == "" and app.selected == g.capital(f), "One click selects the exposed town")
	await key(KEY_ESCAPE)
	app.sea.focus = focus
	app.sea.zoom = zoom
	app.sea.change()
	p.merge(before, true)
	app.options = settings
	app.apply_options()
	await frame()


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
	await capture_frame("hud")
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
		await capture_frame("hud_" + str(ui))
		await button("stock")
		check(app.popup == "stock","Exact values")
		await capture_frame("stock_" + str(ui))
		if ui == 80:
			var original: Dictionary = p.duplicate(true)
			p.g = 3
			p.u = 2
			p.w = 18
			p.era = 1
			p.charters = PackedByteArray([app.game.Chronicle.BARTER])
			var bill: Dictionary = app.game.Economy.collect(app.game, app.me, true)
			check(app.ledger.flow_hint(bill, 2).contains("−3") and app.ledger.flow_hint(bill, 1).contains("−2"),
				"Barter and paid recruitment have separate reasons")
			await frame()
			await capture_frame("net_flow")
			p.merge(original, true)
		await button("close")
	app.options = saved
	app.apply_options()
	p.g = 126789
	p.w = 10000000
	p.gold = 9876
	await frame()
	await capture_frame("large")
	await development()
	for i in app.layers.LABELS.size():
		await button("layers")
		if i == 0:
			await capture_frame("layers")
			await button("weather")
			check(not app.options.weather, "Weather off without changing the clock")
			await button("weather")
		await button("layer_" + str(i))
		check(app.layers.mode == i and app.popup == "", "Map mode " + str(i))
		await capture_frame("mode_" + str(i))
	await key(KEY_L)
	await button("layer_0")
	await button("home")
	await capture_frame("capital")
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
	await capture_frame("offer")
	await button("cards")
	await capture_frame("cards")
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
	await capture_frame("collection")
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
