extends "dialog_layout.gd"
## Army overview, the selected production line and private battle reports.
const L = preload("res://i18n/catalog.gd")
const Muster = preload("res://muster.gd")
const ROWS := 3
const WIDTH := 520.
const PAD := 18.
const INNER := WIDTH - 2 * PAD
const TABS := ["army.title", "army.muster", "army.archive"]
const ACTIONS := ["army_fronts", "army_produce", "army_history"]
const LINES := ["muster.squad", "muster.artillery", "muster.ship"]
enum { FRONTS, PRODUCTION, HISTORY }
var page := 0
var tab := FRONTS
var line := 0
var details := false
var expanded := {}


func open(view := FRONTS, report := {}):
	tab = view
	page = 0
	details = false
	expanded = report


func handle(a, key: String) -> bool:
	if a.popup != "army":
		return false
	if key in ACTIONS:
		open(ACTIONS.find(key))
	elif key == "army_details":
		details = not details
	elif key in ["army_prev", "army_next"]:
		page += -1 if key == "army_prev" else 1
		expanded = {}
	elif key.begins_with("record_") and tab == HISTORY:
		var reports: Array = a.game.s.f[a.me].reports
		var id := int(key.trim_prefix("record_"))
		if id >= 0 and id < reports.size():
			expanded = {} if expanded == reports[id] else reports[id]
	elif key.begins_with("muster_") and tab == PRODUCTION:
		var args := key.split("_")
		var slot := int(args[-1])
		if slot < 0 or slot >= LINES.size():
			return true
		line = slot
		if args[1] == "line":
			return true
		if args[1] == "build":
			var plant: int = Muster.PLANTS[slot]
			if Muster.Works.count(a.game, a.me, plant):
				return true
			var existing := _inactive_plant(a.game, a.me, plant)
			a.builder.close()
			if existing >= 0:
				a.zoom_to(a.game.s.works[existing].pos)
				a.builder.select_work(a, existing)
			else:
				a.builder.handle(a, "plan_tool_" + str(plant), a.pointer)
			return true
		var operation := Muster.ADD
		if args[1] == "cancel":
			operation = Muster.CANCEL
		elif args[1] == "auto":
			operation = Muster.AUTO_OFF if a.game.s.f[a.me].production[line].repeat else Muster.AUTO_ON
		elif args[1] != "add":
			return true
		a.issue(a.game.MUSTER, slot, operation)
	else:
		return false
	return true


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


func march_base(g, me: int, rival: int) -> int:
	if rival < 0 or g.job_at(rival):
		return -1
	var start: int = g.route(me, rival)
	return start if start >= 0 and start != g.BEACON and not g.job_at(start) else -1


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
			if owner < 0 or g.peace(owner, me) or i == g.BEACON:
				continue
			var d := home.distance_squared_to(g.positions[i])
			var ready: bool = not busy.has(i) and g.route(me, i) >= 0
			if (ready and not open) or (ready == open and d < nearest):
				best = i
				nearest = d
				open = ready
		if best >= 0:
			return best
	return -1


# The three tabs double as the heading. Their positions never depend on the
# selected line, the number of reports or the availability of a building.
func _header(height: float) -> Vector2:
	var b := side(app, "", WIDTH, height)
	var start := b.position + Vector2(PAD, 10)
	var w := (WIDTH - PAD - 81.) / TABS.size()
	for i in TABS.size():
		var r := Rect2(start.x + i * (w + 6), start.y, w, 44)
		var tint := _choice(r, ACTIONS[i], i == tab)
		center(r.get_center().x, start.y + 29, L.t(TABS[i]), 20, tint, app.bold, w - 12)
	return b.position + Vector2(PAD, 66)


func _choice(r: Rect2, key: String, active: bool) -> Color:
	var hot := target(r, key)
	app.draw_rect(box(r), Color("394a42") if active else Color("28454a") if hot else Color("1b353e"))
	return app.GOLD if active else app.BONE


