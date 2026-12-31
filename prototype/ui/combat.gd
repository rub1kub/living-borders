extends RefCounted
## Shared public forecast. A private reserve is consulted only on the receiving
## player's screen. No client orders are issued from this presentation code.
const L = preload("res://i18n/catalog.gd")
const Game = preload("res://game.gd")
var shown := PackedInt64Array()
var pressed := PackedInt64Array()
var support_terms := {}
var held_support := PackedInt64Array()
# The bell tracks the most exposed town. Manually visiting another battle
# changes only the visible warning, never the bell or the defence order.
var _queue := []
var _inspected := Vector3i(-1, -1, -1)
var _selected_start := -1
var current := -1
var next := -1
const DOUBLE_TAP := .35
var _order_world := -1
var _order_point := Vector2.INF
var _repeat_until := 0.
var _pending := ""
var _pending_until := 0.


# The warning can switch towns (or disappear) immediately after release.
# Protect only the original pointer location, never the next front's hotkey.
func sent(a, key: String):
	_order_world = a.game.get_instance_id()
	_order_point = a.down if a.pressed and a.pressed_id == key else Vector2.INF
	_repeat_until = a.time + DOUBLE_TAP
	_pending = key if a.net.mode == a.net.CLIENT else ""
	_pending_until = a.time + 1.25


func repeated(a, point: Vector2) -> bool:
	return (a.time < _repeat_until and _order_world == a.game.get_instance_id()
		and _order_point.distance_to(point) * a.get_viewport_transform().x.x <= 12.)


# A guest sends before the next snapshot. Don't advertise the unchanged
# order twice. Give it back promptly if the host rejected or missed it.
func _waiting(a, action: String) -> bool:
	if not _pending:
		return false
	if a.time < _pending_until and _order_world == a.game.get_instance_id():
		if action == _pending:
			return true
		_repeat_until = a.time + DOUBLE_TAP
	_pending = ""
	return false


func _help(a, j: Dictionary, key: String) -> Dictionary:
	var plan := Game.Relief.offer(a.game, a.me, j.b)
	if plan:
		support_terms[key] = plan.terms
	return plan


# On the selected town only, preview the same roads its button commits.
# Draw below the buildings and merge shared stretches of the route.
func preview_help(sea, site: int):
	var a = sea.app
	var g = sea.model
	if (a.selected != site or g.s.who[site] != a.me or a.page or a.popup or a.spectating
			or a.hidden_hud or a.builder.active or a.march.source >= 0):
		return
	var job: Dictionary = g.job_at(site)
	if job.get("kind", -1) != Game.ATTACK or job.has("relief") or g.guard_plan([], a.me).has(site):
		return
	var plan := Game.Relief.offer(g, a.me, site)
	var seen := {}
	for troop in plan.get("troops", []):
		for n in range(1, troop.path.size()):
			var from: int = troop.path[n - 1]
			var edge: int = sea.path_id(from, troop.path[n])
			if not seen.has(edge) and sea.paths.has(edge):
				seen[edge] = true
				sea.track(sea.paths[edge], from, a.MINT, true)


# Use the nearest arrival on both fronts. A second countdown takes over
# after the first wave joins, so the number never includes a late column.
static func journey_label(j: Dictionary, now: int) -> String:
	var eta := Game.Relief.in_transit(j, now)
	var attack: int = j.counter.arrival - now if j.has("counter") else 0
	if attack > 0 and (not eta or attack < eta):
		return L.t("war.extra_due") % attack
	return L.t("war.help_due") % eta if eta else ""


static func change(current: int, expected: int) -> String:
	return str(current) if current == expected else "%d→%d" % [current, expected]


func _unavailable(g, f: int, j: Dictionary) -> String:
	if j.has("relief"):
		return L.t("war.blocked") if j.relief.is_empty() else ""
	if j.b == Game.BEACON:
		return ""
	var network: Dictionary = g._network(f)
	if not network.linked[j.b]:
		return L.t("war.supply")
	if network.towns.size() == 1:
		return L.t("war.alone")
	# Even the fastest route must leave via an open first road.
	var busy := false
	for i in g.adj[j.b]:
		if not network.linked[i] or g.front_access.open_ground(g, f, i, g.positions[j.b]) < 0:
			continue
		if g.job_at(i).get("kind", -1) in [Game.ATTACK, Game.MOVE]:
			busy = true
			continue
		if not Game.Relief.lent(g, i, g.s.t) and g.defence(i) > 1:
			return L.t("war.too_late")
		busy = true
	return L.t("war.occupied_guards" if busy else "war.blocked")


