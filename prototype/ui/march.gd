extends RefCounted
## A drag begins on the standing town itself. Its outskirts remain available
## for border strokes. As with buttons, only the last displayed offer can be paid.
const L = preload("res://i18n/catalog.gd")
const Game = preload("res://game.gd")
var choosing := false
var _base := -1
var source := -1
var target := -1
var _option := 0
var _shown := PackedInt64Array()
var _origin := Vector2.INF
var _owner := -1


func reset():
	choosing = false
	_base = -1
	source = -1
	target = -1
	_shown = PackedInt64Array()


func _available(a, town: int) -> bool:
	var g = a.game
	return (
		a.running and not a.page and not a.popup and not a.hidden_hud and not a.spectating
		and not a.builder.active and not a.quote and g.alive(a.me) and g.s.winner < 0
		and town >= 0 and town < g.positions.size() and town != Game.BEACON
		and g.s.who[town] == a.me and g._network(a.me).linked[town]
		and g.job_at(town).get("kind", -1) not in [Game.MOVE, Game.ATTACK]
	)


func validate(a):
	if choosing and (a.selected != _base or not _available(a, _base) or a.game.positions[_base] != _origin):
		reset()


# Picking a destination is an inspection. Only the regular order button spends
# supplies, and declaring war remains a separate, confirmed action.
func _neighbours(a) -> PackedInt32Array:
	var g = a.game
	var result := PackedInt32Array()
	for site in g.adj[_base]:
		var owner: int = g.s.who[site]
		if g.job_at(site) or (site == Game.BEACON and (not g.s.beacon or g.s.t < g.open_at)):
			continue
		if (owner >= 0 and not g.peace(a.me, owner) and g.front_access.allows(g, a.me, _base, site)) or (owner < 0 and site == Game.BEACON):
			result.append(site)
	return result


func _frame(a):
	var sea = a.sea
	var bounds := Rect2(_origin, Vector2.ZERO)
	for site in _neighbours(a):
		bounds = bounds.expand(a.game.positions[site])
	var available: Vector2 = Vector2(a.size.x - 126., a.builder.shelf_top(a) - 270.)
	var fit: float = minf(available.x / maxf(bounds.size.x, 1.), available.y / maxf(bounds.size.y, 1.))
	var room := Rect2(Vector2(63., 128.), available)
	if room.has_point(sea.screen(bounds.position)) and room.has_point(sea.screen(bounds.end)):
		return
	if fit < sea.factor:
		sea.zoom = maxf(1., sea.zoom * fit / sea.factor)
		sea.change()
	sea.focus = bounds.get_center() + (a.size * .5 - room.get_center()) / sea.factor
	sea.change()
	a.selected = _base


func handle(a, key: String, pos: Vector2) -> bool:
	if key == "march_choose":
		if a.popup == "army":
			var rival: int = a.army._rival(a.game, a.me)
			var start: int = a.army.march_base(a.game, a.me, rival)
			if start < 0:
				a.toast(L.t("battle.recheck"))
				return true
			a.builder.close()
			a.look_at_site(start)
		if _available(a, a.selected):
			reset()
			a.inspector.reset()
			_base = a.selected
			_origin = a.game.positions[_base]
			choosing = true
			_frame(a)
		return true
	if not choosing:
		return false
	validate(a)
	if not choosing:
		return true
	if key in ["esc", "close", "march_back"]:
		reset()
		return true
	if key in ["minus", "plus", "pause", "speed"]:
		return false
	if key == "march_find":
		var goal: int = a.army._rival(a.game, a.me)
		reset()
		if goal >= 0:
			a.look_at_site(goal)
		return true
	if key:
		reset()
		return false
	var site: int = a.site_at(pos)
	var targets := _neighbours(a)
	# Taps on the visible ring count even at overview scale.
	if site not in targets and site != _base:
		for other in targets:
			if _marker(a, other).distance_to(pos) <= _radius(a, other) + 3.:
				site = other
				break
	if site == _base:
		reset()
	elif site in targets:
		var start := _base
		reset()
		a.look_at_site(site, start)
	else:
		a.toast(L.t("war.pick_neighbour" if site < 0 else "war.no_link"))
	return true