# Reserve two lines before letting the shared text renderer fit a long label.
func _caption(area: Rect2, value: String, size: int, tint: Color, face: Font):
	var physical: float = app.get_viewport_transform().y.y
	var pixels := maxi(10, app.font_pixels(size * scale, physical))
	var limit := floori(area.size.x * scale * physical)
	var middle := area.get_center().y + size * .34
	if face.get_string_size(value, 0, -1, pixels).x > limit:
		var cut := value.find(" · ")
		if cut < 0:
			# Keep amounts with their unit and prefer a complete clause.
			var end := maxi(value.rfind(". "), value.rfind(", ")) + 1
			if end > value.length() * .32 and end < value.length() * .68:
				cut = end
		if cut < 0:
			var mid := value.length() >> 1
			var left := value.rfind(" ", mid)
			var right := value.find(" ", mid)
			cut = left if right < 0 or (left > 0 and mid - left <= right - mid) else right
		if cut > 0:
			var gap := area.size.y * .20
			var second := value.substr(cut + 1).trim_prefix("·").strip_edges()
			text_at(area.position.x, middle - gap, value.left(cut).strip_edges(), size, tint, face, 0, area.size.x)
			text_at(area.position.x, middle + gap, second, size, tint, face, 0, area.size.x)
			return
	text_at(area.position.x, middle, value, size, tint, face, 0, area.size.x)


func _pages(x: float, y: float, pages: int):
	if pages <= 1:
		return
	center(x + 87, y + 29, "%d / %d" % [page + 1, pages], 17, app.BONE, app.bold, 78)
	for prev in [true, false]:
		var r := Rect2(x if prev else x + 130, y, 44, 44)
		var disabled: bool = page == 0 if prev else page == pages - 1
		var hot := target(r, "block" if disabled else "army_prev" if prev else "army_next")
		app.draw_rect(box(r), Color("28454a") if hot and not disabled else Color("1b353e"))
		var c := r.get_center() - Vector2(2, 2)
		for i in range(-2, 3):
			var offset := Vector2((absi(i) - 1) * (4 if prev else -4), i * 4)
			app.draw_rect(box(Rect2(c + offset, Vector2(4, 4))), app.LINE if disabled else app.BONE)


func _order_row(x: float, y: float, j: Dictionary):
	var g = app.game
	var incoming: bool = j.f != app.me
	var state: Dictionary = g.forecast(j.b, j.power, j.end)
	var risk: bool = incoming == state.wins
	var color: Color = app.RED if risk else app.GOLD if state.militia else app.MINT
	var until: int = j.clash - g.s.t
	var clock := L.t("army.approach") % until if until > 0 else L.t("army.fighting") % (j.end - g.s.t)
	var place: String = L.t("battle.capital") if incoming and j.b == g.capital(app.me) else g.title(j.b)
	var title := L.t("army.incoming" if incoming else "army.sending") % place
	var r := Rect2(x, y, INNER, 56)
	if target(r, "alert" + str(j.b)):
		app.draw_rect(box(r), Color("233d40"))
	icon("guard" if incoming else "attack", x + 18, y + 28, 28)
	var eta: String = app.combat.journey_label(j, g.s.t)
	if eta:
		text_at(x + 42, y + 22, title, 18, color, app.bold, 0, INNER - 218)
		text_at(x + 42, y + 45, eta, 16, app.LOW, app.body, 0, INNER - 218)
	else:
		_caption(Rect2(x + 42, y, INNER - 218, 56), title, 18, color, app.bold)
	text_at(r.end.x - 6, y + 34, clock, 17, app.BONE, app.body, 2, 160)


func _reserve(x: float, y: float):
	var g = app.game
	var p = g.s.f[app.me]
	var cap: int = g.cap(app.me)
	var next: int = g.INCOME - g.s.t % g.INCOME
	var bill: Dictionary = g.Economy.collect(g, app.me, true)
	var gain: int = bill.after_units - p.u
	var status := L.t("army.gain_in") % [next, gain] if gain else L.t("army.no_food")
	if not gain and bill.full:
		status = L.t("army.above" if p.u > bill.cap else "army.full")
	var linked: int = g._network(app.me).towns.size()
	var extra := cap - 5 - linked
	var capacity: String = L.t("army.capacity") % [linked, extra] if extra else L.t("army.route")
	var tip := L.t("army.recruit") % g.INCOME
	if bill.queued or bill.free:
		tip = app.ledger.recruits_hint(bill)
	elif not bill.hire:
		if bill.full:
			tip = L.t("muster.free0")
		else:
			tip = L.t("army.food_need") % bill.after.x
	var fields := [[status, tip], [L.t("army.cap") % cap, capacity]]
	var bell: int = g.recruits(app.me)
	if bell:
		fields.append([L.t("army.bell_in") % (30 - g.s.t % 30), L.t("army.free") % bell])
	for pair in fields:
		_caption(Rect2(x + 6, y, 165, 54), pair[0], 17, app.BONE, app.bold)
		_caption(Rect2(x + 182, y, INNER - 188, 54), pair[1], 17, app.LOW, app.body)
		y += 54


