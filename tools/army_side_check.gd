extends "front_input.gd"
## Offline army layout and input regression. Use --silent [--small] [--english] [--shots].

var tabs := []
var tag := ""
var resolution: Vector2i


func check_panel(view: String):
	check(root.size == resolution, view + " test viewport is " + str(resolution))
	var first := -1
	for i in app.buttons.size():
		if app.buttons[i][1] == "army_fronts":
			first = i - 2
			break
	if not check(first >= 0 and app.buttons[first][1] == "block" and app.buttons[first + 1][1] == "close",
			view + " has a local frame and a close button"):
		return
	var b: Rect2 = app.buttons[first][0]
	var controls := [b.position]
	for i in range(first + 1, first + 5):
		controls.append(app.buttons[i][0].position)
		controls.append(app.buttons[i][0].size)
	if tabs.is_empty():
		tabs = controls
	check(b.position.distance_to(Vector2(20, 86)) < .1 and b.end.y <= app.size.y - 101
			and b.end.x < app.size.x * .48 and is_equal_approx(b.size.x, 520 * app.army.scale),
			view + " stays below resources and above the cards")
	var stable := true
	for i in controls.size():
		stable = stable and controls[i].is_equal_approx(tabs[i])
	check(stable, view + " keeps header positions and width")
	var errors := []
	for i in range(first + 1, app.buttons.size()):
		var r: Rect2 = app.buttons[i][0]
		var id: String = app.buttons[i][1]
		# An incoming battle warning is drawn after the panel on the top HUD.
		if r.end.y <= 86 and id == "block" and r.size.y == 59 and r.position.y == 17:
			continue # Backdrop of the top warning absorbs stray map actions.
		if r.end.y <= 86 and (id.begins_with("alert") or id.begins_with("rally")
				or id.begins_with("relief") or id.begins_with("front_next")):
			if app.hit(r.get_center()) != id or not Rect2(Vector2.ZERO, app.size).encloses(r):
				errors.append(id)
			continue
		if not b.grow(.1).encloses(r) or app.hit(r.get_center()) != id:
			errors.append(id)
	check(errors.is_empty(), view + " controls contained and clickable " + str(errors))
	errors.clear()
	for pos in [Vector2(3, 3), Vector2(app.size.x - 3, 3), app.size - Vector2(3, 3),
			Vector2(3, app.size.y - 3), app.size * .5, app.size * Vector2(.8, .65)]:
		if app.hit(pos) in ["close", "block"]:
			errors.append(pos)
	check(errors.is_empty() and visible_button("plus") and visible_button("cards")
			and app.hit(shield()) == "army" and visible_button("menu"),
			view + " map corners and HUD remain available " + str(errors))


# Keep a synthetic press and its release together in this viewport. The OS
# can change the foreground window while a graphical test waits for a frame.
func click(p: Vector2):
	var screen := root.get_final_transform()
	var point: Vector2 = screen * app.get_global_transform_with_canvas() * p
	var pos := screen.affine_inverse() * point.round()
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	motion.global_position = pos
	root.push_input(motion, true)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = pos
		event.global_position = pos
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event, true)
	await frame()


func key(code):
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code & KEY_CODE_MASK
		event.physical_keycode = event.keycode
		event.shift_pressed = bool(code & KEY_MASK_SHIFT)
		event.pressed = down
		root.push_input(event, true)
	await frame()


func touch_tab(id: String):
	for b in app.buttons:
		if b[1] != id:
			continue
		var pos: Vector2 = app.get_global_transform_with_canvas() * b[0].get_center()
		for down in [true, false]:
			var event := InputEventScreenTouch.new()
			event.position = pos
			event.pressed = down
			root.push_input(event, true)
		await frame()
		return
	check(false, "Missing tab " + id)


func check_map():
	await key(KEY_A)
	await key(KEY_G)
	check(app.game.s.f[0].guard and app.popup == "army", "Guard shortcut toggles automatic mobilisation")
	var before: Vector2 = app.sea.focus
	var pos: Vector2 = app.get_global_transform_with_canvas() * (app.size * Vector2(.8, .55))
	for down in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.position = pos
		mouse.button_index = MOUSE_BUTTON_RIGHT
		mouse.pressed = down
		root.push_input(mouse, true)
		if down:
			var motion := InputEventMouseMotion.new()
			motion.relative = Vector2(-72, -30)
			pos += motion.relative
			motion.position = pos
			motion.button_mask = MOUSE_BUTTON_MASK_RIGHT
			root.push_input(motion, true)
	await frame()
	check(app.popup == "army" and app.sea.focus != before, "Right drag pans beside the army")
	app.sea.focus = app.game.positions[1]
	app.sea.change()
	await frame()
	await click(app.sea.screen(app.game.positions[1]))
	check(app.popup.is_empty() and app.selected == 1, "One click beside the army selects a town")


