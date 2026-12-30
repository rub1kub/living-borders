extends "first_input.gd"
## godot --headless --path prototype --script ../tools/envoy_side_check.gd -- --silent
## For images use a windowed renderer and add --shots. All input is local to this process.
const T = preload("res://treaties.gd")
const World = preload("res://maps/world.gd")
var locale := "ru"
var shots := ""


func _button(id: String) -> Rect2:
	for item in app.buttons:
		if item[1] == id and app.hit(item[0].get_center()) == id:
			return item[0]
	return Rect2()


func _panel() -> Rect2:
	for item in app.buttons:
		var r: Rect2 = item[0]
		if item[1] == "block" and r.position.distance_to(Vector2(20, 86)) < 1:
			return r
	return Rect2()


func _layout(label: String):
	var b := _panel()
	if not check(b.has_area() and b.end.x < app.size.x * .47 and b.end.y <= app.size.y - 100
			and not b.intersects(app.ledger.bounds), label + " anchored below stock"):
		return
	var actions: Array[Rect2] = []
	var bad := []
	for item in app.buttons:
		var r: Rect2 = item[0]
		var id: String = item[1]
		if r.size == app.size:
			bad.append(id)
		if id in ["close", "war_back"] or id.begins_with("envoy_") or id.begins_with("talk") or (
				id.begins_with("treaty") or id.begins_with("declare_")):
			if not b.encloses(r) or app.hit(r.get_center()) != id or actions.any(func(a): return r.intersects(a)):
				bad.append(id)
			actions.append(r)
	check(not bad and not actions.is_empty(), label + " reachable and disjoint " + str(bad))
	for p in [Vector2(4, 4), Vector2(app.size.x - 4, 4), app.size - Vector2(4, 4),
			Vector2(4, app.size.y - 4), app.size * .5, Vector2(b.end.x + 4, b.get_center().y)]:
		if app.hit(p) != "":
			bad.append(p)
	check(not bad, label + " map corners and centre uncovered " + str(bad))


func _snap(label: String):
	if not shots:
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var name := "%s_%s_%d_%d.png" % [locale, label, app.options.ui, app.options.text]
	check(image.get_size() == root.size and image.save_png(shots.path_join(name)) == OK, name)


func _position(f: int) -> Vector2:
	var home: Vector2 = app.game.positions[app.game.capital(f)]
	app.sea.zoom = app.game.map_data.scale * 2.4
	app.sea.focus = home
	app.sea.change()
	return app.sea.screen(home)


# Deliver the two halves of each physical-pixel click to this test window
# together. Focus changes elsewhere on the desktop cannot split the gesture.
func _mouse(p: Vector2, which: MouseButton):
	var screen := root.get_final_transform()
	var pos: Vector2 = screen * app.get_global_transform_with_canvas() * p
	pos = screen.affine_inverse() * pos.round()
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	motion.global_position = pos
	root.push_input(motion, true)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = pos
		event.global_position = pos
		event.button_index = which
		event.pressed = down
		root.push_input(event, true)
	await frame()


func click(p: Vector2):
	await _mouse(p, MOUSE_BUTTON_LEFT)


func _right_click(f: int):
	var p := _position(f)
	await frame()
	await _mouse(p, MOUSE_BUTTON_RIGHT)
	check(app.popup == "country" and app.partner == f, "Inspect country %d on the map" % f)


func _match(world, clock: int):
	app.chosen_world = world
	app.reset()
	app.running = true
	app.close_menu()
	app.paused = true
	app.game.s.t = clock
	app.game.s.next = clock + app.game.INTERVAL
	app.game.s.beacon = false
	app.diplomacy.reset()
	app.notice = ""
	await frame()


func _settings(ui: int, text: int):
	app.options.ui = ui
	app.options.text = text
	app.options.language = locale
	app.apply_options()
	await frame()


