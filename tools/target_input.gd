extends "defence_input.gd"
## godot --headless --fixed-fps 30 --path prototype --script ../tools/target_input.gd -- --silent
## Add --small --english or --shots for the compact layout and visual checks.
## --huge tests the opening capital and its first border order on the 540-site map.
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
	var rival: int = app.army._rival(g, app.me)
	await button("march_find")
	check(not app.march.choosing and not app.builder.active and app.selected == rival
			and not visible_button("bridgehead") and not visible_button("confirm")
			and not g.s.wars and not g.s.jobs and funds(g.s.f[0]) == before,
		"Front navigation inspects the rival without picking a town site")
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
	await key(KEY_Z)
	check(app.selected == 19 and app.march_origin == -1 and visible_button("confirm")
			and not app.builder.active and not g.s.jobs and funds(g.s.f[0]) == before,
		"An alternate route can be previewed without founding a town")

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


func selected_ground():
	var g = app.game
	var home: int = g.capital(0)
	var before := funds(g.s.f[0])
	await click(town(home))
	if not check(app.selected == home and visible_button("march_choose"), "Inspect our capital on the map"):
		return
	var ground := Vector2.INF
	var offer: Dictionary
	var grid = g.frontier.grid
	for i in 32:
		var pos: Vector2 = g.positions[home] + Vector2.from_angle(TAU * i / 32.) * maxf(42., 7. * g.frontier.tile_step)
		var point: Vector2 = app.sea.screen(grid.center(grid.index_of(pos)))
		if not Rect2(Vector2.ZERO, app.size).has_point(point) or app.hit(point) or app.site_at(point) >= 0:
			continue
		offer = g.frontier.preview(g, 0, g.frontier.sector(pos))
		if not offer.err and grid.index_of(pos) in offer.cells:
			ground = point
			break
	if not check(ground.is_finite(), "Claimable free ground near the selected capital"):
		return
	await click(ground)
	if not check(app.selected < 0 and app.claim_preview == offer.cells and visible_button("claim_ok")
			and visible_button("claim_cancel") and not visible_button("march_choose")
			and g.frontier.terms(app.quote) == g.frontier.terms(offer) and not g.s.claims
			and not g.s.jobs and funds(g.s.f[0]) == before, "A ground click replaces the inspector with an unpaid quote"):
		return
	await capture_frame("target_border")
	await button("claim_cancel")
	check(not app.quote and not app.claim_preview and not g.s.claims and funds(g.s.f[0]) == before,
		"On-screen cancel spends nothing")
	await click(town(home))
	await click(ground)
	await click(ground)
	check(not app.quote and not g.s.claims and not g.s.jobs and funds(g.s.f[0]) == before,
		"A repeated click on the sector cannot confirm a purchase")
	await click(town(home))
	await _finger(0, ground, true)
	await key(KEY_ESCAPE)
	await _finger(0, ground, false)
	check(app.selected < 0 and not app.quote and not g.s.claims and funds(g.s.f[0]) == before,
		"Dismissing the inspector mid-touch never converts a preview into a quick order")
	await _finger(0, town(home), true)
	await _finger(0, town(home), false)
	var cell: int = grid.index_of(app.sea.world(ground))
	await _finger(0, ground, true)
	check(app.orders.pressed.has("points"), "Touch records the intended ground while a town is selected")
	g.s.land[cell] = 2
	await _finger(0, ground, false)
	check(not app.quote and app.selected == home and not g.s.claims and not g.s.jobs and funds(g.s.f[0]) == before,
		"Ground taken before finger release never redirects to battle")
	g.s.land[cell] = 0
	if g.s.who[ORIGIN] == 0 and ORIGIN != home:
		await _finger(0, town(ORIGIN), true)
		await _finger(0, town(ORIGIN), false)
		await _finger(0, ground, true)
		check(app.selected == ORIGIN and app.orders.pressed.has("points"), "Inspect a second town before its capture")
		g.s.who[ORIGIN] = 1
		await _finger(0, ground, false)
		check(not app.quote and not g.s.claims and not g.s.jobs and funds(g.s.f[0]) == before,
			"Losing the selected town invalidates the pending tap")
		g.s.who[ORIGIN] = 0
	await _finger(0, ground, true)
	await _finger(0, ground + Vector2(2, 1), false)
	check(app.claim_preview == offer.cells and not g.s.claims and funds(g.s.f[0]) == before,
		"Finger jitter keeps the original free sector without paying")
	for b in app.buttons:
		if b[1] == "claim_ok":
			var confirm: Vector2 = b[0].get_center()
			await _finger(0, confirm, true)
			await _finger(0, confirm, false)
			break
	check(not app.quote and g.s.claims.size() == 1 and g.s.claims[0].cells == offer.cells
		and funds(g.s.f[0]) == before - funds(offer), "Only explicit confirmation pays for the displayed patrol")
	await create_timer(.6).timeout


