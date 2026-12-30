extends RefCounted
## Camera overlays never select objects or modify ownership.
const L = preload("res://i18n/catalog.gd")
const Seasons = preload("res://seasons.gd")
const Weather = preload("res://weather.gd")
enum { WORLD, STATES, SUPPLY, RESOURCES, PACTS, FRONTS }
const LABELS := ["world", "states", "supply", "resources", "pacts", "fronts"]
const ICONS := ["leaf", "banner", "defence", "wood", "diplomacy", "attack"]
const GOODS := ["", "gold", "food", "wood"]
const GOODS_LABELS := ["view.front_all", "reserve.gold", "reserve.wheat", "reserve.wood"]
const NEIGHBOURS := [
	Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN,
	Vector2i(-1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1)
]
const OWN := Color("f2c772")
const FRIEND := Color("70d6aa")
const PEACE := Color("79bada")
const NEUTRAL := Color("bbb7c3")
const RIVAL := Color("e48b74")
var supply = preload("res://ui/supply.gd").new()
var mode := WORLD
var resource := 0
var reserved: Array[Rect2] = []
var _available := 0
var _marked := false
var _terrain_key := []
var _highlands := {}
var _palette := PackedColorArray()
var _last_mode := -1
var _last_world := 0


func sync(sea):
	var app = sea.app
	var g = sea.model
	var current: int = mode if app.running and not app.hidden_hud else WORLD
	var colors := PackedColorArray(sea.INKS)
	if current == PACTS:
		for f in g.seats:
			if f == app.me:
				colors[f] = OWN
			elif g.allied(app.me, f) or g.treaties.alliance(g, app.me, f):
				colors[f] = FRIEND
			elif g.peace(app.me, f):
				colors[f] = PEACE
			else:
				colors[f] = RIVAL if g.at_war(app.me, f) else NEUTRAL
	if _last_mode != current or _palette != colors or _last_world != g.get_instance_id():
		_palette = colors
		_last_mode = current
		_last_world = g.get_instance_id()
		sea.frontier.set_layer(current, colors)


func button(a, rect: Rect2):
	var hot: bool = a.target(rect, "layers")
	if hot or mode != WORLD or a.popup == "layers":
		a.panel(rect, Color("2b4546"), a.GOLD, 4, false)
	var c := rect.get_center()
	a.icon("layers" if mode == WORLD else ICONS[mode], c.x, c.y, 28)
	if hot and not a.popup:
		a.center(c.x, rect.position.y - 13, L.t("view.layers"), 17, a.BONE, a.bold, 142, 5)