func _marker(a, town: int) -> Vector2:
	return a.sea.screen(a.game.positions[town]) - Vector2(0, minf(8. * a.sea.factor, 22.))


func _radius(a, town: int) -> float:
	var r := clampf(24. * a.sea.factor, 19. * _ratio(a), 56. * _ratio(a))
	return minf(r, _marker(a, _base).distance_to(_marker(a, town)) * .34)


func _ratio(a) -> float:
	return clampf(.72 / maxf(.38, a.get_viewport_transform().y.y), 1., 1.6)


func choices(a):
	var g = a.game
	var targets := _neighbours(a)
	var from := _marker(a, _base)
	var ratio := _ratio(a)
	for site in targets:
		var to := _marker(a, site)
		var tone: Color = a.GOLD if g.can_march(a.me, site) else a.BONE
		var r := _radius(a, site)
		var delta := from.direction_to(to)
		var tip := to - delta * (r + 4. * ratio)
		var start := from + delta * r
		for pass_id in 2:
			var ink: Color = a.DARK if not pass_id else tone
			var weight := (4. if not pass_id else 2.) * ratio
			a.draw_arc(to, r, 0., TAU, 44, ink, weight, true)
			if tip.distance_to(start) > 15. * ratio:
				a.draw_line(start, tip, ink, weight, true)
				for side in [-1., 1.]:
					var end: Vector2 = tip + (delta.orthogonal() * side * 5. - delta * 10.) * ratio
					a.draw_line(tip, end, ink, weight, true)
	var w := minf(a.size.x - 44., (648. if targets.is_empty() else 555.) * ratio)
	var box := Rect2((a.size.x - w) * .5, a.builder.shelf_top(a) - 79. * ratio - 6., w, 79. * ratio)
	a.target(box, "block")
	a.panel(box, a.INK, a.LINE, 6)
	var x := box.position.x + 18. * ratio
	var y := box.position.y
	var edge := box.end.x - 124. * ratio
	a.btn(Rect2(edge, y + 17. * ratio, 111. * ratio, 45. * ratio), "march_back", L.t("envoy.cancel"), false, 17 * ratio)
	if targets.is_empty() and a.army._rival(g, a.me) >= 0:
		edge -= 152. * ratio
		a.btn(Rect2(edge, y + 17. * ratio, 142. * ratio, 45. * ratio), "march_find", L.t("war.find_front"), true, 17 * ratio)
	var units: String = L.t("war.from_town") % [g.title(_base), g.s.f[a.me].u]
	a.text_at(x, y + 30. * ratio, units, 20 * ratio, a.GOLD, a.bold, 0, edge - x - 8.)
	a.text_at(x, y + 58. * ratio, L.t("war.no_neighbour" if targets.is_empty() else "war.pick_neighbour"),
		18 * ratio, a.BONE, a.body, 0, edge - x - 8.)


func begin(app, pos: Vector2):
	reset()
	var g = app.game
	if app.spectating or app.quote or app.builder.active or app.builder.picked >= 0:
		return
	var town: int = app.site_at(pos)
	if town < 0 or town == Game.BEACON or g.s.who[town] != app.me:
		return
	var center: Vector2 = app.sea.screen(g.positions[town])
	var delta := pos - center
	var factor: float = app.sea.factor
	var hit := Rect2(-17, -17, 34, 34) if app.sea.overview else Rect2(
		-maxf(11, factor * 15.), -maxf(16, factor * 31.),
		maxf(22, factor * 30.), maxf(16, factor * 31.) + maxf(8., factor * 2.)
	)
	if not hit.has_point(delta) and app.sea.flag_at(pos) != town:
		return
	source = town
	_origin = g.positions[town]


