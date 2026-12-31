extends "first_input.gd"
## godot --headless --fixed-fps 30 --path prototype --script ../tools/defence_input.gd -- --silent
## Prepare deterministic opponents in the bay. Only player input can mobilize our militia.
const Game = preload("res://game.gd")


# Simulate the gap between sending a command and seeing the host's snapshot.
# Never start a transport or connect the test profile to a room.
class DelayedGuest extends "res://net.gd":
	var orders := []

	func play(kind: int, i: int, opt: int = 0, terms := PackedInt64Array()) -> bool:
		orders.append([kind, i, opt, terms])
		return true


func shield() -> Vector2:
	var r: Rect2 = app.ledger.bounds
	return Vector2(r.end.x - (r.size.x - 53.) / 8., r.get_center().y)


func fixture(wars := true):
	var g = Game.new(143, app.chosen_world)
	g.s.beacon = false
	g.s.t = 34
	g.s.next = 120
	g.timers.fill(10000)
	for p in g.s.f:
		p.g = 40
		p.w = 40
	# The northern nation can attack the capital over land from 3.
	# The southern nation can cross the channel from 16 and 19.
	for order in [[0, 1], [0, 2], [0, 4], [1, 7], [1, 8], [3, 16], [3, 19]]:
		if not g.act(order[0], Game.SETTLE, order[1]):
			check(false, "Failed to prepare settlement %d" % order[1])
	for tick in 12:
		g.tick([])
	if not g.act(1, Game.SETTLE, 3):
		check(false, "Failed to establish northern landing")
	for tick in 15:
		g.tick([])
	for f in g.seats:
		g.s.f[f].u = g.cap(f)
	g.s.f[0].u = 6
	if wars:
		for f in range(1, g.seats):
			if not g.act(0, Game.TREATY, f, g.treaties.WAR):
				check(false, "Failed to declare war on %d" % f)
	# Manual call-ups are the baseline. The automated cases enable it in the UI.
	g.act(0, Game.GUARD, 0, 0)
	app.game = g
	await frame()
	check(g.s.jobs.is_empty() and g.connected(0).size() == 4, "Four linked towns ready")
	return g


func advance(g, end: int):
	while g.s.t < end and g.s.winner < 0:
		g.tick([])
	await frame()


func visible_button(id: String) -> bool:
	for b in app.buttons:
		if b[1] == id and app.hit(b[0].get_center()) == id:
			return true
	return false


func touch_warning(id: String):
	for b in app.buttons:
		if b[1] != id or b[0].position.y > 80:
			continue
		var p: Vector2 = b[0].get_center()
		if app.hit(p) != id:
			continue
		for down in [true, false]:
			var event := InputEventScreenTouch.new()
			event.position = root.get_final_transform() * app.get_global_transform_with_canvas() * p
			event.index = 0
			event.pressed = down
			Input.parse_input_event(event)
			await frame()
		return
	check(false, "Unreachable warning " + id)


func rows() -> Array:
	var result := []
	for b in app.buttons:
		if b[1].begins_with("alert") and b[0].position.y > 80 and b[0].size.x > 400 and app.hit(b[0].get_center()) == b[1]:
			result.append(b)
	return result


func guard_on():
	await click(shield())
	if not check(
		app.popup == "army" and visible_button("guard"), "Militia standing order available"
	):
		return
	await button("guard")
	check(app.game.s.f[0].guard and app.popup == "army", "Player enabled automatic militia")
	await button("close")


func live_rally():
	var g = await fixture()
	if not check(not app.paused and g.act(3, Game.ATTACK, 1), "Incoming attack in live play"):
		return
	var battle = g.job_at(1)
	var before: int = g.s.f[0].u
	var defence: int = g.defence(1)
	await frame()
	check(
		visible_button("alert1") and visible_button("rally1") and g.s.t < battle.clash,
		"Early warning and one-click militia visible before the crossing"
	)
	await wait_until(battle.start + 1)
	check(not app.paused and g.s.t < battle.clash, "The warning did not pause play")
	await button("rally1")
	check(
		battle.get("militia", false) and g.s.f[0].u == before - 2 and g.defence(1) == defence + 2,
		"HUD call-up spends two squads and adds two defence"
	)
	await key(KEY_SPACE)
	check(app.paused and not visible_button("rally1"), "Only an explicit pause stops play")
	await button("alert1")
	check(app.selected == 1 and not visible_button("defend"), "A second call-up is unavailable")
	check(g.s.f[0].u == before - 2, "Reopening the alert did not spend more troops")
	await advance(g, battle.end)
	check(g.s.who[1] == 0 and not g.job_at(1) and not app.danger(), "Garrison held the town")
	await key(KEY_ESCAPE)


func order_shortcuts():
	var g = await fixture()
	var keys = app.hotkeys
	var p: Dictionary = g.s.f[0]
	var home: int = g.capital(0)
	var guards: int = g.defence(home)
	var reserve: int = p.u
	if not check(g.act(3, Game.ATTACK, 1, 1), "Attack can be stopped by militia or town guards"):
		return
	await frame()
	await button("alert1")
	if not check(visible_button("dispatch1") and visible_button("defend"), "Town offers both sources"):
		return
	for b in app.buttons:
		if b[1] == "dispatch1":
			app.pointer = b[0].get_center()
	check(keys._hint_id(app, "dispatch1") == "" and keys._hint_id(app, "defend") == "defend",
		"Only the button using reserves advertises R when both orders are available")
	for b in app.buttons:
		if b[1] == "defend":
			app.pointer = b[0].get_center()
	var hint: Rect2 = keys._hint_box(app, "defend", Vector2(80, 38))
	check(hint.has_area() and hint.end.y <= app.inspector.top(app), "R does not cover the donor town or travel time")
	app.pointer = Vector2.ZERO
	await key(KEY_R)
	check(p.u == reserve - 2 and g.defence(home) == guards and g.job_at(1).get("militia", false)
		and not g.job_at(1).has("relief"), "Keyboard militia spends only the two reserve squads")
	if app.selected >= 0:
		await key(KEY_ESCAPE)
	g = await fixture()
	p = g.s.f[0]
	p.u = 0
	if not check(g.act(3, Game.ATTACK, 1, 1), "Same attack without spare squads"):
		return
	await frame()
	await button("alert1")
	check(keys.assign("defend", KEY_F9), "Rebind the defence order in the test profile")
	check(visible_button("dispatch1") and not visible_button("defend")
		and keys._hint_id(app, "dispatch1") == "defend", "A lone dispatch receives the defence shortcut")
	app.pointer = Vector2.ZERO
	await key(KEY_R)
	check(not g.job_at(1).has("relief"), "The unbound key sends no troops")
	await key(KEY_F9)
	check(g.job_at(1).has("relief") and g.defence(home) == guards - 2 and p.u == 0,
		"The rebound key borrows only the advertised town's guards")
	check(keys.assign("defend", KEY_R), "Restore the original shortcut")
	if app.selected >= 0:
		await key(KEY_ESCAPE)
	check(g.act(1, Game.ATTACK, 2), "Another town takes priority in the warning")
	await frame()
	await button("army")
	var other := 1 if app.combat.current == 2 else 2
	for row in rows():
		if row[1] == "alert" + str(other):
			app.pointer = row[0].get_center()
	if check(app.hit(app.pointer) == "alert" + str(other), "Hover a different battle in the army list"):
		await key(KEY_J)
		check(app.selected == other and not app.popup and p.u == 0 and g.defence(home) == guards - 2,
			"J follows that row without sending a second order")
	await key(KEY_ESCAPE)