# One sheet, one highlighted row. The shared caption describes the row
# under the pointer or the current layer on touch devices.
func menu(a):
	var scale := maxf(.25, a.get_viewport_transform().get_scale().x)
	var unit := minf(maxf(1., 1. / scale), (a.size.y - 184.) / 356.)
	var width := minf(maxf(278. * unit, 306.), a.size.x - 46.)
	var b := Rect2(a.size.x - width - 23., a.size.y - 93. - 356. * unit, width, 356. * unit)
	a.target(b, "block")
	a.panel(b)
	var x: float = b.position.x
	var y: float = b.position.y
	var pad := 14. * unit
	var inner := width - pad * 2.
	var title_size := maxi(19, roundi(17. * unit))
	var label_size := maxi(17, roundi(15. * unit))
	var tip_size := maxi(15, roundi(13. * unit))
	a.text_at(x + pad, y + 25. * unit, L.t("view.layers"), title_size, a.BONE, a.bold, 0, inner * .65)
	a.text_at(b.end.x - pad, y + 25. * unit, Seasons.label(a.now()), label_size, a.GOLD, a.bold, 2, inner * .35)
	y += 38. * unit
	var show := mode
	var filter_tip := ""
	for i in LABELS.size():
		var r := Rect2(x + 6. * unit, y, width - 12. * unit, 35. * unit)
		var hot: bool = a.target(r, "layer_" + str(i))
		if hot:
			show = i
		if hot or mode == i:
			a.draw_rect(r, Color("354943") if mode == i else Color("203b40"))
		if mode == i:
			a.draw_rect(Rect2(r.position + Vector2(0., 6.) * unit, Vector2(2., 23.) * unit), a.GOLD)
		a.icon(ICONS[i], x + 25. * unit, r.get_center().y, 21. * unit)
		a.text_at(x + 45. * unit, y + 23. * unit, L.t("view." + LABELS[i]), label_size,
			a.GOLD if mode == i else a.BONE, a.bold, 0, width - 60. * unit)
		y = r.end.y
		if i != RESOURCES:
			continue
		# Always one tap from any layer, including on a touch screen.
		var step := inner / 4.
		for k in GOODS.size():
			var tab := Rect2(x + pad + step * k, y, step, 34. * unit)
			var selected: bool = mode == RESOURCES and resource == k
			var over: bool = a.target(tab, "resource_" + str(k))
			if over:
				filter_tip = L.t("view.front_filter") % L.t(GOODS_LABELS[k])
				a.draw_rect(tab, Color("203b40"))
			if selected:
				a.draw_rect(Rect2(tab.position + Vector2(3., 31.) * unit, Vector2(step - 6. * unit, 2. * unit)), a.GOLD)
			if k:
				a.icon(GOODS[k], tab.get_center().x, tab.get_center().y, 20. * unit)
			else:
				a.center(tab.get_center().x, y + 22. * unit, L.t(GOODS_LABELS[0]), tip_size, a.GOLD if selected else a.BONE, a.bold, step)
		y += 34. * unit
	var tip: String = filter_tip if filter_tip else L.t("view." + LABELS[show] + "_tip")
	a.text_at(x + pad, y + 21. * unit, tip, tip_size, a.LOW, a.body, 0, inner)
	y += 34. * unit
	a.draw_line(Vector2(x + pad, y), Vector2(b.end.x - pad, y), a.LINE, unit)
	var site: int = a.sea.region_at(a.sea.focus)
	var weather: String = Weather.label(a.now(), a.game.map_data.seed, a.game.biome(site) if site >= 0 else -1)
	var toggle := Rect2(x, y, width, 40. * unit)
	if a.target(toggle, "weather"):
		a.draw_rect(toggle.grow(-3.), Color("203b40"))
	a.text_at(x + pad, y + 25. * unit, weather, tip_size, a.BONE, a.bold, 0, inner * .43)
	a.text_at(b.end.x - pad, y + 25. * unit, L.t("view.weather_on" if a.options.weather else "view.weather_off"),
		tip_size, a.GOLD if a.options.weather else a.LOW, a.bold, 2, inner * .55)


func legend(a):
	if mode == PACTS:
		var r := Rect2(a.size.x * .5 - 298, a.size.y - 141, 596, 44)
		var keys := ["view.key0", "view.key1", "view.key2", "diplomacy.neutral", "envoy.war"]
		a.panel(r)
		for i in keys.size():
			var x := r.position.x + 16 + i * 116
			a.draw_circle(Vector2(x, r.get_center().y), 5., [OWN, FRIEND, PEACE, NEUTRAL, RIVAL][i])
			a.text_at(x + 13, r.position.y + 28, L.t(keys[i]), 16, a.BONE, a.bold, 0, 96)
	elif mode != WORLD:
		var line := L.t("view." + LABELS[mode] + "_key")
		if mode == FRONTS:
			if not _available:
				line = L.t("view.front_busy" if a.spectating else "view.front_none")
		elif mode == SUPPLY and supply.cut:
			line = L.t("city_trade.legend" if _marked else "city_trade.missing") % supply.cut
		elif mode == RESOURCES:
			if resource:
				line = L.t("view.front_filter") % L.t(GOODS_LABELS[resource])
			var site: int = a.sea.region_at(a.sea.world(a.pointer))
			if site < 0:
				site = a.sea.region_at(a.sea.focus)
			if site >= 0:
				line = Seasons.biome_name(a.game.biome(site)) + "   ·   " + line
		a.hint(line)


func marks(a):
	reserved.clear()
	if a.hidden_hud or not a.running:
		return
	if mode == RESOURCES:
		_resources(a)
	elif mode == SUPPLY:
		_supply(a)
	elif mode == FRONTS:
		_fronts(a)