func _at(app, pos: Vector2) -> int:
	if app.hit(pos) != "":
		return -1
	var i: int = app.site_at(pos)
	if i == source or i < 0 or (app.game.s.who[i] < 0 and i != Game.BEACON):
		return -1
	return i


func point_at(app, pos: Vector2):
	var i := _at(app, pos)
	if target != i:
		target = i
		_owner = app.game.s.who[i] if i >= 0 else -1
		_shown = PackedInt64Array()


func _source_ok(app) -> bool:
	var g = app.game
	return (
		app.running and not app.page and not app.popup and not app.hidden_hud
		and not app.pinch and not app.spectating and g.s.winner < 0 and g.alive(app.me)
		and source >= 0 and source < g.positions.size()
		and g.s.who[source] == app.me and g.positions[source] == _origin
	)


func _feedback(a) -> Array:
	var g = a.game
	_shown = PackedInt64Array()
	if not g._network(a.me).linked[source]:
		return [L.t("war.supply"), "", a.RED]
	var owner: int = g.s.who[target]
	if owner != _owner:
		return [L.t("battle.recheck"), "", a.RED]
	if owner >= 0 and g.allied(a.me, owner):
		return [L.t("war.ally"), "", a.LOW]
	if owner >= 0 and g.peace(a.me, owner):
		return [L.t("war.truce"), "", a.LOW]
	if source in g.adj[target] and not g.front_access.allows(g, a.me, source, target):
		return [g.blocked_route(a.me, target, source), "", a.RED]
	if source not in g.adj[target]:
		return [L.t("war.no_link"), "", a.RED]
	if not g.s.has("wars") and g.route(a.me, target) != source:
		return [L.t("war.legacy"), "", a.RED]
	_option = g.suggest_attack(a.me, target, 2, -1, source)
	var offer: Dictionary = g.rate(a.me, target, Game.ATTACK, _option, source)
	if not g.can_march(a.me, target):
		return [L.t("war.neutral") % g.country(owner) if g.can_declare(a.me, owner)
			else L.t("rules.peace_until_00_50"), "", a.GOLD]
	if offer.err:
		return [offer.err, "", a.RED]
	var prediction: Dictionary = g.forecast(target, offer.power, g.s.t + offer.time)
	_shown = g.march_terms(target, offer)
	var result := L.t("war.compare") % [offer.power, prediction.defence, offer.time]
	var shade: Color = a.RED
	if prediction.wins:
		shade = a.GOLD if prediction.militia else a.MINT
	return [L.t("war.attack") % [g.title(target), a.combat._squads(offer.u)], result, shade, offer]


# Keep the price off the road and out of both towns at any camera scale.
func _label_rect(a, start: Vector2, end: Vector2, size: Vector2, ratio: float) -> Rect2:
	var top := 130.
	var roof := clampf(a.sea.factor * 32., 57. * ratio, 153. * ratio)
	var side := clampf(a.sea.factor * 22., 53. * ratio, 110. * ratio)
	var high := end - Vector2(size.x * .5, size.y + roof)
	var low := end + Vector2(-size.x * .5, 38. * ratio)
	var left := end - Vector2(size.x + side, size.y * .5)
	var right := end + Vector2(side, -size.y * .5)
	var candidates := [high, low] if end.y < start.y else [low, high]
	candidates.append_array([left, right] if end.x < start.x else [right, left])
	var limit := Vector2(a.size.x - 12., a.builder.shelf_top(a) - 14.) - size
	var best := Rect2()
	var minimum := INF
	var road := Rect2(start, end - start).abs().grow(15. * ratio)
	var normal := start.direction_to(end).orthogonal()
	var clearance := .5 * normal.abs().dot(size) + 15. * ratio
	for pos: Vector2 in candidates:
		var rect := Rect2(pos.clamp(Vector2(12., top), limit), size)
		var penalty := pos.distance_to(rect.position)
		if rect.intersects(road) and absf(normal.dot(rect.get_center() - start)) < clearance:
			penalty += 1000.
		for center in [start, end]:
			if rect.intersects(Rect2(center - Vector2(side, roof), Vector2(2. * side, roof + 23. * ratio))):
				penalty += 300.
		if penalty < minimum:
			best = rect
			minimum = penalty
	return best