func _donors(g, plan: Dictionary) -> String:
	var towns := PackedStringArray()
	for troop in plan.troops:
		towns.append(g.title(troop.source) + " −" + str(troop.strength))
	return L.t("war.loan") % ", ".join(towns)


func danger(app) -> Dictionary:
	var g = app.game
	var ranks: Array[Vector3i] = []
	for index in g.s.jobs.size():
		var j: Dictionary = g.s.jobs[index]
		if j.kind != Game.ATTACK:
			continue
		var rank := 2
		if g.s.who[j.b] == app.me:
			var urgent: bool = g.forecast(j.b, j.power, j.end).wins
			rank = (0 if urgent else 3) + int(j.b != g.capital(app.me))
		elif j.f != app.me or not Game.Relief.offer(g, app.me, j.b):
			continue # Only interrupt the attacker for a reversal they can answer.
		ranks.append(Vector3i(rank, j.end, index))
	ranks.sort()
	_queue.clear()
	for item in ranks:
		_queue.append(g.s.jobs[item.z])
	if not _queue:
		_waiting(app, "")
		current = -1
		next = -1
		_selected_start = -1
		return {}
	return _queue[0]


func focus(app, site: int):
	_order_point = Vector2.INF
	_selected_start = -1
	if not _queue:
		return
	var j: Dictionary = app.game.job_at(site)
	if j.get("kind", -1) == Game.ATTACK:
		_inspected = Vector3i(_queue[0].b, _queue[0].start, site)
		_selected_start = j.start


func _page(app, first: Dictionary) -> int:
	if _selected_start >= 0 and _inspected == Vector3i(first.b, first.start, app.selected):
		for n in _queue.size():
			if _queue[n].b == app.selected and _queue[n].start == _selected_start:
				return n
	_selected_start = -1
	return 0


func _support_label(own: bool, gap: int, strength: int) -> String:
	if not own and gap > strength:
		return L.t("war.partial") % [strength, gap]
	return L.t("war.counter" if own else "war.gather") % strength


func _status(j: Dictionary, now: int, state: Dictionary, automatic: bool) -> String:
	# The forecast already includes guards travelling to this battle.
	if state.wins and not automatic and j.has("relief"):
		return L.t("war.lacking") % state.gap
	var journey := journey_label(j, now)
	return journey if journey else L.t("battle.auto" if automatic else "combat.at_risk" if state.wins else "battle.holding")


