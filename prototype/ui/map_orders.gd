extends RefCounted
## Mouse and touch share one price lock from press to release. A country
## panel and the manual march picker are inspection modes, never shortcuts.
const L = preload("res://i18n/catalog.gd")
var hover := {}
var pressed := {}
var _key := []
var _cached := {}


func _free(a) -> bool:
	return (
		a.running and not a.net.placement.active and not a.spectating and not a.hidden_hud and not a.drag and not a.pinch
		and not a.page and not a.popup and not a.net.comms.opened and not a.builder.active
		and a.builder.picked < 0 and not a.quote and not a.sketching and a.moving < 0
		and not a.march.choosing and a.march.source < 0
		and a.game.s.winner < 0 and a.game.alive(a.me)
	)


func _read(a, p: Vector2, refresh := false) -> Dictionary:
	if not _free(a) or a.hit(p) or not Rect2(Vector2.ZERO, a.size).has_point(p):
		return {}
	var g = a.game
	var grid = g.frontier.grid
	var pos: Vector2 = a.sea.world(p)
	var idx: int = grid.index_of(pos)
	var site: int = a.site_at(p)
	if site >= 0 and g.s.who[site] < 0 and site != g.BEACON:
		site = -1 # an unused settlement slot is just grass
	if site < 0 and grid.site(idx) < 0:
		return {}
	var f: int = g.s.who[site] if site >= 0 else g.s.land[idx] - 1
	if f == a.me:
		return {}
	# Only free ground may replace our town inspector. Leave other towns
	# to the manual route picker, which remembers the chosen origin.
	if a.selected >= 0 and (f >= 0 or site >= 0 or a.selected == g.BEACON
			or a.selected >= g.s.who.size() or g.s.who[a.selected] != a.me or a.inspector._choice):
		return {}
	var player = g.s.f[a.me]
	var key := [g.get_instance_id(), L.current, idx, site, f, a.selected, g.s.t, g.s.land_rev, player.g, player.w, player.u,
		g.s.jobs.size(), g.s.claims.size(), g.s.wars.size(), g.plot_revision, player.get("artillery", 0),
		player.get("skills", []), player.get("charters", PackedByteArray()), player.get("draft", 0)]
	if not refresh and key == _key:
		return _cached
	_key = key
	_cached = {}
	if f >= 0 or site >= 0:
		var ground := site < 0
		if ground:
			site = g.frontier.nearest_town(g, f, grid.center(idx))
		if site < 0:
			return {}
		_cached = {"site": site, "owner": f, "terms": PackedInt64Array()}
		if not g.can_march(a.me, site) or g.job_at(site):
			return _cached
		var opt: int = g.suggest_attack(a.me, site)
		var q: Dictionary = g.rate(a.me, site, g.ATTACK, opt)
		if q.err:
			if not ground:
				_cached.info = L.t("combat.route_hint") if q.err == L.t("rules.no_route_to_the_capital") else q.err
			return _cached
		_cached.q = q
		# A click on a foreign field is only an order if this exact cell
		# would go to us. Outside the district, inspect without spending.
		if ground and idx not in a.sea.battle.gains(g, site, a.me, q.a):
			_cached.info = L.t("war.outside") % g.title(site)
			return _cached
		_cached.opt = opt
		_cached.terms = g.march_terms(site, q)
		_cached.state = g.forecast(site, q.power, g.s.t + q.time)
		return _cached
	# Only sample the neighbourhood of a border, even on the largest maps.
	var gap: int = ceili(g.frontier.tile_step * 8.5 / grid.STEP)
	var near := false
	for y in range(maxi(0, idx / grid.W - gap), mini(grid.H, idx / grid.W + gap + 1)):
		var left: int = y * grid.W + maxi(0, idx % grid.W - gap)
		var right: int = y * grid.W + mini(grid.W - 1, idx % grid.W + gap)
		if g.s.land.slice(left, right + 1).has(a.me + 1):
			near = true
			break
	if near:
		var points: PackedVector2Array = g.frontier.sector(pos)
		var q: Dictionary = g.frontier.preview(g, a.me, points)
		if idx in q.cells:
			_cached = {"site": -1, "owner": -1, "origin": a.selected, "points": points, "q": q, "terms": g.frontier.terms(q)}
	return _cached


func update(a):
	hover = _read(a, a.pointer) if not a.pressed else pressed if _free(a) else {}


