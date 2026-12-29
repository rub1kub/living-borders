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
	if not j:
		return
	var g = app.game
	var state: Dictionary = g.forecast(j.b, j.power, j.end)
	var player: Dictionary = g.s.f[app.me]
	var capital: bool = j.b == g.capital(app.me)
	var can_save: bool = state.militia and player.u >= 2
	var automatic: bool = can_save and player.guard
	var manual: bool = can_save and not automatic
	var tone: Color = app.GOLD if automatic else app.RED if state.wins else app.MINT
	var x: float = app.size.x * .5
	var b := Rect2(x - 245, 14, 490, 68)
	app.panel(b, Color("392727fa") if state.wins and not automatic else app.INK, tone, 7)
	var over = app.target(Rect2(b.position, Vector2(317, 68)), "alert" + str(j.b))
	var place: String = L.t("battle.capital") if capital else g.title(j.b)
	var clash: bool = g.s.t >= j.clash
	var label := L.t("battle.danger" if clash else "battle.approach") % [place, (j.end if clash else j.clash) - g.s.t]
	app.text_at(x - 228, 41, label, 19, app.BONE if over else tone, app.bold, 0, 290)
	app.text_at(x - 228, 66, g.country(j.f), 16, app.C[j.f], app.bold, 0, 98)
	app.text_at(x + 51, 66, L.t("battle.incoming") % [j.power, state.defence], 16, app.BONE, app.body, 2, 171)
	var action := "battle.goto" if state.wins else "battle.holding"
	if automatic:
		action = "battle.auto"
	elif manual:
		action = "battle.rally"
	elif j.get("militia", false) and not state.wins:
		action = "battle.ready"
	app.btn(Rect2(x + 70, 25, 162, 46), ("rally" if manual else "alert") + str(j.b),
		L.t(action), manual, 16)


func marker(app, j: Dictionary, center: Vector2):
	var g = app.game
	var state: Dictionary = g.forecast(j.b, j.power, j.end)
	var defending: bool = g.s.who[j.b] == app.me
	var good: bool = (not state.wins) if defending else state.wins
	var tint: Color = app.MINT if good else app.RED
	if state.militia and not defending:
		tint = app.GOLD
	var rect := Rect2((center - Vector2(73, 15)).round(), Vector2(146, 30))
	app.panel(rect, Color("10232af6"), tint, 4, false)
	app.diamond(rect.position + Vector2(13, 15), 5, app.C[j.f])
	app.center(center.x - 29, center.y + 6, "%d : %d" % [j.power, state.defence], 16, app.BONE, app.bold, 58)
	app.icon("guard", center.x + 13, center.y, 19)
	app.center(center.x + 46, center.y + 6, str((j.clash if g.s.t < j.clash else j.end) - g.s.t) + L.t("hud.s"), 15, tint, app.bold, 44)
	if not app.spectating and not app.sketching and not app.builder.active and not app.quote and not app.popup:
		app.target(rect, "alert" + str(j.b))


func _outlook(a, state: Dictionary, active: bool) -> Array:
	if state.gap == 0:
		return [L.t("battle.tie_short"), a.RED]
	if not state.wins:
		return [L.t("battle.fort_due" if state.fort_due else "battle.stopped"), a.RED]
	if state.militia:
		return [L.t("battle.risk"), a.GOLD]
	if active:
		return [L.t("battle.ahead"), a.MINT]
	return [L.t("battle.advantage"), a.MINT]