func draw(a):
	if not _source_ok(a):
		_shown = PackedInt64Array()
		return
	var g = a.game
	var screen := Rect2(Vector2.ZERO, a.size)
	var from: Vector2 = a.sea.screen(_origin)
	var ratio := maxf(1., .71 / maxf(.4, a.get_viewport_transform().y.y))
	for i in g.adj[source]:
		if i == target or (g.s.who[i] < 0 and (i != Game.BEACON or not g.s.beacon)):
			continue
		if g.s.who[i] >= 0 and g.peace(a.me, g.s.who[i]):
			continue
		var at: Vector2 = a.sea.screen(g.positions[i])
		if screen.has_point(at):
			a.draw_arc(at, 15 * ratio, .16, TAU - .16, 24, Color(a.DARK, .74), 4 * ratio, true)
			a.draw_arc(at, 15 * ratio, .16, TAU - .16, 24, Color(a.GOLD, .95), 2 * ratio, true)
	if target < 0:
		return
	var info := _feedback(a)
	var tone: Color = info[2]
	var to: Vector2 = a.sea.screen(g.positions[target])
	var direction := from.direction_to(to)
	var point := to - direction * 17 * ratio
	if from.distance_to(to) > 52 * ratio:
		var start := from + direction * 14 * ratio
		a.draw_line(start, point, a.DARK, 5 * ratio, true)
		a.draw_line(start, point, tone, 2.5 * ratio, true)
		for sign_x in [-1., 1.]:
			var back := point + (direction.orthogonal() * float(sign_x) * 7. - direction * 12.) * ratio
			a.draw_line(point, back, a.DARK, 5 * ratio, true)
			a.draw_line(point, back, tone, 2.5 * ratio, true)
	a.draw_arc(to, 16 * ratio, 0., TAU, 26, tone, 2 * ratio, true)
	var paid := info.size() == 4
	var size := Vector2(382. if paid else 432., 98. if paid else 46.) * ratio
	var box := _label_rect(a, from, to, size, ratio)
	a.panel(box, Color("10232af9"), tone, 5)
	var mid := box.get_center().x
	var y := box.position.y
	a.center(mid, y + 29 * ratio, info[0], 19 * ratio, tone, a.bold, size.x - 30 * ratio)
	if paid:
		a.center(mid, y + 56 * ratio, info[1], 17 * ratio, a.BONE, a.body, size.x - 24 * ratio)
		var units: Array = [["food", info[3].g]]
		if info[3].w:
			units.append(["wood", info[3].w])
		if info[3].get("mobile", 0):
			units.append(["artillery", 1])
		var px := mid - (units.size() - 1) * 32 * ratio
		for entry in units:
			if entry[0] == "artillery":
				a.sea.structures.icon(a, Game.Works.BATTERY, Vector2(px - 13 * ratio, y + 77 * ratio), 25 * ratio)
			else:
				a.icon(entry[0], px - 13 * ratio, y + 77 * ratio, 21 * ratio)
			a.text_at(px + 3 * ratio, y + 83 * ratio, str(entry[1]), 16 * ratio, a.BONE, a.bold)
			px += 64 * ratio


func release(a, pos: Vector2):
	var g = a.game
	var start := source
	var site := target
	var terms := _shown
	var valid := _source_ok(a) and _at(a, pos) == site and site >= 0
	reset()
	if not valid or g.s.who[site] == a.me:
		return
	if g.s.who[site] != _owner:
		a.toast(L.t("battle.recheck"))
		return
	if not terms.is_empty():
		if a.net.play(Game.ATTACK, site, _option, terms):
			a.play_fx("march")
			return
		a.toast(L.t("battle.recheck"))
	# With no declaration, a stale preview or a blocked route, open the
	# actual town. This can never start a war or charge an unseen price.
	a.look_at_site(site, start)