func _supply(a):
	var g = a.game
	var sea = a.sea
	var linked = g._network(a.me).linked
	supply.sync(g, a.me)
	_marked = false
	var unit := 1. / maxf(.3, a.get_viewport_transform().x.x)
	for i in sea.visible_sites:
		if i == g.BEACON:
			continue
		if g.s.who[i] != a.me:
			if supply.possible(g, a.me, i):
				_marked = true
				var center: Vector2 = sea.screen(g.positions[i])
				var radius := (10. if sea.overview else 19.) * unit
				for j in g.adj[i]:
					if j == g.BEACON or g.s.who[j] != a.me:
						continue
					var endpoint: Vector2 = sea.screen(g.positions[j])
					if endpoint.distance_to(center) <= 2. * radius:
						continue
					var offset := center.direction_to(endpoint) * radius
					a.draw_dashed_line(center + offset, endpoint - offset, a.DARK, 3. * unit, 5. * unit, true, true)
					a.draw_dashed_line(center + offset, endpoint - offset, OWN, 1.5 * unit, 5. * unit, true, true)
				for side in [-1., 1.]:
					var start: float = PI * side * .5
					a.draw_arc(center, radius, start - 1., start + 1., 12, a.DARK, 4. * unit, true)
					a.draw_arc(center, radius, start - 1., start + 1., 12, OWN, 2. * unit, true)
			continue
		var pos: Vector2 = sea.screen(g.positions[i])
		var color := FRIEND if linked[i] else RIVAL
		for j in g.adj[i]:
			if j == g.BEACON or g.s.who[j] != a.me or (i > j and j in sea.visible_sites):
				continue
			var end: Vector2 = sea.screen(g.positions[j])
			a.draw_line(pos, end, Color(a.DARK, .76), 4.2, true)
			a.draw_dashed_line(pos, end, color, 2.2, 7., true, true)
		a.draw_arc(pos, 11. if sea.overview else 25., 0., TAU, 28, color, 2., true)


# A cell is attached to the map, not the camera. Panning keeps the same
# representative. In mixed view spread the choice across all three goods.
func _clusters(a) -> Array:
	var g = a.game
	var sea = a.sea
	var key := [g.get_instance_id(), g.plot_revision]
	if key != _terrain_key:
		_terrain_key = key
		_highlands.clear()
	var scale := maxf(.25, a.get_viewport_transform().get_scale().x)
	var step := clampf(a.size.x * scale / 8.8, 98., 145.) if sea.overview else 72.
	var visible := Rect2(14., 92. * scale, a.size.x * scale - 28., (a.size.y - 252.) * scale)
	var avoid: Array[Rect2] = []
	if sea.overview:
		for rect in a.overview.boxes:
			avoid.append(rect.grow(12. / scale))
		for f in g.seats:
			if g.alive(f):
				var pt: Vector2 = sea.screen(g.positions[g.capital(f)])
				avoid.append(Rect2(pt, Vector2.ZERO).grow(16. / scale))
	var best := {}
	for i in sea.visible_sites:
		if i == g.BEACON:
			continue
		var pos: Vector2 = sea.screen(g.positions[i]) * scale
		if g.s.who[i] >= 0:
			pos.y += 16. if sea.overview else 24.
		if not visible.has_point(pos):
			continue
		if sea.overview and a.overview._overlaps(avoid, Rect2(pos / scale, Vector2.ONE)):
			continue
		var kind := 2 if g.is_crop(i) else 3
		if resource <= 1:
			if not _highlands.has(i):
				_highlands[i] = g.biome(i) == 2
			if _highlands[i]:
				kind = 1
		if resource and kind != resource:
			continue
		var index: Vector2 = g.positions[i] * sea.factor * scale / step
		var slot := Vector2i(index.floor())
		var score := index.distance_squared_to(Vector2(slot) + Vector2(.5, .5))
		if not resource and sea.overview:
			# The bonus only chooses a real site. A mountain-rich seed must
			# not crowd all nearby farms and forests out of the overview.
			var preferred := 1 + posmod(hash(slot), 3)
			score -= .18 if preferred == kind else .012 if kind == 1 else 0.
		if not best.has(slot) or score < best[slot].score:
			best[slot] = {"slot": slot, "score": score, "pos": pos, "kind": kind, "site": i}
	var candidates := best.values()
	candidates.sort_custom(func(p, q): return p.score < q.score)
	var used := {}
	var budget := maxi(16, ceili(a.size.x * a.size.y * scale * scale / 15000.))
	for item in candidates:
		var near := false
		for d in NEIGHBOURS:
			var other: Vector2i = item.slot + d
			if used.has(other) and item.pos.distance_squared_to(used[other].pos) < step * step * .44:
				near = true
				break
		if not near:
			used[item.slot] = item
			if sea.overview and used.size() >= budget:
				break
	return used.values()