func repeated_warning():
	var g = await fixture()
	if not check(g.act(3, Game.ATTACK, 1) and g.act(1, Game.ATTACK, 2), "Two simultaneous calls for militia"):
		return
	await frame()
	var first: int = app.combat.current
	var other: int = app.combat.next
	var point := Vector2.INF
	for b in app.buttons:
		if b[1] == "rally" + str(first):
			point = b[0].get_center()
	if not check(point.is_finite(), "First warning offers a direct call"):
		return
	await click(point)
	check(g.s.f[0].u == 4 and g.job_at(first).get("militia", false) and app.hit(point) == "rally" + str(other),
		"The other town now occupies the same button")
	await _finger(0, point + Vector2(2, 1), true)
	await _finger(0, point + Vector2(2, 1), false)
	check(g.s.f[0].u == 4 and not g.job_at(other).get("militia", false),
		"A quick repeat cannot call up the other town's militia")
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = KEY_R
		e.physical_keycode = KEY_R
		e.shift_pressed = true
		e.pressed = down
		Input.parse_input_event(e)
		await frame()
	check(g.s.f[0].u == 2 and g.job_at(other).get("militia", false), "Shift+R still answers the next warning")
	await create_timer(.55).timeout


func delayed_warning():
	var g = await fixture()
	g.s.f[0].u = 0
	if not check(g.act(3, Game.ATTACK, 1) and g.act(1, Game.ATTACK, 2), "Two simultaneous requests for guards"):
		return
	var link = app.net
	var guest := DelayedGuest.new()
	guest.app = app
	guest.mode = guest.CLIENT
	guest.comms = link.comms
	guest.voice = link.voice
	app.net = guest
	await frame()
	var first: int = app.combat.current
	var other: int = app.combat.next
	var point := Vector2.INF
	for b in app.buttons:
		if b[1] == "relief" + str(first):
			point = b[0].get_center()
	if check(point.is_finite(), "Guest sees the guards offered by the host"):
		await _finger(0, point, true)
		await _finger(0, point, false)
		await create_timer(.42).timeout
		check(app.hit(point) == "block" and not g.job_at(first).has("relief"), "The old snapshot cannot offer the same order again")
		await _finger(0, point, true)
		await _finger(0, point, false)
		if check(guest.orders.size() == 1, "Only one order before the delayed reply"):
			var order: Array = guest.orders[0]
			check(g.act(0, order[0], order[1], order[2], order[3]), "Host accepts the displayed support")
			await frame()
			check(app.hit(point) == "relief" + str(other), "A different town needs support after the reply")
			await _finger(0, point, true)
			await _finger(0, point, false)
			check(guest.orders.size() == 1, "A repeat at the moment of the delayed switch is ignored")
			await touch_warning("alert" + str(other))
			await touch_warning("relief" + str(other))
			check(guest.orders.size() == 2 and guest.orders[1][1] == other, "Inspecting the other town allows its own order")
	app.net = link
	guest.free()
	await create_timer(.55).timeout
	if app.selected >= 0:
		await key(KEY_ESCAPE)
	await button("normal")


func partial_help():
	var g = Game.new(143, app.chosen_world)
	g.s.beacon = false
	g.s.t = 34
	g.s.next = 120
	for order in [[0, 4], [3, 16], [3, 19]]:
		if not check(g.act(order[0], Game.SETTLE, order[1]), "Set up the two-town defence"):
			return
	for tick in 27:
		g.tick([])
	g.s.f[0].u = 0
	g.s.f[0].w = Game.Works.COST[Game.Works.FORT]
	g.s.f[3].u = g.cap(3)
	app.game = g
	if not check(g.act(3, Game.TREATY, 0, g.treaties.WAR) and g.act(3, Game.ATTACK, 4, 2),
			"A reinforced march on our only village"):
		return
	await frame()
	var j: Dictionary = g.job_at(4)
	var plan := Game.Relief.offer(g, 0, 4)
	var state: Dictionary = g.forecast(4, j.power, j.end)
	check(visible_button("relief4") and plan.strength == 2 and state.gap == 3
		and app.combat._support_label(false, state.gap, plan.strength) == app.L.t("war.partial") % [2, 3],
		"The warning compares available guards with the full shortfall")
	await capture_frame("partial_help")
	await button("relief4")
	state = g.forecast(4, j.power, j.end)
	check(g.defence(0) == 3 and state.gap == 1 and Game.Relief.in_transit(j, g.s.t) == 3
		and app.combat._status(j, g.s.t, state, false) == app.L.t("war.lacking") % 1,
		"While guards travel, the warning shows the remaining deficit")
	await button("alert4")
	await button("reinforce")
	await button("plan_ok")
	await advance(g, j.end)
	var report: Dictionary = g.s.f[0].reports[0]
	check(g.s.who[4] == 0 and report.defence == 6 and report.relief == 2 and g.defence(0) == 7,
		"Guards save the village 6 to 5, then return to the capital under the same fort")
	if app.selected >= 0:
		await key(KEY_ESCAPE)
	await button("normal")