func _classic():
	await _match(World.new(), 49)
	var g = app.game
	await _right_click(1)
	check(not _button("declare_1").has_area(), "No war during opening protection")
	check(app.diplomacy._relation(1).label == app.L.t("diplomacy.neutral"), "Neutral before declaration")
	await _snap("protected")
	g.s.t = 50
	await frame()
	_layout("Country")
	var b := _panel()
	await button("envoy_country_2")
	check(app.popup == "country" and app.partner == 2, "Compare without leaving details")
	await button("envoy_country_1")
	await key(KEY_D)
	check(app.popup == "diplomacy" and b == _panel(), "D preserves origin and size")
	await key(KEY_F6)
	check(app.hotkeys._focus == "close", "F6 starts inside the panel")
	await key(KEY_F6)
	await key(KEY_F7)
	check(app.popup == "country" and b == _panel(), "F7 follows country info")
	await button("talk1")
	await button("talk2")
	await button("talk1")
	check(app.partner == 1 and b == _panel(), "Quick contacts for four players")
	await key(KEY_2)
	check(app.diplomacy._tab == 1 and _button("treaty8").has_area(), "Trade shortcuts")
	await button("talk2")
	check(app.diplomacy._tab == 1, "Switching contacts preserves the market")
	await button("talk1")
	await key(KEY_3)
	check(_button("treaty13").has_area(), "Aid shortcut")
	await key(KEY_I)
	check(app.popup == "country" and b == _panel(), "I returns to the same panel")
	await button("talk1")
	await key(KEY_1)
	check(_button("treaty0").has_area() and _button("treaty12").has_area(), "Treaties shortcut")
	var original := _button("declare_1")
	await button("declare_1")
	check(app.war_prompt == 1 and not g.at_war(0, 1), "Declaration needs confirmation")
	check(not original.intersects(_button("declare_1")), "Double-click cannot declare from talks")
	_layout("Confirm")
	await button("war_back")
	check(app.war_prompt < 0 and not g.at_war(0, 1), "Cancellation preserves neutrality")
	await button("treaty0")
	check(_button("treaty5").has_area() and not g.peace(0, 1), "Pending peace")
	await button("envoy_inspect")
	await button("declare_1")
	await _snap("war_offer")
	await button("war_back")
	check(not g.s.offers.is_empty(), "Cancelling a declaration preserves an offer")
	await button("talk1")
	await button("treaty5")
	check(g.s.offers.is_empty(), "Withdraw")
	await _right_click(1)
	await button("declare_1")
	await button("declare_1")
	check(g.at_war(0, 1) and not _button("declare_1").has_area(), "Country declaration accepted")
	check(app.diplomacy._relation(1).label == app.L.t("envoy.war"), "War status in country details")
	await _snap("war")
	await button("talk1")
	check(app.diplomacy._relation(1).label == app.L.t("envoy.war"), "War visible during talks")
	await _snap("war_talks")
	check(g.act(1, g.TREATY, 0, T.PEACE), "Receive truce")
	await frame()
	await button("treaty4")
	check(not g.at_war(0, 1) and g.peace(0, 1), "Accept peace")
	await _right_click(1)
	check(not _button("declare_1").has_area(), "Truce protects partner")
	await button("talk1")
	await button("treaty6")
	check(g.act(1, g.TREATY, 0, T.ACCEPT), "Partner agrees to alliance")
	await frame()
	await button("envoy_break")
	await _snap("break")
	await button("envoy_keep")
	check(g.treaties.alliance(g, 0, 1), "Keep pact")
	await button("envoy_break")
	await button("treaty7")
	check(not g.treaties.alliance(g, 0, 1) and g.peace(0, 1), "End alliance with notice")


func _map_flow():
	await _match(World.new(), 50)
	await _right_click(1)
	var b := _panel()
	await button("talk1")
	await _right_click(2)
	check(_panel() == b, "Right-click changes country from an open diplomatic panel")
	await button("talk2")
	var p: Vector2 = app.size * Vector2(.72, .55)
	var zoom: float = app.sea.zoom
	await _mouse(p, MOUSE_BUTTON_WHEEL_UP)
	check(app.sea.zoom > zoom and _panel() == b, "Zoom outside the panel")
	zoom = app.sea.zoom
	await _mouse(b.get_center(), MOUSE_BUTTON_WHEEL_DOWN)
	check(app.sea.zoom == zoom, "Panel absorbs wheel input")
	var before: Vector2 = app.sea.focus
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_RIGHT
	down.position = p
	down.pressed = true
	root.push_input(down, true)
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(75, 45)
	motion.position = p + motion.relative
	motion.button_mask = MOUSE_BUTTON_MASK_RIGHT
	root.push_input(motion, true)
	var up = down.duplicate()
	up.position = motion.position
	up.pressed = false
	root.push_input(up, true)
	await frame()
	check(before != app.sea.focus and app.popup == "diplomacy" and _panel() == b, "Pan on exposed terrain")
	var city := _position(1)
	await frame()
	await click(city)
	check(app.popup == "" and app.selected == app.game.capital(1), "One map click selects the city")
	await key(KEY_ESCAPE)
	await _right_click(1)
	await click(app.size - Vector2(4, 4))
	check(app.popup == "" and app.page == "", "Far map corner receives the click")


