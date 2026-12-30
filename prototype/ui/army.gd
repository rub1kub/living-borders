extends "dialog_layout.gd"
## Army overview, the selected production line and private battle reports.
const L = preload("res://i18n/catalog.gd")
const Muster = preload("res://muster.gd")
const ROWS := 3
const WIDTH := 640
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
			var ready: bool = not busy.has(i)
			if (ready and not open) or (ready == open and d < nearest):
				best = i
				nearest = d
				open = ready
		if best >= 0:
			return best
	return -1


func _header(b: Rect2):
	var y := b.position.y + 12.
	var x := b.position.x + 20.
	for i in TABS.size():
		var area := Rect2(x + i * 178, y, 174, 47)
		var hot := target(area, ACTIONS[i])
		var tint: Color = app.GOLD if i == tab else app.BONE if hot else app.LOW
		center(area.get_center().x, y + 31, L.t(TABS[i]), 22, tint, app.bold, 162)
		if i == tab or hot:
			draw_line(area.position + Vector2(25, 46), area.end - Vector2(25, 1), tint, 2.)


func _pages(x: float, y: float, count: int):
	var pages := maxi(1, ceili(float(count) / ROWS))
	page = clampi(page, 0, pages - 1)
	if pages <= 1:
		return
	btn(Rect2(x, y, 42, 40), "army_prev", "‹", false, 25, page == 0)
	center(x + 91, y + 27, "%d / %d" % [page + 1, pages], 17, app.BONE, app.bold, 90)
	btn(Rect2(x + 140, y, 42, 40), "army_next", "›", false, 25, page == pages - 1)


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
	var r := Rect2(x, y, WIDTH - 48, 52)
	var hot := target(r, "alert" + str(j.b))
	if hot:
		panel(r, Color("233d40"), app.LOW, 4, false)
	icon("guard" if incoming else "attack", x + 18, y + 26, 26)
	text_at(x + 41, y + 33, title, 19, color, app.bold, 0, 345)
	text_at(r.end.x - 8, y + 33, clock, 18, app.BONE, app.body, 2, 175)


func _reserve(x: float, y: float):
	var g = app.game
	var p = g.s.f[app.me]
	var cap: int = g.cap(app.me)
	var next: int = g.INCOME - g.s.t % g.INCOME
	var status := L.t("army.above") if p.u > cap else L.t("army.full") if p.u == cap else L.t("army.recruit_in") % next
	var linked: int = g._network(app.me).towns.size()
	var extra := cap - 5 - linked
	var capacity: String = L.t("army.capacity") % [linked, extra] if extra else L.t("army.route")
	var fields := [[status, L.t("army.recruit") % g.INCOME], [L.t("army.cap") % cap, capacity]]
	var bell: int = g.recruits(app.me)
	if bell:
		fields.append([L.t("army.bell_in") % (30 - g.s.t % 30), L.t("army.free") % bell])
	for pair in fields:
		text_at(x, y, pair[0], 17, app.BONE, app.bold, 0, 184)
		text_at(x + 196, y, pair[1], 17, app.LOW, app.body, 0, WIDTH - 246)
		y += 30


