extends RefCounted
## Shared public forecast. A private reserve is consulted only on the receiving
## player's screen. No client orders are issued from this presentation code.
const L = preload("res://i18n/catalog.gd")
const Game = preload("res://game.gd")
var shown := PackedInt64Array()
var pressed := PackedInt64Array()
var support_terms := {}
var held_support := PackedInt64Array()


func _help(a, j: Dictionary, key: String) -> Dictionary:
	var plan := Game.Relief.offer(a.game, a.me, j.b)
	if plan:
		support_terms[key] = plan.terms
	return plan


func _journey(j: Dictionary, now: int) -> String:
	var eta := Game.Relief.in_transit(j, now)
	if eta > 0:
		return L.t("war.help_due") % eta
	if j.has("counter") and j.counter.arrival > now:
		return L.t("war.extra_due") % (j.counter.arrival - now)
	return ""


func _donors(g, plan: Dictionary) -> String:
	var towns := PackedStringArray()
	for troop in plan.troops:
		towns.append(g.title(troop.source) + " −" + str(troop.strength))
	return L.t("war.loan") % ", ".join(towns)


func danger(app) -> Dictionary:
	var first := {}
	var best := 1000000
	var g = app.game
	for j in g.s.jobs:
		if j.kind != Game.ATTACK or g.s.who[j.b] != app.me:
			continue
		var urgent: bool = g.forecast(j.b, j.power, j.end).wins
		var priority: int = (0 if urgent else 2000) + (0 if j.b == g.capital(app.me) else 1000)
		priority += j.end - g.s.t
		if priority < best:
			first = j
			best = priority
	return first


func warning(app, j: Dictionary):
	var g = app.game
	var state: Dictionary = g.forecast(j.b, j.power, j.end)
	var player: Dictionary = g.s.f[app.me]
	var manual: bool = state.militia and player.u >= 2 and not player.guard
	var automatic: bool = state.militia and player.guard and g.guard_plan([], app.me).has(j.b)
	var tone: Color = app.GOLD if automatic else app.RED if state.wins else app.MINT
	var x: float = app.size.x * .5
	var physical := maxf(.35, app.get_viewport_transform().x.x)
	var width := maxf(490., minf(302. / physical, 2. * (x - app.ledger.bounds.end.x - 16.)))
	var factor := width / 490.
	var b := Rect2(x - width * .5, 17, width, 59)
	var target := "alert" + str(j.b)
	app.panel(b, Color("392727fa") if state.wins and not automatic else app.INK, tone, 6)
	var over: bool = app.target(b, target)
	var place: String = L.t("battle.capital") if j.b == g.capital(app.me) else g.title(j.b)
	var clash: bool = g.s.t >= j.clash
	var label := L.t("battle.danger" if clash else "battle.approach") % [place, (j.end if clash else j.clash) - g.s.t]
	app.text_at(x - 230 * factor, 53, label, 20 * factor, app.BONE if over else tone, app.bold, 0, 264 * factor)
	var key := "relief" + str(j.b)
	var plan := _help(app, j, key) if state.wins and not automatic and not manual else {}
	if plan:
		app.btn(Rect2(x + 42 * factor, 23, 192 * factor, 47), key,
			L.t("war.gather") % plan.strength, true, 17 * factor)
	elif manual:
		app.btn(Rect2(x + 42 * factor, 23, 192 * factor, 47), "rally" + str(j.b), L.t("battle.rally"), true, 17 * factor)
	else:
		var status := "battle.auto" if automatic else "combat.at_risk" if state.wins else "battle.holding"
		var journey := _journey(j, g.s.t)
		app.text_at(x + 228 * factor, 53, journey if journey else L.t(status), 18 * factor, tone, app.bold, 2, 186 * factor)


func receipt(a, line: String, record: Dictionary):
	var success: bool = not record.has("cause") and (record.attacker == a.me) == record.won
	var tint: Color = a.MINT if success else a.RED
	var coins: int = record.get("loot", 0)
	var extra := 65 if coins else 0
	var width := clampf(a.bold.get_string_size(line, 0, -1, a.font_pixels(18)).x + 70 + extra, 265, 490)
	var box := Rect2(a.size.x*.5-width*.5,19,width,54)
	var hot: bool = a.target(box,"battle_report")
	a.panel(box, Color("20383b") if hot else a.INK, tint, 5)
	a.icon("guard" if success else "alarm",box.position.x+25,46,26)
	a.text_at(box.position.x+47,52,line,18,tint,a.bold,0,width-60-extra)
	if coins:
		a.icon("gold", box.end.x - 56, 46, 24)
		a.text_at(box.end.x - 40, 52, ("+" if success else "−") + str(coins), 18, tint, a.bold)