func simultaneous():
	var g = await fixture()
	check(g.act(3, Game.ATTACK, 1), "First strike across the strait")
	await frame()
	await key(KEY_F2)
	check(app.hidden_hud, "HUD hidden before the second wave")
	check(
		g.act(3, Game.ATTACK, 4) and g.act(1, Game.ATTACK, 2) and g.act(1, Game.ATTACK, 0),
		"Four simultaneous threats from two nations"
	)
	await frame()
	check(
		not app.hidden_hud and app.last_attack == 0 and visible_button("rally0"),
		"Capital warning supersedes another warning on the same tick"
	)
	if app.hidden_hud:
		await key(KEY_F2)
	check(
		app.hit(Vector2(57, 52)) == "home" and app.hit(shield()) == "army",
		"Shield is separate from home"
	)
	await capture_frame("four_alerts")
	var before_cycle: int = g.s.f[0].u
	var cursor_site: int = app.combat.next
	if check(cursor_site > 0 and visible_button("front_next" + str(cursor_site)), "Cycle is visible only for several battles"):
		for b in app.buttons:
			if b[1] == "alert" + str(cursor_site):
				app.pointer = b[0].get_center()
		await key(KEY_J)
		check(app.selected == 0 and app.combat.current == 0, "J follows the urgent warning even over another marker")
		var visited := [0]
		for n in 3:
			var wanted: int = app.combat.next
			if n == 1:
				await touch_warning("front_next" + str(wanted))
			else:
				await key(KEY_J)
			check(app.selected == wanted and app.combat.current == wanted, "Cycle visits the matching town with one action")
			visited.append(app.selected)
		visited.sort()
		check(visited == [0, 1, 2, 4] and g.s.f[0].u == before_cycle and app.combat.next == 0,
			"Visiting a front neither issues orders nor skips towns")
		await key(KEY_ESCAPE)
		await create_timer(.55).timeout
	var focus = app.sea.focus
	await click(shield())
	var first := rows()
	if not check(
		app.popup == "army" and app.selected == -1 and app.sea.focus == focus and first.size() == 3,
		"Shield opens three battle rows without moving the camera"
	):
		return
	check(first[0][1] == "alert0", "Capital ranks first despite a longer march")
	await button("army_next")
	var second := rows()
	check(second.size() == 1 and app.army.page == 1, "Fourth battle on next page")
	var ids := []
	for b in first + second:
		ids.append(b[1])
	ids.sort()
	check(ids == ["alert0", "alert1", "alert2", "alert4"], "Every threatened town appears once")
	await button("army_prev")
	await click(first[0][0].get_center())
	check(
		app.popup == "" and app.selected == 0 and visible_button("defend"),
		"Row opens capital defence"
	)
	var battle = g.job_at(0)
	var before: int = g.s.f[0].u
	await button("defend")
	check(battle.get("militia", false) and g.s.f[0].u == before - 2, "Inspector calls militia once")
	await advance(g, battle.end)
	check(g.alive(0) and g.s.who[0] == 0 and app.page == "", "Manual defence saved the capital")


func overlay_rally():
	var g = await fixture()
	check(g.act(3, Game.ATTACK, 1), "Attack during army review")
	await frame()
	await capture_frame("army_before_alert")
	check(app.hit(shield()) == "army", "The reserve remains clickable during the warning")
	await click(shield())
	await capture_frame("army_during_alert")
	check(app.popup == "army" and visible_button("rally1"), "Top warning above the army window")
	await button("rally1")
	check(
		app.popup == "army" and g.job_at(1).get("militia", false) and g.s.f[0].u == 4,
		"Rally above the army window spends once and keeps the list open"
	)
	if app.popup == "army":
		await button("close")
	g = await fixture()
	await button("normal")
	for i in 5:
		await button("plus")
	var site: Vector2 = g.positions[2]
	check(
		not Rect2(Vector2.ZERO, app.size).has_point(app.sea.screen(site)), "Town starts off screen"
	)
	# Exercise live host menus without connecting a second peer or binding a port.
	app.net.mode = app.net.HOST
	app.net._active = true
	await button("menu")
	check(app.page == "pause" and not app.paused, "Host menu leaves the simulation running")
	check(g.act(1, Game.ATTACK, 2), "Attack while in the live menu")
	await frame()
	check(visible_button("rally2") and visible_button("alert2"), "Host menu exposes the warning")
	await button("settings")
	check(app.page == "settings" and visible_button("rally2"), "Warning stays above settings")
	var battle = g.job_at(2)
	await wait_until(battle.start + 1)
	await touch_warning("rally2")
	check(
		(
			app.page == "settings"
			and battle.get("militia", false)
			and g.s.f[0].u == 4
			and not visible_button("rally2")
		),
		"Touch rally keeps settings open and charges exactly once"
	)
	await touch_warning("alert2")
	check(
		app.page == "" and app.popup == "" and app.selected == 2 and not app.paused,
		"Touch warning closes the menu and selects the threatened town"
	)
	# The bay's north edge limits panning, so the town cannot sit at the exact centre.
	var centre := Rect2(app.size * .25, app.size * .5)
	check(centre.has_point(app.sea.screen(site)), "Camera brings the town into the central view")
	app.net._active = false
	app.net.mode = app.net.SOLO
	if app.page != "":
		await key(KEY_ESCAPE)
	if app.page == "pause":
		await key(KEY_ESCAPE)
	if app.selected >= 0:
		await key(KEY_ESCAPE)
	if not app.paused:
		await key(KEY_SPACE)
	# Let the touch-to-mouse filter expire before the next mouse scenario.
	await create_timer(.55).timeout


func border(g, target: int, owner: int):
	var grid = g.frontier.grid
	var district: PackedInt32Array = grid.disc(g.positions[target], 21.)
	var correct := 0
	for idx in district:
		correct += int(g.s.land[idx] == owner + 1)
	check(
		district.size() > 75 and correct == district.size(),
		"Town %d and its %d district cells belong to nation %d" % [target, correct, owner]
	)
	var view = app.sea.frontier
	check(view._revision == g.s.land_rev, "Frontier renderer consumed the ownership revision")
	if DisplayServer.get_name() != "headless":
		var pixels: PackedByteArray = view._holdings.get_image().get_data()
		var colors: PackedColorArray = view.material.get_shader_parameter("inks")
		check(
			pixels == g.s.land and colors[owner] == app.C[owner], "Territory texture and ink match"
		)


