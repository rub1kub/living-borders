extends RefCounted
## Shared public forecast. A private reserve is consulted only on the receiving
## player's screen. No client orders are issued from this presentation code.
const L = preload("res://i18n/catalog.gd")
const Game = preload("res://game.gd")
var shown := PackedInt64Array()
var pressed := PackedInt64Array()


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
	if manual:
		app.btn(Rect2(x + 42 * factor, 23, 192 * factor, 47), "rally" + str(j.b), L.t("battle.rally"), true, 17 * factor)
	else:
		var status := "battle.auto" if automatic else "combat.at_risk" if state.wins else "battle.holding"
		app.text_at(x + 228 * factor, 53, L.t(status), 18 * factor, tone, app.bold, 2, 186 * factor)


func receipt(a, line: String, record: Dictionary):
	var success: bool = not record.has("cause") and (record.attacker == a.me) == record.won
	var tint: Color = a.MINT if success else a.RED
	var width := clampf(a.bold.get_string_size(line, 0, -1, a.font_pixels(18)).x + 70, 265, 490)
	var box := Rect2(a.size.x*.5-width*.5,19,width,54)
	var hot: bool = a.target(box,"battle_report")
	a.panel(box, Color("20383b") if hot else a.INK, tint, 5)
	a.icon("guard" if success else "alarm",box.position.x+25,46,26)
	a.text_at(box.position.x+47,52,line,18,tint,a.bold,0,width-60)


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
	app.center(center.x - 46, center.y + 6, str(j.power), 16, app.BONE, app.bold, 26)
	app.icon("guard", center.x - 20, center.y, 18)
	app.center(center.x + 3, center.y + 6, str(state.defence), 16, app.BONE, app.bold, 25)
	var clash: bool = g.s.t >= j.clash
	var clock := L.t("combat.left" if clash else "combat.in") % [(j.end if clash else j.clash) - g.s.t]
	app.center(center.x + 49, center.y + 6, clock, 15, tint, app.bold, 60)
	if not app.spectating and not app.sketching and not app.builder.active and not app.quote and not app.popup:
		app.target(rect, "alert" + str(j.b))


func _outlook(a, state: Dictionary) -> Array:
	if state.gap == 0:
		return [L.t("battle.tie_short"), a.RED]
	if not state.wins:
		return [L.t("battle.fort_due") if state.fort_due else L.t("combat.behind") % -state.gap, a.RED]
	if state.militia:
		return [L.t("combat.standby") % (state.defence + 2), a.GOLD]
	return [L.t("combat.lead") % state.gap, a.MINT]


func _composition(r: Dictionary) -> String:
	var siege: int = r.get("siege", 0)
	var units: int = r.get("units", r.get("u", 0))
	var extra: int = r.get("extra", r.power - units - siege)
	# The host includes artillery within the total siege value.
	var guns: int = clampi(r.get("guns", 0), 0, siege)
	var parts := PackedStringArray([L.t("combat.squads") % units])
	if extra:
		parts.append(L.t("combat.extra") % extra)
	if siege > guns:
		parts.append(L.t("combat.siege") % (siege - guns))
	if guns:
		parts.append(L.t("combat.guns") % guns)
	return "   ·   ".join(parts)


func _stakes(g, i: int) -> String:
	if i == g.BEACON:
		return L.t("combat.beacon")
	return L.t("combat.elimination" if i == g.capital(g.s.who[i]) else "combat.district")