func quick_orders():
	await button("normal")
	app.close_panel()
	var g = await fixture(false)
	var player = g.s.f[0]
	var before := funds(player)
	await click(town(TARGET))
	check(app.selected == TARGET and not g.s.wars and not g.s.jobs and funds(player) == before,
		"A neutral city cannot be attacked with a tap")
	await button("declare_1")
	await button("declare_1")
	check(g.at_war(0, 1) and not g.s.jobs, "The declaration itself never sends an attack")
	await click(town(TARGET))
	check(g.job_at(TARGET).get("kind", -1) == Game.ATTACK, "Tap the same town after declaring war to send troops")
	g = await fixture()
	player = g.s.f[0]
	before = funds(player)
	var expected = g.rate(0, TARGET, Game.ATTACK, g.suggest_attack(0, TARGET))
	await click(town(TARGET))
	check(g.job_at(TARGET).get("a",-1) == expected.a and app.selected < 0
		and player.u == before.z - expected.u, "A single tap sends exactly one expedition at war")
	await capture_frame("quick_attack")
	await advance(g, g.job_at(TARGET).get("clash", g.s.t) + 2)
	await capture_frame("quick_clash")
	g = await fixture(true)
	before = funds(g.s.f[0])
	await _finger(0, town(TARGET), true)
	check(app.orders.pressed.has("q"), "Touch holds the order for release")
	g.s.who[TARGET] = 3
	await _finger(0, town(TARGET), false)
	check(not g.s.jobs and funds(g.s.f[0]) == before, "Touch never redirects to a new owner")
	g.s.who[TARGET] = 1
	await _finger(0, town(TARGET), true)
	await _finger(0, town(TARGET), false)
	check(g.job_at(TARGET).get("kind",-1) == Game.ATTACK, "A single tap also sends troops on touch")
	await create_timer(.6).timeout
	g = await fixture()
	var ground := Vector2.INF
	for place in g.connected(0):
		for i in 20:
			var pos: Vector2 = g.positions[place] + Vector2.from_angle(TAU * i / 20.) * 42.
			var point: Vector2 = app.sea.screen(pos)
			var plan: Dictionary = app.orders._read(app, point)
			if plan.has("points") and not plan.q.err:
				ground = point
				break
		if ground.is_finite():
			break
	if not check(ground.is_finite(), "Free ground within reach"):
		return
	player = g.s.f[0]
	before = funds(player)
	var offer: Dictionary = app.orders._read(app, ground)
	await click(ground)
	if not check(g.s.claims.size() == 1 and not app.quote and player.u == before.z - offer.q.u,
			"A patrol leaves immediately on a single click"):
		return
	var final_tick: int = g.s.claims[0].end
	await advance(g, final_tick - 2)
	await capture_frame("quick_patrol")
	await advance(g, final_tick)
	check(g.s.claims.is_empty() and player.u == before.z and g.s.land[g.frontier.grid.index_of(app.sea.world(ground))] == 1,
		"The selected point is occupied and the patrol returns")


