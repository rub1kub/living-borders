extends RefCounted
const L = preload("res://i18n/catalog.gd")
var _ui = preload("res://ui/dialog_layout.gd").new()
const T = preload("res://treaties.gd")
const PER_PAGE = 6
const TABS = ["envoy.tab0", "envoy.tab1", "envoy.tab2"]
const TRADE = [T.BUY_FOOD, T.BUY_WOOD, T.SELL_FOOD, T.SELL_WOOD, T.FOOD, T.WOOD]
const LABELS = {
	T.FOOD: "diplomacy.give_4_food_for_4_wood_2",
	T.WOOD: "diplomacy.give_4_wood_for_4_food_2",
	T.BUY_FOOD: "envoy.buy_food", T.BUY_WOOD: "envoy.buy_wood",
	T.SELL_FOOD: "envoy.sell_food", T.SELL_WOOD: "envoy.sell_wood"
}
const REVERSE = {
	T.FOOD: T.WOOD, T.WOOD: T.FOOD,
	T.BUY_FOOD: T.SELL_FOOD, T.BUY_WOOD: T.SELL_WOOD,
	T.SELL_FOOD: T.BUY_FOOD, T.SELL_WOOD: T.BUY_WOOD
}

var _partner := -1
var _page := 0
var _tab := 0
var _confirm := false


func reset():
	_partner = -1
	_tab = 0
	_page = 0
	_confirm = false


func handle(app, key: String) -> bool:
	if app.popup != "diplomacy" or not key.begins_with("envoy_"):
		return false
	_confirm = false
	match key:
		"envoy_previous": _page -= 1
		"envoy_next": _page += 1
		"envoy_break": _confirm = true
		"envoy_keep": _tab = 0
		"envoy_inspect":
			app.popup = "country"
		"envoy_tab0", "envoy_tab1", "envoy_tab2": _tab = int(key.right(1))
	return true


func offer_title(kind: int) -> String:
	match kind:
		T.PEACE: return L.t("hud.truce")
		T.ALLIANCE: return L.t("envoy.alliance")
		T.TRIBUTE: return L.t("envoy.tribute")
		T.GIFT, T.GOLD_GIFT: return L.t("hud.gift")
	return L.t("hud.trade")


func _terms(g, kind: int, incoming := false) -> String:
	match kind:
		T.PEACE: return L.t("diplomacy.truce_for_s") % T.duration(g, kind)
		T.ALLIANCE: return L.t("envoy.pact") % T.duration(g, kind)
		T.TRIBUTE: return L.t("envoy.receive" if incoming else "envoy.pay") % T.duration(g, kind)
		T.GIFT: return L.t("diplomacy.receive_3_food_as_a_gift" if incoming else "diplomacy.gift_3_food")
		T.GOLD_GIFT: return L.t("envoy.take_gold" if incoming else "envoy.give_gold")
	return L.t(LABELS[REVERSE[kind] if incoming else kind])


func _mood(trust):
	if trust >= 20:
		return L.t("diplomacy.friendly")
	return L.t("diplomacy.hostile") if trust <= -20 else L.t("diplomacy.neutral")


func _trust(g, me: int, f: int) -> String:
	var score = g.s.relations[g.edge(me, f)]
	return L.t("envoy.trust") % (("+" if score > 0 else "") + str(score))


