extends "defence_input.gd"
## godot --headless --fixed-fps 30 --path prototype --script ../tools/target_input.gd -- --silent
## Add --small --english or --shots for the compact layout and visual checks.
## Town 2 borders enemy town 3, but automatic routing would send troops from 0.
const ORIGIN := 2
const TARGET := 3


func town(i: int) -> Vector2:
	return app.sea.screen(app.game.positions[i])


func prepare(wars: bool):
	if app.selected >= 0 or app.march.choosing or app.quote:
		await key(KEY_ESCAPE)
	if app.selected >= 0:
		await key(KEY_ESCAPE)
	await button("normal")
	var g = await fixture(wars)
	await click(town(ORIGIN))
	check(app.selected == ORIGIN and visible_button("march_choose") and not app.march.choosing,
		"Town inspector offers a march without taking over the map")
	return g


func choose():
	await button("march_choose")
	return check(app.march.choosing and not app.sketching and not app.quote, "Choosing a neighbour")


func empty_front():
	var g = app.game
	var before := funds(g.s.f[0])
	await click(town(g.capital(0)))
	if not await choose():
		return
	check(visible_button("march_back") and visible_button("march_find") and not visible_button("confirm"),
		"An isolated capital offers a route to the front instead of an attack")
	await capture_frame("target_empty")
	await button("march_find")
	check(not app.march.choosing and app.builder.active and not app.builder.offer.err
			and not g.s.wars and not g.s.jobs and funds(g.s.f[0]) == before,
		"Finding a nearby site is a free preview")
	await key(KEY_ESCAPE)


func shortcuts():
	var g = await prepare(true)
	var before := funds(g.s.f[0])
	await key(KEY_X)
	if not check(app.march.choosing and visible_button("march_back"), "X opens target selection"):
		return
	var p: Vector2 = root.get_final_transform() * app.get_global_transform_with_canvas() * town(TARGET)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = p
		e.global_position = p
		e.button_index = MOUSE_BUTTON_RIGHT
		e.pressed = down
		Input.parse_input_event(e)
		await frame()
	check(not app.march.choosing and app.selected == ORIGIN and not app.popup
		and visible_button("march_choose") and not g.s.jobs and funds(g.s.f[0]) == before,
		"Right click over the rival cancels targeting without opening diplomacy")
	if await choose():
		await button("march_back")
		check(not app.march.choosing and app.selected == ORIGIN and funds(g.s.f[0]) == before,
			"On-screen cancel preserves town and reserves")


func from_army():
	var g = await prepare(true)
	var before := funds(g.s.f[0])
	await key(KEY_A)
	check(app.popup == "army" and visible_button("march_choose"), "A front offers orders in the army panel")
	var start: int = g.route(0, app.army._rival(g, 0))
	await button("march_choose")
	check(app.march.choosing and not app.popup and app.selected == start and g.s.jobs.is_empty()
		and funds(g.s.f[0]) == before, "Army panel proposes a source without spending reserves")
	await key(KEY_ESCAPE)


func lost_origin():
	var g = await prepare(true)
	if not await choose() or not check(g.act(1, Game.ATTACK, ORIGIN), "Enemy strikes the selected origin"):
		return
	await frame()
	check(not app.march.choosing and not visible_button("march_choose"),
		"An incoming attack invalidates the old target picker")
	await advance(g, g.job_at(ORIGIN).end)
	check(g.s.who[ORIGIN] == 1 and not app.march.choosing and not g.job_at(TARGET),
		"No automatic orders after losing the selected town")


func dispatched(g, offer: Dictionary, before: Vector3i):
	var job: Dictionary = g.job_at(TARGET)
	check(g.s.jobs.size() == 1 and job.get("a") == ORIGIN and job.get("kind") == Game.ATTACK
		and funds(g.s.f[0]) == before - funds(offer), "Only the displayed expedition was paid and dispatched")


func preview_and_send(g, before: Vector3i):
	var offer: Dictionary = g.rate(0, TARGET, Game.ATTACK, app.assault_extra, ORIGIN)
	if not check(app.selected == TARGET and app.march_origin == ORIGIN and not app.march.choosing
			and g.route(0, TARGET) != ORIGIN and visible_button("confirm")
			and app.combat.shown == g.march_terms(TARGET, offer)
			and not g.s.jobs and funds(g.s.f[0]) == before and not app.quote,
			"Preview preserves the chosen town and spends nothing"):
		return
	await button("confirm")
	dispatched(g, offer, before)


