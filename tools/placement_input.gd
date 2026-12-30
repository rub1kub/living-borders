extends "first_input.gd"
## godot --headless --fixed-fps 30 --path prototype --script ../tools/placement_input.gd -- --silent --placement
## Add --small --huge for the 960x540 continent regression, --shots for GPU captures.


func site_visible(point: Vector2) -> bool:
	var marker := Rect2(app.sea.screen(point), Vector2.ZERO).grow(22.)
	return (app.net.placement.candidate == point and Rect2(Vector2.ZERO, app.size).encloses(marker)
		and not app.buttons.any(func(row): return marker.intersects(row[0]))
		and app.buttons.any(func(row): return row[1] == "place_confirm"))


func zoom_input(pos: Vector2, gesture: bool):
	var before: Vector2 = app.sea.world(pos)
	var zoom: float = app.sea.zoom
	var screen: Vector2 = app.get_viewport_transform() * pos
	if gesture:
		var pinch := InputEventMagnifyGesture.new()
		pinch.position = screen
		pinch.factor = 1.13
		Input.parse_input_event(pinch)
	else:
		var wheel := InputEventMouseButton.new()
		wheel.position = screen
		wheel.global_position = screen
		wheel.button_index = MOUSE_BUTTON_WHEEL_UP
		wheel.pressed = true
		Input.parse_input_event(wheel)
	await frame()
	check(app.sea.zoom > zoom and app.sea.screen(before).distance_to(pos) < 2.,
		"Gesture retains anchor" if gesture else "Wheel retains cursor")


func navigation():
	var phase = app.net.placement
	var first: Vector2 = phase.candidate
	await capture_frame("placement-auto")
	for step in 2:
		await button("place_in")
		check(site_visible(first), "Button zoom keeps suggested site visible at %s" % app.sea.screen(first))
	await capture_frame("placement-zoom")
	await key(KEY_PLUS)
	var center: Vector2 = app.size * .5
	await zoom_input(center + Vector2(64, -40), false)
	await zoom_input(center - Vector2(42, 31), true)
	var dir := -1. if first.x < app.sea.world_size.x * .5 else 1.
	var offset := Vector2(center.x * .72 * dir, 0.)
	for command in ["place_return", KEY_ENTER, KEY_HOME]:
		await drag_path(PackedVector2Array([center - offset, center + offset]))
		check(not Rect2(Vector2.ZERO, app.size).has_point(app.sea.screen(first))
			and app.buttons.any(func(row): return row[1] == "place_return")
			and not app.buttons.any(func(row): return row[1] == "place_confirm"), "Hidden site cannot be confirmed")
		var zoom: float = app.sea.zoom
		if command is String:
			await capture_frame("placement-away")
			await button(command)
		else:
			await key(command)
		if not check(phase.active and not phase.pending and site_visible(first) and app.sea.zoom == zoom
				and not app.game.s.plots, "Return preserves preview and zoom without founding"):
			return
	var under_title := Vector2(center.x, 40.)
	await drag_path(PackedVector2Array([center, center + under_title - app.sea.screen(first)]))
	check(app.hit(app.sea.screen(first)) == "block" and not site_visible(first),
		"Title covering the chosen cell also blocks confirmation")
	await key(KEY_ENTER)
	if not check(phase.active and site_visible(first) and not app.game.s.plots,
			"Enter reveals a covered marker before accepting"):
		return
	await button("place_out")
	check(site_visible(first), "Zooming out keeps the suggestion")
	await button("place_view")
	check(site_visible(first), "Map overview keeps the suggestion")


func shores():
	var phase = app.net.placement
	var g = app.game
	for sign_y in [-1, 1]:
		var best := Vector2.INF
		for anchor in g.map_data.sites:
			var p: Vector2 = app.sea.screen(anchor)
			if best.is_finite() and p.y * sign_y <= best.y * sign_y:
				continue
			if not app.hit(p) and phase.reason(g, app.sea.world(p), phase.homes).is_empty():
				best = p
		if not check(best.is_finite(), "Reachable shore on full map"):
			continue
		await click(best)
		var chosen: Vector2 = phase.candidate
		check(chosen != phase.NONE and site_visible(chosen), "Pick at map edge")
		for keycode in [KEY_KP_ADD, KEY_KP_ADD, KEY_KP_SUBTRACT]:
			await key(keycode)
			check(site_visible(chosen), "Manual site stays clear of controls at both edges")
		await capture_frame("placement-north" if sign_y < 0 else "placement-south")
		await button("place_view")
		check(site_visible(chosen), "Full map preserves manual selection")


