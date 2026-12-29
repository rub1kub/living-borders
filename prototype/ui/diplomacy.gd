extends RefCounted
const L = preload("res://i18n/catalog.gd")
const T = preload("res://treaties.gd")
const COLUMNS = 3
const STEP_X = 236
const STEP_Y = 60
const GAP = 8
const INNER = COLUMNS * STEP_X - GAP
const HALF = INNER * .5
const OFFER_NAMES = ["hud.truce", "hud.trade", "hud.trade", "hud.gift"]
const ACTIONS = [T.PEACE, T.FOOD, T.GIFT, T.WOOD]


func _name(g, f):
	var title = g.country(f)
	return title if title else L.t("hud.rival") + " " + str(f + 1)


func _mood(trust):
	if trust >= 20:
		return L.t("diplomacy.friendly")
	return L.t("diplomacy.hostile") if trust <= -20 else L.t("diplomacy.neutral")


# Direct routes first, then distance between capitals. Offers never reorder the targets.
func _contacts(g, me):
	var nearby = {}
	for i in g.reach(me):
		if i != g.BEACON:
			nearby[g.s.who[i]] = true
	var sites = g.positions
	var home = sites[g.capital(me)]
	var contacts = []
	for f in g.seats:
		if f == me or not g.alive(f):
			continue
		var distance = home.distance_squared_to(sites[g.capital(f)])
		contacts.append({"f": f, "near": nearby.has(f), "distance": distance})
	contacts.sort_custom(
		func(a, b):
			if a.near != b.near:
				return a.near
			return a.distance < b.distance if a.distance != b.distance else a.f < b.f
	)
	return contacts


func _remaining(g, offer):
	if not offer:
		return 0
	var deadline = mini(offer[2], g.open_at) if g.s.beacon and offer[3] == T.PEACE else offer[2]
	return maxi(0, deadline - g.s.t)


func _contact(app, rect, contact, selected):
	var g = app.game
	var f = contact.f
	var id = g.edge(app.me, f)
	var offer = g.s.offers.get(id, [])
	var remaining = _remaining(g, offer)
	var incoming = remaining > 0 and offer[1] == app.me
	var status = ""
	var tint = app.LOW
	if remaining > 0:
		status = L.t("diplomacy.awaiting_reply")
		if incoming:
			status = "←  " + L.t(OFFER_NAMES[offer[3]])
			tint = app.GOLD
		status += "  ·  " + str(remaining) + L.t("hud.s")
	elif g.allied(app.me, f):
		status = L.t("teams.ally")
		tint = app.MINT
	elif g.peace(app.me, f):
		status = L.t("hud.truce") + "  " + app.fmt(g.s.truce[id] - g.s.t)
		tint = app.MINT
	elif contact.near:
		status = L.t("hud.route_open")

	var hover = app.target(rect, "block" if selected else "talk" + str(f))
	var fill = Color("365054") if hover else Color("192f36")
	if selected:
		fill = app.GOLD
	elif incoming:
		fill = Color("493d2b") if hover else Color("382f26")
	app.panel(rect, fill, app.GOLD if selected or hover or incoming else Color("43585a"), 4, false)
	var mark = rect.position + Vector2(17, rect.size.y * .5)
	app.diamond(mark, 10, app.DARK)
	app.diamond(mark, 7, app.C[f])
	var x = rect.position.x + 34
	var y = rect.position.y
	var width = rect.size.x - 42
	var ink = app.DARK if selected else app.BONE
	app.text_at(x, y + (22 if status else 33), _name(g, f), 18, ink, app.bold, 0, width)
	if status:
		app.text_at(x, y + 44, status, 16, app.DARK if selected else tint, app.body, 0, width)