func regular_clicks():
	var g = await prepare(true)
	var before := funds(g.s.f[0])
	await capture_frame("target_town")
	await click(town(TARGET))
	await preview_and_send(g, before)

	# Town 19 is reachable from our town 4, never from the selected town 2.
	g = await prepare(true)
	before = funds(g.s.f[0])
	await click(town(19))
	check(g.route(0, 19) == 4 and app.selected == 19 and app.march_origin == ORIGIN
			and not visible_button("confirm") and visible_button("bridgehead")
			and not g.s.jobs and funds(g.s.f[0]) == before,
		"A distant tap never silently substitutes another staging town")

	g = await prepare(true)
	before = funds(g.s.f[0])
	if not await choose():
		return
	await capture_frame("target_choice")
	await key(KEY_ESCAPE)
	check(not app.march.choosing and app.selected == ORIGIN and visible_button("march_choose")
			and not g.s.jobs and funds(g.s.f[0]) == before, "Escape returns to the same town")
	if not await choose():
		return
	var ring: Vector2 = app.march._marker(app, TARGET)
	await click(ring + Vector2.RIGHT * (app.march._radius(app, TARGET) - 1.))
	await capture_frame("target_preview")
	await preview_and_send(g, before)


func neutral_touch():
	var g = await prepare(false)
	var before := funds(g.s.f[0])
	if not await choose():
		return
	var point := town(TARGET)
	await _finger(0, point, true)
	await _finger(0, point, false)
	check(app.selected == TARGET and app.march_origin == ORIGIN and not app.march.choosing
		and visible_button("declare_1") and not visible_button("confirm") and not g.s.wars
		and not g.s.jobs and funds(g.s.f[0]) == before, "Tapping a neutral neighbour never declares war")
	# Respect the same post-touch mouse suppression as the actual input path.
	await create_timer(.55).timeout
	await button("declare_1")
	check(visible_button("war_back") and not g.s.wars and not g.s.jobs, "Declaration requires consent")
	await button("declare_1")
	check(g.at_war(0, 1), "Declaration accepted")
	await preview_and_send(g, before)


func invalid_targets():
	for test in ["ground", "distant", "stroke"]:
		var g = await prepare(false)
		var before := funds(g.s.f[0])
		if not await choose():
			return
		var point: Vector2 = town(5) if test == "distant" else app.sea.screen(Vector2(390, 117))
		check(5 not in g.adj[ORIGIN] and app.site_at(point) == (5 if test == "distant" else -1)
				and not app.hit(point), "Exposed map point for " + test)
		if test == "stroke":
			var end := await begin_drag_path(PackedVector2Array([point, point + Vector2(-55, -24)]))
			check(not app.sketching, "Target mode never starts a brush stroke")
			await end_drag_path(end)
		else:
			await click(point)
		check(not g.s.wars and app.war_prompt < 0 and not g.s.jobs and funds(g.s.f[0]) == before
				and not app.sketching and not app.quote and not visible_button("confirm"),
			"Invalid target preserves peace, land and reserves: " + test)


func old_gestures():
	var g = await prepare(true)
	var before := funds(g.s.f[0])
	var start := town(ORIGIN)
	var end := await begin_drag_path(PackedVector2Array([start, start + Vector2(55, -25)]))
	check(app.sketching and not app.march.choosing, "A normal drag from the town can still draw land")
	await end_drag_path(end)
	check(not app.sketching and not app.quote.is_empty() and not g.s.jobs and funds(g.s.f[0]) == before,
		"Drawing does not dispatch troops")
	await key(KEY_ESCAPE)
	var offer: Dictionary = g.rate(0, TARGET, Game.ATTACK, g.suggest_attack(0, TARGET, 2, -1, ORIGIN), ORIGIN)
	await drag_path(PackedVector2Array([town(ORIGIN), town(TARGET)]))
	dispatched(g, offer, before)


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
	if not check(ProjectSettings.globalize_path(app.PREFS) == profile.path_join("interface.cfg"),
			"Target selection uses an isolated profile"):
		return finish()
	if not await start_classic():
		return finish()
	if not app.paused:
		await key(KEY_SPACE)
	app.set_option("language", "en" if "--english" in args else "ru")
	if "--small" in args:
		app.set_option("text", 115)
	await frame()
	await empty_front()
	await regular_clicks()
	await shortcuts()
	await from_army()
	await neutral_touch()
	await invalid_targets()
	await old_gestures()
	await lost_origin()
	finish()