func run():
	if not isolate_profile():
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(960, 540) if "--small" in args else Vector2i(1440, 840)
	await frame()
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	await frame()
	if not app.get_script() or not app.get_script().can_instantiate():
		failed += 1
		return finish()
	app.set_option("language", "en" if "--english" in args else "ru")
	if "--small" in args:
		app.set_option("text", 115)
		app.set_option("ui", 110)
	await frame()
	if "--huge" in args:
		await button("solo")
		if not await launch_match("play_solo"):
			return finish()
	elif not await start_classic():
		return finish()
	var phase = app.net.placement
	var g = app.game
	if not check(phase.active and g.s.t == 0 and phase.deadline == 0, "Untimed solo choice after loading"):
		return finish()
	await capture_frame("placement-open")
	var original := PackedVector2Array(g.map_data.sites)
	var center: Vector2 = app.size * .5
	await key(KEY_SPACE)
	await key(KEY_ENTER)
	check(phase.active and not app.paused and not app.popup and not app.net.comms.opened,
		"Keyboard does not trigger the game or chat underneath")
	await button("place_in")
	await button("place_in")
	var focus: Vector2 = app.sea.focus
	await drag_path(PackedVector2Array([center, center + Vector2(125, 50)]))
	check(app.sea.zoom > 1. and app.sea.focus != focus and not app.sketching and not app.quote
			and phase.candidate == phase.NONE, "Drag pans without drawing or choosing a capital")
	await button("place_view")
	check(app.sea.zoom == 1., "Full overview")
	await click(app.sea.screen(g.positions[g.BEACON]))
	check(phase.candidate == phase.NONE and phase.message, "Reject water and beacon")
	await button("place_auto")
	check(phase.candidate != phase.NONE and phase.active, "Automatic suggestion can still be moved")
	await navigation()
	if not phase.active:
		return finish()
	await shores()
	await key(KEY_ESCAPE)
	check(phase.leaving and phase.active, "Escape asks before leaving")
	await key(KEY_ESCAPE)
	check(not phase.leaving and phase.active, "Escape resumes placement")
	var chosen := Vector2.ZERO
	for step in 300:
		var spot := center + Vector2.from_angle(step * .62) * (15. + .65 * step)
		var point: Vector2 = app.sea.world(spot)
		if not phase.reason(g, point, phase.homes).is_empty() or app.hit(spot):
			continue
		point = g.frontier.grid.center(g.frontier.grid.index_of(point))
		if original.has(point) or phase._anchors.has(point):
			continue
		await click(spot)
		if phase.candidate != phase.NONE:
			chosen = phase.candidate
			break
	check(chosen != Vector2.ZERO and g.s.t == 0 and not g.s.plots, "Arbitrary off-grid preview before orders")
	await capture_frame("placement-picked")
	await button("place_confirm")
	check(not phase.active and g.positions[g.capital(0)] == chosen, "Exactly the selected cell becomes capital")
	check(PackedVector2Array(g.map_data.sites) == original and g.s.plots.size() == g.seats, "Map template remains pristine")
	check(app.sea.visible and app.sea.sites == g.positions and app.sea.visible_sites.has(g.capital(0)),
		"Camera follows the real capital")
	for seat in g.seats:
		var idx: int = g.frontier.grid.index_of(g.positions[g.capital(seat)])
		check(g.s.land[idx] == seat + 1, "Capital centre belongs to seat " + str(seat))
	await capture_frame("placement-start")
	await click(app.sea.screen(chosen))
	check(app.selected == g.capital(0), "Regular mouse input reaches the new capital")
	finish()
