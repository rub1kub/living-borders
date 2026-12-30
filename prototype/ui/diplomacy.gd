extends "dialog_layout.gd"
## Both views share one map-side frame, a live status row and a contact strip.
const L = preload("res://i18n/catalog.gd")
const T = preload("res://treaties.gd")
const PER_PAGE = 4
const INNER := 476.
const COLUMN := 234.
const TABS = ["envoy.tab0", "envoy.tab1", "envoy.tab2"]
const TRADE = [T.BUY_FOOD, T.BUY_WOOD, T.SELL_FOOD, T.SELL_WOOD, T.FOOD, T.WOOD]
const LABELS = {
	T.FOOD: "envoy.swap_food", T.WOOD: "envoy.swap_wood",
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


func handle(owner, key: String) -> bool:
	if owner.popup not in ["country", "diplomacy"] or not key.begins_with("envoy_"):
		return false
	_confirm = false
	if key.begins_with("envoy_country_"):
		var seat := int(key.trim_prefix("envoy_country_"))
		if seat != owner.me and owner.game.alive(seat):
			owner.partner = seat
		return true
	match key:
		"envoy_previous": _page -= 1
		"envoy_next": _page += 1
		"envoy_break": _confirm = true
		"envoy_keep": _tab = 0
		"envoy_inspect": owner.popup = "country"
		"envoy_tab0", "envoy_tab1", "envoy_tab2": _tab = int(key.right(1))
		_: return false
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
	return L.t(LABELS[REVERSE[kind] if incoming else kind]).replace("\n", " ")


func _score(f: int, change := 0) -> String:
	var score := clampi(app.game.s.relations[app.game.edge(app.me, f)] + change, -100, 100)
	return ("+" if score > 0 else "") + str(score)


func _relation(f: int) -> Dictionary:
	var g = app.game
	var id = g.edge(app.me, f)
	if g.allied(app.me, f):
		return {"label": L.t("envoy.our_team"), "ink": app.MINT}
	if g.treaties.alliance(g, app.me, f):
		var left = app.fmt(g.s.alliances[id][2] - g.s.t)
		return {"label": L.t("envoy.pact_end") % left, "ink": app.MINT}
	if g.peace(app.me, f):
		return {"label": L.t("envoy.truce_end") % app.fmt(g.s.truce[id] - g.s.t), "ink": app.MINT}
	# Trust describes past decisions. It never authorises an attack.
	if not g.at_war(app.me, f):
		return {"label": L.t("diplomacy.neutral"), "ink": app.LOW}
	if f != _partner:
		return {"label": L.t("envoy.war"), "ink": app.RED}
	var outgoing := false
	for order in g.s.jobs:
		if order.kind != g.ATTACK:
			continue
		var owner: int = g.s.who[order.b]
		if order.f == f and owner == app.me:
			return {"label": L.t("envoy.attacked"), "ink": app.RED}
		if order.f == app.me and owner == f:
			outgoing = true
	return {"label": L.t("envoy.attacking" if outgoing else "envoy.war"), "ink": app.RED}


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
	return ", ".join(names)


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


func _remaining(g, offer: Array) -> int:
	if not offer:
		return 0
	var left := maxi(0, offer[2] - g.s.t)
	return mini(left, T.duration(g, offer[3])) if offer[3] in T.DURATION else left


# A new offer must not move the contact under the pointer. List accessible
# neighbours first and sort by capital distance within the two groups.
func _contacts(g, me: int) -> Array:
	var nearby := {}
	for i in g.reach(me):
		if i != g.BEACON:
			nearby[g.s.who[i]] = true
	var home: Vector2 = g.positions[g.capital(me)]
	var contacts := []
	for f in g.seats:
		if f != me and f != _partner and g.alive(f):
			contacts.append(f)
	contacts.sort_custom(func(a, b):
		if nearby.has(a) != nearby.has(b):
			return nearby.has(a)
		var da := home.distance_squared_to(g.positions[g.capital(a)])
		var db := home.distance_squared_to(g.positions[g.capital(b)])
		return da < db if da != db else a < b
	)
	return contacts


func _contact(rect: Rect2, f: int, details: bool):
	var g = app.game
	var offer: Array = g.s.offers.get(g.edge(app.me, f), [])
	var remaining := _remaining(g, offer)
	var incoming: bool = remaining > 0 and offer[1] == app.me
	var relation := _relation(f)
	var status: String = relation.label
	var ink: Color = relation.ink
	if remaining:
		status = offer_title(offer[3]) if incoming else L.t("diplomacy.awaiting_reply")
		status += "  " + str(remaining) + L.t("hud.s")
		ink = app.GOLD if incoming else app.LOW
	var key := "envoy_country_" if details and not incoming else "talk"
	var hover := target(rect, key + str(f))
	var fill := Color("382f26") if incoming else Color("192f36")
	panel(rect, Color("30484c") if hover else fill, app.GOLD if hover or incoming else Color("42575a"), 4, false)
	var x := rect.position.x
	var y := rect.position.y
	app.sea.draw_banner(app, f, box(Rect2(x + 10, y + 17, 32, 20)))
	var room := rect.size.x - 62
	var label := fit_name(g.country(f), app.bold, 18, room)
	text_at(x + 52, y + 22, label, 18, app.BONE, app.bold, 0, room)
	text_at(x + 52, y + 44, status, 16, ink, app.body, 0, room if remaining else room - 48)
	if not remaining:
		text_at(rect.end.x - 9, y + 44, _score(f), 16, app.LOW, app.bold, 2, 44)


func _list(origin: Vector2, contacts: Array, details: bool):
	var g = app.game
	var pages := ceili(contacts.size() / float(PER_PAGE))
	_page = clampi(_page, 0, pages - 1)
	var first := _page * PER_PAGE
	var count := mini(PER_PAGE, contacts.size() - first)
	var x := origin.x
	var y := origin.y
	var urgent := -1
	var deadline := T.TTL + 1
	if pages > 1:
		for i in contacts.size():
			if i >= first and i < first + count:
				continue
			var f: int = contacts[i]
			var offer: Array = g.s.offers.get(g.edge(app.me, f), [])
			var left := _remaining(g, offer)
			if left > 0 and offer[1] == app.me and left < deadline:
				urgent = f
				deadline = left
		btn(Rect2(x + 220, y, 96, 42), "envoy_previous", L.t("envoy.previous"), false, 17, _page == 0)
		center(x + 348, y + 27, "%d / %d" % [_page + 1, pages], 17, app.LOW, app.bold, 60)
		btn(Rect2(x + 380, y, 96, 42), "envoy_next", L.t("envoy.next"), false, 17, _page == pages - 1)
	if urgent < 0:
		text_at(x, y + 28, L.t("envoy.contacts"), 18, app.LOW, app.bold, 0, 206)
	else:
		var name := fit_name(g.country(urgent), app.bold, 17, 95)
		btn(Rect2(x, y, 210, 42), "talk" + str(urgent), L.t("envoy.next_offer") % name, true, 17)
	for i in count:
		var rect := Rect2(x + (i % 2) * 242, y + 50 + (i / 2) * 61, COLUMN, 54)
		if count == 1:
			rect.size.x = INNER
		_contact(rect, contacts[first + i], details)


func _neutral() -> bool:
	var g = app.game
	return g.alive(app.me) and g.s.winner < 0 and not g.peace(app.me, _partner) and not g.at_war(app.me, _partner)


func _declare(rect: Rect2):
	if not app.game.can_declare(app.me, _partner):
		btn(rect, "block", L.t("envoy.protected") % app.fmt(app.game.peace_until), false, 17, true)
		return
	var hover := target(rect, "declare_" + str(_partner))
	panel(rect, Color("603a35") if hover else Color("392a2b"), app.RED if hover else Color("975f4c"), 4, false)
	var mid := rect.get_center()
	center(mid.x, mid.y + 6, L.t("envoy.declare"), 18, app.RED, app.bold, rect.size.x - 16)


func _war_confirmation(area: Rect2):
	var g = app.game
	var mid := area.get_center()
	center(mid.x, mid.y - 90, L.t("envoy.war_question"), 25, app.BONE, app.head, INNER)
	center(mid.x, mid.y - 43, L.t("envoy.war_effect"), 19, app.BONE, app.body, INNER)
	center(mid.x, mid.y - 9, L.t("envoy.war_trust") % _score(_partner, -30), 18, app.RED, app.body, INNER)
	if g.edge(app.me, _partner) in g.s.offers:
		center(mid.x, mid.y + 24, L.t("envoy.war_offer"), 17, app.LOW, app.body, INNER)
	# The confirm button is never underneath the original declaration button.
	btn(Rect2(area.position.x, mid.y + 75, COLUMN, 50), "declare_" + str(_partner),
		L.t("envoy.war_confirm"), false, 18)
	btn(Rect2(mid.x + 4, mid.y + 75, COLUMN, 50), "war_back", L.t("envoy.cancel"), true, 18)


# Public facts only. Two remaining countries may still declare war.
func _country(area: Rect2, available: bool):
	var g = app.game
	var p: Dictionary = g.s.f[_partner]
	var home: int = g.capital(_partner)
	var x := area.position.x
	var y := area.position.y
	var neutral := _neutral()
	var extra := 40. if not available and neutral else 0.
	var step := (area.size.y - 110. - extra) / 6.
	var info := [
		["envoy.cap", g.title(home)],
		["envoy.guard", str(g.defence(home))],
		["envoy.cities", str(g.count(_partner))],
		["envoy.people", str(_population(g, _partner))],
		["envoy.era", g.Chronicle.title(p.era)],
		["envoy.style", _paths(g, p.cards)]
	]
	text_at(x, y + 18, _allies(g, _partner), 18, app.LOW, app.body, 0, INNER)
	for j in info.size():
		var baseline := y + 18 + (j + 1) * step
		text_at(x, baseline, L.t(info[j][0]), 18, app.LOW, app.body, 0, 178)
		text_at(area.end.x, baseline, info[j][1], 19, app.BONE, app.bold, 2, 285)
	var skills := ["era.army", "era.power", "era.resist"]
	for j in 3:
		var value := L.t(skills[j]) + "  " + str(p.skills[j])
		center(x + 77 + j * 161, area.end.y - 55 - extra, value, 18, app.GOLD, app.bold, 153)
	if neutral:
		_declare(Rect2(x + 242 if available else x, area.end.y - 36, COLUMN if available else INNER, 46))
	if not available:
		var hint := "envoy.duel" if g.countries() == 2 and g.s.winner < 0 else "envoy.unavailable"
		center(area.get_center().x, area.end.y - 5 - extra, L.t(hint), 18, app.LOW, app.body, INNER)
		return
	var label = L.t("hud.diplomacy")
	var offer: Array = g.s.offers.get(g.edge(app.me, _partner), [])
	var left := _remaining(g, offer)
	if left > 0:
		label = L.t("envoy.inbox" if offer[1] == app.me else "diplomacy.awaiting_reply")
		label += "  " + str(left) + L.t("hud.s")
	btn(Rect2(x, area.end.y - 36, COLUMN if neutral else INNER, 46), "talk" + str(_partner), label, true)


func _balance(x: float, y: float, cost: Vector3i):
	var p: Dictionary = app.game.s.f[app.me]
	var values := [p.gold - cost.z, p.g - cost.x, p.w - cost.y]
	for j in 3:
		if values[j] < 0:
			var key: String = ["envoy.short_gold", "envoy.short_food", "envoy.short_wood"][j]
			center(x + INNER * .5, y, L.t(key) % -values[j], 18, app.RED, app.bold, INNER)
			return
	text_at(x, y, L.t("envoy.after"), 17, app.LOW, app.body, 0, 136)
	for j in 3:
		var left := x + 159 + 112 * j
		icon(["gold", "food", "wood"][j], left, y - 6, 23)
		text_at(left + 17, y, str(values[j]), 18, app.BONE, app.bold, 0, 76)


func _offer_button(rect: Rect2, kind: int):
	var g = app.game
	var missing := not T.affordable(g.s.f[app.me], T.COST[kind])
	var key := "treaty" + str(kind)
	var label: String
	if kind == T.PEACE:
		label = L.t("envoy.propose") % T.duration(g, kind)
	elif kind == T.TRIBUTE:
		label = L.t("envoy.tribute_terms") % T.duration(g, kind)
	elif kind in TRADE:
		label = L.t(LABELS[kind])
	else:
		label = _terms(g, kind)
	if not label.contains("\n"):
		btn(rect, key, label, false, 18, missing)
		return
	# Price and goods have independent space, including at 115% text size.
	var parts := label.split("\n", true, 1)
	var hover := target(rect, "block" if missing else key) and not missing
	var fill := Color("14282e") if missing else Color("365054") if hover else Color("20353b")
	panel(rect, fill, app.GOLD if hover else Color("66716a"), 4, false)
	var mid := rect.get_center()
	center(mid.x, mid.y - 5, parts[0], 18, app.DIM if missing else app.BONE, app.bold, rect.size.x - 16)
	center(mid.x, mid.y + 17, parts[1], 17, app.RED if missing else app.LOW, app.body, rect.size.x - 16)


func _rules(kind: int) -> String:
	if kind == T.ALLIANCE:
		return L.t("envoy.pact_rule")
	if kind == T.TRIBUTE:
		return L.t("envoy.tribute_rule")
	if kind in T.DURATION:
		return L.t("envoy.peace_rule")
	return L.t("envoy.trade_rule" if kind in TRADE else "envoy.gift_rule")


func _limit(g) -> String:
	if g.s.beacon:
		return L.t("envoy.beacon_rule")
	return L.t("envoy.team_rule" if g.s.teams else "envoy.win_rule")


func _line(area: Rect2, offset: float, message: String, tint = null, size := 17):
	center(area.get_center().x, area.position.y + offset, message, size,
		app.LOW if tint == null else tint, app.body, area.size.x)


func _agreements(area: Rect2):
	var g = app.game
	var x := area.position.x
	var y := area.position.y
	var gap := (area.size.y - 215.) * .25
	if g.allied(app.me, _partner):
		_line(area, 77, L.t("envoy.fixed_ally"), app.MINT, 21)
		_line(area, 112, L.t("envoy.fixed"))
		return
	if T.duration(g, T.PEACE) <= 0:
		_line(area, 62, L.t("envoy.open"), app.BONE, 19)
		if _neutral():
			_declare(Rect2(x, y + 95, INNER, 46))
		return
	if g.treaties.alliance(g, app.me, _partner):
		_line(area, 48, L.t("envoy.pact_rule"), app.MINT, 19)
		_line(area, 88, _limit(g))
		btn(Rect2(x, y + 138, INNER, 50), "envoy_break", L.t("envoy.break"))
		return
	var peace: bool = g.peace(app.me, _partner)
	if not peace:
		_offer_button(Rect2(x, y, COLUMN, 56), T.PEACE)
		_offer_button(Rect2(x + 242, y, COLUMN, 56), T.TRIBUTE)
	_line(area, 81 + gap, L.t("envoy.truce_rule" if peace else "envoy.choices"), app.MINT if peace else app.LOW)
	var neutral := _neutral()
	var row := y + 96 + gap * 2
	if neutral:
		_declare(Rect2(x if g.s.teams else x + 242, row, INNER if g.s.teams else COLUMN, 46))
	if g.s.teams:
		_line(area, 166 + gap * 3, L.t("envoy.fixed"))
	else:
		_offer_button(Rect2(x, row, COLUMN if neutral else INNER, 46), T.ALLIANCE)
		_line(area, 166 + gap * 3, L.t("envoy.pact_rule"))
	_line(area, 194 + gap * 3, _limit(g))


func _propose(area: Rect2):
	var x := area.position.x
	var y := area.position.y
	match _tab:
		0:
			_agreements(area)
		1:
			var step := (area.size.y - 34.) / 3.
			for j in TRADE.size():
				_offer_button(Rect2(x + (j % 2) * 242, y + (j / 2) * step, COLUMN, step - 7), TRADE[j])
			_line(area, area.size.y - 10, L.t("envoy.trade_rule"))
		2:
			_offer_button(Rect2(x, y + 14, COLUMN, 52), T.GIFT)
			_offer_button(Rect2(x + 242, y + 14, COLUMN, 52), T.GOLD_GIFT)
			_line(area, 114, L.t("envoy.gift_rule"), app.BONE, 19)
			_line(area, 149, L.t("envoy.bot_rule"))


func _breaking(area: Rect2):
	var g = app.game
	var id = g.edge(app.me, _partner)
	_line(area, 32, L.t("envoy.break"), app.BONE, 24)
	_line(area, 83, L.t("envoy.notice") % g.treaties.notice(g, id), app.BONE, 19)
	_line(area, 122, L.t("envoy.penalty") % _score(_partner, -25), app.RED, 18)
	btn(Rect2(area.position.x, area.end.y - 67, COLUMN, 52), "envoy_keep", L.t("envoy.keep"), true, 18)
	btn(Rect2(area.position.x + 242, area.end.y - 67, COLUMN, 52), "treaty7", L.t("envoy.break"), false, 18)


# Prices and affordability refer only to the local side of a pending exchange.
func _pending(area: Rect2, offer: Array, remaining: int):
	var incoming: bool = offer[1] == app.me
	var kind: int = offer[3]
	var cost: Vector3i = -T.COST[kind] if incoming else T.COST[kind]
	var missing := not T.affordable(app.game.s.f[app.me], cost)
	var message = L.t("diplomacy.incoming_offer" if incoming else "diplomacy.awaiting_reply")
	var x := area.position.x
	var bottom := area.end.y
	var action_y := bottom - 85
	var title: String = message + "   " + str(remaining) + L.t("hud.s")
	text_at(area.end.x, area.position.y - 29, title, 19, app.RED if remaining <= 4 else app.GOLD,
		app.bold, 2, 334)
	_line(area, 34, _terms(app.game, kind, incoming), app.BONE, 23)
	_line(area, 73, _rules(kind), app.LOW, 18)
	if kind in T.DURATION:
		_line(area, 103, _limit(app.game))
	if cost != Vector3i.ZERO:
		_balance(x, action_y - 19, cost)
	if not incoming:
		btn(Rect2(x, action_y, INNER, 50), "treaty5", L.t("diplomacy.withdraw_offer"))
		return
	btn(Rect2(x, action_y, COLUMN, 50), "treaty5", L.t("diplomacy.decline"))
	btn(Rect2(x + 242, action_y, COLUMN, 50), "treaty4",
		L.t("diplomacy.accept"), not missing, 19, missing)
	_line(area, area.size.y - 9, L.t("envoy.refuse") % _score(_partner, -4))


func _negotiations(area: Rect2):
	var g = app.game
	var offer: Array = g.s.offers.get(g.edge(app.me, _partner), [])
	var remaining := _remaining(g, offer)
	if _confirm and (remaining or not g.treaties.alliance(g, app.me, _partner)):
		_confirm = false
	btn(Rect2(area.position, Vector2(122, 45)), "envoy_inspect", L.t("envoy.inspect"), false, 17)
	var body := Rect2(area.position + Vector2(0, 59), area.size - Vector2(0, 59))
	if _confirm:
		_breaking(body)
	elif remaining:
		_pending(body, offer, remaining)
	else:
		for j in TABS.size():
			btn(Rect2(area.position.x + 130 + j * 118, area.position.y, 110, 45),
				"envoy_tab" + str(j), L.t(TABS[j]), j == _tab, 17)
		_propose(body)


func _sheet(owner, partner: int, details: bool):
	var g = owner.game
	if owner.me == partner or not g.alive(partner):
		return
	if partner != _partner or details:
		_confirm = false
	_partner = partner
	var available: bool = g.countries() >= 3 and g.alive(owner.me) and g.s.winner < 0
	var b := side(owner, g.country(partner))
	var x := b.position.x + 22
	var y := b.position.y
	var relation := _relation(partner)
	app.sea.draw_banner(app, partner, box(Rect2(x, y + 57, 35, 21)))
	text_at(x + 46, y + 75, relation.label, 18, relation.ink, app.bold, 0, 266)
	text_at(x + INNER, y + 75, L.t("envoy.trust") % _score(partner), 18, app.LOW, app.body, 2, 151)
	var contacts := _contacts(g, app.me) if available else []
	var list_y := b.end.y - (185 if contacts.size() > 2 else 124)
	var end_y := list_y - 15 if contacts else b.end.y - 34
	var body := Rect2(x, y + 96, INNER, end_y - y - 96)
	if owner.war_prompt == partner and g.can_declare(owner.me, partner):
		_war_confirmation(body)
	elif details or not available:
		_country(body, available)
	else:
		_negotiations(body)
	if contacts:
		_list(Vector2(x, list_y), contacts, details)


func inspect(owner, partner: int):
	_sheet(owner, partner, true)


func draw(owner, other: int):
	_sheet(owner, other, false)