func _relation(app, f: int) -> Dictionary:
	var g = app.game
	var id = g.edge(app.me, f)
	if g.allied(app.me, f):
		return {"label": L.t("envoy.our_team"), "ink": app.MINT}
	if g.treaties.alliance(g, app.me, f):
		var left = app.fmt(g.s.alliances[id][2] - g.s.t)
		return {"label": L.t("envoy.pact_end") % left, "ink": app.MINT}
	if g.peace(app.me, f):
		return {"label": L.t("envoy.truce_end") % app.fmt(g.s.truce[id] - g.s.t), "ink": app.MINT}
	# Sentiment alone can still be positive while an army is approaching.
	var outgoing := false
	for order in g.s.jobs:
		if order.kind != g.ATTACK:
			continue
		var owner: int = g.s.who[order.b]
		if order.f == f and owner == app.me:
			return {"label": L.t("envoy.attacked"), "ink": app.RED}
		if order.f == app.me and owner == f:
			outgoing = true
	if outgoing:
		return {"label": L.t("envoy.attacking"), "ink": app.GOLD}
	return {"label": _mood(g.s.relations[id]), "ink": app.LOW}


# The two most common paths use only cards already played.
func _paths(g, cards: Array) -> String:
	var counts := {}
	for card in cards.size():
		if cards[card] > 0:
			var path = g.path_index(card / 3)
			counts[path] = counts.get(path, 0) + cards[card]
	if counts.is_empty():
		return L.t("envoy.start")
	var paths = counts.keys()
	paths.sort_custom(func(a, b): return counts[a] > counts[b] if counts[a] != counts[b] else a < b)
	var names := PackedStringArray()
	for path in paths.slice(0, 2):
		names.append(L.t(g.Deck.PATHS[path]))
	return "  ·  ".join(names)


func _allies(g, f: int) -> String:
	if g.s.teams:
		return L.t("envoy.team") % (g.s.sides[f] + 1)
	var names := []
	for seat in g.seats:
		if g.treaties.alliance(g, seat, f):
			names.append(g.country(seat))
	if names.is_empty():
		return L.t("envoy.alone")
	return L.t("envoy.with") % names[0] + (L.t("envoy.others") % (names.size() - 1) if names.size() > 1 else "")


func _population(g, f: int) -> int:
	var people := 0
	for i in g.s.who.size():
		if i != g.BEACON and g.s.who[i] == f:
			people += g.s.villages[i].n
	return people


# This sheet is equally useful in duels. It never needs the opponent's private snapshot.
func inspect(app, partner: int):
	var g = app.game
	if not g.alive(partner) or partner == app.me:
		return
	var p = g.s.f[partner]
	var home = g.capital(partner)
	var b = _ui.popup(app, g.country(partner), 620, 478)
	var x = b.get_center().x
	var y = b.position.y
	var relation = _relation(app, partner)
	var status = _allies(g, partner)
	_ui.center(x, y + 81, relation.label + "   ·   " + status, 18,
		relation.ink if relation.ink != app.LOW else app.C[partner], app.bold, 548)
	var fields = [
		["envoy.cap", g.title(home)], ["envoy.guard", str(g.defence(home))],
		["envoy.cities", str(g.count(partner))], ["envoy.people", str(_population(g, partner))],
		["envoy.era", g.Chronicle.title(p.era)], ["envoy.style", _paths(g, p.cards)]
	]
	for j in fields.size():
		var left = x - 280 + 286 * (j % 2)
		var top = y + 103 + 72 * (j / 2)
		_ui.text_at(left + 8, top + 17, L.t(fields[j][0]), 17, app.LOW, app.body, 0, 258)
		_ui.text_at(left + 8, top + 46, fields[j][1], 22, app.BONE, app.bold, 0, 258)
	_ui.panel(Rect2(x - 280, y + 320, 560, 63), Color("192f36"), app.LINE, 4, false)
	for j in 3:
		var label = L.t(["era.army", "era.power", "era.resist"][j])
		_ui.center(x + (j - 1) * 184, y + 359, label + "  " + str(p.skills[j]), 19, app.BONE, app.bold, 168)
	if g.countries() >= 3 and g.alive(app.me) and g.s.winner < 0:
		_ui.btn(Rect2(x - 165, y + 402, 330, 50), "talk" + str(partner), L.t("hud.diplomacy"), true)
	else:
		var hint := "envoy.duel" if g.countries() == 2 and g.s.winner < 0 else "envoy.unavailable"
		_ui.center(x, y + 435, L.t(hint), 17, app.LOW, app.body, 550)