static func deployed(g, me: int, jobs: Array) -> int:
	var total := 0
	for j in jobs:
		if j.f == me:
			total += g.committed_units(j)
	return total


func _overview(jobs: Array, pages: int):
	var g = app.game
	var p = g.s.f[app.me]
	var away := deployed(g, app.me, jobs)
	var rows := clampi(jobs.size() - page * ROWS, 1, ROWS)
	var extra := (162 if g.recruits(app.me) else 108) if details else 0
	var origin := _header(66 + 80 + extra + rows * 56 + 74)
	var x := origin.x
	var y := origin.y
	var more := target(Rect2(x, y, INNER - 184, 76), "army_details")
	var tint: Color = app.GOLD if more or details else app.BONE
	icon("guard", x + 19, y + 22, 32)
	text_at(x + 44, y + 29, L.t("army.spare") % [p.u, g.cap(app.me)], 21, tint, app.bold, 0, INNER - 260)
	text_at(x + 44, y + 59, L.t("army.count_away") % away, 18, app.LOW, app.body, 0, INNER - 238)
	for i in 3:
		var offset := (2 - i) if details else i
		app.draw_rect(box(Rect2(x + INNER - 217 + i * 4, y + 16 + offset * 4, 20 - i * 8, 4)), tint)
	_pages(x + INNER - 174, y + 15, pages)
	if pages == 1:
		btn(Rect2(x + INNER - 174, y + 15, 174, 46), "home", L.t("army.home"), false, 17)
	y += 80
	if details:
		_reserve(x, y)
		y += extra
	if jobs.is_empty():
		var label := L.t("army.peace") % (g.peace_until - g.s.t) if g.s.t < g.peace_until else L.t("army.quiet")
		text_at(x + 6, y + 34, label, 18, app.LOW, app.body, 0, INNER - 12)
	for i in mini(rows, jobs.size() - page * ROWS):
		_order_row(x, y + i * 56, jobs[page * ROWS + i])
	var bottom := y + rows * 56 + 8
	var toggle := Rect2(x, bottom, INNER - 208, 50)
	if target(toggle, "guard"):
		app.draw_rect(box(toggle), Color("294442"))
	var guard: Color = app.MINT if p.guard else app.LOW
	app.draw_rect(box(Rect2(x + 6, bottom + 15, 38, 20)), guard if p.guard else app.LINE)
	app.draw_rect(box(Rect2(x + (27 if p.guard else 9), bottom + 18, 14, 14)), app.INK if p.guard else app.BONE)
	text_at(x + 54, bottom + 32, L.t("army.guard_yes" if p.guard else "army.guard_no"), 18, guard, app.bold, 0, toggle.size.x - 58)
	var rival := _rival(g, app.me)
	if rival >= 0:
		var button := Rect2(x + INNER - 198, bottom, 198, 50)
		if march_base(g, app.me, rival) >= 0:
			btn(button, "march_choose", L.t("war.choose"), false, 18)
		else:
			btn(button, "alert" + str(rival), L.t("army.rival"), false, 18)


func _report_details(x: float, y: float, record: Dictionary):
	_caption(Rect2(x, y, INNER - 20, 54), app.combat.reason(app, record), 18, app.BONE, app.body)
	var losses: String = app.combat.losses(app, record)
	if losses.is_empty():
		return
	# The last clause is gold. Keep its full amount separate from the unit counts.
	var cut := losses.rfind("·") if record.get("loot", 0) else -1
	if cut > 0:
		icon("gold", x + 12, y + 98, 24)
		var color: Color = app.GOLD if record.attacker == app.me else app.RED
		text_at(x + 32, y + 104, losses.substr(cut + 1).strip_edges(), 18, color, app.bold, 0, INNER - 52)
		losses = losses.left(cut).strip_edges()
	text_at(x, y + 74, losses, 17, app.LOW, app.body, 0, INNER - 20)


