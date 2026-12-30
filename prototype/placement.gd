extends RefCounted
## Capitals are real, free terrain cells. Atlas positions remain unchanged and
## provide enough legal fallbacks even if everyone ignores the countdown.
const L = preload("res://i18n/catalog.gd")
const WAIT_MS := 45000
const NONE := Vector2(-1, -1)
var active := false
var homes := PackedVector2Array()
var candidate := NONE
var pending := false
var deadline := 0
var gap := 0.
var message := ""
var leaving := false
var _anchors := PackedVector2Array()


static func enabled() -> bool:
	var args := OS.get_cmdline_user_args()
	# Non-interactive runners use automatic starts unless driving this phase.
	return "--placement" in args or (DisplayServer.get_name() != "headless" and "--script" not in OS.get_cmdline_args())


func begin(a):
	var g = a.game
	active = true
	homes.resize(g.seats)
	homes.fill(NONE)
	candidate = NONE
	pending = false
	leaving = false
	message = ""
	deadline = Time.get_ticks_msec() + WAIT_MS if a.net.mode != a.net.SOLO else 0
	var grid = g.frontier.grid
	_anchors.clear()
	gap = 100. if g.map_data.scale == 1 else 155.
	for f in g.seats:
		var p: Vector2 = grid.center(grid.index_of(g.positions[g.capital(f)]))
		# A chosen cell can displace at most one automatic site. This also
		# works on tightly packed custom islands with sixteen players.
		for previous in _anchors:
			gap = minf(gap, p.distance_to(previous) * .495)
		if g.s.beacon:
			gap = minf(gap, p.distance_to(g.positions[g.BEACON]) * .99)
		_anchors.append(p)
	if a.get("sea") != null:
		a.sea.reset_camera()
		a.sea.hide()
		a.pressed = false
		a.drag = false
		a.buttons.clear()
		a.hotkeys.clear_focus()


func close(a, started := false):
	if not active:
		return
	active = false
	homes.clear()
	_anchors.clear()
	if a.get("sea") != null:
		a.sea.show()
		a.pressed = false
		a.drag = false
		a.pan_button = 0
		a.buttons.clear()
		if started:
			a.frac = 0.
			a.sea.sync_plots(a.game)
			a.sea.zoom = maxf(1.25, a.game.map_data.scale * .95)
			a.sea.focus = a.game.positions[a.game.capital(a.me)]
			a.sea.change()
			a.sea.queue_redraw()
		a.queue_redraw()


func reason(g, point: Vector2, previous: PackedVector2Array) -> String:
	var grid = g.frontier.grid
	if grid.site(grid.index_of(point)) < 0:
		return "placement.land"
	if g.s.beacon and point.distance_to(g.positions[g.BEACON]) < gap:
		return "placement.beacon"
	for other in previous:
		if other != NONE and point.distance_to(other) < gap:
			return "placement.near"
	if not has_exit(g, point):
		return "placement.stranded"
	return ""


static func has_exit(g, point: Vector2) -> bool:
	# An accessible shore also counts. Ordinary founding allows a sea
	# crossing inside this radius, even before a shipyard has been built.
	var grid = g.frontier.grid
	var near: float = g.Plots.spacing(g)
	var reach: float = g.Plots.radius(g)
	for direction in [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]:
		var i: int = grid.index_of(point + direction * (near + grid.STEP))
		if grid.site(i) >= 0 and (not g.s.beacon or grid.center(i).distance_to(g.positions[g.BEACON]) >= near):
			return true
	# A peninsula or narrow strait may miss all four rapid probes.
	for i in grid.disc(point, reach):
		var p: Vector2 = grid.center(i)
		if p.distance_to(point) >= near and (not g.s.beacon or p.distance_to(g.positions[g.BEACON]) >= near):
			return true
	return false


func valid(g, places: PackedVector2Array, complete := false) -> bool:
	if places.size() != g.seats:
		return false
	for i in places.size():
		var p := places[i]
		if p == NONE and not complete:
			continue
		if not reason(g, p, places.slice(0, i)).is_empty():
			return false
		if p != g.frontier.grid.center(g.frontier.grid.index_of(p)):
			return false
	return true


func suggest(g, seat: int) -> Vector2:
	# Use the map generator's balanced sites, skipping any displaced by
	# a free pick. The host validates bots and humans by exactly the same rule.
	for n in _anchors.size():
		var p := _anchors[(seat + n) % _anchors.size()]
		if reason(g, p, homes).is_empty():
			return p
	var grid = g.frontier.grid
	for site in g.map_data.sites:
		var point: Vector2 = grid.center(grid.index_of(site))
		if reason(g, point, homes).is_empty():
			return point
	return NONE