func rally_towns():
	var g = await fixture()
	g.s.f[0].u = 0
	var home: int = g.capital(0)
	var old: int = g.defence(home)
	var local: int = g.defence(1)
	if not check(g.act(3, Game.ATTACK, 1, 1), "Reinforced column enters from the south"):
		return
	var job: Dictionary = g.job_at(1)
	await frame()
	if not check(visible_button("relief1"), "With no reserve, call on neighbouring towns"):
		return
	await button("alert1")
	check(app.selected == 1 and visible_button("dispatch1"), "Town names the donors and exposes the same order")
	await capture_frame("city_support")
	var plan := Game.Relief.offer(g, 0, 1)
	var last_second: Dictionary = job.duplicate()
	last_second.end = g.s.t + 1
	if check(app.combat._unavailable(g, 0, last_second) == app.L.t("war.too_late"),
			"An open road is not enough when no time remains"):
		last_second.relief = []
		check(app.combat._unavailable(g, 0, last_second) == app.L.t("war.blocked"),
			"Losing the path in transit explains the missing guards")
	if not check(plan and plan.strength == 2 and plan.troops[0].source == home, "Nearest relief can turn the battle"):
		return
	var edited: PackedInt64Array = plan.terms.duplicate()
	edited[-3] += 1
	check(not g.act(0, Game.RELIEF, 1, 0, edited) and not g.act(2, Game.RELIEF, 1, 0, plan.terms), "Refuse a different road or country")
	await touch_warning("relief1")
	if not check(job.has("relief"), "Touch the alert to dispatch real guards"):
		return
	check(g.defence(home) == old - 2 and g.defence(1) == local, "Travelling troops can't defend two towns")
	check(not g.act(0, Game.RELIEF, 1, 0, plan.terms), "Do not double spend the garrison")
	await capture_frame("support_march")
	var due: int = job.relief[0].arrival
	var waves := {"relief": [{"arrival": 18}, {"arrival": 11}], "counter": {"arrival": 15}}
	check(app.combat.journey_label(waves, 10) == app.L.t("war.help_due") % 1
		and app.combat.journey_label(waves, 11) == app.L.t("war.extra_due") % 4
		and app.combat.journey_label(waves, 15) == app.L.t("war.help_due") % 3
		and not app.combat.journey_label(waves, 18), "Clock follows each next arrival in order")
	check(app.army.deployed(g, 0, app.army._fronts(g, 0)) == 0, "Borrowed guards do not spend our marching squads")
	await advance(g, due - 1)
	check(g.defence(1) == local and not g.forecast(1, job.power, job.end).wins, "Committed guards arrive in the forecast only")
	await advance(g, due)
	check(g.defence(1) == local + 2, "Guards enter the threatened town")
	await advance(g, job.end)
	check(g.s.who[1] == 0 and g.defence(home) == old and g.s.f[0].reports[0].relief == 2, "Help saved the town and went home")
	check(not g.act(0, Game.RELIEF, 1, 0, plan.terms), "Ignore support for an expired raid")
	# Let the touch-to-mouse suppression window expire before switching devices.
	await create_timer(.55).timeout
	g = await fixture()
	if not check(g.act(1, Game.ATTACK, 2) and g.act(0, Game.MILITIA, 2), "Local militia reverses the initial odds"):
		return
	job = g.job_at(2)
	var more := Game.Relief.offer(g, 1, 2)
	if not check(not more.is_empty() and g.act(1, Game.RELIEF, 2, 0, more.terms), "Attacker can commit a reserve once"):
		return
	check(not g.act(1, Game.RELIEF, 2, 0, more.terms), "No second offensive wave")
	await frame()
	await button("alert2")
	if not check(visible_button("dispatch2"), "The defender can respond from the town"):
		return
	await button("dispatch2")
	await advance(g, job.end)
	check(g.s.who[2] == 0 and g.s.f[0].reports[0].counter == 2, "A second wave can be stopped by nearby guards")
	var record: Dictionary = g.s.f[0].reports[0]
	var digits := "%d→%d" % [record.power - record.counter, record.power]
	check(app.combat.reason(app, record).contains(digits), "Report shows both attacking waves in the final score")
	app.selected = -1


func guided_front():
	var g = await fixture()
	var stock := funds(g.s.f[0])
	# Make an enemy town behind the ordinary landing. Neither our road
	# nor an unrelated front against another country should be offered.
	var goal := 5
	g.adj = g.adj.duplicate(true)
	for road in g.adj:
		road.erase(goal)
	g.adj[goal] = [3]
	g.adj[3].append(goal)
	g._networks.clear()
	app.look_at_site(goal)
	await frame()
	if check(visible_button("bridgehead") and not visible_button("confirm"), "A blocked rear town offers its reachable front"):
		await capture_frame("show_front")
		await key(KEY_Z)
		check(app.selected == 3 and g.route(0, app.selected) >= 0 and g.s.jobs.is_empty()
			and stock == funds(g.s.f[0]), "Z only shows the reachable town without issuing a march")
	await key(KEY_ESCAPE)


func rescue_attack():
	var g = await fixture()
	var site := 3
	if not check(g.act(0, Game.ATTACK, site), "The ordinary march can be contested"):
		return
	await frame()
	check(not visible_button("relief3"), "No prompt for a winning march")
	if not check(g.act(1, Game.MILITIA, site), "Opponent holds with militia"):
		return
	await frame()
	if not check(visible_button("relief3") and app.combat.next < 0, "Attacker has a single warning after a reversal"):
		return
	await capture_frame("answer_attack")
	var stock: int = g.s.f[0].u
	await button("relief3")
	var job: Dictionary = g.job_at(site)
	check(job.has("counter") and g.s.f[0].u == stock - 2 and not visible_button("relief3"),
		"Answer the reversal directly from the alert, only once")
	var total: int = job.units + 2
	var due: int = job.counter.arrival
	var army = app.army
	await click(shield())
	check(app.popup == "army" and army.deployed(g, 0, army._fronts(g, 0)) == total
		and app.combat.journey_label(job, g.s.t) == app.L.t("war.extra_due") % 4,
		"Count paid support from the moment it leaves the reserve")
	await capture_frame("army_waves")
	await button("close")
	app.look_at_site(site)
	await frame()
	if app.selected == site:
		await capture_frame("attack_pending")
		await key(KEY_ESCAPE)
	await advance(g, due)
	check(army.deployed(g, 0, army._fronts(g, 0)) == total and job.units == total
		and not app.combat.journey_label(job, g.s.t), "Joining does not count the same squads twice")
	await advance(g, job.end)
	check(army.deployed(g, 0, army._fronts(g, 0)) == 0, "Completed march leaves the deployed count")
	check(g.s.who[site] == 0 and g.s.f[0].reports[0].counter == 2, "The second wave actually affected the outcome")