func warning(app, first: Dictionary):
	var page := _page(app, first)
	var j: Dictionary = _queue[page] if page else first
	current = j.b
	next = _queue[(page + 1) % _queue.size()].b if _queue.size() > 1 else -1
	var g = app.game
	var state: Dictionary = g.forecast(j.b, j.power, j.end)
	var player: Dictionary = g.s.f[app.me]
	var own: bool = j.f == app.me
	var manual: bool = not own and state.militia and player.u >= 2 and not player.guard
	var automatic: bool = not own and state.militia and player.guard and g.guard_plan([], app.me).has(j.b)
	var tone: Color = app.GOLD if automatic or own else app.RED if state.wins else app.MINT
	var x: float = app.size.x * .5
	var physical := maxf(.35, app.get_viewport_transform().x.x)
	var right: float = app.size.x - (166. if app.net.mode else 282.) - 113.
	var room := minf(x - app.ledger.bounds.end.x - 12., right - x)
	var width := maxf(490., minf(maxf(302. / physical, 566. if next >= 0 else 490.), 2. * room))
	var factor := width / (566. if next >= 0 else 490.)
	var b := Rect2(x - width * .5, 17, width, 59)
	var target := "alert" + str(j.b)
	app.target(b, "block")
	app.panel(b, Color("392727fa") if state.wins and not automatic else app.INK, tone, 6)
	var start := b.position.x
	if next >= 0:
		var cycle := Rect2(start + 6 * factor, 23, 71 * factor, 47)
		var hot: bool = app.target(cycle, "front_next" + str(next))
		app.panel(cycle, Color("365054") if hot else Color("20353b"), app.GOLD if hot else app.LINE, 4, false)
		app.center(cycle.get_center().x - 6 * factor, 52, "%d/%d" % [page + 1, _queue.size()],
			17 * factor, app.BONE, app.bold, 46 * factor)
		for k in range(-2, 3):
			app.draw_rect(Rect2(cycle.end.x - (11 + 3 * absi(k)) * factor, 45 + 3 * k, 3, 3), app.BONE)
		start += 78 * factor
	var key := "relief" + str(j.b)
	var plan := _help(app, j, key) if own or (state.wins and not automatic and not manual) else {}
	var action := key if plan else "rally" + str(j.b) if manual else ""
	# Without an action the entire warning opens just one town.
	var over: bool = app.target(Rect2(start, 17, 286 * factor if action else b.end.x - start, 59), target)
	var place: String = L.t("battle.capital") if j.b == g.capital(app.me) else g.title(j.b)
	var clash: bool = g.s.t >= j.clash
	var label := L.t("battle.danger" if clash else "battle.approach") % [place, (j.end if clash else j.clash) - g.s.t]
	app.text_at(start + 13 * factor, 53, label, 20 * factor, app.BONE if over else tone, app.bold, 0, 266 * factor)
	var button := Rect2(b.end.x - 198 * factor, 23, 192 * factor, 47)
	if _waiting(app, action):
		app.btn(button, "block", L.t("war.sent"), false, 17 * factor, true)
	elif action:
		var label_text := _support_label(own, state.gap, plan.strength) if plan else L.t("battle.rally")
		app.btn(button, action, label_text, true, 17 * factor)
	else:
		app.text_at(button.end.x - 9 * factor, 53, _status(j, g.s.t, state, automatic), 18 * factor, tone, app.bold, 2, 186 * factor)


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
	# Small HUD scales must not reduce the countdown or the force counts
	# below readable type. Clamp the hit area together with its caption.
	var scale := clampf(.76 / maxf(.35, app.get_viewport_transform().x.x), 1., 2.)
	var attack := change(j.power, state.power)
	var defence := change(g.defence(j.b), state.defence)
	var first := 26. + 11. * maxi(0, attack.length() - 2)
	var last := 25. + 11. * maxi(0, defence.length() - 2)
	var span := Vector2((121. + first + last) * scale, 31. * scale)
	var pos: Vector2 = (center - span * .5).round()
	pos.x = clampf(pos.x, 5., app.size.x - 5. - span.x)
	var rect := Rect2(pos, span)
	app.panel(rect, Color("10232af6"), tint, 4, false)
	var mast := pos + Vector2(10, 7) * scale
	app.draw_line(mast, mast + Vector2(0, 16) * scale, app.BONE, 2. * scale)
	app.draw_colored_polygon(PackedVector2Array([mast, mast + Vector2(13, 0) * scale,
		mast + Vector2(9, 4) * scale, mast + Vector2(13, 9) * scale, mast + Vector2(0, 9) * scale]), app.C[j.f])
	var base := pos.y + 21 * scale
	app.center(pos.x + (24 + first * .5) * scale, base, attack, 16 * scale, app.BONE, app.bold, first * scale)
	app.icon("guard", pos.x + (37 + first) * scale, pos.y + 15 * scale, 18 * scale)
	app.center(pos.x + (49 + first + last * .5) * scale, base, defence, 16 * scale, app.BONE, app.bold, last * scale)
	var clash: bool = g.s.t >= j.clash
	var clock := L.t("combat.left" if clash else "combat.in") % [(j.end if clash else j.clash) - g.s.t]
	app.center(rect.end.x - 36 * scale, base, clock, 15 * scale, tint, app.bold, 64 * scale)
	if not app.spectating and not app.sketching and not app.builder.active and not app.quote and not app.popup:
		app.target(rect, "alert" + str(j.b))


func _squads(units: int) -> String:
	return L.counted(units, "combat.one", "combat.few", "combat.squads")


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


func _stakes(a, i: int, actor: int) -> String:
	var g = a.game
	if i == g.BEACON:
		return L.t("combat.beacon")
	if i == g.capital(g.s.who[i]):
		return L.t("combat.elimination")
	if actor == a.me:
		var restored: int = a.layers.supply.restored(g, actor, i)
		if restored:
			return L.counted(restored, "city_trade.one", "city_trade.few", "city_trade.restored")
	return L.t("combat.district")


func _origin(a, d, site: int, left: float, top: float, clock: String, color: Color):
	var source := L.t("combat.start") % a.game.title(site)
	d.text_at(left, top + 109, d.fit_name(source, a.body, 18, 254), 18, a.BONE, a.body, 0, 254)
	d.text_at(left, top + 140, clock, 18, color, a.bold, 0, 254)


func assault_risk(state: Dictionary) -> String:
	if state.gap == 0:
		return L.t("battle.tie_short")
	if not state.wins:
		return L.t("battle.fort_due") if state.fort_due else L.t("combat.behind") % -state.gap
	if state.militia:
		# Militia adds two. A tie still belongs to the defender.
		return L.t("campaign.militia_target") % (state.defence + 3)
	return ""