func marker(app, j: Dictionary, center: Vector2):
	var g = app.game
	var state: Dictionary = g.forecast(j.b, j.power, j.end)
	var defending: bool = g.s.who[j.b] == app.me
	var good: bool = (not state.wins) if defending else state.wins
	var tint: Color = app.MINT if good else app.RED
	if state.militia and not defending:
		tint = app.GOLD
	if app.me != j.f and not defending:
		tint = app.LOW
	var rect := Rect2((center - Vector2(83, 15)).round(), Vector2(166, 30))
	app.panel(rect, Color("10232af6"), tint, 4, false)
	# The flying pennant belongs to the approaching column. The shield
	# belongs to the town. Keep them in this order on both players' maps.
	var mast := rect.position + Vector2(10, 7)
	app.draw_line(mast, mast + Vector2(0, 16), app.BONE, 2.)
	app.draw_colored_polygon(PackedVector2Array([mast, mast + Vector2(13, 0),
		mast + Vector2(9, 4), mast + Vector2(13, 9), mast + Vector2(0, 9)]), app.C[j.f])
	app.center(center.x - 46, center.y + 6, str(state.power), 16, app.BONE, app.bold, 26)
	app.icon("guard", center.x - 20, center.y, 18)
	app.center(center.x + 3, center.y + 6, str(state.defence), 16, app.BONE, app.bold, 25)
	var clash: bool = g.s.t >= j.clash
	var clock := L.t("combat.left" if clash else "combat.in") % [(j.end if clash else j.clash) - g.s.t]
	app.center(center.x + 49, center.y + 6, clock, 15, tint, app.bold, 60)
	if not app.spectating and not app.sketching and not app.builder.active and not app.quote and not app.popup:
		app.target(rect, "alert" + str(j.b))


func _squads(units: int) -> String:
	# A localization gets the whole number phrase. In Russian 11–14 are
	# exceptions to the last-digit rule (21 отряд, 22 отряда, 12 отрядов).
	var form := "combat.squads"
	if L.current == "ru":
		if units % 100 not in [11, 12, 13, 14]:
			match units % 10:
				1: form = "combat.one"
				2, 3, 4: form = "combat.few"
	elif units == 1:
		form = "combat.one"
	return L.t(form) % units


func _support(r: Dictionary) -> String:
	var siege: int = r.get("siege", 0)
	var extra: int = r.power - r.get("units", r.get("u", 0)) - siege
	# Siege already includes artillery. Only show its contribution once.
	var guns: int = clampi(r.get("guns", 0), 0, siege)
	var parts := PackedStringArray()
	if extra:
		parts.append(L.t("combat.extra") % extra)
	if siege > guns:
		parts.append(L.t("combat.siege") % (siege - guns))
	if guns:
		parts.append(L.t("combat.guns") % guns)
	return "   ".join(parts)


func _stakes(g, i: int) -> String:
	if i == g.BEACON:
		return L.t("combat.beacon")
	return L.t("combat.elimination" if i == g.capital(g.s.who[i]) else "combat.district")


func _origin(a, d, site: int, left: float, top: float, clock: String, color: Color):
	var source := L.t("combat.start") % a.game.title(site)
	d.text_at(left, top + 109, d.fit_name(source, a.body, 18, 254), 18, a.BONE, a.body, 0, 254)
	d.text_at(left, top + 140, clock, 18, color, a.bold, 0, 254)


func _outlook(a, state: Dictionary) -> Array:
	if state.gap == 0:
		return [L.t("battle.tie_short"), a.RED]
	if not state.wins:
		return [L.t("battle.fort_due") if state.fort_due else L.t("combat.behind") % -state.gap, a.RED]
	if state.militia:
		return [L.t("combat.standby"), a.GOLD]
	return [L.t("combat.lead"), a.MINT]