func _teams():
	await _match(World.new(), 0)
	var g = app.game
	check(g.set_teams(g.TWO_TEAMS, 4), "Fixed teams")
	g.s.t = 50
	await _right_click(2)
	check(not _button("declare_2").has_area(), "No war against teammate")
	await button("talk2")
	check(not _button("treaty6").has_area() and not _button("envoy_break").has_area(), "Teams stay fixed")
	await key(KEY_2)
	check(_button("treaty8").has_area(), "Team trade remains available")
	await _right_click(1)
	g.s.beacon = true
	g.s.t = g.open_at
	g.s.next = g.s.t + g.INTERVAL
	await button("talk1")
	await key(KEY_1)
	check(not _button("treaty0").has_area() and _button("declare_1").has_area(), "Open Beacon allows war only on treaties tab")
	await button("close")
	check(app.page == "" and not app.popup, "Panel cross closes only the sheet")


func _crowded(world):
	await _match(world, 80)
	var g = app.game
	for f in range(1, g.seats):
		g.set_nick(f, "Широкие просторы" if locale == "ru" else "Western Frontier")
		g.s.relations[g.edge(0, f)] = [100, -100, 0, 15][f % 4]
	var rival = g.s.f[15]
	rival.era = 27
	rival.skills = [99, 50, 143]
	rival.cards[3] = 7
	rival.cards[6] = 5
	await _right_click(15)
	for pair in [[65, 90], [65, 115], [80, 100], [110, 90], [110, 115]]:
		await _settings(pair[0], pair[1])
		_layout("16 countries")
		var b := _panel()
		await _snap("country")
		await button("talk15")
		await key(KEY_1)
		_layout("Agreements")
		await _snap("treaties")
		await button("envoy_tab1")
		check(b == _panel() and _button("treaty11").has_area(), "Same frame in trade")
		_layout("Market")
		await _snap("trade")
		await button("envoy_tab2")
		_layout("Aid")
		if pair[0] == 110 and pair[1] == 115:
			await _snap("aid")
		await button("envoy_inspect")
		check(b == _panel(), "Inspect without a modal")
	await button("talk15")
	await key(KEY_1)
	var contacts: Array = app.diplomacy._contacts(g, app.me)
	var seen := {}
	for page in 4:
		for f in contacts:
			if _button("talk" + str(f)).has_area():
				seen[f] = true
		if page < 3:
			await key(KEY_BRACKETRIGHT)
	check(seen.size() == 14, "Every other partner reachable")
	await key(KEY_BRACKETLEFT)
	check(app.diplomacy._page == 2, "Previous contacts shortcut")
	await button("envoy_previous")
	await button("envoy_previous")
	var f: int = contacts.back()
	check(g.act(f, g.TREATY, 0, T.BUY_WOOD), "Off-page trade")
	g.s.f[0].w = 0
	await frame()
	await button("talk" + str(f))
	check(app.partner == f and not _button("treaty4").has_area(), "Shortfall blocks acceptance")
	_layout("Incoming")
	await _snap("incoming")
	g.s.f[0].w = 5
	await frame()
	await _snap("balance")
	await button("treaty4")
	check(g.s.f[0].w == 0, "Exchange executed once")


func _held_button(p: Vector2, pressed: bool):
	var e := InputEventMouseButton.new()
	e.position = app.get_global_transform_with_canvas() * p
	e.global_position = e.position
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	root.push_input(e, true)
	await frame()