func _history(reports: Array, pages: int):
	var first := page * ROWS
	var rows := clampi(reports.size() - first, 1, ROWS)
	var more := pages > 1
	var extra := 0
	var selected := reports.find(expanded) if expanded else -1
	if selected < first or selected >= first + rows:
		expanded = {}
		selected = -1
	if expanded:
		extra = 58 if not expanded.has("units") else 120 if expanded.get("loot", 0) else 88
	var origin := _header(66 + (52 if more else 0) + 68 * rows + extra + 14)
	var x := origin.x
	var y := origin.y
	_pages(x + (INNER - 174) * .5, y, pages)
	if more:
		y += 52
	if reports.is_empty():
		center(x + INNER * .5, y + 40, L.t("army.no_history"), 19, app.LOW, app.body, INNER - 12)
	for i in mini(rows, reports.size() - page * ROWS):
		var index := page * ROWS + i
		var record: Dictionary = reports[index]
		var tint: Color = app.LOW
		if not record.has("cause"):
			tint = app.MINT if (record.attacker == app.me) == record.won else app.RED
		var area := Rect2(x, y, INNER - 114, 64)
		if target(area, "record_" + str(index)) or index == selected:
			app.draw_rect(box(area), Color("1a353d"))
		text_at(x + 6, y + 38, app.fmt(record.time), 17, app.LOW, app.body, 0, 64)
		_caption(Rect2(x + 80, y + 4, area.size.x - 86, 56), app.combat.result(app, record), 18, tint, app.bold)
		btn(Rect2(x + INNER - 106, y + 8, 106, 48), "alert" + str(record.target), L.t("army.on_map"), false, 16)
		y += 68
		if index == selected:
			_report_details(x + 10, y, record)
			y += extra


# Prefer a site that will actually start producing, then a broken supply line.
func _inactive_plant(g, f: int, kind: int) -> int:
	var found := -1
	var deadline := 2147483647
	for i in g.s.works.size():
		var b: Dictionary = g.s.works[i]
		if b.f != f or b.kind != kind:
			continue
		if found < 0:
			found = i
		if b.end > g.s.t and b.end < deadline and Muster.Works.supplied(g, b, f):
			deadline = b.end
			found = i
	return found


func _price(x: float, y: float, width: float, gold: int, material: int, food: bool, seconds: int):
	var player: Dictionary = app.game.s.f[app.me]
	var stock: int = player.g if food else player.w
	text_at(x + width, y + 7, L.t("muster.cost") % seconds, 18, app.BONE, app.body, 2, 132)
	if gold:
		icon("gold", x + 14, y, 27)
		text_at(x + 33, y + 7, str(gold), 19, app.GOLD if player.gold >= gold else app.RED, app.bold)
		x += 90
	icon("food" if food else "wood", x + 14, y, 27)
	text_at(x + 33, y + 7, str(material), 19, app.BONE if stock >= material else app.RED, app.bold)