func _declaration(a, d, i: int, f: int, x: float, top: float):
	var g = a.game
	var can: bool = g.can_declare(a.me, f)
	var prompt: bool = can and a.war_prompt == f
	var remote: bool = g.route(a.me, i) < 0
	var title := L.t("combat.required")
	var hint := L.t("envoy.war_effect")
	var key := "declare_" + str(f)
	var detail := L.t("combat.route_hint") if remote else ""
	if prompt:
		title = L.t("combat.enemy") % g.country(f)
		hint = L.t("envoy.war_cost")
		detail = L.t("envoy.war_offer" if g.edge(a.me, f) in g.s.offers else "combat.separate")
	elif not can:
		var id = g.edge(a.me, f)
		if g.treaties.alliance(g, a.me, f):
			title = L.t("envoy.pact_end") % a.fmt(g.s.alliances[id][2] - g.s.t)
			hint = L.t("combat.ally_hint")
		elif g.s.truce.get(id, 0) > g.s.t:
			title = L.t("envoy.truce_end") % a.fmt(g.s.truce[id] - g.s.t)
			hint = L.t("combat.truce_hint")
		else:
			title = L.t("rules.peace_until_00_50" if g.s.t < 50 else "rules.unavailable")
			hint = L.t("combat.truce_hint")
	d.text_at(x, top + 36, d.fit_name(title, a.bold, 21, 444), 21, a.GOLD, a.bold, 0, 444)
	d.text_at(x, top + 68, hint, 18, a.RED if prompt else a.BONE, a.body, 0, 476)
	if detail:
		d.text_at(x, top + 93, detail, 17, a.LOW, a.body, 0, 476)
	# A second click at the same point must cancel, never start a war.
	var first := Rect2(x, top + 110, 236, 46)
	var second := Rect2(x + 246, top + 110, 236, 46)
	if prompt:
		d.btn(first, "war_back", L.t("envoy.cancel"), false, 18)
		d.btn(second, key, L.t("envoy.war_confirm"), true, 18)
	else:
		d.btn(first, key, L.t("envoy.declare"), can, 18, not can)
		if g.countries() > 2:
			d.btn(second, "talk" + str(f), L.t("hud.diplomacy"), false, 18)


func attack(a, d, i: int, left: float, x: float, top: float):
	var g = a.game
	var f: int = g.s.who[i]
	if f >= 0 and not g.at_war(a.me, f):
		shown = PackedInt64Array()
		_declaration(a, d, i, f, x, top)
		return
	var r: Dictionary = g.rate(a.me, i, Game.ATTACK, a.assault_extra, a.march_origin)
	shown = g.march_terms(i, r)
	var diplomacy: bool = f >= 0 and g.countries() > 2
	var width := 318 if diplomacy else 482
	if diplomacy:
		d.btn(Rect2(x + 328, top + 110, 154, 46), "talk" + str(f), L.t("hud.diplomacy"), false, 17)
	if r.a < 0:
		if a.march_origin >= 0 and g.route(a.me, i) >= 0:
			d.text_at(x, top + 36, L.t("combat.lost_route"), 21, a.GOLD, a.bold, 0, 444)
			d.text_at(x, top + 73, L.t("combat.alternative"), 18, a.BONE, a.body, 0, 476)
			d.btn(Rect2(x, top + 110, width, 46), "bridgehead", L.t("combat.change_origin"), true, 18)
			return
		d.text_at(x, top + 34, L.t("combat.too_far"), 21, a.GOLD, a.bold, 0, 444)
		var road: String = r.err if r.err and r.err != L.t("rules.no_route_to_the_capital") else L.t("combat.route_hint")
		d.text_at(x, top + 64, road, 18, a.BONE, a.body, 0, 477)
		d.text_at(x, top + 90, L.t("combat.route_link"), 18, a.BONE, a.body, 0, 477)
		return

	var clock := L.t("combat.travel") % [maxi(0, r.time - Game.CLASH_SECONDS), Game.CLASH_SECONDS]
	_origin(a, d, r.a, left, top, clock, a.LOW)
	var state: Dictionary = g.forecast(i, r.power, g.s.t + r.time)
	var outlook := _outlook(a, state)
	var support := _support(r)
	var blocked: bool = not r.err.is_empty()
	var note: String = r.err if blocked else _stakes(g, i)
	if not blocked and g.occupation(i, g.s.t):
		note = L.t("war.counter_delay") % [g.occupation(i, g.s.t), g.s.villages[i].watch_until - g.s.t, Game.RETURN_DELAY]
	var tone: Color = a.RED if blocked else a.BONE
	if not blocked and support and not g.occupation(i, g.s.t) and (not state.wins or state.militia):
		note = outlook[0]
		tone = outlook[1]
	d.text_at(x, top + 32, L.t("battle.incoming") % [r.power, state.defence], 20, a.BONE, a.bold, 0, 211)
	if support:
		d.text_at(x + 448, top + 32, support, 17, a.GOLD, a.bold, 2, 228)
	elif not blocked:
		d.text_at(x + 448, top + 32, outlook[0], 17, outlook[1], a.bold, 2, 228)
	d.text_at(x, top + 60, note, 17, tone, a.bold if blocked else a.body, 0, 473)

	var player: Dictionary = g.s.f[a.me]
	var available: int = player.u - r.u
	var tx := x + 12
	for k in ["g", "w"]:
		if r[k] > 0:
			d.icon("food" if k == "g" else "wood", tx, top + 86, 25)
			d.text_at(tx + 18, top + 92, str(r[k]), 18, a.RED if player[k] < r[k] else a.GOLD, a.bold, 0, 36)
			tx += 65
	if r.get("mobile", 0) and r.get("siege", 0):
		d.text_at(tx - 7, top + 92, L.t("combat.battery"), 17, a.GOLD, a.body, 0, 132)
	elif available >= 0:
		d.text_at(tx - 7, top + 92, L.t("battle.reserve") % available, 17, a.LOW, a.body, 0, 132)
	var siege: bool = a.assault_extra == Game.SIEGE
	# With few squads, even a regular order can require a timber siege.
	# Quote the actual alternative instead of promising a march without it.
	var choice: Dictionary = g.rate(a.me, i, Game.ATTACK, 0 if siege else Game.SIEGE, a.march_origin)
	if siege or (choice.siege and (choice.power > r.power or choice.u < r.u)):
		var label := L.t("battle.regular")
		if choice.siege:
			label = L.t("combat.field_siege" if choice.get("mobile", 0) else "battle.siege") % choice.siege
		d.btn(Rect2(x + 276, top + 68, 206, 36), "march_siege", label, false, 16)
	if not siege:
		d.btn(Rect2(x, top + 110, 44, 46), "march_less", "−", false, 23, a.assault_extra == 0)
		d.btn(Rect2(x + width - 44, top + 110, 44, 46), "march_more", "+", false, 23,
			a.assault_extra >= 2 or available <= 0)
	var inset := 0 if siege else 52
	d.btn(Rect2(x + inset, top + 110, width - 2 * inset, 46), "confirm",
		L.t("combat.send") % _squads(r.u), not blocked, 19, blocked)