func _overview(jobs: Array):
	var g = app.game
	var p = g.s.f[app.me]
	var away := 0
	for j in jobs:
		if j.f == app.me:
			away += j.units
	var rows := maxi(1, mini(ROWS, jobs.size()))
	var height := 216 + rows * 52
	if details:
		height += 119 if g.recruits(app.me) else 89
	var b := popup(app, "", WIDTH, height)
	_header(b)
	var x := b.position.x + 24.
	var y := b.position.y + 97.
	var more := target(Rect2(x, y - 29, 244, 43), "army_details")
	icon("guard", x + 16, y - 7, 29)
	text_at(x + 41, y, L.t("army.spare") % [p.u, g.cap(app.me)], 21, app.GOLD if more or details else app.BONE, app.bold, 0, 192)
	text_at(x + 245, y, L.t("army.count_away") % away, 19, app.LOW, app.body, 0, 162)
	_pages(b.end.x - 206, y - 27, jobs.size())
	if jobs.size() <= ROWS:
		var home := target(Rect2(b.end.x - 188, y - 28, 164, 44), "home")
		text_at(b.end.x - 27, y, L.t("army.home"), 17, app.BONE if home else app.GOLD, app.body, 2, 153)
	if details:
		_reserve(x, y + 37)
		y += 119 if g.recruits(app.me) else 89
	y += 17
	if jobs.is_empty():
		var label := L.t("army.peace") % (50 - g.s.t) if g.s.t < 50 else L.t("army.quiet")
		text_at(x + 41, y + 32, label, 18, app.LOW, app.body, 0, 465)
	for i in mini(rows, jobs.size() - page * ROWS):
		_order_row(x, y + i * 52, jobs[page * ROWS + i])
	var bottom := b.end.y - 70.
	var toggle := Rect2(x, bottom, 265, 48)
	var hot := target(toggle, "guard")
	var tint: Color = app.MINT if p.guard else app.LOW
	if hot:
		panel(toggle, Color("294442"), app.LINE, 4, false)
	panel(Rect2(x + 6, bottom + 14, 37, 20), tint if p.guard else app.INK, tint, 6, false)
	draw_circle(Vector2(x + (33 if p.guard else 16), bottom + 24), 6., app.INK if p.guard else app.LOW)
	text_at(x + 54, bottom + 31, L.t("army.guard_yes" if p.guard else "army.guard_no"), 18, tint, app.bold, 0, 206)
	var rival := _rival(g, app.me)
	if rival >= 0:
		btn(Rect2(b.end.x - 246, bottom, 222, 48), "alert" + str(rival), L.t("army.rival"), false, 18)