func _last_truce():
	await _match(World.new(), 61)
	var g = app.game
	g.s.who[g.capital(2)] = 1
	for i in [1, 16]:
		g.s.who[i] = 0
	g.s.f[0].u = 8
	g.s.f[3].guard = false
	if not check(g.act(0, g.TREATY, 3, T.WAR) and g.act(0, g.ATTACK, 15), "A third capital is about to fall"):
		return
	var end: int = g.job_at(15).end
	while g.s.t < end - 3:
		g.tick([])
	await _right_click(1)
	await button("talk1")
	await _snap("tribute_limits")
	await button("treaty12")
	await _snap("tribute_wait")
	var gold: int = g.s.f[0].gold
	check(g.act(1, g.TREATY, 0, T.ACCEPT), "Sign the paid truce")
	while g.s.t < end - 1:
		g.tick([])
	await frame()
	check(g.peace(0, 1) and g.s.f[0].gold == gold - 4 and _button("treaty6").has_area(),
		"Treaty is in effect before the transition")
	var p := _button("treaty6").get_center()
	await _held_button(p, true)
	check(app.pressed_id == "treaty6", "Hold the alliance proposal while the battle ends")
	g.tick([])
	await frame()
	await _held_button(p, false)
	check(app.diplomacy._relation(1).label == app.L.t("diplomacy.neutral") and _button("declare_1").has_area()
			and not g.s.offers and not g.s.wars.has(g.edge(0, 1)) and app.war_prompt < 0 and g.s.f[0].gold == gold - 4,
		"Neutral status immediately replaces the countdown without executing the held button")
	check(g.s.log[0][1] == "event.duel_peace" and g.event_text(g.s.log[0]) != "event.duel_peace",
		"A real break is explained in the local language")
	await _snap("tribute_duel")


func _beacon_deadline():
	await _match(World.new(), 61)
	var g = app.game
	g.s.beacon = true
	g.s.t = g.open_at - 3
	g.s.next = g.open_at + 30
	# The standard opening coincides with a regular income tick.
	var gold: int = g.Economy.collect(g, 0, true).after.z
	check(g.act(1, g.TREATY, 0, T.TRIBUTE), "Late tribute offered")
	await _right_click(1)
	await button("talk1")
	var offer: Array = g.s.offers[g.edge(0, 1)]
	check(app.diplomacy._remaining(g, offer) == 3 and app.diplomacy._terms(g, T.TRIBUTE, true)
			== app.L.t("envoy.receive") % 3, "Both clocks stop at the Beacon")
	await _snap("tribute_beacon")
	var p := _button("treaty4").get_center()
	await _held_button(p, true)
	check(app.pressed_id == "treaty4", "Hold a reply")
	for tick in 3:
		g.tick([])
	await frame()
	await _held_button(p, false)
	check(not g.peace(0, 1) and not g.s.offers and not g.s.wars and g.s.f[0].gold == gold
			and not _button("treaty4").has_area() and app.war_prompt < 0, "No stale payment or war at Beacon opening")


func _duel():
	await _match(World.new(2), 50)
	await _right_click(1)
	_layout("Duel")
	check(not _button("talk1").has_area() and _button("declare_1").has_area(), "Duel allows war only")
	await _snap("duel")
	var original := _button("declare_1")
	await button("declare_1")
	check(not original.intersects(_button("declare_1")), "Double-click cannot declare in duel")
	await _snap("confirm")
	await button("declare_1")
	check(app.game.at_war(0, 1) and not app.game.s.offers, "Confirmed duel")
	await key(KEY_ESCAPE)
	check(app.popup == "" and app.page == "", "Esc returns to map")


func run():
	var args := OS.get_cmdline_user_args()
	if "--silent" not in args:
		printerr("Use -- --silent for offline UI checks")
		quit(1)
		return
	var clean := OS.get_environment("TIDE_QA_USER").replace("\\", "/")
	if not clean or not ProjectSettings.globalize_path("user://").replace("\\", "/").begins_with(clean + "/"):
		if not isolate_profile():
			quit(1)
			return
	if "--shots" in args and DisplayServer.get_name() != "headless":
		shots = OS.get_environment("TEMP").path_join("shots")
		DirAccess.make_dir_recursive_absolute(shots)
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(960, 540)
	await frame()
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	await frame()
	var large := World.new()
	if not check(large.configure("random", 12071, "QA", World.make_tiles("random", 12071, 55), [], 6, 16),
			"16-seat world"):
		return finish()
	for language in ["ru", "en"]:
		locale = language
		await _settings(80, 100)
		await _classic()
		await _map_flow()
		await _teams()
		await _last_truce()
		await _beacon_deadline()
		await _crowded(large)
		await _duel()
	finish()
