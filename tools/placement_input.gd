extends "first_input.gd"
## godot --headless --fixed-fps 30 --path prototype --script ../tools/placement_input.gd -- --silent --placement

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