func ongoing(a, d, j: Dictionary, left: float, x: float, top: float):
	var g = a.game
	var i: int = j.b
	var state: Dictionary = g.forecast(i, j.power, j.end)
	var fighting: bool = g.s.t >= j.clash
	var remaining: int = (j.end if fighting else j.clash) - g.s.t
	var clock := L.t("combat.clash" if fighting else "combat.approach") % maxi(0, remaining)
	_origin(a, d, j.a, left, top, clock, a.GOLD)
	var support := _support(j)
	var who: String = L.t("combat.your_army") if j.f == a.me else g.country(j.f)
	d.text_at(x, top + 34, L.t("battle.incoming") % [state.power, state.defence], 21, a.BONE, a.bold, 0, 225)
	d.text_at(x + 447, top + 34, d.fit_name(who, a.bold, 18, 205), 18, a.C[j.f], a.bold, 2, 205)
	var key := "dispatch" + str(i)
	var plan := _help(a, j, key) if a.me == j.f or a.me == g.s.who[i] else {}
	var journey := _journey(j, g.s.t)
	if j.f == a.me and plan:
		d.text_at(x, top + 68, L.t("war.counter_hint") % [plan.strength, plan.eta], 17, a.GOLD, a.body, 0, 475)
		d.btn(Rect2(x, top + 94, 480, 50), key, L.t("war.counter") % plan.strength, true, 18)
		return
	if journey and not plan:
		d.text_at(x, top + 67, journey, 18, a.GOLD, a.bold, 0, 480)
	elif support and not plan:
		d.text_at(x, top + 67, _squads(j.units) + "   " + support, 18, a.BONE, a.body, 0, 480)
	if g.s.who[i] != a.me:
		var outlook := _outlook(a, state)
		d.text_at(x, top + (102 if support or journey else 83), outlook[0], 19, outlook[1] if j.f == a.me else a.BONE, a.bold, 0, 475)
		d.text_at(x, top + 134, _stakes(g, i), 18, a.LOW, a.body, 0, 475)
		return
	var player: Dictionary = g.s.f[a.me]
	var can_save: bool = state.militia and player.u >= 2
	if plan and (not can_save or not player.guard or not g.guard_plan([], a.me).has(i)):
		d.text_at(x, top + 67, _donors(g, plan), 17, a.GOLD, a.body, 0, 480)
		var add_fort: bool = not can_save and i != g.BEACON and j.end - g.s.t > g.Works.TIME[g.Works.FORT] and g.Works.fort_bonus(g, i, j.end) == 0
		var amount := L.t("war.dispatch") % [plan.strength, plan.eta]
		d.btn(Rect2(x, top + 94, 282 if add_fort or can_save else 480, 48), key, amount, true, 17)
		if can_save:
			d.btn(Rect2(x + 292, top + 94, 188, 48), "defend", L.t("battle.rally"), false, 17)
		elif add_fort:
			var cost: int = g.Works.COST[g.Works.FORT]
			d.btn(Rect2(x + 292, top + 94, 188, 48), "reinforce", L.t("battle.fort") % cost, player.w >= cost, 17, player.w < cost)
		return
	if can_save and not player.guard:
		if not support and not journey:
			d.text_at(x, top + 70, L.t("combat.rally_hint"), 18, a.GOLD, a.body, 0, 475)
		d.btn(Rect2(x, top + 94, 480, 50), "defend", L.t("hud.militia_2_squads_2_defense"), true, 18)
		return
	var text := L.t("battle.holding")
	if state.wins:
		if can_save:
			text = L.t("battle.auto_hint" if g.guard_plan([], a.me).has(i) else "combat.priority")
		elif state.militia:
			text = L.t("rules.need_2_free_squads")
		else:
			text = L.t("combat.overwhelmed")
	elif state.fort_due:
		text = L.t("battle.fort_holds")
	elif j.get("militia", false):
		text = L.t("battle.militia_holds")
	elif state.gap == 0:
		text = L.t("battle.tie")
	var build: bool = (
		state.wins and not can_save and i != g.BEACON and j.end - g.s.t > g.Works.TIME[g.Works.FORT]
		and g.Works.fort_bonus(g, i, j.end) == 0 and state.gap <= (4 if player.u >= 2 else 2)
	)
	var color: Color = a.MINT if not state.wins else a.GOLD if can_save else a.RED
	d.text_at(x, top + (124 if support or build or journey else 94), text, 18, color, a.bold, 0, 279 if build else 476)
	if build:
		if not support and not journey and not plan:
			var hint := L.t("combat.build_both" if state.gap > 2 else "combat.build_fort")
			d.text_at(x, top + 70, hint, 18, a.BONE, a.body, 0, 475)
		var cost: int = g.Works.COST[g.Works.FORT]
		d.btn(Rect2(x + 292, top + 94, 188, 48), "reinforce",
			L.t("battle.fort") % cost, player.w >= cost, 17, player.w < cost)