func district_defence(automatic: bool):
	var g = await fixture()
	if automatic:
		await guard_on()
	var p = g.s.f[0]
	check(p.guard == automatic and p.u == 6, "Standing order alone costs nothing")
	border(g, 2, 0)
	if not check(g.act(1, Game.ATTACK, 2), "Same attack against the eastern town"):
		return
	var battle = g.job_at(2)
	await advance(g, battle.start + 1)
	check(p.u == 6 and not battle.get("militia", false), "No instant reaction on the first tick")
	await advance(g, battle.start + 2)
	check(
		battle.get("militia", false) == automatic and p.u == (4 if automatic else 6),
		"Automatic defence follows the player's order"
	)
	await advance(g, battle.clash)
	check(
		g.s.who[2] == 0 and g.job_at(2) == battle, "Ownership stays with defender until combat ends"
	)
	await advance(g, battle.end)
	var owner := 0 if automatic else 1
	check(g.s.who[2] == owner and g.s.who[4] == 0, "Only the contested town can change hands")
	border(g, 2, owner)
	border(g, 4, 0)
	check(p.u == (5 if automatic else 7), "Only one call-up, including one regular recruit")


func reserves():
	var g = await fixture()
	await guard_on()
	g.s.f[0].u = 2
	# A forest card now suffices to hold town 1. The enemy's crossing
	# bonus at town 4 is too high for militia to make a difference.
	check(g.act(3, Game.ATTACK, 1), "Incoming attack on forest town")
	g.s.f[0].cards[5] = 1
	g.s.f[3].cards[2] = 7
	check(g.act(3, Game.ATTACK, 4), "Second army has an overwhelming bonus")
	await advance(g, g.s.t + 3)
	check(
		(
			g.job_at(1).power <= g.defence(1)
			and g.job_at(4).power > g.defence(4) + 2
			and g.s.f[0].u == 2
		),
		"No spending on guaranteed wins or unwinnable battles"
	)
	check(
		g.act(1, Game.ATTACK, 2) and g.act(1, Game.ATTACK, 0),
		"Two close battles compete for reserves"
	)
	await advance(g, g.s.t + 2)
	check(
		(
			g.job_at(0).get("militia", false)
			and not g.job_at(2).get("militia", false)
			and g.s.f[0].u == 0
		),
		"Last two squads defend the capital first"
	)


func funds(p) -> Vector3i:
	return Vector3i(p.g, p.w, p.u)


func declaration():
	var g = Game.new(143, app.chosen_world)
	g.s.t = 49
	app.game = g
	app.look_at_site(g.capital(1))
	await frame()
	check(not visible_button("declare_1") and not visible_button("confirm"),
		"Opening peace blocks war and march")
	g.s.beacon = true
	g.s.t = g.open_at - 12
	g.s.next = g.open_at + 30
	check(g.act(0, Game.SETTLE, 3), "Settle beside the empty Beacon")
	await advance(g, g.open_at)
	app.look_at_site(Game.BEACON)
	await frame()
	check(visible_button("confirm") and not app.combat.shown.is_empty() and g.s.wars.is_empty(),
		"Unowned Beacon can be claimed without starting a war")
	g = await fixture(false)
	var p = g.s.f[0]
	var initial := funds(p)
	var treaty: int = g.edge(0, 1)
	app.look_at_site(5)
	await frame()
	check(not visible_button("bridgehead") and visible_button("declare_1")
			and visible_button("talk1") and not visible_button("confirm") and app.combat.shown.is_empty(),
		"Neutral capital offers diplomacy and a separate declaration without founding a town")
	app.look_at_site(3)
	await frame()
	check(not visible_button("bridgehead") and not visible_button("confirm")
			and not visible_button("march_less") and not g.act(0, Game.ATTACK, 3),
		"Neutral towns never quote a march")
	g.s.truce[treaty] = g.s.t + 10
	await frame()
	check(not visible_button("declare_1") and visible_button("talk1") and not visible_button("confirm"),
		"Truce blocks declaration but keeps talks available")
	g.s.truce.erase(treaty)
	g.s.alliances[treaty] = [0, 1, g.s.t + 50]
	await frame()
	check(not visible_button("declare_1") and not visible_button("confirm") and visible_button("talk1"),
		"Alliance also blocks aggression")
	g.s.alliances.erase(treaty)
	await frame()
	var first := Vector2.INF
	for b in app.buttons:
		if b[1] == "declare_1":
			first = b[0].get_center()
	if not check(first.is_finite(), "First declaration step reachable"):
		return
	await click(first)
	check(app.war_prompt == 1 and visible_button("war_back") and app.hit(first) == "war_back"
			and not g.at_war(0, 1) and funds(p) == initial,
		"Double tap cannot declare war")
	await click(first)
	check(app.war_prompt == -1 and not g.at_war(0, 1), "Cancellation keeps neutrality")
	await button("close")
	await button("normal")
	await drag_path(PackedVector2Array([app.sea.screen(g.positions[2]), app.sea.screen(g.positions[3])]))
	check(app.selected == 3 and app.march_origin == 2 and visible_button("declare_1")
			and not app.sketching and not app.quote and funds(p) == initial,
		"Dragging into a neutral town selects a staging town without attacking or buying land")
	await button("declare_1")
	await button("declare_1")
	check(g.at_war(0, 1) and app.war_prompt == -1 and visible_button("confirm")
			and not visible_button("declare_1") and not g.job_at(3) and funds(p) == initial,
		"Confirmed declaration does not spend troops or send an expedition")
	var planned = g.rate(0, 3, Game.ATTACK, app.assault_extra, 2)
	check(g.route(0, 3) != 2 and app.combat.shown == g.march_terms(3, planned),
		"Declaration keeps the selected origin instead of another adjacent town")
	await button("confirm")
	check(g.job_at(3).get("a", -1) == 2, "Expedition starts at the selected town")


func _finger(index: int, p: Vector2, down: bool):
	var e := InputEventScreenTouch.new()
	e.position = root.get_final_transform() * app.get_global_transform_with_canvas() * p
	e.index = index
	e.pressed = down
	Input.parse_input_event(e)
	await frame()