func reserve(g, seat: int, point: Vector2) -> bool:
	if not active or seat < 0 or seat >= homes.size() or homes[seat] != NONE:
		return false
	var grid = g.frontier.grid
	var cell: int = grid.index_of(point)
	if cell < 0:
		return false
	point = grid.center(cell)
	if not reason(g, point, homes).is_empty():
		return false
	homes[seat] = point
	return true


func finish(g) -> bool:
	if not active or g.s.t != 0:
		return false
	for f in g.seats:
		if homes[f] == NONE and not reserve(g, f, suggest(g, f)):
			return false
	if not valid(g, homes, true):
		return false
	# The ordinary first snapshot already transports plots, ownership and
	# resource counts. A capital uses its own ID as parent, just like a move.
	for f in g.seats:
		var town: int = g.capital(f)
		g.s.plots[town] = [homes[f], town]
	g.apply_plots()
	var fringe = g.frontier
	g.s.land.fill(0)
	var extent: float = 37. if g.map_data.scale == 1 else 5.5 * fringe.tile_step
	for f in g.seats:
		g.s.area[f] = [0, 0]
	# On cramped custom maps award overlap to the nearest starting capital.
	for f in g.seats:
		for cell in fringe.grid.disc(homes[f], extent):
			var owner: int = g.s.land[cell] - 1
			var p: Vector2 = fringe.grid.center(cell)
			if owner < 0 or p.distance_squared_to(homes[f]) < p.distance_squared_to(homes[owner]):
				fringe.place(g.s, cell, f)
	g.s.land_rev += 1
	return true


func update(a, dt: float):
	var direction: Vector2 = a.hotkeys.pan(a)
	if direction != Vector2.ZERO:
		a.sea.focus += direction * dt * 330. / a.sea.factor
		a.sea.change()
	if a.sea.zoom == 1.:
		# The placement map is drawn separately from the hidden world. Fit
		# its outermost land cells between the title and confirmation bar.
		a.sea.factor = minf(a.sea.factor, (a.size.y - 208.) / a.sea.world_size.y)
	a.queue_redraw()


func _visible(a) -> bool:
	if candidate == NONE:
		return false
	var marker := Rect2(a.sea.screen(candidate), Vector2.ZERO).grow(23.)
	if not Rect2(Vector2.ZERO, a.size).encloses(marker):
		return false
	for item in a.buttons:
		if marker.intersects(item[0]):
			return false
	return true


# Only explicit navigation follows the chosen site. Mouse wheel, pinch and
# dragging keep using the cursor and never snap back to the selection.
func _show_site(a, zoom: float):
	var sea = a.sea
	var site: Vector2 = homes[a.me] if homes[a.me] != NONE else candidate
	if zoom <= 1.:
		sea.reset_camera()
	elif site == NONE:
		sea.rescale(a.size * .5, zoom)
	else:
		sea.zoom = zoom
		sea.focus = site
		sea.change()
		# The ordinary camera stops at the map edge. Keep a small gutter on
		# the placement canvas so even a coastal site clears the controls.
		var p: Vector2 = sea.screen(site)
		var inset := p.clamp(Vector2(25, 92), a.size - Vector2(25, 103))
		sea.focus += (p - inset) / sea.factor


func action(a, key: String, p: Vector2):
	var sea = a.sea
	match key:
		"place_quit":
			a.home()
			return
		"place_back":
			leaving = not leaving
			return
		"place_out", "place_in":
			_show_site(a, sea.zoom * (1.4 if key == "place_in" else 1. / 1.4))
			return
		"place_return":
			_show_site(a, sea.zoom)
			return
		"place_view":
			sea.reset_camera()
			return
	if pending or leaving or homes[a.me] != NONE:
		return
	match key:
		"place_auto":
			candidate = suggest(a.game, a.me)
			message = ""
			_show_site(a, sea.zoom)
		"place_confirm":
			if candidate != NONE and reason(a.game, candidate, homes).is_empty():
				if not _visible(a):
					_show_site(a, sea.zoom)
					return
				pending = true
				if not a.net.request_home(candidate):
					pending = false
					message = "deployment.busy"
		"":
			var point: Vector2 = sea.world(p)
			var grid = a.game.frontier.grid
			var idx: int = grid.index_of(point)
			if idx >= 0:
				point = grid.center(idx)
			message = reason(a.game, point, homes)
			candidate = point if message.is_empty() else NONE


func key_input(a, event: InputEventKey):
	if not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_ESCAPE:
			action(a, "place_back", Vector2.ZERO)
		KEY_ENTER, KEY_KP_ENTER:
			action(a, "place_confirm", Vector2.ZERO)
		KEY_HOME:
			action(a, "place_return", Vector2.ZERO)
		KEY_PLUS, KEY_EQUAL, KEY_KP_ADD:
			action(a, "place_in", Vector2.ZERO)
		KEY_MINUS, KEY_KP_SUBTRACT:
			action(a, "place_out", Vector2.ZERO)