# Direct routes first, then distance between capitals. Offers never reorder targets.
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


func _remaining(g, offer: Array) -> int:
	if not offer:
		return 0
	var left: int = maxi(0, offer[2] - g.s.t)
	return mini(left, T.duration(g, offer[3])) if offer[3] in T.DURATION else left


func _contact(app, rect: Rect2, f: int):
	var g = app.game
	var selected = _partner == f
	var id = g.edge(app.me, f)
	var offer = g.s.offers.get(id, [])
	var remaining = _remaining(g, offer)
	var incoming = remaining > 0 and offer[1] == app.me
	var relation := _relation(app, f)
	var status: String = relation.label
	var tint: Color = relation.ink
	if remaining > 0:
		status = offer_title(offer[3]) if incoming else L.t("diplomacy.awaiting_reply")
		status += "  ·  " + str(remaining) + L.t("hud.s")
		tint = app.GOLD if incoming else app.LOW
	var hover = _ui.target(rect, "block" if selected else "talk" + str(f))
	var fill = Color("365054") if hover or selected else Color("192f36")
	if incoming and not selected:
		fill = Color("493d2b") if hover else Color("382f26")
	_ui.panel(rect, fill, app.GOLD if selected or hover or incoming else Color("43585a"), 4, false)
	var x := rect.position.x
	var y := rect.position.y
	app.draw_rect(_ui.box(Rect2(x + 10, y + 11, 5, rect.size.y - 22)), app.C[f])
	var name: String = _ui.fit_name(g.country(f), app.bold, 19, rect.size.x - 40)
	_ui.text_at(x + 26, y + 24, name, 19, app.BONE, app.bold, 0, rect.size.x - 40)
	_ui.text_at(x + 26, y + 48, status, 16, tint, app.body, 0, rect.size.x - 40)


func _list(app, b: Rect2, contacts: Array):
	var pages := ceili(contacts.size() / float(PER_PAGE))
	_page = clampi(_page, 0, pages - 1)
	var first := _page * PER_PAGE
	var x := b.position.x + 24
	var y := b.position.y + 74
	for index in range(first, mini(contacts.size(), first + PER_PAGE)):
		var rect := Rect2(x, y + (index - first) * 68, 286, 62)
		_contact(app, rect, contacts[index].f)
	if pages > 1:
		for index in contacts.size():
			if index / PER_PAGE == _page or contacts[index].f == _partner:
				continue
			var f = contacts[index].f
			var offer = app.game.s.offers.get(app.game.edge(app.me, f), [])
			if offer and offer[1] == app.me and _remaining(app.game, offer) > 0:
				_ui.btn(Rect2(x, y - 53, 286, 42), "talk" + str(f),
					L.t("envoy.next_offer") % _ui.fit_name(app.game.country(f), app.bold, 17, 150), true, 17)
				break
		_ui.btn(Rect2(x, y + 416, 104, 43), "envoy_previous", L.t("envoy.previous"), false, 17, _page == 0)
		_ui.center(x + 143, y + 444, "%d / %d" % [_page + 1, pages], 17, app.LOW, app.bold, 72)
		_ui.btn(Rect2(x + 182, y + 416, 104, 43), "envoy_next", L.t("envoy.next"), false, 17, _page == pages - 1)


func _line(app, x, y, message: String, tint = null, size := 17):
	_ui.center(x, y, message, size, app.LOW if tint == null else tint, app.body, 586)


func _stock(app, x, y, cost := Vector3i.ZERO):
	var p = app.game.s.f[app.me]
	var values := [p.g, p.w, p.gold]
	_ui.text_at(x - 204, y, L.t("envoy.stock"), 18, app.LOW, app.body, 0, 126)
	for j in 3:
		var left = x - 53 + 100 * j
		_ui.icon(["food", "wood", "gold"][j], left, y - 6, 23)
		var color = app.RED if values[j] < cost[j] else app.BONE
		_ui.text_at(left + 17, y, str(values[j]), 18, color, app.bold, 0, 62)