func drawing_and_marching():
	await button("normal")
	app.close_panel()
	var g = await fixture(false)
	var p = g.s.f[0]
	var initial := funds(p)
	var ward: Vector2 = g.positions[3]
	var ring := PackedVector2Array()
	for delta in [Vector2(-10,-10), Vector2(10,-10), Vector2(10,10), Vector2(-10,10), Vector2(-10,-10)]:
		ring.append(app.sea.screen(ward + delta))
	await drag_path(ring)
	check(visible_button("claim_city") and not visible_button("claim_ok") and not app.quote.cells
		and app.quote.town == 3 and not app.net.play_claim(app.line_points), "A foreign plot suggests its town without claiming it")
	await capture_frame("blocked_plot")
	await button("claim_city")
	check(app.selected == 3 and visible_button("declare_1") and not g.s.wars and funds(p) == initial,
		"Following the suggestion spends nothing and starts no war")
	await button("close")
	check(g.act(1, Game.TREATY, 0, g.treaties.WAR), "Opponent declares a war")
	app.observe()
	var expiry: float = app._war_until
	check(expiry > app.time and app._war_message.contains(g.country(1)), "War notice names the aggressor")
	await frame()
	app.observe()
	check(expiry == app._war_until, "Repeated updates cannot replay the declaration")
	await capture_frame("war_notice")
	await drag_path(ring)
	check(visible_button("claim_city") and not visible_button("claim_ok") and not app.net.play_claim(app.line_points),
		"War alone never grants a province")
	await key(KEY_ESCAPE)
	await button("normal")
	var a: Vector2 = app.sea.screen(g.positions[2])
	var b: Vector2 = app.sea.screen(ward)
	var line := PackedVector2Array([a, a.lerp(b, .5), b])
	var end: Vector2 = await begin_drag_path(line)
	check(app.march.source == 2 and app.march.target == 3 and not app.march._shown.is_empty(),
		"Release price and route are visible before ordering a march")
	await frame()
	var district: PackedInt32Array = app.sea.battle.preview(app.sea)
	check(not district.is_empty() and district == g.frontier.capture_preview(g, 3, 0, 2),
		"A held order highlights exactly the district won by this march")
	await capture_frame("march_quote")
	await key(KEY_ESCAPE)
	await end_drag_path(end)
	check(app.march.source < 0 and not app.quote and not app.sketching and not g.job_at(3)
		and funds(p) == initial, "Esc cancels a held march and the pending brush")
	end = await begin_drag_path(line)
	check(g.act(0, Game.TREATY, 3, g.treaties.WAR), "A second real war exists")
	g.s.who[3] = 3
	await frame()
	await end_drag_path(end)
	check(not g.job_at(3) and funds(p) == initial, "Never redirect a held march to a new owner")
	g.s.who[3] = 1
	await frame()
	# A second finger means zoom, even if the first finger is over a live target.
	await _finger(0, a, true)
	var touch := InputEventScreenDrag.new()
	touch.index = 0
	touch.position = root.get_final_transform() * app.get_global_transform_with_canvas() * b
	touch.relative = root.get_final_transform().basis_xform(b - a)
	Input.parse_input_event(touch)
	await frame()
	check(app.march.target < 0 and app.drag and not app.sketching, "A touch drag pans and cannot select a march")
	await _finger(1, a, true)
	await _finger(0, b, false)
	await _finger(1, a, false)
	check(not app.pinch and app.march.source < 0 and not app.sketching and not app.quote
		and not g.job_at(3) and funds(p) == initial, "A second finger cancels instead of sending troops")
	await create_timer(.55).timeout
	end = await begin_drag_path(line)
	var displayed: PackedInt64Array = app.march._shown
	if check(displayed.size() == 10, "A fresh quote is displayed after the pinch"):
		await end_drag_path(end)
		check(g.job_at(3).get("a", -1) == 2 and p.u == initial.z - displayed[3]
			and not app.quote and not app.sketching, "Releasing the drag sends the displayed squads exactly once")
		check(g.s.who[3] == 1 and g.s.land[g.frontier.grid.index_of(ward)] == 2, "The defender keeps the town during the march")
	else:
		await key(KEY_ESCAPE)
		await end_drag_path(end)


func march_panel():
	var g = await fixture()
	var original: Vector2i = root.size
	var settings: Dictionary = app.options.duplicate()
	root.size = Vector2i(960, 540)
	await frame()
	for lang in ["ru", "en"]:
		for limits in [[65, 90], [80, 100], [110, 115]]:
			app.options.language = lang
			app.options.ui = limits[0]
			app.options.text = limits[1]
			app.apply_options()
			app.look_at_site(3)
			await frame()
			var offer = g.rate(0, 3, Game.ATTACK, app.assault_extra)
			check(visible_button("confirm") and visible_button("talk1") and visible_button("march_less")
					and app.combat.shown == g.march_terms(3, offer),
				"Small-screen march controls %s %d/%d" % [lang, limits[0], limits[1]])
		var words = ["1 отряд", "2 отряда", "5 отрядов", "11 отрядов", "21 отряд"] if lang == "ru" else [
			"1 squad", "2 squads", "5 squads", "11 squads", "21 squads"
		]
		var counts := [1, 2, 5, 11, 21]
		for n in counts.size():
			check(app.combat._squads(counts[n]) == words[n], "Squad count " + words[n])
	app.options = settings
	root.size = original
	app.apply_options()
	await frame()
	await button("close")