func capture_ground():
	await button("normal")
	app.close_panel()
	var g = await fixture()
	var before := funds(g.s.f[0])
	var grid = g.frontier.grid
	var center: Vector2 = g.positions[TARGET]
	var far := -1
	var near := -1
	# Give the defended town a shallow field and a large outer estate.
	# Both resolve to the same nearest town, but only one changes hands.
	for cell in grid.disc(center, 92.):
		var pos: Vector2 = grid.center(cell)
		var d := center.distance_to(pos)
		var pt: Vector2 = app.sea.screen(pos)
		if (not Rect2(Vector2.ZERO, app.size).has_point(pt) or app.hit(pt) or app.site_at(pt) >= 0
				or g.s.land[cell] not in [0, 2] or g.frontier.nearest_town(g, 1, pos) != TARGET):
			continue
		if far < 0 and d >= 64.:
			far = cell
		if near < 0 and d > 29. and d < 44. and cell in g.frontier.capture_preview(g, TARGET, 0):
			near = cell
		if near >= 0 and far >= 0:
			break
	if not check(far >= 0 and near >= 0, "Two visible fields belonging to one defender"):
		return
	for cell in [far, near]:
		g.frontier.place(g.s, cell, 1)
	g.s.land_rev += 1
	var outer: Vector2 = app.sea.screen(grid.center(far))
	var inner: Vector2 = app.sea.screen(grid.center(near))
	var event := InputEventMouseMotion.new()
	event.position = root.get_final_transform() * app.get_global_transform_with_canvas() * outer
	event.global_position = event.position
	Input.parse_input_event(event)
	await frame()
	var plan: Dictionary = app.orders.hover
	if not check(plan.get("site", -1) == TARGET and not plan.terms and plan.has("info")
			and plan.has("q") and far not in app.sea.battle.preview(app.sea), "A field beyond the highlighted district offers inspection only"):
		return
	await capture_frame("outside_district")
	await click(outer)
	check(app.selected == TARGET and not g.s.jobs and funds(g.s.f[0]) == before, "A distant field cannot spend on an unrelated town")
	await button("close")
	await _finger(0, outer, true)
	await _finger(0, outer, false)
	check(app.selected == TARGET and not g.s.jobs and funds(g.s.f[0]) == before, "Inspection is safe on touch too")
	await create_timer(.6).timeout # Ignore emulated mouse clicks immediately after touch.
	await button("close")
	check(app.selected < 0, "Touch inspection closes before the new order")
	var quote: Dictionary = app.orders._read(app, inner)
	if not check(quote.get("site", -1) == TARGET and not quote.terms.is_empty(), "The inner field still allows a single-click march"):
		return
	await click(inner)
	var order: Dictionary = g.job_at(TARGET)
	if not check(order.get("a", -1) == quote.q.a, "One click on the captured field dispatches exactly the previewed march"):
		return
	var marked: PackedInt32Array = app.sea.battle.gains(g, TARGET, 0, order.a)
	check(near in marked and far not in marked, "The road and district are still exact during the march")
	g.s.f[1].guard = false
	await advance(g, order.end)
	check(g.s.land[near] == 1 and g.s.land[far] == 2, "Only the highlighted field changed hands")


func risky_expedition():
	await button("normal")
	var g = await fixture()
	app.notice = ""
	var player = g.s.f[0]
	player.u = 4
	var before := funds(player)
	var target := town(TARGET)
	var event := InputEventMouseMotion.new()
	event.position = root.get_final_transform() * app.get_global_transform_with_canvas() * target
	event.global_position = event.position
	Input.parse_input_event(event)
	await frame()
	var order: Dictionary = app.orders.hover
	if not check(order.has("state") and order.state.militia and order.q.power == 3 and order.state.defence == 2
			and app.combat.assault_risk(order.state) == app.L.t("campaign.militia_target") % 5,
			"Hover explains that even 4 against 2 can be stopped by militia"):
		return
	await capture_frame("risk_hover")
	await _finger(0, target, true)
	await _finger(0, target, false)
	check(app.selected == TARGET and visible_button("confirm") and app.combat.shown == order.terms
			and funds(player) == before and not g.s.jobs, "A risky touch opens the advertised plan without spending")
	await capture_frame("risk_touch")
	for b in app.buttons:
		if b[1] == "confirm":
			var p: Vector2 = b[0].get_center()
			await _finger(0, p, true)
			await _finger(0, p, false)
			break
	check(g.job_at(TARGET).get("power", 0) == 3 and funds(player) == before - funds(order.q),
		"Explicit touch confirmation sends the chosen expedition exactly once")
	await advance(g, g.s.t + 3)
	check(g.job_at(TARGET).get("militia", false) and g.defence(TARGET) == 4,
		"The predicted militia threshold matches the actual defence")
	await create_timer(.6).timeout
	g = await fixture()
	g.s.f[0].u = 4
	await click(town(TARGET))
	check(g.job_at(TARGET).get("power", 0) == 3 and funds(g.s.f[0]) == before - funds(order.q),
		"Mouse still gives a quick order when militia could respond")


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
	if "--huge" in args:
		await button("solo")
		if not await launch_match("play_solo"):
			return finish()
	elif not await start_classic():
		return finish()
	if not app.paused:
		await key(KEY_SPACE)
	app.set_option("language", "en" if "--english" in args else "ru")
	if "--small" in args:
		app.set_option("text", 115)
	await frame()
	if "--huge" in args:
		check(app.game.map_data.scale == 9, "The opening uses the huge map")
		await selected_ground()
		return finish()
	await empty_front()
	await fixture()
	await selected_ground()
	await quick_orders()
	await capture_ground()
	await risky_expedition()
	await regular_clicks()
	await shortcuts()
	await from_army()
	await neutral_touch()
	await invalid_targets()
	await old_gestures()
	await lost_origin()
	finish()