func _offer_button(app, rect: Rect2, kind: int):
	var p = app.game.s.f[app.me]
	var missing = not T.affordable(p, T.COST[kind])
	var label := _terms(app.game, kind)
	if kind in [T.PEACE, T.ALLIANCE]:
		label = L.t("envoy.propose" if kind == T.PEACE else "envoy.propose_alliance") % T.duration(app.game, kind)
	_ui.btn(rect, "treaty" + str(kind), label, false, 18, missing)


func _rules(g, kind: int) -> String:
	if kind == T.ALLIANCE:
		return L.t("envoy.pact_rule")
	if kind in T.DURATION:
		return L.t("envoy.peace_rule")
	if kind in TRADE:
		return L.t("envoy.trade_rule")
	return L.t("envoy.gift_rule")


func _limit(g) -> String:
	if g.s.beacon:
		return L.t("envoy.beacon_rule")
	return L.t("envoy.team_rule" if g.s.teams else "envoy.win_rule")


func _agreements(app, x, y):
	var g = app.game
	var me = app.me
	if g.allied(me, _partner):
		_line(app, x, y + 76, L.t("envoy.fixed_ally"), app.MINT, 23)
		_line(app, x, y + 123, L.t("envoy.fixed"))
		return
	if T.duration(g, T.PEACE) <= 0:
		_line(app, x, y + 89, L.t("envoy.open"), app.LOW, 20)
		return
	if g.treaties.alliance(g, me, _partner):
		_line(app, x, y + 49, L.t("envoy.pact_rule"), app.MINT, 19)
		_line(app, x, y + 90, _limit(g))
		_ui.btn(Rect2(x - 164, y + 145, 328, 52), "envoy_break", L.t("envoy.break"))
		return
	if g.peace(me, _partner):
		_line(app, x, y + 40, L.t("envoy.peace_rule"), app.MINT, 19)
	else:
		_offer_button(app, Rect2(x - 295, y, 251, 54), T.PEACE)
		_offer_button(app, Rect2(x - 34, y, 329, 54), T.TRIBUTE)
		_line(app, x, y + 83, L.t("envoy.peace_rule"))
	if g.s.teams:
		_line(app, x, y + 157, L.t("envoy.fixed"))
	else:
		_offer_button(app, Rect2(x - 295, y + 110, 590, 54), T.ALLIANCE)
		_line(app, x, y + 195, L.t("envoy.pact_rule"))
	_line(app, x, y + 225, _limit(g))
	_stock(app, x, y + 263)


func _propose(app, x, y):
	for j in TABS.size():
		var rect := Rect2(x - 295 + j * 200, y, 190, 46)
		_ui.btn(rect, "envoy_tab" + str(j), L.t(TABS[j]), j == _tab, 18)
	y += 70
	match _tab:
		0:
			_agreements(app, x, y)
		1:
			for j in TRADE.size():
				var rect := Rect2(x - 295 + (j % 2) * 300, y + (j / 2) * 64, 290, 54)
				_offer_button(app, rect, TRADE[j])
			_line(app, x, y + 220, L.t("envoy.trade_rule"))
			_stock(app, x, y + 263)
		2:
			_offer_button(app, Rect2(x - 295, y + 22, 290, 54), T.GIFT)
			_offer_button(app, Rect2(x + 5, y + 22, 290, 54), T.GOLD_GIFT)
			_line(app, x, y + 124, L.t("envoy.gift_rule"), app.BONE, 19)
			_line(app, x, y + 165, L.t("envoy.bot_rule"))
			_stock(app, x, y + 263)