func release(a, p: Vector2):
	if a.pressed and not a.drag and p.distance_to(a.down) < 15:
		if a.pan_button == MOUSE_BUTTON_RIGHT:
			candidate = NONE
			message = ""
		elif not a.pan_button and a.hit(p) == a.pressed_id:
			action(a, a.pressed_id, p)
	a.pressed = false
	a.drag = false
	a.pan_button = 0


func _flag(a, seat: int, point: Vector2):
	var p: Vector2 = a.sea.screen(point)
	var color: Color = a.sea.INKS[seat]
	var mine: bool = seat == a.me
	var extent: float = 37. if a.game.map_data.scale == 1 else 5.5 * a.game.frontier.tile_step
	var radius := maxf(10., (extent if mine else gap) * a.sea.factor)
	a.draw_circle(p, radius, Color(color, .18))
	a.draw_arc(p, radius, 0., TAU, 72, a.GOLD if mine else color, 2., true)
	a.draw_circle(p, 21. if mine else 16., a.DARK)
	a.draw_circle(p, 19. if mine else 14., a.GOLD if mine else color, false, 2., true)
	var size := Vector2.ONE * (30 if mine else 22)
	a.draw_texture_rect(a.sea.markers[a.sea.color_order[seat]][1], Rect2(p - size * .5, size), false)


func draw(a):
	var sea = a.sea
	var x: float = a.size.x * .5
	var y: float = a.size.y - 70.
	var mine: bool = homes[a.me] != NONE
	var ready: int = homes.size() - homes.count(NONE)
	a.draw_rect(Rect2(Vector2.ZERO, a.size), Color("213f49"))
	a.draw_texture_rect(sea.terrain, Rect2(sea.screen(Vector2(-150, -150)), sea.terrain.get_size() * sea.factor), false)
	if a.game.s.beacon:
		var beacon: Vector2 = sea.screen(a.game.positions[a.game.BEACON])
		a.draw_texture_rect(sea.markers[-1][2], Rect2(beacon - Vector2(15, 15), Vector2(30, 30)), false)
	for seat in homes.size():
		if homes[seat] != NONE:
			_flag(a, seat, homes[seat])
	if not mine and candidate != NONE:
		_flag(a, a.me, candidate)
	var title := L.t("placement.wait" if mine else "placement.title")
	var top := Rect2(x - 234, 14, 468, 52)
	a.panel(top)
	a.target(top, "block")
	if deadline > 0:
		a.text_at(top.position.x + 18, 47, title, 22, a.BONE, a.bold, 0, 279)
		var left := maxi(0, ceili((deadline - Time.get_ticks_msec()) / 1000.))
		a.text_at(top.end.x - 18, 47, "%d/%d    %s" % [ready, a.net.humans, a.fmt(left)], 20, a.GOLD, a.bold, 2, 142)
	else:
		a.center(x, 47, title, 23, a.BONE, a.bold, 430)
	a.btn(Rect2(18, 16, 132, 48), "place_back", L.t("deployment.cancel" if leaving else "placement.exit"), false, 18)
	var nav: float = a.size.x - 174
	a.btn(Rect2(nav, 16, 46, 48), "place_out", "−", false, 25)
	a.btn(Rect2(nav + 50, 16, 60, 48), "place_view", L.t("placement.all"), false, 17)
	a.btn(Rect2(nav + 114, 16, 46, 48), "place_in", "+", false, 25)
	var bar := Rect2(x - 313, y - 7, 626, 62)
	a.panel(bar)
	a.target(bar, "block")
	if leaving:
		a.text_at(x - 294, y + 31, L.t("placement.leave"), 19, a.BONE, a.bold, 0, 270)
		a.btn(Rect2(x - 14, y, 150, 48), "place_back", L.t("deployment.cancel"), true, 18)
		a.btn(Rect2(x + 144, y, 160, 48), "place_quit", L.t("placement.exit"), false, 18)
	elif mine or pending:
		a.center(x, y + 31, L.t("placement.accepted" if mine else "placement.check"), 19, a.BONE, a.bold, 588)
	else:
		var away := candidate != NONE and not _visible(a)
		var tip := message if message else "placement.adjust" if candidate != NONE else "placement.hint"
		if away:
			tip = "placement.offscreen"
		a.text_at(x - 295, y + 31, L.t(tip), 19, a.RED if message else a.BONE, a.bold, 0, 274)
		a.btn(Rect2(x - 10, y, 133, 48), "place_auto", L.t("deployment.auto"), false, 17)
		var confirm := Rect2(x + 132, y, 172, 48)
		if away:
			a.btn(confirm, "place_return", L.t("placement.return"), true, 18)
		else:
			a.btn(confirm, "place_confirm", L.t("placement.confirm"), candidate != NONE, 18, candidate == NONE)