func _outlook(a, state: Dictionary, underway := false) -> Array:
	if underway and state.militia:
		return [L.t("combat.standby"), a.GOLD]
	var risk := assault_risk(state)
	if risk:
		return [risk, a.GOLD if state.militia else a.RED]
	return [L.t("combat.lead"), a.MINT]


# Show the same expedition the player would see after declaring. Never turn
# this estimate into march terms or inspect the opponent's mobilisation orders.
func _war_preview(a, i: int) -> Dictionary:
	var g = a.game
	var r: Dictionary = g.rate(a.me, i, Game.ATTACK, a.assault_extra, a.march_origin)
	if r.a < 0:
		var alternative: bool = a.march_origin >= 0 and g.route(a.me, i) >= 0
		var reason: String = r.err if r.err and r.err != L.t("rules.no_route_to_the_capital") else L.t("combat.route_hint")
		return {
			"offer": r, "tone": a.GOLD,
			"blocked": L.t("combat.lost_route" if alternative else "combat.too_far"),
			"detail": L.t("combat.alternative") if alternative else reason
		}
	var state: Dictionary = g.forecast(i, r.power, g.s.t + r.time)
	var risk := assault_risk(state)
	return {
		"offer": r, "state": state,
		"detail": r.err if r.err else risk if risk else _stakes(a, i, a.me),
		"tone": a.RED if r.err or not state.wins else a.GOLD if risk else a.LOW
	}


func _war_cost(a, d, preview: Dictionary, left: float, top: float):
	var r: Dictionary = preview.offer
	if r.a < 0:
		d.text_at(left, top + 108, preview.blocked, 19, a.GOLD, a.bold, 0, 254)
		return
	var score := L.t("war.report") % [r.power, preview.state.defence]
	d.text_at(left, top + 108, score, 19, a.BONE, a.bold, 0, 254)
	var tx := left + 11.
	for pair in [["guard", "u"], ["food", "g"], ["wood", "w"]]:
		var n: int = r[pair[1]]
		if n:
			d.icon(pair[0], tx, top + 137, 22)
			var tint: Color = a.RED if a.game.s.f[a.me][pair[1]] < n else a.BONE
			d.text_at(tx + 15, top + 143, str(n), 17, tint, a.bold, 0, 32)
			tx += 53.
	if r.get("mobile", 0):
		a.sea.structures.icon(a, Game.Works.BATTERY, d.point(Vector2(tx, top + 137)), 22. * d.scale)
		d.text_at(tx + 15, top + 143, "1", 17, a.BONE, a.bold)
	d.text_at(left + 254, top + 143, str(r.time) + L.t("hud.s"), 17, a.LOW, a.body, 2, 52)