func _breaking(app, x, y):
	var g = app.game
	var id = g.edge(app.me, _partner)
	_ui.center(x, y + 60, L.t("envoy.break"), 26, app.BONE, app.head, 560)
	_line(app, x, y + 122, L.t("envoy.notice") % g.treaties.notice(g, id), app.BONE, 19)
	_line(app, x, y + 166, L.t("envoy.penalty"), app.RED, 19)
	_ui.btn(Rect2(x - 295, y + 220, 290, 56), "envoy_keep", L.t("envoy.keep"), true)
	_ui.btn(Rect2(x + 5, y + 220, 290, 56), "treaty7", L.t("envoy.break"))


# Show a trade from the local player's perspective, including client-side affordability.
func _pending(app, x, y, offer, remaining):
	var incoming = offer[1] == app.me
	var kind = offer[3]
	var message = L.t("diplomacy.incoming_offer" if incoming else "diplomacy.awaiting_reply")
	var tint = app.RED if remaining <= 4 else app.GOLD
	var p = app.game.s.f[app.me]
	var missing = not T.affordable(p, -T.COST[kind] if incoming else T.COST[kind])
	_ui.center(x, y + 34, message + "   ·   " + str(remaining) + L.t("hud.s"), 21, tint, app.bold, 560)
	_ui.center(x, y + 94, _terms(app.game, kind, incoming), 26, app.BONE, app.head, 572)
	_line(app, x, y + 139, _rules(app.game, kind), app.BONE, 19)
	if kind in T.DURATION:
		_line(app, x, y + 172, _limit(app.game))
	if kind != T.PEACE and kind != T.ALLIANCE:
		_stock(app, x, y + 215, -T.COST[kind] if incoming else T.COST[kind])
	if not incoming:
		_ui.btn(Rect2(x - 173, y + 257, 346, 56), "treaty5", L.t("diplomacy.withdraw_offer"))
		return
	_ui.btn(Rect2(x - 295, y + 257, 290, 56), "treaty5", L.t("diplomacy.decline"))
	_ui.btn(
		Rect2(x + 5, y + 257, 290, 56), "treaty4",
		L.t("diplomacy.low_on_supplies" if missing else "diplomacy.accept"), not missing, 19, missing
	)
	_line(app, x, y + 349, L.t("envoy.refuse"))


func draw(app, other: int):
	var g = app.game
	var me = app.me
	if me == other or not g.alive(me) or not g.alive(other) or g.s.winner >= 0:
		return
	if g.countries() < 3:
		inspect(app, other)
		return
	var contacts = _contacts(g, me)
	if other != _partner:
		# Comparing partners should not send a trader back to the first tab.
		_confirm = false
		_partner = other
		_page = contacts.find_custom(func(c): return c.f == other) / PER_PAGE
	var b = _ui.popup(app, L.t("hud.diplomacy"), 956, 560)
	_list(app, b, contacts)
	var x = b.end.x - 319
	var y = b.position.y + 74
	var id = g.edge(me, other)
	var relation := _relation(app, other)
	_ui.text_at(x - 295, y + 26, _ui.fit_name(g.country(other), app.head, 26, 405), 26, app.BONE, app.head, 0, 405)
	_ui.btn(Rect2(x + 132, y, 163, 43), "envoy_inspect", L.t("envoy.inspect"), false, 17)
	_ui.text_at(x - 295, y + 65, relation.label, 19, relation.ink, app.bold, 0, 345)
	_ui.text_at(x + 295, y + 65, _trust(g, me, other), 18, app.LOW, app.body, 2, 220)
	var offer = g.s.offers.get(id, [])
	var remaining = _remaining(g, offer)
	if _confirm and not g.treaties.alliance(g, me, other):
		_confirm = false
	if _confirm:
		_breaking(app, x, y + 90)
	elif remaining > 0:
		_pending(app, x, y + 90, offer, remaining)
	else:
		_propose(app, x, y + 90)