func _resources(a):
	# Native-size texture pixels and a one-pixel silhouette remain readable
	# over both snow and dark foliage. Nothing on this layer is a button.
	var transform: Transform2D = a.get_viewport_transform()
	var offset := transform.origin
	var group := _clusters(a)
	a.draw_set_transform_matrix(transform.affine_inverse())
	for item in group:
		var icon: Texture2D = a.icons[GOODS[item.kind]]
		var p := (Vector2(item.pos) + offset - icon.get_size() * .5).round()
		for d in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			a.draw_texture(icon, p + d, Color("152426de"))
		a.draw_texture(icon, p)
	a.draw_set_transform_matrix(Transform2D.IDENTITY)


# Preview only. Use the same route and costs as the inspector. If an
# ordinary column is short of recruits, a siege can still be affordable.
func _targets(g, me: int) -> Dictionary:
	var legal := {}
	if me < 0 or not g.alive(me) or g.s.winner >= 0:
		return legal
	for i in g.reach(me):
		if not g.can_march(me, i) or g.job_at(i):
			continue
		var march: Dictionary = g.rate(me, i, g.ATTACK)
		if march.err and g.s.f[me].u >= 3:
			march = g.rate(me, i, g.ATTACK, g.SIEGE)
		if not march.err and march.a >= 0:
			legal[i] = march.a
	return legal


func _fronts(a):
	var g = a.game
	var sea = a.sea
	var targets := {} if a.spectating else _targets(g, a.me)
	_available = targets.size()
	if a.builder.active or a.sketching or a.quote:
		return
	var unit := 1. / maxf(.25, a.get_viewport_transform().get_scale().x)
	var visible := Rect2(Vector2.ZERO, a.size).grow(30. * unit)
	# Open gold corners mark choices, never another set of solid orders.
	for i in targets:
		var pos: Vector2 = sea.screen(g.positions[i])
		if not visible.has_point(pos):
			continue
		var radius := (10. if sea.overview else 19.) * unit
		if sea.overview:
			reserved.append(Rect2(pos, Vector2.ZERO).grow(radius + 3. * unit))
		else:
			pos.y -= 8. * sea.factor
			radius = maxf(radius, 22. * sea.factor)
		for n in 4:
			var angle := (.5 + n) * PI * .5
			a.draw_arc(pos, radius, angle - .38, angle + .38, 8, Color("172630"), 4. * unit, true)
			a.draw_arc(pos, radius, angle - .36, angle + .36, 8, Color("ffe984"), 2. * unit, true)
	# Live routes themselves are painted by battle_view. Show the affected
	# town, including on remote fronts where no detailed trail is visible.
	for j in g.s.jobs:
		if j.kind != g.ATTACK:
			continue
		var pos: Vector2 = sea.screen(g.positions[j.b])
		if not visible.has_point(pos):
			continue
		if sea.overview:
			reserved.append(Rect2(pos, Vector2.ZERO).grow(14. * unit))
		var defended: bool = g.s.who[j.b] == a.me
		if defended and (sea.overview or sea.factor < .92) and sea.battle._guides.has(j.b):
			continue # Already ringed by the defensive front.
		var own: bool = defended or j.f == a.me
		var radius := maxf((11. if own else 8.) * unit, 34. * sea.factor if not sea.overview else 0.)
		var tint := RIVAL if defended else FRIEND if own else Color("e4a87f")
		var alpha := .75 + .25 * cos((a.now() - j.start) * 3.) if own else .75
		a.draw_arc(pos, radius, .0, TAU, 36, Color("17263096"), 3.3 * unit, true)
		a.draw_arc(pos, radius, .0, TAU, 36, Color(tint, alpha), (1.9 if own else 1.35) * unit, true)