func result(a, record: Dictionary) -> String:
	var key := "battle.cancelled"
	if not record.has("cause"):
		var own: bool = record.attacker == a.me
		key = "battle.won" if record.won else "battle.lost"
		if not own:
			key = "battle.taken" if record.won else "combat.saved"
		if record.won and record.target == Game.BEACON:
			key = "combat.took_beacon" if own else "combat.lost_beacon"
		elif record.won and record.target == a.game.capital(record.get("defender", -1)):
			key = "combat.took_capital" if own else "combat.lost_capital"
	return L.t(key) % a.game.title(record.target)


func reason(a, record: Dictionary) -> String:
	match record.get("cause", ""):
		"source":
			return L.t("battle.lost_origin") % a.game.title(record.source)
		"truce":
			return L.t("rules.truce_in_effect")
		"target":
			return L.t("battle.unavailable")
	var initial: int = record.get("initial_defence", record.defence)
	var line := L.t("battle.incoming") % [record.power, initial]
	if initial != record.defence:
		line += " → " + str(record.defence)
	if record.get("relief", 0):
		line += " · " + L.t("war.arrived") % record.relief
	if record.militia:
		line += " · " + L.t("battle.ready")
	elif record.power == record.defence:
		line += " · " + L.t("battle.tie_short")
	return line


func losses(a, record: Dictionary) -> String:
	if record.has("units"):
		var lost := mini(2, record.units)
		var garrison := 2 if record.militia else 0
		var cost := [lost, garrison] if record.attacker == a.me else [garrison, lost]
		var text := L.t("combat.casualties") % cost
		if record.get("loot", 0):
			var key := "combat.trophy" if record.attacker == a.me else "combat.plundered"
			text += "   ·   " + L.t(key) % record.loot
		return text
	return ""


func report(a, record: Dictionary) -> String:
	if record.get("cause", "") == "source":
		return L.t("combat.cut") % [a.game.title(record.source), a.game.title(record.target)]
	return result(a, record)