func _production():
	var g = app.game
	var f: int = app.me
	var player: Dictionary = g.s.f[f]
	var plant: int = Muster.PLANTS[line]
	var facilities := Muster.Works.count(g, f, plant)
	var queue: Dictionary = player.production[line]
	var ready := Muster.ready(g, f, line)
	var limit := Muster.limit_of(g, f, line, facilities)
	# A building may finish between mouse-down and release. Keep all three
	# lines in place, regardless of whether a queue is available.
	var origin := _header(492 if facilities else 420)
	var x := origin.x
	var y := origin.y
	var w := (INNER - 12.) / LINES.size()
	for i in LINES.size():
		var r := Rect2(x + i * (w + 6), y, w, 112)
		var tint := _choice(r, "muster_line_" + str(i), i == line)
		var q: Dictionary = player.production[i]
		var clock: bool = i != line and q.quantity > 0 and q.end > g.s.t
		var cx := r.get_center().x
		var cy := y + 36
		app.sea.structures.icon(app, Muster.PLANTS[i], point(Vector2(cx, cy)), 48. * scale)
		center(cx, cy + 41, L.t(LINES[i]), 18, tint, app.bold, w - 10)
		if clock:
			center(cx, y + 99, app.fmt(q.end - g.s.t), 16, app.MINT, app.body, w - 10)
	y += 130
	var id := str(line)
	var reason := Muster.blocker(queue.quantity, ready, limit) if facilities else Muster.OPEN
	var title := L.t(["muster.reserve", "muster.count", "muster.primary"][line]) % [ready, limit]
	var hint := "muster.how" + id
	if not facilities:
		title = L.t(Muster.Works.NAMES[plant])
	elif reason == Muster.AT_LIMIT:
		hint = "muster.free" + id
	elif reason == Muster.BOOKED:
		hint = "muster.booked_tip"
	elif reason == Muster.QUEUE_FULL:
		hint = "muster.queue_tip"
	text_at(x + 4, y + 24, title, 21, app.BONE, app.bold, 0, INNER - 8)
	_caption(Rect2(x + 4, y + 34, INNER - 8, 56), L.t(hint), 18, app.LOW, app.body)
	y += 120
	if not facilities:
		var existing := _inactive_plant(g, f, plant)
		if existing < 0:
			_price(x + 4, y, INNER - 8, Muster.Works.GOLD[plant], Muster.Works.COST[plant],
					false, Muster.Works.duration(g, f, plant))
		else:
			var work: Dictionary = g.s.works[existing]
			var left: int = work.end - g.s.t
			var linked := Muster.Works.supplied(g, work, f)
			var status := L.t("muster.underway") % left if linked and left > 0 else L.t("muster.link")
			text_at(x + 4, y + 7, status, 18, app.MINT if linked else app.GOLD, app.body, 0, INNER - 8)
		var action := L.t("muster.place" if existing < 0 else "army.on_map")
		btn(Rect2(x, y + 36, INNER, 52), "muster_build_" + id, action, true, 18)
		return
	var material: int = Muster.FOOD[line] if Muster.FOOD[line] else Muster.WOOD[line]
	_price(x + 4, y, INNER - 8, Muster.GOLD[line], material, Muster.FOOD[line] > 0, Muster.SECONDS[line])
	var enabled := reason == Muster.OPEN and Muster.affordable(player, line)
	var label := L.t(["muster.add" if enabled else "muster.missing", "muster.full" + id,
			"muster.booked", "muster.queue_full"][reason])
	btn(Rect2(x, y + 36, 248, 52), "muster_add_" + id, label, enabled, 18, not enabled)
	var auto_label := L.t("muster.loop_on" if queue.repeat else "muster.loop_off")
	btn(Rect2(x + 258, y + 36, INNER - 258, 52), "muster_auto_" + id, auto_label, queue.repeat, 18)
	y += 100
	if queue.quantity:
		var time: int = queue.end - g.s.t
		var status := L.t("muster.queue") % [queue.quantity, time] if time > 0 else L.t("muster.await") % queue.quantity
		_caption(Rect2(x + 4, y, INNER - 174, 58), status, 18, app.MINT, app.body)
		btn(Rect2(x + INNER - 154, y + 5, 154, 48), "muster_cancel_" + id, L.t("muster.cancel"), false, 17)
	elif reason == Muster.AT_LIMIT and line == Muster.SQUAD:
		btn(Rect2(x, y + 5, INNER, 48), "progress", L.t("muster.expand"), false, 18)
	else:
		var note := L.t("muster.pause" if queue.repeat else "muster.repeat_tip")
		center(x + INNER * .5, y + 36, note, 17, app.LOW, app.body, INNER - 8)


func draw(owner):
	app = owner
	if tab == PRODUCTION:
		_production()
		return
	var entries: Array = _fronts(app.game, app.me) if tab == FRONTS else app.game.s.f[app.me].reports
	var pages := maxi(1, ceili(float(entries.size()) / ROWS))
	page = clampi(page, 0, pages - 1)
	if tab == FRONTS:
		_overview(entries, pages)
	else:
		_history(entries, pages)