func begin(a, p: Vector2):
	pressed = _read(a, p, true)
	# A finger has no hover preview. Remember the input device at press,
	# before the final finger is removed, without changing the hover cache.
	if not a.fingers.is_empty() and pressed.has("state") and (not pressed.state.wins or pressed.state.militia):
		pressed = pressed.duplicate()
		pressed.review = true
	hover = pressed


func send(a, p: Vector2) -> bool:
	var plan := pressed
	pressed = {}
	hover = {}
	if not plan or not _free(a):
		return false
	# Use the original ground cell for natural finger jitter. Camera
	# changes must not accept a quote for a different part of the map.
	var actual := _read(a, a.down if plan.site < 0 else p, true)
	if (not actual or plan.site != actual.site or plan.owner != actual.owner or plan.terms != actual.terms
		or (plan.site < 0 and (plan.origin != actual.origin or plan.points != actual.points))):
		a.toast(L.t("battle.recheck"))
		return true
	if plan.site >= 0:
		if not plan.terms or plan.get("review", false):
			a.look_at_site(plan.site)
			return true
		if not a.net.play(a.Game.ATTACK, plan.site, plan.opt, plan.terms):
			a.toast(L.t("battle.recheck"))
		else:
			a.play_fx("march")
		return true
	# A tap that also dismisses an inspector is never a purchase. Reuse
	# the drawn border's confirmation and its release-time price check.
	if plan.origin >= 0:
		a.close_panel()
		a.line_points = plan.points
		a.refresh_claim()
	elif plan.q.err:
		a.toast(plan.q.err)
	elif not a.net.play_claim(plan.points, plan.terms):
		a.toast(L.t("hud.the_border_has_shifted_check_your"))
	else:
		a.play_fx("march")
	return true


func draw(a):
	if not hover or a.selected >= 0 or not _free(a) or a.hit(a.pointer):
		return
	var factor := maxf(1., .73 / maxf(.4, a.get_viewport_transform().y.y))
	var info: String = hover.get("info", "")
	var detailed := not info and hover.has("q")
	if not info and not detailed:
		return
	var q: Dictionary = hover.get("q", {})
	var fight: bool = detailed and hover.site >= 0
	var risk: String = a.combat.assault_risk(hover.state) if fight else ""
	var mobile: int = q.get("mobile", 0) if detailed else 0
	var width := ((390. if fight or info else 350.) + 50. * mobile) * factor
	var box := Rect2(a.pointer + Vector2(18., 22.) * factor, Vector2(width, (70. if risk else 44.) * factor))
	if box.end.x > a.size.x - 12.:
		box.position.x = maxf(12., a.pointer.x - 18. * factor - width)
	if box.end.y > a.builder.shelf_top(a) - 8.:
		box.position.y = a.pointer.y - box.size.y - 22. * factor
	if info:
		var ink: Color = a.BONE if q else a.RED
		a.panel(box, Color("11232bf2"), a.LINE, 5)
		a.center(box.get_center().x, box.position.y + 28. * factor, info, 17 * factor, ink, a.bold, width - 20.)
		return
	var label := L.t("war.quick") % [q.power, hover.terms[8]] if fight else L.t("war.secure")
	var tone: Color = a.RED if q.err or (fight and q.power <= hover.terms[8]) else a.GOLD
	a.panel(box, Color("11232bf2"), tone, 5)
	var x := box.position.x + 13. * factor
	var y := box.position.y + 22. * factor
	if risk:
		a.text_at(x, box.end.y - 12. * factor, risk, 17 * factor, a.RED, a.bold, 0, width - 26. * factor)
	if q.err:
		a.center(box.get_center().x, y + 6. * factor, q.err, 17 * factor, tone, a.bold, width - 20.)
		return
	a.text_at(x, y + 6. * factor, label, 17 * factor, tone, a.bold, 0, width - (226. + 50. * mobile) * factor)
	x = box.end.x - (197. + 50. * mobile) * factor
	if mobile:
		a.sea.structures.icon(a, a.Game.Works.BATTERY, Vector2(x, y), 24 * factor)
		a.text_at(x + 14 * factor, y + 6 * factor, "1", 17 * factor, a.BONE, a.bold)
		x += 50. * factor
	for entry in [["guard", q.u], ["food", q.g], ["wood", q.w]]:
		if entry[1]:
			a.icon(entry[0], x, y, 20 * factor)
			a.text_at(x + 14 * factor, y + 6 * factor, str(entry[1]), 17 * factor, a.BONE, a.bold)
		x += 49. * factor
	a.text_at(box.end.x - 12 * factor, y + 6 * factor, str(q.time) + L.t("hud.s"), 16 * factor, a.LOW, a.body, 2, 50 * factor)
