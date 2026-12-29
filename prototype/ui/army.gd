extends RefCounted
## Read the orders that are already in flight. Opening a row only moves the camera.
const L = preload("res://i18n/catalog.gd")
const ROWS := 3
const WIDTH := 780
const STEP := 68
var page := 0
var history := false


func _fronts(g, me: int) -> Array:
	var home: int = g.capital(me)
	# Sort threats to the capital, other incoming attacks, then our own marches.
	# The original order breaks ties, keeping simultaneous rows stable.
	var order: Array[Vector3i] = []
	for i in g.s.jobs.size():
		var j = g.s.jobs[i]
		if j.kind != g.ATTACK or (j.f != me and g.s.who[j.b] != me):
			continue
		var priority := 0 if j.b == home else 2 if j.f == me else 1
		order.append(Vector3i(priority, j.end - g.s.t, i))
	order.sort()
	var jobs := []
	for rank in order:
		jobs.append(g.s.jobs[rank.z])
	return jobs


func _rival(g, me: int) -> int:
	# Prefer a reachable target. Early on, offer a nearby capital to scout.
	var home: Vector2 = g.positions[g.capital(me)]
	var busy := {}
	for j in g.s.jobs:
		busy[j.b] = true
		if j.kind == g.MOVE:
			busy[j.a] = true
	for group in [g.reach(me), g.map_data.capitals]:
		var best := -1
		var nearest := INF
		var open := false
		for i in group:
			var owner: int = g.s.who[i]
			if owner < 0 or g.allied(owner, me) or i == g.BEACON:
				continue
			var d := home.distance_squared_to(g.positions[i])
			var ready: bool = not busy.has(i) and not g.peace(me, owner)
			if (ready and not open) or (ready == open and d < nearest):
				best = i
				nearest = d
				open = ready
		if best >= 0:
			return best
	return -1


func _rule(app, x: float, y: float, icon: String, label: String, detail: String):
	app.icon(icon, x + 12, y - 7, 25)
	app.text_at(x + 36, y, label, 18, app.BONE, app.bold, 0, 198)
	app.text_at(x + 248, y, detail, 17, app.LOW, app.body, 0, 472)


func _row(app, rect: Rect2, j: Dictionary):
	var g = app.game
	var incoming: bool = j.f != app.me
	var other: int = j.f if incoming else g.s.who[j.b]
	var label := ""
	if incoming:
		label = L.t("army.capital_danger") if j.b == g.capital(app.me) else L.t("hud.under_attack")
		if j.get("militia", false):
			label = L.t("army.mobilized")
	var name: String = g.country(other) if other >= 0 else L.t("army.neutral")
	var state: Dictionary = g.forecast(j.b, j.power, j.end)
	var strength := L.t("battle.incoming") % [j.power, state.defence]
	if state.gap == 0:
		label = L.t("battle.tie_short")
	elif incoming and not state.wins:
		label = L.t("battle.holding" if not j.get("militia", false) else "battle.ready")
	elif not incoming:
		label = L.t("battle.stopped" if not state.wins else "battle.risk" if state.militia else "battle.ahead")
	var until: int = j.get("clash", j.end - 6) - g.s.t
	var clock := (
		L.t("army.approach") % until if until > 0 else L.t("army.fighting") % (j.end - g.s.t)
	)
	var x := rect.position.x
	var y := rect.position.y
	app.btn(rect, "alert" + str(j.b), "")
	app.text_at(x + 18, y + 25, g.title(j.b), 19, app.BONE, app.bold, 0, 228)
	app.text_at(x + 18, y + 48, label, 16, app.RED if incoming == state.wins else app.GOLD if state.militia else app.MINT, app.body, 0, 228)
	app.diamond(Vector2(x + 271, y + 18), 6, app.C[other] if other >= 0 else app.LOW)
	app.text_at(x + 286, y + 25, name, 18, app.BONE, app.bold, 0, 210)
	app.text_at(x + 265, y + 48, strength, 16, app.LOW, app.body, 0, 231)
	app.text_at(rect.end.x - 18, y + 25, clock, 18, app.BONE, app.bold, 2, 188)
	app.text_at(rect.end.x - 18, y + 48, L.t("army.locate"), 16, app.GOLD, app.bold, 2, 188)