func expedition(site: int, extra: int):
	var g = await fixture()
	await button("normal")
	var p = g.s.f[0]
	var initial := funds(p)
	var base = g.rate(0, site, Game.ATTACK)
	if not check(not base.err and base.u + 2 <= p.u, "Route allows a full expedition to %d" % site):
		return
	for invalid in [-1, 4, 999]:
		check(
			(
				g.rate(0, site, Game.ATTACK, invalid).err != ""
				and not g.act(0, Game.ATTACK, site, invalid)
				and not app.net.play(Game.ATTACK, site, invalid)
				and funds(p) == initial
				and not g.job_at(site)
			),
			"Simulation and network reject extra squads %d without spending" % invalid
		)
	# Optional detailed order. Choosing the origin first retains manual
	# force selection. Clicking a hostile town directly sends the order.
	var origin: int = g.route(0, site)
	await click(app.sea.screen(g.positions[origin]))
	await click(app.sea.screen(g.positions[site]))
	if not check(
		(
			app.selected == site
			and app.assault_extra == 2
			and visible_button("march_less")
			and not visible_button("march_more")
			and visible_button("confirm")
		),
		"Start with a force that can overcome militia"
	):
		return
	await button("march_less")
	await button("march_less")
	check(app.assault_extra == 0 and not visible_button("march_less"), "The cheaper expedition is always selectable")
	p.u = base.u + 1
	await button("march_more")
	check(
		(
			app.assault_extra == 1
			and not visible_button("march_more")
			and visible_button("confirm")
			and not g.act(0, Game.ATTACK, site, 2)
			and p.u == base.u + 1
		),
		"One reserve squad allows only one reinforcement"
	)
	p.u = base.u
	await frame()
	check(
		(
			not visible_button("confirm")
			and visible_button("march_less")
			and not g.act(0, Game.ATTACK, site, 1)
		),
		"Loss of a squad blocks confirmation but allows a smaller march"
	)
	await button("march_less")
	check(app.assault_extra == 0 and visible_button("confirm"), "Basic attack affordable again")
	p.u = initial.z
	await frame()
	await button("march_more")
	await button("march_more")
	check(app.assault_extra == 2 and not visible_button("march_more"), "At most two extra squads")
	if extra == 1:
		await button("march_less")
	var q = g.rate(0, site, Game.ATTACK, app.assault_extra)
	check(
		(
			not q.err
			and app.assault_extra == extra
			and q.u == base.u + extra
			and q.g == base.g + extra
			and q.w == base.w
			and q.time == base.time + 2 * extra
			and q.power == base.power + extra
			and funds(p) == initial
			and not g.job_at(site)
		),
		"Preview adds one food, one power and two seconds per extra squad"
	)
	p.g = q.g - 1
	await frame()
	check(
		not visible_button("confirm") and not g.act(0, Game.ATTACK, site, extra),
		"Missing rations prevent dispatch"
	)
	p.g = initial.x
	await frame()
	await button("confirm")
	var battle = g.job_at(site)
	check(
		(
			battle
			and battle.f == 0
			and battle.opt == extra
			and battle.units == q.u
			and battle.power == q.power
			and battle.end == g.s.t + q.time
			and battle.clash == battle.end - Game.CLASH_SECONDS
			and funds(p) == initial - funds(q)
		),
		"Expedition launches with the quoted strength, cost and clock"
	)


func changing_march():
	var g = await fixture()
	var p = g.s.f[0]
	p.u = g.cap(0)
	if not check(g.act(0, Game.ATTACK, 7, 2), "Landing for an assault on the north"):
		return
	await advance(g, g.job_at(7).end)
	p.u = 5
	var small = g.rate(0, 5, Game.ATTACK)
	p.u = 6
	var regular = g.rate(0, 5, Game.ATTACK)
	var siege = g.rate(0, 5, Game.ATTACK, Game.SIEGE)
	p.artillery = 1
	var mobile = g.rate(0, 5, Game.ATTACK, Game.SIEGE)
	var strength: String = app.L.t("combat.siege") % siege.siege + "   " + app.L.t("combat.guns") % Game.Muster.SUPPORT
	check(mobile.mobile == 1 and app.combat._support(mobile) == strength and p.artillery == 1,
		"Mobile artillery shown once, still unspent during preview")
	p.artillery = 0
	check(siege.power == 8 and small.power == siege.power and small.w == siege.w
		and siege.u == 5 and regular.u == 6 and regular.power == 6 and regular.w < siege.w,
		"One more squad cannot remove the siege or its timber-free alternative")
	app.look_at_site(5)
	await frame()
	if not check(visible_button("march_siege") and app.assault_extra == Game.SIEGE,
			"Recommend an affordable siege that can beat militia"):
		return
	await button("march_siege")
	check(app.assault_extra == 0 and visible_button("confirm"), "Choose the ordinary march instead")
	await button("march_siege")
	g.act(0, Game.GUARD, 0, 1)
	check(g.act(1, Game.ATTACK, 2), "Home defence will need two squads")
	await frame()
	var point := Vector2.INF
	for entry in app.buttons:
		if entry[1] == "confirm":
			point = entry[0].get_center()
	if not check(point.is_finite(), "Find the actual send button"):
		return
	var planned: PackedInt64Array = app.combat.shown
	var pointer = root.get_final_transform() * app.get_global_transform_with_canvas() * point
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = pointer
		event.global_position = pointer
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		Input.parse_input_event(event)
		await frame()
		if down:
			await advance(g, g.s.t + 2)
	check(g.job_at(2).get("militia", false) and p.u == 4 and not g.job_at(5)
		and app.selected == 5 and app.notice == app.L.t("battle.recheck"),
		"Auto defence during a click does not silently change the expedition")
	var after := funds(p)
	check(not g.act(0, Game.ATTACK, 5, Game.SIEGE, planned) and funds(p) == after
		and not app.net.play(Game.ATTACK, 5, Game.SIEGE, planned) and funds(p) == after,
		"An out-of-date offer spends nothing on either host or client")
	await button("confirm")
	check(g.job_at(5).get("units", 0) == 4, "The updated march can be explicitly accepted")


func reports():
	var g = await fixture()
	check(g.act(0, Game.ATTACK, 3, 2), "March ends on a draft")
	g.s.next = g.job_at(3).end
	await advance(g, g.s.next)
	var history: Array = g.s.f[0].reports
	check(not g.s.f[0].hand.is_empty() and history.size() == 1 and history[0].won
			and app.notice == app.combat.report(app, history[0]),
		"Battle result stays visible when a new hand arrives")
	check(not app.net._public_countries(g.s.f)[0].has("reports"), "Personal history stays private")
	await button("army")
	check(not visible_button("alert3"), "History stays out of the live overview")
	await button("army_history")
	check(visible_button("alert3"), "Read a finished battle from the army screen")
	await button("alert3")
	check(app.selected == 3 and app.popup == "", "Locate the town of the finished battle")
	await button("close")
	g = await fixture()
	if not check(g.act(1, Game.ATTACK, 2) and g.act(0, Game.ATTACK, 7, 2) and g.job_at(7).a == 2,
			"A staging town is threatened while its expedition is away"):
		return
	await advance(g, g.job_at(2).end)
	history = g.s.f[0].reports
	check(not g.job_at(7) and history.size() == 2 and history[0].get("cause") == "source"
		and history[0].source == 2 and history[0].target == 7 and history[1].target == 2,
		"The history keeps both the lost town and the cancelled march")
	check(app.notice.contains(g.title(2)) and app.notice.contains(g.title(7)),
		"Both towns named on cancellation")
	for n in 8:
		g._remember(0, {"time": n, "target": 7, "source": 2, "cause": "source"})
	check(history.size() == 6 and history.back().time == 2 and history.front().time == 7,
		"History keeps the six latest entries")
	await button("army")
	await button("army_history")
	await button("army_next")
	check(app.army.page == 1 and visible_button("army_prev"), "Earlier battle page")
	await button("close")