func exercise(ui: int, font: int):
	app.set_option("ui", ui)
	app.set_option("text", font)
	tag = "%s-%d-%d-" % [app.options.language, ui, font]
	tabs.clear()
	await frame()
	await click(shield())
	await key(KEY_I)
	check(rows().size() == 3 and rows()[0][1] == "alert0" and app.army.details, "Capital and reserve details")
	check_panel("Fronts")
	await capture_frame(tag + "fronts")
	await key(KEY_BRACKETRIGHT)
	check(rows().size() == 1 and app.army.page == 1, "Fourth threat")
	check_panel("Second page")
	await button("army_prev")
	check(app.army.page == 0, "Previous page by mouse")
	await touch_tab("army_produce")
	# The game suppresses synthetic mouse events for half a second after touch.
	await create_timer(.65).timeout
	check(visible_button("muster_add_0"), "Touch opens production")
	if ui == 65:
		await button("muster_add_0")
		await button("muster_auto_0")
	else:
		await key(KEY_MASK_SHIFT | KEY_ENTER)
		await key(KEY_MASK_SHIFT | KEY_A)
	check(app.game.s.f[0].production[0].repeat, "Paid repeat enabled explicitly")
	check_panel("Production")
	await capture_frame(tag + "production")
	await key(KEY_2)
	check(visible_button("muster_build_1"), "Bastion placement")
	await key(KEY_3)
	check(visible_button("muster_build_2"), "Shipyard placement")
	check_panel("Shipyard")
	await capture_frame(tag + "ship")
	await key(KEY_1)
	await key(KEY_DELETE)
	check(not app.game.s.f[0].production[0].repeat and not visible_button("muster_cancel_0"), "Cancel and stop repeat")
	await key(KEY_H)
	await button("record_0")
	check(app.army.expanded.get("loot") == 1234567890123456, "Full amount in selected report")
	check_panel("History")
	await capture_frame(tag + "loot")
	await button("army_next")
	check(visible_button("record_3") and not app.army.expanded, "Paging clears the report")
	await key(KEY_ENTER)
	check(app.army.expanded.get("attacker") == 0, "Open the latest offensive report on page two")
	check_panel("Trophy")
	await capture_frame(tag + "trophy")
	await key(KEY_BRACKETLEFT)
	await button("record_2")
	check(app.army.expanded.has("cause"), "Cancelled march still has a reason")
	await capture_frame(tag + "cancelled")
	await key(KEY_F)
	check_panel("Back to fronts")
	var zoom: float = app.sea.zoom
	await button("plus")
	check(app.sea.zoom > zoom and app.popup == "army", "Bottom-right zoom through the mouse")
	await button("minus")
	await button("close")
	check(app.popup == "", "Close returns to the map")


func run():
	var clean := OS.get_environment("TIDE_QA_USER").replace("\\", "/")
	var prefs := ProjectSettings.globalize_path("user://").replace("\\", "/")
	if (clean.is_empty() or not prefs.begins_with(clean + "/")) and not isolate_profile():
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	resolution = Vector2i(960, 540) if "--small" in args else Vector2i(1440, 840)
	root.mode = Window.MODE_WINDOWED
	root.title = "Army UI regression"
	root.borderless = true
	root.unresizable = true
	root.min_size = resolution
	root.max_size = resolution
	root.size = resolution
	await frame()
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	await frame()
	if not app.get_script() or not app.get_script().can_instantiate():
		failed += 1
		return finish()
	if not await start_classic():
		return finish()
	app.set_option("language", "en" if "--english" in args else "ru")
	if not app.paused:
		await button("pause")
	var g = await fixture()
	app.sea.focus = g.positions[1].lerp(g.positions[2], .5)
	app.sea.zoom = 1.25
	app.sea.change()
	app.notice = ""
	g.s.works.append({"kind":Game.Works.BARRACKS, "pos":g.positions[0] + Vector2(4, 0),
			"home":0, "f":0, "start":0, "end":1, "launch":g.positions[0]})
	check(g.act(3, Game.ATTACK, 1) and g.act(3, Game.ATTACK, 4)
			and g.act(1, Game.ATTACK, 2) and g.act(1, Game.ATTACK, 0), "Four incoming marches")
	for target in [1, 2, 4, 7, 8, 3]:
		var record := {"time":60 - target, "source":0, "target":target, "attacker":1 if target < 5 else 0,
				"defender":0 if target < 5 else 1, "won":true, "power":18, "defence":14,
				"initial_defence":12, "militia":true, "units":9, "loot":1234567890123456}
		if target == 4:
			record = {"time":53, "target":4, "source":7, "cause":"source"}
		g.s.f[0].reports.append(record)
	await frame()
	for ui in [65, 110]:
		for font in [90, 115]:
			await exercise(ui, font)
	await check_map()
	finish()
