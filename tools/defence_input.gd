extends "first_input.gd"
## godot --headless --fixed-fps 30 --path prototype --script ../tools/defence_input.gd -- --silent
## Prepare deterministic opponents in the bay. Only player input can mobilize our militia.
const Game = preload("res://game.gd")
func shield() -> Vector2:
	var r: Rect2 = app.ledger.bounds
	return Vector2(r.end.x - (r.size.x - 53.) / 8., r.get_center().y)


func fixture():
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
	await click(shield())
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
			and battle.clash == battle.end - 6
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
	# When the runner has redirected user data to a clean temp folder, leave
	# the project name intact so Godot can reuse its startup shader cache.
	var temp := OS.get_environment("TEMP").replace("\\", "/").trim_suffix("/")
	var prefs := ProjectSettings.globalize_path("user://interface.cfg")
	if not temp.is_empty() and prefs.begins_with(temp + "/") and not FileAccess.file_exists(prefs):
		profile = prefs.get_base_dir()
	elif not isolate_profile():
		quit(1)
		return
	root.size = Vector2i(1440, 840)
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
	await live_rally()
	await simultaneous()
	await overlay_rally()
	await district_defence(false)
	await district_defence(true)
	await reserves()
	await expedition(3, 2)
	await expedition(16, 1)
	await changing_march()
	await reports()
	await fort_response(3, 1, 0)
	await fort_response(1, 2, 2)
	await last_fort()
	await defeat()
	finish()