func attack(a, i: int, left: float, x: float, top: float):
	var g = a.game
	var f: int = g.s.who[i]
	var r: Dictionary = g.rate(a.me, i, Game.ATTACK, a.assault_extra)
	shown = g.march_terms(i, r)
	if r.a < 0:
		a.wrap_text(x, top + 34, L.t("battle.frontier"), 438, 18, a.BONE, 23)
	else:
		var state: Dictionary = g.forecast(i, r.power, g.s.t + r.time)
		var outlook := _outlook(a, state, false)
		var siege: bool = a.assault_extra == Game.SIEGE
		var bonus: int = r.get("siege", 0)
		var cards: int = r.power - r.u - bonus
		var origin := L.t("battle.from") % [g.title(r.a), r.time]
		if cards > 0:
			origin += "  ·  " + L.t("battle.card_power") % cards
		a.text_at(left, top + 138, origin, 16, a.LOW, a.body, 0, 250)
		var choice: Dictionary = g.rate(a.me, i, Game.ATTACK, Game.SIEGE)
		if siege or (not choice.err and choice.power > r.power):
			var label := L.t("battle.siege") % choice.siege if choice.siege else L.t("battle.regular")
			a.btn(Rect2(left + 138, top + 83, 116, 41), "march_siege", label, siege, 16)
		elif bonus > 0:
			a.text_at(left + 145, top + 112, L.t("battle.siege") % bonus, 16, a.GOLD, a.bold, 0, 110)
		a.text_at(x, top + 33, L.t("battle.incoming") % [r.power, state.defence], 18, a.BONE, a.bold, 0, 201)
		a.text_at(x + 213, top + 33, outlook[0], 16, outlook[1], a.bold, 0, 238)
		var tx := x + 12
		for k in ["g", "w"]:
			if r[k] > 0:
				a.icon("food" if k == "g" else "wood", tx, top + 64, 25)
				a.text_at(tx + 18, top + 71, str(r[k]), 18, a.GOLD, a.bold)
				tx += 60
		var available: int = g.s.f[a.me].u - r.u
		var reserve := L.t("battle.reserve") % maxi(0, available)
		a.text_at(x + 123, top + 70, reserve, 16, a.RED if available < 2 else a.LOW, a.body, 0, 132)
		a.btn(Rect2(x + 268, top + 44, 42, 39), "march_less", "−", false, 21, siege or a.assault_extra == 0)
		a.icon("guard", x + 331, top + 64, 23)
		a.center(x + 385, top + 70, L.t("battle.units") % r.u, 16, a.BONE, a.bold, 82)
		a.btn(Rect2(x + 432, top + 44, 42, 39), "march_more", "+", false, 21, a.assault_extra >= 2 or available <= 0)
	var action := L.t("hud.take_the_beacon_2" if i == g.BEACON else "hud.launch_attack")
	var diplomacy: bool = f >= 0 and g.countries() > 2
	a.btn(Rect2(x, top + 90, 261 if diplomacy else 474, 45), "confirm", r.err if r.err and r.a >= 0 else action,
		not r.err, 17, not not r.err)
	if diplomacy:
		a.btn(Rect2(x + 275, top + 90, 198, 45), "talk" + str(f), L.t("hud.diplomacy"), false, 17)


func ongoing(a, j: Dictionary, x: float, top: float):
	var g = a.game
	var i: int = j.b
	var state: Dictionary = g.forecast(i, j.power, j.end)
	var fighting: bool = g.s.t >= j.clash
	var remaining: int = (j.end if fighting else j.clash) - g.s.t
	var clock := L.t("army.fighting" if fighting else "army.approach") % remaining
	a.text_at(x, top + 37, L.t("battle.incoming") % [j.power, state.defence], 20, a.BONE, a.bold, 0, 228)
	a.text_at(x + 240, top + 37, clock, 17, a.GOLD, a.body, 0, 209)
	var route: String = g.country(j.f) + "   ·   " + g.title(j.a) + "  →  " + g.title(i)
	if j.get("siege", 0) > 0:
		route += "   ·   " + L.t("battle.siege") % j.siege
	a.text_at(x, top + 66, route, 17, a.LOW, a.body, 0, 477)
	if g.s.who[i] != a.me:
		var outlook := _outlook(a, state, true)
		a.text_at(x, top + 112, outlook[0], 19, outlook[1], a.bold, 0, 475)
		return
	var player: Dictionary = g.s.f[a.me]
	var can_save: bool = state.militia and player.u >= 2
	if can_save and not player.guard:
		a.btn(Rect2(x, top + 86, 474, 45), "defend", L.t("hud.militia_2_squads_2_defense"), true, 17)
		return
	var text := L.t("battle.holding")
	if state.wins:
		if can_save:
			text = L.t("battle.auto_hint")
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
	a.text_at(x, top + 114, text, 17, color, a.bold, 0, 279 if build else 476)
	if build:
		var cost: int = g.Works.COST[g.Works.FORT]
		a.btn(Rect2(x + 292, top + 86, 182, 45), "reinforce",
			L.t("battle.fort") % cost, player.w >= cost, 16, player.w < cost)


func result(a, record: Dictionary) -> String:
	var key := "battle.cancelled"
	if not record.has("cause"):
		key = "battle.won" if record.won else "battle.lost"
		if record.attacker != a.me:
			key = "battle.taken" if record.won else "battle.saved"
	return L.t(key) % a.game.title(record.target)


func reason(a, record: Dictionary) -> String:
	match record.get("cause", ""):
		"source":
			return L.t("battle.lost_origin") % a.game.title(record.source)
		"truce":
			return L.t("rules.truce_in_effect")
		"target":
			return L.t("battle.unavailable")
	var line := L.t("battle.incoming") % [record.power, record.defence]
	if record.militia:
		line += "   ·   " + L.t("battle.militia_bonus")
	if record.power == record.defence:
		line += "   ·   " + L.t("battle.tie_short")
	return line


func report(a, record: Dictionary) -> String:
	return result(a, record) + "   ·   " + reason(a, record)