func attack(a, d, i: int, left: float, x: float, top: float):
	var g = a.game
	var f: int = g.s.who[i]
	var r: Dictionary = g.rate(a.me, i, Game.ATTACK, a.assault_extra)
	shown = g.march_terms(i, r)
	var action := L.t("combat.capital" if i == g.capital(f) else "combat.capture")
	if i == g.BEACON:
		action = L.t("hud.take_the_beacon_2")
	if r.a < 0:
		d.wrap_text(x, top + 30, L.t("combat.route_hint"), 436, 18, a.BONE, 23)
		action = L.t("combat.next_site")
	else:
		var state: Dictionary = g.forecast(i, r.power, g.s.t + r.time)
		var outlook := _outlook(a, state)
		var siege: bool = a.assault_extra == Game.SIEGE
		var bonus: int = r.get("siege", 0)
		var origin := L.t("combat.start") % [g.title(r.a), r.time]
		d.text_at(left, top + 144, origin, 17, a.LOW, a.body, 0, 254)
		var choice: Dictionary = g.rate(a.me, i, Game.ATTACK, Game.SIEGE)
		if siege or (choice.siege and (choice.power > r.power or choice.u < r.u)):
			var label := L.t("battle.siege") % choice.siege if choice.siege else L.t("battle.regular")
			if choice.get("mobile", 0):
				label = L.t("combat.field_siege") % choice.siege
			d.btn(Rect2(left, top + 79, 248, 43), "march_siege", label, siege, 16)
		elif bonus > 0:
			d.text_at(left, top + 110, L.t("battle.siege") % bonus, 16, a.GOLD, a.bold, 0, 110)
		d.text_at(x, top + 30, L.t("battle.incoming") % [r.power, state.defence], 18, a.BONE, a.bold, 0, 201)
		d.text_at(x + 213, top + 30, outlook[0], 16, outlook[1], a.bold, 0, 238)
		var brief := _composition(r) if r.power != r.u else _stakes(g, i)
		if f >= 0 and g.peace(a.me, f):
			brief = L.t("rules.truce_in_effect")
		d.text_at(x, top + 55, brief, 16, a.LOW, a.body, 0, 448)
		var tx := x + 12
		for k in ["g", "w"]:
			if r[k] > 0:
				d.icon("food" if k == "g" else "wood", tx, top + 85, 25)
				d.text_at(tx + 18, top + 91, str(r[k]), 18, a.GOLD, a.bold, 0, 37)
				tx += 65
		var available: int = g.s.f[a.me].u - r.u
		var reserve := L.t("battle.reserve") % maxi(0, available)
		d.text_at(x + 135, top + 91, reserve, 16, a.RED if available < 2 else a.LOW, a.body, 0, 124)
		d.btn(Rect2(x + 268, top + 64, 42, 43), "march_less", "−", false, 21, siege or a.assault_extra == 0)
		d.icon("guard", x + 331, top + 85, 23)
		d.center(x + 385, top + 91, L.t("battle.units") % r.u, 16, a.BONE, a.bold, 82)
		d.btn(Rect2(x + 432, top + 64, 42, 43), "march_more", "+", false, 21,
			siege or a.assault_extra >= 2 or available <= 0)
		if r.err:
			action = r.err
	var diplomacy: bool = f >= 0 and g.countries() > 2
	var blocked: bool = r.a >= 0 and not r.err.is_empty()
	d.btn(Rect2(x, top + 112, 261 if diplomacy else 474, 44), "bridgehead" if r.a < 0 else "confirm",
		action, not blocked, 17, blocked)
	if diplomacy:
		d.btn(Rect2(x + 275, top + 112, 198, 44), "talk" + str(f), L.t("hud.diplomacy"), false, 17)


func ongoing(a, d, j: Dictionary, left: float, x: float, top: float):
	var g = a.game
	var i: int = j.b
	var state: Dictionary = g.forecast(i, j.power, j.end)
	var fighting: bool = g.s.t >= j.clash
	var remaining: int = (j.end if fighting else j.clash) - g.s.t
	var clock := L.t("army.fighting" if fighting else "army.approach") % remaining
	d.text_at(x, top + 28, L.t("battle.incoming") % [j.power, state.defence], 20, a.BONE, a.bold, 0, 228)
	d.text_at(left, top + 119, clock, 19, a.GOLD, a.bold, 0, 235)
	var route := L.t("combat.route") % [g.country(j.f), g.title(j.a), g.title(i)]
	d.text_at(x, top + 52, route, 16, a.LOW, a.body, 0, 455)
	d.text_at(x, top + 75, _composition(j), 16, a.BONE, a.body, 0, 474)
	if g.s.who[i] != a.me:
		var outlook := _outlook(a, state)
		d.text_at(x, top + 104, outlook[0], 18, outlook[1] if j.f == a.me else a.BONE, a.bold, 0, 475)
		d.text_at(x, top + 132, _stakes(g, i), 16, a.LOW, a.body, 0, 475)
		return
	var player: Dictionary = g.s.f[a.me]
	var can_save: bool = state.militia and player.u >= 2
	if can_save and not player.guard:
		d.btn(Rect2(x, top + 86, 474, 45), "defend", L.t("hud.militia_2_squads_2_defense"), true, 17)
		return
	var text := L.t("battle.holding")
	if state.wins:
		if can_save:
			text = L.t("battle.auto_hint" if g.guard_plan([], a.me).has(i) else "combat.priority")
		elif state.militia:
			text = L.t("rules.need_2_free_squads")
		else:
			text = L.t("battle.short") % [j.power, state.defence + (0 if j.get("militia", false) else 2)]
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
	d.text_at(x, top + 114, text, 17, color, a.bold, 0, 279 if build else 476)
	if build:
		var cost: int = g.Works.COST[g.Works.FORT]
		d.btn(Rect2(x + 292, top + 86, 182, 45), "reinforce",
			L.t("battle.fort") % cost, player.w >= cost, 16, player.w < cost)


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
		return L.t("combat.casualties") % cost
	return ""


func report(a, record: Dictionary) -> String:
	if record.get("cause", "") == "source":
		return L.t("combat.cut") % [a.game.title(record.source), a.game.title(record.target)]
	return result(a, record)