func _history(reports: Array):
	var rows := maxi(1, mini(ROWS, reports.size()))
	if expanded not in reports:
		expanded = {}
	var more := reports.size() > ROWS
	var height := 105 + 54 * rows + (60 if expanded else 0) + (45 if more else 0)
	var b := popup(app, "", WIDTH, height)
	_header(b)
	var x := b.position.x + 24.
	var y := b.position.y + 73.
	_pages(b.get_center().x - 91, b.end.y - 56, reports.size())
	if reports.is_empty():
		center(b.get_center().x, y + 36, L.t("army.no_history"), 19, app.LOW, app.body, WIDTH - 56)
	for i in mini(rows, reports.size() - page * ROWS):
		var index := page * ROWS + i
		var record: Dictionary = reports[index]
		var tint: Color = app.LOW
		if not record.has("cause"):
			tint = app.MINT if (record.attacker == app.me) == record.won else app.RED
		var area := Rect2(x, y, WIDTH - 166, 50)
		var hot := target(area, "record_" + str(index))
		if hot or record == expanded:
			panel(area, Color("1a353d"), app.LINE, 4, false)
		text_at(x + 10, y + 32, app.fmt(record.time), 17, app.LOW, app.body, 0, 67)
		text_at(x + 85, y + 32, app.combat.result(app, record), 19, tint, app.bold, 0, 381)
		btn(Rect2(b.end.x - 130, y + 3, 106, 44), "alert" + str(record.target), L.t("army.on_map"), false, 16)
		if record == expanded:
			text_at(x + 10, y + 73, app.combat.reason(app, record), 18, app.BONE, app.body, 0, WIDTH - 70)
			text_at(x + 10, y + 99, app.combat.losses(app, record), 17, app.LOW, app.body, 0, WIDTH - 70)
			y += 60
		y += 54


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
	var b := popup(app, "", WIDTH, 354)
	_header(b)
	var x := b.position.x + 21.
	var y := b.position.y + 83.
	for i in LINES.size():
		var r := Rect2(x, y + i * 75, 206, 66)
		var hot := target(r, "muster_line_" + str(i))
		if i == line or hot:
			panel(r, Color("243e42"), app.GOLD if i == line else app.LINE, 4, false)
		app.sea.structures.icon(app, Muster.PLANTS[i], point(r.position + Vector2(27, 32)), 39. * scale)
		var q: Dictionary = player.production[i]
		var item := L.t(LINES[i])
		var clock: bool = i != line and q.quantity > 0 and q.end > g.s.t
		text_at(x + 53, r.position.y + (28 if clock else 40), item, 18, app.GOLD if line == i else app.BONE, app.bold, 0, 145)
		if clock:
			text_at(x + 53, r.position.y + 52, app.fmt(q.end - g.s.t), 16, app.MINT, app.body, 0, 140)
	x += 226.
	var width := WIDTH - 270.
	var id := str(line)
	var title := L.t("muster.primary" if line == Muster.SHIP else "muster.count") % [ready, limit]
	if not facilities:
		title = L.t(Muster.Works.NAMES[plant])
	text_at(x, y + 27, title, 21, app.BONE, app.bold, 0, width)
	wrap_text(x, y + 57, L.t("muster.how" + id), width, 17, app.LOW, 23)
	if not facilities:
		var existing := _inactive_plant(g, f, plant)
		if existing < 0:
			_price(x, y + 134, width, Muster.Works.GOLD[plant], Muster.Works.COST[plant],
					false, Muster.Works.duration(g, f, plant))
		else:
			var work: Dictionary = g.s.works[existing]
			var left: int = work.end - g.s.t
			var linked := Muster.Works.supplied(g, work, f)
			var status := L.t("muster.underway") % left if linked and left > 0 else L.t("muster.link")
			text_at(x, y + 141, status, 17, app.MINT if linked else app.GOLD, app.body, 0, width)
		var action := L.t("muster.place" if existing < 0 else "army.on_map")
		btn(Rect2(x, y + 167, width, 51), "muster_build_" + id, action, true, 18)
		return
	var material: int = Muster.FOOD[line] if Muster.FOOD[line] else Muster.WOOD[line]
	_price(x, y + 115, width, Muster.GOLD[line], material, Muster.FOOD[line] > 0, Muster.SECONDS[line])
	var full: bool = queue.quantity >= mini(limit - ready, Muster.MAX_QUEUE)
	var poor := not Muster.affordable(player, line)
	var label := L.t("muster.full" if full else "muster.missing" if poor else "muster.add")
	btn(Rect2(x, y + 146, 192, 50), "muster_add_" + id, label, not full and not poor, 18, full or poor)
	var auto_label := L.t("muster.loop_on" if queue.repeat else "muster.loop_off")
	btn(Rect2(x + 203, y + 146, width - 203, 50), "muster_auto_" + id, auto_label, queue.repeat, 16)
	y = b.end.y - 58.
	if queue.quantity:
		var time: int = queue.end - g.s.t
		var status := L.t("muster.queue") % [queue.quantity, time] if time > 0 else L.t("muster.await") % queue.quantity
		text_at(b.position.x + 26, y + 28, status, 18, app.MINT, app.body, 0, WIDTH - 220)
		btn(Rect2(b.end.x - 180, y, 156, 42), "muster_cancel_" + id, L.t("muster.cancel"), false, 17)
	elif queue.repeat:
		center(b.get_center().x, y + 28, L.t("muster.pause"), 17, app.LOW, app.body, WIDTH - 48)
	else:
		center(b.get_center().x, y + 28, L.t("muster.repeat_tip"), 17, app.LOW, app.body, WIDTH - 48)


func draw(owner):
	app = owner
	match tab:
		FRONTS:
			_overview(_fronts(app.game, app.me))
		PRODUCTION:
			_production()
		HISTORY:
			_history(app.game.s.f[app.me].reports)