func _past(app, rect: Rect2, record: Dictionary):
	var x := rect.position.x + 18
	var y := rect.position.y
	var tint: Color = app.LOW
	if not record.has("cause"):
		tint = app.MINT if (record.attacker == app.me) == record.won else app.RED
	app.btn(rect, "alert" + str(record.target), "")
	app.text_at(x, y + 25, app.combat.result(app, record), 18, tint, app.bold, 0, 556)
	app.text_at(x, y + 48, app.combat.reason(app, record), 16, app.BONE, app.body, 0, 556)
	app.text_at(rect.end.x - 18, y + 25, app.fmt(record.time), 17, app.BONE, app.body, 2, 114)
	app.text_at(rect.end.x - 18, y + 48, L.t("army.locate"), 16, app.GOLD, app.bold, 2, 118)


func draw(app):
	var g = app.game
	var p = g.s.f[app.me]
	var cap: int = g.cap(app.me)
	var jobs := _fronts(g, app.me)
	var away := 0
	for j in jobs:
		if j.f == app.me:
			away += j.units
	var reports: Array = p.reports
	var past := not reports.is_empty() and (history or jobs.is_empty())
	var entries := reports if past else jobs
	var rows := mini(ROWS, entries.size())
	var bell: int = p.cards[6]
	var height := 426 + rows * STEP + (32 if bell else 0)
	var panel: Rect2 = app.base_window(L.t("army.title"), WIDTH, height)
	var x := panel.position.x + 30
	var y := panel.position.y
	var w := WIDTH - 60
	app.icon("guard", x + 10, y + 35, 38)
	var labels := [L.t("army.available"), L.t("army.away"), L.t("army.reserve_cap")]
	var counts := [p.u, away, cap]
	for i in 3:
		var middle := x + w * (i + .5) / 3.
		app.center(
			middle, y + 102, str(counts[i]), 32, app.GOLD if i == 0 else app.BONE, app.bold, 220
		)
		app.center(middle, y + 129, labels[i], 18, app.LOW, app.body, 220)

	var next: int = g.INCOME - g.s.t % g.INCOME
	var status := L.t("army.full") if p.u >= cap else L.t("army.recruit_in") % next
	_rule(app, x, y + 170, "food", status, L.t("army.recruit") % g.INCOME)
	_rule(app, x, y + 202, "banner", L.t("army.cap") % (cap - 5), L.t("army.route"))
	if bell:
		y += 32
		var ring := L.t("army.bell_in") % (30 - g.s.t % 30)
		_rule(app, x, y + 202, "bell", ring, L.t("army.free") % bell)

	var pages := maxi(1, ceili(float(entries.size()) / ROWS))
	page = clampi(page, 0, pages - 1)
	y += 247
	var header := L.t("army.orders") % jobs.size() if jobs else L.t("army.quiet")
	if past:
		header = L.t("army.recent")
	app.text_at(x, y, header, 22, app.GOLD, app.bold, 0, 266)
	if reports and jobs:
		app.btn(Rect2(x + 276, y - 29, 220, 42), "army_history",
			L.t("army.orders") % jobs.size() if past else L.t("army.recent"), false, 17)
	if pages > 1:
		app.btn(Rect2(x + w - 202, y - 29, 44, 42), "army_prev", "‹", false, 25, page == 0)
		app.center(x + w - 101, y, "%d / %d" % [page + 1, pages], 17, app.BONE, app.bold, 105)
		app.btn(Rect2(x + w - 44, y - 29, 44, 42), "army_next", "›", false, 25, page == pages - 1)
	elif g.s.t < 50:
		app.text_at(x + w, y, L.t("army.peace") % (50 - g.s.t), 18, app.MINT, app.bold, 2, 287)
	for i in mini(rows, entries.size() - page * ROWS):
		var area := Rect2(x, y + 22 + i * STEP, w, 62)
		if past:
			_past(app, area, reports[page * ROWS + i])
		else:
			_row(app, area, jobs[page * ROWS + i])

	y += 46 + rows * STEP
	var actions := [L.t("hud.attack"), L.t("army.defend")]
	var tips := [
		L.t("army.attack_tip") % L.t("hud.launch_attack"),
		L.t("army.defend_tip")
	]
	for i in 2:
		app.text_at(x, y + i * 29, actions[i], 18, app.BONE, app.bold, 0, 106)
		app.text_at(x + 118, y + i * 29, tips[i], 17, app.LOW, app.body, 0, w - 118)
	var rival := _rival(g, app.me)
	app.btn(Rect2(x, y + 56, 196, 50), "home", L.t("army.home"), false, 17)
	app.btn(Rect2(x + 208, y + 56, 268, 50), "guard",
		L.t("army.guard_on" if p.guard else "army.guard_off"), p.guard, 16)
	app.btn(
		Rect2(x + 488, y + 56, 232, 50),
		"alert" + str(rival),
		L.t("army.rival"),
		false,
		19,
		rival < 0
	)