func fort_response(attacker: int, site: int, extra: int):
	var g = await fixture()
	var p = g.s.f[0]
	if extra == 0:
		p.u = 1
	var initial := funds(p)
	var defence: int = g.defence(site)
	if not check(
		g.act(attacker, Game.ATTACK, site, extra), "Incoming expedition against %d" % site
	):
		return
	var battle = g.job_at(site)
	await frame()
	await button("alert" + str(site))
	check(
		(
			app.selected == site
			and not visible_button("defend")
			and not visible_button("rally" + str(site))
			and visible_button("reinforce")
			and (p.u < 2 or battle.power > defence + 2)
		),
		"Fort offered when militia is unavailable or too weak"
	)
	var fort := Game.Works.FORT
	p.w = Game.Works.COST[fort] - 1
	await frame()
	check(not visible_button("reinforce"), "Insufficient timber blocks the fort shortcut")
	p.w = initial.y
	await frame()
	await button("reinforce")
	var plan = app.builder
	var pos: Vector2 = plan.point
	var cell: int = g.frontier.grid.index_of(pos)
	if not check(
		(
			plan.active
			and plan.kind == fort
			and pos.is_finite()
			and cell >= 0
			and g.s.land[cell] == 1
			and not plan.offer.err
			and plan.offer.a == site
			and plan.offer.pos == pos
			and app.sea.visible_world.has_point(pos)
			and visible_button("plan_ok")
		),
		"Preview lies on friendly land and serves the threatened town %d" % site
	):
		return
	check(
		funds(p) == initial and g.s.works.is_empty() and g.defence(site) == defence,
		"Fort preview spends nothing and grants no instant defence"
	)
	await button("plan_cancel")
	check(not plan.active and g.s.works.is_empty() and funds(p) == initial, "Free cancellation")
	await button("alert" + str(site))
	await button("reinforce")
	check(plan.point == pos and funds(p) == initial, "Same valid suggestion before confirmation")
	await button("plan_ok")
	if not check(
		(
			not plan.active
			and g.s.works.size() == 1
			and funds(p) == initial - Vector3i(0, Game.Works.COST[fort], 0)
		),
		"Only confirmation pays timber once"
	):
		return
	var work = g.s.works[0]
	check(
		(
			work.kind == fort
			and work.home == site
			and work.pos == pos
			and work.end == g.s.t + Game.Works.TIME[fort]
			and work.end < battle.end
		),
		"Construction at the quoted site finishes before the attack resolves"
	)
	await advance(g, work.end - 1)
	check(g.defence(site) == defence, "No bonus during construction")
	await advance(g, work.end)
	check(g.defence(site) == defence + 2, "Fort strengthens the right town")
	if extra == 2:
		await button("rally" + str(site))
		check(battle.get("militia", false) and p.u == initial.z - 2, "Militia now closes the gap")
	await advance(g, battle.end)
	check(g.s.who[site] == 0 and not g.job_at(site), "Fort defence held town %d" % site)


func last_fort():
	var g = await fixture()
	g.s.f[0].u = 1
	if not check(g.act(1, Game.ATTACK, 2), "Short window to fortify"):
		return
	var deadline: int = g.job_at(2).end - Game.Works.TIME[Game.Works.FORT]
	await advance(g, deadline - 1)
	await button("alert2")
	check(visible_button("reinforce"), "Last safe second to begin construction")
	await advance(g, deadline)
	check(
		app.selected == 2 and not visible_button("reinforce") and not g.s.works,
		"Late fort shortcut disappears before the attack resolves"
	)
	await button("close")


func defeat():
	var g = await fixture()
	g.set_nick(1, "North")
	if not check(g.act(1, Game.ATTACK, 0), "Undefended capital under attack"):
		return
	var battle = g.job_at(0)
	var resistance: int = g.defence(0)
	await advance(g, battle.end - 1)
	check(g.alive(0) and app.page == "" and visible_button("rally0"), "One last chance to defend")
	await advance(g, battle.end)
	if not check(
		app.page == "result" and not g.alive(0) and g.s.defeats.has(0), "Capital loss opens defeat"
	):
		return
	var reason = g.s.defeats[0]
	check(
		(
			reason.at == battle.end
			and reason.power == battle.power
			and reason.defence == resistance
			and reason.from == battle.a
			and g.country(reason.f) == "North"
		),
		"Defeat records the attacker, origin, power, defence and time"
	)
	check(g.s.winner == -1 and g.countries() == 3, "Local defeat precedes the end of the match")
	check(not g.s.land.has(1) and visible_button("solo"), "No ghost territory and replay available")
	await button("home")
	check(app.page == "title" and not app.running, "Return to a fresh menu after defeat")


func run():
	if not isolate_profile():
		quit(1)
		return
	var small := "--small" in OS.get_cmdline_user_args()
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(960, 540) if small else Vector2i(1440, 840)
	await frame()
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	await frame()
	if not app.get_script() or not app.get_script().can_instantiate():
		failed += 1
		return finish()
	if not check(
		ProjectSettings.globalize_path(app.PREFS) == profile.path_join("interface.cfg"),
		"Isolated profile"
	):
		return finish()
	if not await start_classic():
		return finish()
	if small:
		app.set_option("ui", 65)
		app.set_option("text", 115)
	if "--english" in OS.get_cmdline_user_args():
		app.set_option("language", "en")
	await frame()
	await live_rally()
	await order_shortcuts()
	await repeated_warning()
	await delayed_warning()
	await partial_help()
	await rally_towns()
	await simultaneous()
	await rescue_attack()
	await guided_front()
	await overlay_rally()
	await district_defence(false)
	await district_defence(true)
	await reserves()
	await declaration()
	await drawing_and_marching()
	await march_panel()
	await expedition(3, 2)
	await expedition(16, 1)
	await changing_march()
	await reports()
	await fort_response(3, 1, 0)
	await fort_response(1, 2, 2)
	await last_fort()
	await defeat()
	finish()