func _declaration(a, d, i: int, f: int, left: float, x: float, top: float):
	var g = a.game
	var can: bool = g.can_declare(a.me, f)
	var prompt: bool = can and a.war_prompt == f
	var title := L.t("combat.required")
	var hint := L.t("envoy.war_effect")
	var key := "declare_" + str(f)
	var detail := ""
	var tone: Color = a.LOW
	if can:
		var preview := _war_preview(a, i)
		_war_cost(a, d, preview, left, top)
		if not prompt:
			if preview.offer.err:
				title = L.t("campaign.march_blocked")
			detail = preview.detail
			tone = preview.tone
			# Keep the combat risk visible when inspecting a supply crossing.
			if a.layers.supply.restored(g, a.me, i) and i != g.capital(f):
				hint = _stakes(a, i, a.me)
				if hint == detail:
					detail = ""
	if prompt:
		title = L.t("combat.enemy") % g.country(f)
		hint = L.t("envoy.war_cost")
		detail = L.t("envoy.war_offer" if g.edge(a.me, f) in g.s.offers else "combat.separate")
	elif not can:
		var id = g.edge(a.me, f)
		if g.route(a.me, i) < 0:
			detail = L.t("combat.route_hint")
		if g.treaties.alliance(g, a.me, f):
			title = L.t("envoy.pact_end") % a.fmt(g.s.alliances[id][2] - g.s.t)
			hint = L.t("combat.ally_hint")
		elif g.s.truce.get(id, 0) > g.s.t:
			title = L.t("envoy.truce_end") % a.fmt(g.s.truce[id] - g.s.t)
			hint = L.t("combat.truce_hint")
		else:
			title = g.peace_notice() if g.s.t < g.peace_until else L.t("rules.unavailable")
			hint = L.t("combat.truce_hint")
	d.text_at(x, top + 36, d.fit_name(title, a.bold, 21, 444), 21, a.GOLD, a.bold, 0, 444)
	d.text_at(x, top + 68, hint, 18, a.RED if prompt else a.BONE, a.body, 0, 476)
	if detail:
		d.text_at(x, top + 93, detail, 17, tone, a.body, 0, 476)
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
		_declaration(a, d, i, f, left, x, top)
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
		var town: int = a.inspector.front_town(a, i)
		if town >= 0:
			d.text_at(x, top + 38, L.t("war.behind_lines"), 21, a.GOLD, a.bold, 0, 442)
			d.text_at(x, top + 76, L.t("war.front_hint"), 18, a.BONE, a.body, 0, 475)
			d.btn(Rect2(x, top + 110, width, 46), "bridgehead", L.t("war.front_go") % g.title(town), true, 18)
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
	var note: String = r.err if blocked else _stakes(a, i, a.me)
	if not blocked and g.occupation(i, g.s.t):
		note = L.t("war.counter_delay") % [g.occupation(i, g.s.t), g.s.villages[i].watch_until - g.s.t, Game.RETURN_DELAY]
	var tone: Color = a.RED if blocked else a.BONE
	if not blocked and support and not g.occupation(i, g.s.t) and (not state.wins or state.militia):
		note = outlook[0]
		tone = outlook[1]
	d.text_at(x, top + 32, L.t("war.report") % [r.power, state.defence], 20, a.BONE, a.bold, 0, 211)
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
	var defence: int = g.defence(i)
	var score := L.t("war.report") % [change(j.power, state.power), change(defence, state.defence)]
	var width := 280 if j.power != state.power or defence != state.defence else 225
	d.text_at(x, top + 34, score, 21, a.BONE, a.bold, 0, width)
	d.text_at(x + 447, top + 34, d.fit_name(who, a.bold, 18, 430 - width), 18, a.C[j.f], a.bold, 2, 430 - width)
	var key := "dispatch" + str(i)
	var plan := _help(a, j, key) if a.me == j.f or a.me == g.s.who[i] else {}
	var journey := journey_label(j, g.s.t)
	if j.f == a.me and j.has("counter_recalled"):
		journey = L.t("war.recalled")
	if j.f == a.me and plan:
		d.text_at(x, top + 68, L.t("war.counter_hint") % [plan.strength, plan.eta], 17, a.GOLD, a.body, 0, 475)
		d.btn(Rect2(x, top + 94, 480, 50), key, L.t("war.counter") % plan.strength, true, 18)
		return
	var threatened: bool = g.s.who[i] == a.me and state.wins and not (state.militia and g.s.f[a.me].u >= 2)
	if threatened and not journey and not plan:
		journey = _unavailable(g, a.me, j)
	if journey and not plan:
		d.text_at(x, top + 67, journey, 18, a.GOLD, a.bold, 0, 480)
	elif support and not plan:
		d.text_at(x, top + 67, _squads(j.units) + "   " + support, 18, a.BONE, a.body, 0, 480)
	if g.s.who[i] != a.me:
		var outlook := _outlook(a, state, true)
		d.text_at(x, top + (102 if support or journey else 83), outlook[0], 19, outlook[1] if j.f == a.me else a.BONE, a.bold, 0, 475)
		d.text_at(x, top + 134, _stakes(a, i, j.f), 18, a.LOW, a.body, 0, 475)
		return
	var player: Dictionary = g.s.f[a.me]
	var can_save: bool = state.militia and player.u >= 2
	if plan and (not can_save or not player.guard or not g.guard_plan([], a.me).has(i)):
		var missing: int = state.gap - plan.strength
		var donors := _donors(g, plan)
		var room := 290 if missing > 0 else 480
		d.text_at(x, top + 67, d.fit_name(donors, a.body, 17, room), 17, a.GOLD, a.body, 0, room)
		if missing > 0:
			d.text_at(x + 478, top + 67, L.t("war.lacking") % missing, 17, a.RED, a.bold, 2, 178)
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
			text = L.t("war.gap") % state.gap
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
			return L.t("combat.lost_route" if record.get("blocked", false) else "battle.unavailable")
	var initial: int = record.get("initial_defence", record.defence)
	var attack := change(record.power - record.get("counter", 0), record.power)
	var defence := change(initial, record.defence)
	var line := L.t("war.report") % [attack, defence]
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
	if record.get("blocked", false):
		return L.t("war.cut_off") % a.game.title(record.target)
	if record.get("cause", "") == "source":
		return L.t("combat.cut") % [a.game.title(record.source), a.game.title(record.target)]
	return result(a, record)