func _propose(app, x, y, left, truce):
	var p = app.game.s.f[app.me]
	var labels = [
		L.t("diplomacy.truce_for_s") % left,
		L.t("diplomacy.give_4_food_for_4_wood_2"),
		L.t("diplomacy.give_4_wood_for_4_food_2"),
		L.t("diplomacy.gift_3_food")
	]
	if left <= 0:
		labels[0] = L.t("diplomacy.beacon_open_no_more_truces")
	elif truce:
		labels[0] = L.t("diplomacy.truce_in_effect")
	var width = (INNER - GAP) * .5
	for i in ACTIONS.size():
		var k = ACTIONS[i]
		var cost = T.COST[k]
		var disabled = (k == T.PEACE and (left <= 0 or truce)) or p.g < cost.x or p.w < cost.y
		var rect = Rect2(x - HALF + (i % 2) * (width + GAP), y + (56 if i >= 2 else 0), width, 48)
		app.btn(rect, "treaty" + str(k), labels[k], false, 18, disabled)
	app.center(x, y + 134, L.t("diplomacy.your_neighbor_has_16_seconds_to"), 16, app.LOW)


## Terms shown from the point of view of the current player.
func _pending(app, x, y, offer, remaining, left):
	var incoming = offer[1] == app.me
	var details = [
		L.t("diplomacy.truce_for_s") % left,
		L.t("diplomacy.get_4_food_for_4_wood") if incoming else L.t("diplomacy.give_4_food_for_4_wood"),
		L.t("diplomacy.get_4_wood_for_4_food") if incoming else L.t("diplomacy.give_4_wood_for_4_food"),
		L.t("diplomacy.receive_3_food_as_a_gift") if incoming else L.t("diplomacy.gift_3_food")
	]
	var message = L.t("diplomacy.incoming_offer") if incoming else L.t("diplomacy.awaiting_reply")
	var tint = app.RED if remaining <= 4 else app.GOLD if incoming else app.LOW
	app.center(x, y + 19, message + "   ·   " + str(remaining) + L.t("hud.s"), 18, tint, app.bold)
	app.center(x, y + 59, details[offer[3]], 25, app.BONE, app.head, INNER)
	if not incoming:
		app.btn(Rect2(x - 160, y + 84, 320, 52), "treaty5", L.t("diplomacy.withdraw_offer"), false, 18)
		return
	var p = app.game.s.f[app.me]
	var cost = T.COST[offer[3]]
	var missing = p.g < -cost.x or p.w < -cost.y
	app.btn(Rect2(x - 238, y + 84, 232, 52), "treaty5", L.t("diplomacy.decline"), false, 18)
	app.btn(
		Rect2(x + 6, y + 84, 232, 52),
		"treaty4",
		L.t("diplomacy.low_on_supplies") if missing else L.t("diplomacy.accept"),
		not missing,
		18,
		missing
	)


func draw(app, other):
	var g = app.game
	var me = app.me
	if me == other or not g.alive(me) or not g.alive(other) or g.countries() < 3 or g.s.winner >= 0:
		return
	var contacts = _contacts(g, me)
	var rows = ceili(contacts.size() / float(COLUMNS))
	var b = app.base_window(L.t("hud.diplomacy"), INNER + 48, 280 + rows * STEP_Y)
	var x = b.get_center().x
	var y = b.position.y + 68
	for row in rows:
		var start = row * COLUMNS
		var count = mini(COLUMNS, contacts.size() - start)
		var first = x - (count * STEP_X - GAP) * .5
		for col in count:
			var contact = contacts[start + col]
			var rect = Rect2(first + col * STEP_X, y, STEP_X - GAP, STEP_Y - 6)
			_contact(app, rect, contact, contact.f == other)
		y += STEP_Y

	var id = g.edge(me, other)
	var truce = g.peace(me, other)
	var mood = _mood(g.s.relations.get(id, 0))
	if g.allied(me, other):
		mood = L.t("teams.ally")
	elif truce:
		mood += L.t("diplomacy.truce_ends_in") + app.fmt(g.s.truce[id] - g.s.t)
	app.text_at(x - HALF, y + 34, _name(g, other), 25, app.BONE, app.head, 0, HALF - 20)
	app.text_at(x + HALF, y + 32, mood, 18, app.MINT if truce else app.LOW, app.bold, 2, HALF + 10)
	var offer = g.s.offers.get(id, [])
	var remaining = _remaining(g, offer)
	var left = mini(60, g.open_at - g.s.t) if g.s.beacon else 60
	if remaining > 0:
		_pending(app, x, y + 54, offer, remaining, left)
	else:
		_propose(app, x, y + 54, left, truce)
