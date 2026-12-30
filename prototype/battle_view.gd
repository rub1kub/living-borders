extends RefCounted
## One continuous order, from the first marching step to the verdict. The
## model owns the order, the forecast and the clock, including during pauses.
const INK := Color("182730")
const LIGHT := Color("fff0c1")
const FOAM := Color("bdece1")
const NEUTRAL := Color("e9e1cb")
const ROWS := [-1, 0, 1]
const IMPACTS := [1.05, 2.21, 3.46, 4.49]
const LANES := [-1, 0, 1, 0, 1, -1]

# Right-facing silhouettes, with the same scale and outline as the villagers.
# A swept crest for the column, a flat cap for the watch and a russet hood
# for the villagers. Dye, face and silhouette remain legible at native size.
const HEAD := [
	"##chc##...", ".#scch##..", ".#shhhc#..", ".#dssccc#.", ".#bfpf#..."
]
const WATCH := [
	"...####...", "..#laaa#..", ".#adcdd#..", ".#ccchcc#.", ".#dfpf#..."
]
const HOOD := [
	"..........", "..####....", ".#bolo#...", "#bbcccb#..", ".#bfpf#..."
]
const POSES := [
	[".#dbff#...", "#dccd###..", "#sch#chc#.", "#scb#cgc#.", ".#bb#scs#.", ".#b#.###..", ".##..##..."],
	[".#dbff#...", ".#ccd###..", "#sch#chc#.", "#scb#cgc#.", "##bb#scs#.", "#b#.#b##..", ".#...##..."],
	["..#dbff#..", ".#scc####.", "#cchc#chc#", "#scbb#cgc#", ".#bbd#scs#", ".#b#..###.", "##...##..."],
	["#dbff#....", ".#dccd#...", ".#hccf###.", "..#sb#chc#", "..#bb#cgc#", ".#b##dscs#", ".##..####."],
	[".#dbff#...", "#dccch#...", "#scccf#...", "#csbbd#...", "##sccs#...", ".#b##b#...", ".##..##..."]
]
# A canvas supply cart for a timber siege, with the country's colours.
# Artillery support is recognisable by the heavy bronze silhouette.
const CANVAS := [
	"......##########........", ".....#haahaaaahc#.......",
	"....#haadhaaaahcc#......", "....#aaadhadaadcc#......",
	"....#cchccccchccc#......", "....#scscscsscscc#......",
	"....#bsbbbbbbbbb#......."
]
const BRONZE := [
	"..................####..", "..............####goo#..",
	"......########gohhgod#..", ".....#gggohhhhgoddgd##..",
	"....#ogggogdddgdd###....", "....#dogddgo#####.......",
	"....##bcccbo#####......."
]
const WHEELS := [
	".####gggggggggggg####...", ".#obbbbbbbbbbbbbbbbb#...",
	"..##hhh######hhh#####...", "...#gbbg#...#gbbg#......",
	"...#bhgb#...#bhgb#......", "...#gbbg#...#gbbg#......",
	"....####.....####......."
]
var _wagons := {}
var _figures := {}
var _fields := {}
var _guides := {}
var _world := 0
var _incoming := {}
var _district_key := []
var _district := PackedInt32Array()


# Preview the district that would transfer on victory. Keep the player's
# freehand claim separate and in front. Reuse the border shader and rebuild
# the flood only when its inputs change, never once per animation frame.
func preview(sea) -> PackedInt32Array:
	var a = sea.app
	var selection: PackedInt32Array = a.claim_preview
	var i: int = sea.active
	var g = sea.model
	if not selection.is_empty() or i < 0 or i >= g.positions.size() or i == g.BEACON or a.page != "":
		return selection
	var owner: int = g.s.who[i]
	if owner < 0 or a.spectating or a.hidden_hud or a.popup or a.builder.active or a.sketching or a.quote:
		return selection
	var job: Dictionary = g.job_at(i)
	var f: int = a.me
	if job:
		if job.kind != g.ATTACK or job.b != i:
			return selection
		f = job.f
	elif f == owner or g.peace(f, owner) or g.route(f, i) < 0:
		return selection
	var key := [g.get_instance_id(), i, owner, f, g.s.land_rev, g.plot_revision]
	if key != _district_key:
		_district_key = key
		_district = g.frontier.capture_preview(g, i, f)
	return _district


class Frame:
	var units := []
	var flags := []
	var afloat := false
	var contact: Vector2
	var gate: Vector2
	var fallback: Vector2
	var shore := Vector2.INF
	var t: float
	var clock: float
	var ice: bool
	var extra := 0
	var deploy := -1.2

	# Sort each gunwale just in front of its passengers, behind nearer crews.
	func add_boat(deck: Vector2) -> void:
		afloat = true
		units.append([deck + Vector2(0, .25)])


func _ink(sea, f: int) -> Color:
	return sea.INKS[f] if f >= 0 else NEUTRAL


func _figure(sea, f: int, pose: int, hood: bool, guard := false) -> Texture2D:
	var shade: int = sea.color_order[f] if f >= 0 else -1
	var key := (shade + 1) * 16 + (10 if hood else 5 if guard else 0) + pose
	if _figures.has(key):
		return _figures[key]
	var dye := _ink(sea, f).lerp(Color("cbb897"), .08)
	var palette := {
		"#": INK, "s": INK.lerp(dye, .52), "c": dye, "h": dye.lerp(LIGHT, .45),
		"l": Color("efda99"), "d": Color("485360"), "b": Color("704030"),
		"a": Color("acbdb4"), "o": Color("bf7840"), "p": INK, "f": Color("f6bb85"),
		"g": LIGHT if not hood else Color("b2764d")
	}
	var img := Image.create(10, 12, false, Image.FORMAT_RGBA8)
	var shift := 1 if pose == 2 else (-1 if pose == 3 else 0)
	var hat := HOOD if hood else WATCH if guard else HEAD
	for y in 12:
		var row: String = hat[y] if y < 5 else POSES[pose][y - 5]
		for x in row.length():
			if row[x] != ".":
				var col := x + shift if y < 5 else x
				if col >= 0:
					img.set_pixel(col, y, palette[row[x]])
	if guard and not hood and pose != 4:
		# A broad square front with a vertical stripe contrasts with the
		# smaller round emblem on the approaching party.
		var corner := Vector2i(4 + absi(shift), 6 + int(pose == 3))
		img.fill_rect(Rect2i(corner, Vector2i(5, 5)), INK)
		img.fill_rect(Rect2i(corner + Vector2i.ONE, Vector2i(3, 3)), dye)
		img.fill_rect(Rect2i(corner + Vector2i(2, 1), Vector2i(1, 3)), palette.s)
	_figures[key] = ImageTexture.create_from_image(img)
	return _figures[key]


func _wagon(sea, f: int, bronze: bool) -> Texture2D:
	var key: int = sea.color_order[f] * 2 + int(bronze)
	if _wagons.has(key):
		return _wagons[key]
	var dye := _ink(sea, f)
	var palette := {
		"#": INK, "a": Color("cfbf99"), "b": Color("78452e"), "c": dye, "d": Color("564338"),
		"g": Color("b67a39"), "h": LIGHT, "o": Color("d79b48"), "s": dye.lerp(INK, .42)
	}
	var img := Image.create(24, 14, false, Image.FORMAT_RGBA8)
	var rows := (BRONZE if bronze else CANVAS) + WHEELS
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			if row[x] != ".":
				img.set_pixel(x, y, palette[row[x]])
	_wagons[key] = ImageTexture.create_from_image(img)
	return _wagons[key]


func _train(sea, j, frame: Frame, field: Dictionary, route, progress: float, push: float) -> Vector2:
	var side: float = field.axis.x
	var from: Vector2 = sea.sites[j.a]
	var base: Vector2 = field.center - Vector2(side * 36., field.axis.y * 15.) + Vector2.DOWN * 6.
	if (base - from).dot(field.assembly - from) < 0.:
		base = from + Vector2.DOWN * 7.
	var loss := maxf(0., -push) * smoothstep(4.47, 5.85, frame.t)
	var pos := base - Vector2(side * 13. * loss, 0)
	if frame.t < 0.:
		# Follow a point further back along the route, including on bends.
		var length := maxf(1., route.steps * field.stop)
		var rear := maxf(0., progress - 24. / length)
		var point := _column(sea, j, field, route, rear)
		pos = point.lerp(base, smoothstep(.58, 1., progress))
		if progress < .84:
			side = -1. if sea._faces_left(route, j.a, rear * field.stop) else 1.
	var afloat: bool = sea._water(Vector2i(pos.round()))
	if afloat and frame.ice and frame.t > -1.:
		pos = pos.move_toward(field.center, maxf(0., pos.distance_to(field.center) - 25.))
		afloat = false
	if afloat:
		pos.y += sin(frame.clock * 3.5 + side)
	elif frame.t < 0. or loss > 0.:
		pos.y -= absf(sin(frame.clock * 6.)) * .8
	pos = pos.round()
	var artillery: bool = j.get("guns", 0) > 0
	var size := Vector2(side * 24., 14.)
	var opacity := 1. - .68 * loss
	if not afloat:
		sea.line(pos + Vector2(-10, 0), pos + Vector2(9, 0), Color(INK, .57 * opacity), 2.)
	sea.draw_texture_rect(_wagon(sea, j.f, artillery), Rect2(pos - Vector2(12, 14), size), false,
		Color(Color.WHITE, opacity))
	if afloat:
		_hull(sea, pos, frame.clock)
	return pos + Vector2(side * 10., -12.) if artillery else Vector2.INF


func _cloud(sea, pos: Vector2, age: float, drift: float, wet: bool):
	if age < 0. or age >= .86:
		return
	var fade := 1. - age / .86
	for n in 6:
		var u := clampf(age * 1.8 - n * .07, 0., 1.)
		var offset := Vector2((drift * 5. + cos(n * 2.5) * 6.) * u, -(4. + n * 1.6) * u)
		var radius := 1. + roundf(u * (1. + n % 3))
		var p := (pos + offset).round()
		var tone := FOAM if wet else Color("695c53").lerp(Color("d2c8ad"), u)
		sea.draw_rect(Rect2(p - Vector2.ONE * radius, Vector2.ONE * radius * 2.), Color(tone, fade * .61))


func _volley(sea, frame: Frame, muzzle: Vector2, axis: Vector2) -> void:
	for beat in [IMPACTS[0], IMPACTS[2]]:
		var age: float = frame.t - beat
		if age < -.5 or age >= .86:
			continue
		var target := (frame.contact + axis * 10. + Vector2(0., -4.)).round()
		_cloud(sea, muzzle, age + .5, axis.x, false)
		if age < 0.:
			if age < -.38:
				var burst := Color(LIGHT, (-.38 - age) * 7.)
				sea.draw_rect(Rect2(muzzle - Vector2(3., 1.), Vector2(6., 2.)), burst)
				sea.draw_rect(Rect2(muzzle - Vector2(1., 3.), Vector2(2., 6.)), burst)
			# A high arc and a single light pixel keep the ball legible in
			# the trees behind the standards, even on a dark shoreline.
			for n in range(3, -1, -1):
				var u := maxf(0., 1. + age * 2. - n * .043)
				var pos := (muzzle.lerp(target, u) - Vector2(0., 24. * 4. * u * (1. - u))).round()
				if n:
					sea.draw_rect(Rect2(pos - Vector2.ONE, Vector2(2., 2.)), Color(LIGHT, .85 - n * .19))
				else:
					sea.draw_rect(Rect2(pos - Vector2.ONE, Vector2(3., 3.)), INK)
					sea.draw_rect(Rect2(pos, Vector2.ONE), LIGHT)
		else:
			_cloud(sea, target, age, axis.x, frame.afloat)
			if age < .32:
				_contact(sea, target, age, frame.afloat)
				for n in 5:
					var spark := Vector2.from_angle((n * .18 - .91) * PI) * (age * 48. + 3.)
					sea.draw_rect(Rect2(target + spark.round(), Vector2(2., 2.)), Color(LIGHT, 1. - age / .32))


func _more_fronts(app) -> bool:
	return app.running and not app.hidden_hud and app.layers.mode == app.layers.FRONTS


# Only actual marches are drawn. In a large lobby most of them belong to
# other countries. Keep their moving units, but reserve the full trail for
# the player's front, a selected road or the Beacon.
func routes(sea) -> void:
	_guides.clear()
	var game = sea.model
	if _world != game.get_instance_id():
		_world = game.get_instance_id()
		_incoming.clear()
		_fields.clear()
	var mine: int = sea.app.me
	var focus := []
	for job in game.s.jobs:
		if job.kind != game.ATTACK:
			continue
		var lane: Dictionary = sea.paths[sea.path_id(job.a, job.b)]
		if not lane.bounds.intersects(sea.visible_world):
			continue
		var owner: int = game.s.who[job.b]
		var rank := 0
		if job.b == sea.active:
			rank = 7
		elif owner == mine:
			rank = 6 if job.b == game.capital(mine) else 5
		elif job.a == sea.active:
			rank = 4
		elif job.f == mine:
			rank = 3
		elif job.b == game.BEACON or job.b == sea.hover:
			rank = 2
		elif sea.app.page != "" or _more_fronts(sea.app):
			rank = 1
		if rank:
			focus.append([rank * 1000 - (job.end - game.s.t), job, lane])
	focus.sort_custom(func(a, b): return a[0] > b[0])
	var slots := 4 if sea.app.size.x < 1000. else 6
	if sea.app.page != "":
		slots = 3
	# Every incoming order keeps its defensive front. A large war should
	# reduce the long trails, never erase the fact that a town is threatened.
	for n in range(slots, focus.size()):
		var job = focus[n][1]
		if game.s.who[job.b] == mine:
			var home: Vector2 = sea.sites[job.b]
			var radius := 10. if sea.overview else maxf(9., sea.factor * 24.)
			var lane = focus[n][2]
			var bend: Vector2 = sea.point_on(lane, job.a, maxf(.15, 1. - 26. / lane.steps))
			var angle := home.direction_to(bend).angle()
			sea.draw_arc(home, radius / sea.factor, angle - .85, angle + .85, 12,
				INK, 4. / sea.factor, true)
			sea.draw_arc(home, radius / sea.factor, angle - .82, angle + .82, 12,
				_ink(sea, mine), 2. / sea.factor, true)
	# Paint the important ends last, so the direction at a junction survives
	# crossing lines. Reciprocal marches use opposite sides of the same road.
	for n in range(mini(slots, focus.size()) - 1, -1, -1):
		var job = focus[n][1]
		var lane = focus[n][2]
		var reverse: Dictionary = game.job_at(job.a)
		var pair: bool = reverse.get("kind", -1) == game.ATTACK and reverse.a == job.b
		var guide := _route(sea, job, lane, pair)
		_guides[job.b] = guide
	for i in _guides:
		_front(sea, _guides[i])
	_return_watch(sea)


func _lane_point(sea, j, r, field: Dictionary, u: float, offset: Vector2) -> Vector2:
	if field:
		# End at the assembly point so the trail stays under the moving
		# party, even when the final bend turns away from the town gate.
		return _column(sea, j, field, r, u)
	return sea.point_on(r, j.a, u) + offset * sin(PI * u)


func _route(sea, j, r, pair: bool) -> Dictionary:
	var now: float = sea.app.now()
	var clash: float = j.get("clash", j.end - 6)
	var travel := clampf((now - j.start) / maxf(1., clash - j.start), 0., 1.)
	var target: Vector2 = sea.sites[j.b]
	var source: Vector2 = sea.sites[j.a]
	var owner: int = sea.model.s.who[j.b]
	var capital: bool = j.b == sea.model.capital(owner)
	var small: bool = sea.overview or sea.factor < .92
	var field := {} if small else _battlefield(sea, j, target, owner, now < clash)
	var px: float = 1. / sea.factor
	var length := maxf(1., r.steps * field.get("stop", 1.) / px)
	var start := 8. if j.a == sea.model.capital(j.f) else 4.
	var gate := 12. if capital or j.b == sea.Game.BEACON else 8.
	if not sea.overview:
		start = maxf(start, (22. if j.a == sea.model.capital(j.f) else 14.) / px)
		gate = maxf(gate, (33. if capital else 22.) / px)
	var offset := Vector2.ZERO
	if pair:
		offset = source.direction_to(target).orthogonal()
		if field:
			# Keep this lane until contact, even when the opposite order
			# ends earlier. Soldiers, standard and trail use the same lane.
			field.offset = offset * minf(8., r.steps * .12)
		else:
			offset *= minf(5. * px, r.steps * .22)
	var first := minf(.24, start / length)
	var short := small and length < gate + 22.
	var last := maxf(.39, 1. - (gate + (8. if short else 15.)) / length) if small else 1.
	var head := lerpf(first, last, travel) if small else maxf(first, travel)
	var facing := target.direction_to(_lane_point(sea, j, r, field, last, offset))
	if facing.is_zero_approx():
		facing = target.direction_to(source)
	var dye := _ink(sea, j.f)
	var point := _lane_point(sea, j, r, field, head, offset)
	var bearing := _lane_point(sea, j, r, field, maxf(0., head - .06), offset).direction_to(
		_lane_point(sea, j, r, field, minf(1., head + .06), offset))
	if bearing.is_zero_approx():
		bearing = -facing
	# A solid trail ends at the column. Short pale dashes show the road
	# still ahead. Never draw a fixed pair of arrows on top of the troops.
	var route := PackedVector2Array()
	var future := PackedVector2Array()
	var samples := clampi(ceili((last - first) * length / 5.), 2, 112)
	for k in samples + 1:
		var u := lerpf(first, last, float(k) / samples)
		var p := _lane_point(sea, j, r, field, u, offset)
		if u <= head:
			route.append(p)
		else:
			future.append(p)
	if route and route[-1] != point:
		route.append(point)
	if future:
		future.insert(0, point)
		if future.size() % 2:
			future.remove_at(future.size() - 1)
	var w := clampf(px, .55, 10.)
	if route.size() > 1:
		var strength := 1. if now < clash else .53
		sea.draw_polyline(route, Color(INK, strength * .88), w * 4.2, true)
		sea.draw_polyline(route, Color(dye, strength), w * 2., true)
	if not future.is_empty():
		sea.draw_multiline(future, Color(INK, .92), w * 3.6, true)
		sea.draw_multiline(future, Color(dye.lerp(LIGHT, .45), .97), w * 1.8, true)
	if not small and length > 60. and travel < .85:
		var step := clampf(head + .13, first + .08, last - .04)
		var dir := _lane_point(sea, j, r, field, step - .045, offset).direction_to(
			_lane_point(sea, j, r, field, step + .045, offset))
		_arrow(sea, _lane_point(sea, j, r, field, step, offset), dir, dye, w)
	return {"src": j.a, "start": j.start, "home": target, "guard": owner, "point": point,
		"bearing": bearing, "facing": facing, "gate": gate * px, "small": small,
		"short": short, "militia": j.get("militia", false), "incoming": owner == sea.app.me, "clash": clash}


func _arrow(sea, pos: Vector2, dir: Vector2, dye: Color, unit: float) -> void:
	if dir.is_zero_approx():
		return
	var across := dir.orthogonal()
	for n: float in [6., 4.]:
		var tip := pos + dir * n * unit
		var tail := pos - dir * n * .8 * unit
		var wing := across * n * .86 * unit
		sea.draw_colored_polygon(PackedVector2Array([tip, tail + wing,
			pos - dir * n * .26 * unit, tail - wing]), INK if n == 6. else dye)


func _front(sea, g: Dictionary) -> void:
	var px: float = 1. / sea.factor
	var home: Vector2 = g.home
	var angle: float = g.facing.angle()
	var radius: float = g.gate
	var dye := _ink(sea, g.guard)
	# Face the actual last bend, including a ferry approaching from behind
	# the town. Extra white dots appear only after the militia actually joined.
	var width := clampf(px, .58, 10.)
	var rim := Color("f19373") if g.incoming else LIGHT
	if g.incoming and g.small:
		# Keep a threatened town identifiable at a glance even if its
		# nearest neighbour is only a dozen screen pixels away.
		var beat := .5 + .5 * cos((sea.app.now() - g.start) * 3.)
		var arc := radius + (1. - beat) * 1.8 * width
		sea.draw_arc(home, arc, angle + 1., angle + TAU - 1., 23,
			Color(INK, .76), width * 3.6, true)
		sea.draw_arc(home, arc, angle + 1., angle + TAU - 1., 23,
			Color(rim, .58 + beat * .42), width * 1.9, true)
	sea.draw_arc(home, radius, angle - 1.04, angle + 1.04, 16, Color(INK, .93), width * 5., true)
	sea.draw_arc(home, radius, angle - 1., angle + 1., 16, dye, width * 2.8, true)
	for side: float in [-1., 1.]:
		var end := home + Vector2.from_angle(angle + side) * radius
		sea.draw_circle(end, width * 2.2, INK)
		sea.draw_circle(end, width * 1.35, rim)
		if g.militia:
			var post := end + end.direction_to(home) * width * 4.
			sea.draw_circle(post, width * 2.2, INK)
			sea.draw_circle(post, width * 1.35, LIGHT)
	if g.guard < 0 or not g.small or g.short:
		return
	var t: float = sea.app.now() - g.clash
	var deploy := smoothstep(_deploy(g.clash - g.start), .15, t)
	var at: Vector2 = home + g.facing * (radius + px * (deploy * 3. - 1.))
	_shield(sea, at, dye, px, g.militia)


func _shield(sea, pos: Vector2, dye: Color, px: float, raised: bool) -> void:
	for size in [5.7, 4.]:
		var s: float = px * size
		var shape := PackedVector2Array()
		for p in [Vector2(-1., -1.), Vector2(1., -1.), Vector2(.96, .38),
				Vector2(0., 1.16), Vector2(-.96, .38)]:
			shape.append(pos + p * s)
		sea.draw_colored_polygon(shape, INK if size > 4. else dye)
	sea.draw_line(pos + Vector2.UP * 3. * px, pos + Vector2.DOWN * 3. * px,
		LIGHT if raised else dye.lerp(INK, .54), px * 1.8)


func _deploy(duration: float) -> float:
	return -clampf(duration * .52, .75, 4.5)


# The defenders never leave the city in the simulation. Reuse the last
# rendered guard poses for the short walk home, only after a real report of
# a repulse. Never turn a cancelled order or a prediction into a victory.
func _return_watch(sea) -> void:
	var game = sea.model
	var mine: int = sea.app.me
	if sea.overview or sea.factor < .92 or mine < 0 or mine >= game.seats:
		return
	var now: float = sea.app.now()
	for report in game.s.f[mine].get("reports", []):
		var age: float = now - report.time
		if age > 2.1:
			break
		var frame := _returning(sea, report, now)
		if frame:
			_draw_frame(sea, frame)


func _returning(sea, report: Dictionary, now: float) -> Frame:
	var age: float = now - report.time
	var game = sea.model
	if age < 0. or report.get("won", true) or report.defender < 0:
		return null
	var town: int = report.target
	var field: Dictionary = _fields.get(town, {})
	if (field.get("end", -1) != report.time or field.match != game.get_instance_id()
			or field.a != report.source or game.s.who[town] != report.defender
			or game.job_at(town) or not field.has("watch") or not sea.visible_world.has_point(field.gate)):
		return null
	var frame := Frame.new()
	frame.clock = now
	frame.t = -8.
	var deck := Vector2.INF
	for n in field.watch.size():
		var unit = field.watch[n]
		var u := smoothstep(n * .06, 1.58 + n * .075, age)
		if u > .98:
			continue
		var start: Vector2 = unit[0]
		var dest: Vector2 = field.gate
		var pos := start.lerp(dest, u)
		pos.y += sin(PI * u) * (n - 1.5) * 1.6
		var wet: bool = not field.ice and sea._water(Vector2i(pos.round()))
		if wet:
			deck = pos
		var left := dest.x < start.x
		var opacity := 1. - smoothstep(.6, 1., u)
		var pose := 4 if unit[2] == 4 else int(now * 6. + n) % 2
		frame.units.append([pos, unit[1], pose, unit[3], left, true, opacity])
		if pose == 4 and u < .89:
			frame.flags.append([pos, unit[1], -1. if left else 1., u, true, 1. - u])
	if deck.is_finite():
		frame.add_boat(deck)
	return frame if frame.units else null


# Direction and side stay visible at country scale. The pale trailing bars
# identify a siege without a new text label over the map.
func _advance(sea, field: Dictionary, j, route, progress: float, pos: Vector2) -> void:
	var ahead := _column(sea, j, field, route, minf(1., progress + .1))
	var bearing := pos.direction_to(ahead)
	if bearing.is_zero_approx():
		bearing = pos.direction_to(field.center)
	var guide: Dictionary = _guides.get(j.b, {})
	if guide and guide.start == j.start and guide.src == j.a:
		pos = guide.point
		bearing = guide.bearing
	var step: Vector2 = bearing / sea.factor
	var dye := _ink(sea, j.f)
	var scale := .74 if guide.is_empty() or guide.short else 1.
	_arrow(sea, pos, bearing, dye, scale / sea.factor)
	if j.get("siege", 0) > 0:
		sea.line(pos - step * 7., pos - step * 11., INK, 4. / sea.factor)
		sea.line(pos - step * 7., pos - step * 11., LIGHT, 2. / sea.factor)


# Choose a shoulder of the actual last bend. A straight line between the towns
# can approach a harbour from the opposite side of its curved ferry lane.
func _layout(sea, j, home: Vector2, owner: int) -> Dictionary:
	var route = sea.paths[sea.path_id(j.a, j.b)]
	var u := maxf(.15, 1. - 26. / route.steps)
	var approach: Vector2 = sea.point_on(route, j.a, u)
	var delta := approach - home
	var keep: bool = j.b == sea.model.capital(owner)
	var edge := 31. if keep else 17. if j.b == sea.Game.BEACON else 20.
	var bend: Vector2 = sea.point_on(route, j.a, maxf(.1, 1. - (edge + 23.) / route.steps))
	var side := signf(bend.x - home.x)
	if side == 0.:
		side = 1. if sea._faces_left(route, j.a, u) else -1.
	if side > 0. and sea.model.s.build[j.b] > 0:
		edge += 10.
	var wide := edge + 24.
	var best := INF
	var center := Vector2.ZERO
	var iced: bool = sea.model.iced(j.a, j.b)
	var axis := Vector2(-side, clampf(-delta.y * .016, -.42, .42))
	var origin: Vector2 = sea.sites[j.a]
	var forward := origin.direction_to(home)
	var depth := clampf((route.steps - wide) * .33, 11., 17.)
	# Prefer the approach side, clear of the roof and facing the same terrain
	# across each rank. The lower positions are also useful on narrow islands.
	for offset in [
		Vector2(wide, clampf(bend.y - home.y, -18., 19.)), Vector2(wide, 4.),
		Vector2(wide, -10.), Vector2(wide, 17.), Vector2(wide - 6., 24.),
		Vector2(31., 26.), Vector2(26., 32.)
	]:
		var p: Vector2 = home + Vector2(offset.x * side, offset.y)
		var score := p.distance_to(bend) + .35 * p.distance_to(approach)
		# On short roads leave room for a visible march out of the source
		# town, even when a capital occupies much of the other end.
		var travel := (p - axis * depth - origin).dot(forward)
		score += maxf(0., minf(24., .24 * route.steps) - travel) * 2.
		if offset.x < 30.:
			score += 9.
		if delta.y < -20. and offset.y > 18.:
			score += 48.
		for k in [-1, 1]:
			var anchor: Vector2 = (p - axis * k * 11.).round()
			var sea_lane: bool = sea._water(Vector2i(anchor))
			for dy in ROWS:
				for dx in [-6, 6]:
					if sea._water(Vector2i(anchor + Vector2(dx, dy * 7))) != sea_lane:
						score += 5.
			if not iced and k > 0 and sea_lane != sea._water(Vector2i(bend)):
				score += 12.
			if sea_lane and k < 0:
				score += 13.
		if score < best:
			center = p
			best = score
	# The gate is on the near side of the building, not at the front line.
	# End the march upstream of the encounter. Walking all the way to 26px
	# first made the attackers run *backwards* to reach the first exchange.
	var gate := home + Vector2(side * (21. if keep else 11.), 7.)
	var assembly := (center - axis * depth).round()
	var anchor := (center - axis * 11.).round()
	# Pick a consistent landing place. A sand spit between the assembly
	# point and the first rank must not switch boats at t == clash.
	if not iced:
		assembly = _footing(sea, assembly, anchor, sea._water(Vector2i(anchor)))
	var stop := clampf(1. - assembly.distance_to(home) / route.steps, .10, u)
	var limit := maxf(.12, 1. - 35. / maxf(1., stop * route.steps))
	var road_back: Vector2 = sea.point_on(route, j.a, maxf(0., stop - 12. / route.steps))
	if (center - road_back).dot(axis) < 20.:
		road_back = assembly - axis * 9.
	var fallback := approach
	if delta.y < 15. and absf(delta.x) < edge + 4.:
		fallback.x = home.x + side * (edge + 4.)
	return {
		"match": sea.model.get_instance_id(), "start": j.start, "a": j.a,
		"center": center, "approach": approach, "entry": fallback, "gate": gate,
		"assembly": assembly, "back": road_back, "stop": stop, "limit": limit, "deployed": false,
		"axis": axis, "raised": -INF,
		"lead": 0., "change": -1., "previous": 0., "floe": null,
		"pressure": 0., "old_pressure": 0.
	}


func _matches(field: Dictionary, sea, j) -> bool:
	return (not field.is_empty() and field.match == sea.model.get_instance_id()
			and field.start == j.start and field.a == j.a)


# During the march only the last bend diverges from the painted lane. Both
# the lead figure and its standard finish exactly where the clash begins.
func _column(sea, j, field: Dictionary, route, progress: float) -> Vector2:
	var p: Vector2 = sea.point_on(route, j.a, progress * field.stop)
	var blend := smoothstep(field.limit, 1., progress)
	if field.has("offset"):
		p += field.offset * sin(PI * progress)
	return p.lerp(field.assembly, blend).round()


func _pressure(field: Dictionary, outlook: Dictionary, t: float) -> float:
	var lead := 1. if outlook.wins else -1.
	var magnitude := 2.5 + .75 * minf(absf(outlook.gap), 3.)
	if lead != field.lead or field.pressure != magnitude:
		field.old_pressure = field.pressure if field.lead != 0. else magnitude
		field.pressure = magnitude
		field.previous = field.lead if field.lead != 0. else lead
		field.lead = lead
		field.change = t
	var duration := clampf(5.96 - field.change, .055, .80)
	var turn := smoothstep(.0, duration, t - field.change)
	return lerpf(field.previous, lead, turn)


func _battlefield(sea, j, home: Vector2, owner: int, marching: bool) -> Dictionary:
	var field: Dictionary = _incoming.get(j.b, {}) if marching else _fields.get(j.b, {})
	if not _matches(field, sea, j):
		if not marching and _matches(_incoming.get(j.b, {}), sea, j):
			field = _incoming[j.b]
			_incoming.erase(j.b)
		else:
			field = _layout(sea, j, home, owner)
		if marching:
			field.deployed = true
			_incoming[j.b] = field
		else:
			_fields[j.b] = field
	return field


# Call once for each visible ATTACK, including the march. A clash first
# observed in progress (e.g. after joining a match) requires no prior frames.
func paint(sea, j) -> void:
	var home: Vector2 = sea.sites[j.b]
	var now: float = sea.app.now()
	var clash: float = j.get("clash", j.end - 6)
	var marching := now < clash
	var route = sea.paths[sea.path_id(j.a, j.b)]
	if marching:
		if not sea.visible_world.intersects(route.bounds):
			return
	elif not sea.visible_world.has_point(home):
		return
	var owner: int = sea.model.s.who[j.b]
	var field := _battlefield(sea, j, home, owner, marching)
	var frame := Frame.new()
	frame.clock = now
	frame.extra = 0 if j.get("opt", 0) == sea.Game.SIEGE else clampi(j.get("opt", 0), 0, 2)
	frame.deploy = _deploy(clash - j.start)
	var t := now - clash
	if not marching:
		t = 6. * t / maxf(.001, j.end - clash)
	frame.t = t
	var progress := clampf((now - j.start) / maxf(.001, clash - j.start), 0., 1.)
	var column: Vector2 = field.assembly
	if marching:
		column = _column(sea, j, field, route, progress)
		if not sea.visible_world.has_point(column) and not sea.visible_world.has_point(home):
			return
	elif not field.deployed:
		column = field.approach.lerp(field.entry, smoothstep(0., .42, t)).round()
	if marching and (sea.overview or sea.factor < .92):
		_advance(sea, field, j, route, progress, column)
		return
	# forecast.militia describes a possible counter. Only an actual call in
	# the public order brings out villagers. A fort due this turn is already
	# included in forecast.wins, just as it is when the host resolves the job.
	if j.get("militia", false) and not is_finite(field.raised):
		field.raised = maxf(frame.deploy + .32, minf(0., t)) if field.lead == 0. else t
	var push := 0.
	if not marching:
		var outlook: Dictionary = sea.model.forecast(j.b, j.power, j.end)
		push = _pressure(field, outlook, t)
		if sea.overview or sea.factor < .92:
			_distant(sea, j, home, field, j.f, owner, t, push)
			return
	frame.ice = sea.model.iced(j.a, j.b)
	if frame.ice and t > -1.:
		_floe(sea, field)
	var pressure := smoothstep(1.1, 4.15, t) * (1. - smoothstep(4.65, 5.9, t))
	var strength := lerpf(field.old_pressure, field.pressure, smoothstep(0., .72, t - field.change))
	frame.contact = field.center + field.axis * (pressure * push * strength)
	frame.gate = field.gate
	frame.fallback = field.back
	var shore: Vector2 = (field.center + field.axis * 11.).round()
	if not sea._water(Vector2i(shore)):
		frame.shore = shore
	for side in [1, -1]:
		var guard: bool = side == -1
		if guard and t < frame.deploy:
			continue
		var team: int = owner if guard else j.f
		var axis: Vector2 = field.axis * side
		var anchor: Vector2 = (field.center - axis * 11.).round()
		var start: Vector2 = field.gate if guard else column
		if not guard and marching and progress < field.limit:
			axis.x = -1. if sea._faces_left(route, j.a, progress * field.stop) else 1.
		if not guard and t <= 0.:
			anchor = start
		var loss := maxf(0., -push * side) * smoothstep(4.48, 5.85, t)
		var win := maxf(0., push * side) * smoothstep(4.44, 5.82, t)
		var rally := 0.
		if guard and is_finite(field.raised):
			rally = smoothstep(0., clampf(5.94 - field.raised, .06, 1.26), t - field.raised)
		if not frame.ice and sea._water(Vector2i(anchor)):
			if guard:
				start = _footing(sea, field.gate, anchor, true)
			_crew(sea, frame, anchor, axis, start, team, win, loss, rally, guard)
		else:
			_rank(sea, frame, anchor, axis, start, team, win, loss, rally, guard)
	var muzzle := Vector2.INF
	if j.get("siege", 0) > 0:
		muzzle = _train(sea, j, frame, field, route, progress, push)
	_draw_frame(sea, frame)
	if t >= 4.5 and push < 0. and owner >= 0 and sea.app.me in [j.f, owner]:
		field.watch = frame.units.filter(func(unit): return unit.size() > 1 and unit[5])
		field.end = j.end
		field.ice = frame.ice
	if muzzle.is_finite() and not marching:
		_volley(sea, frame, muzzle, field.axis)


func _draw_frame(sea, frame: Frame) -> void:
	for flag in frame.flags:
		_banner(sea, flag[0], flag[1], flag[2], frame.clock, flag[3], flag[4], flag[5])
	frame.units.sort_custom(func(a, b): return a[0].y < b[0].y)
	for unit in frame.units:
		var pt: Vector2 = unit[0].round()
		if unit.size() == 1:
			_hull(sea, pt, frame.t)
			continue
		var tex := _figure(sea, unit[1], unit[2], unit[3], unit[5])
		var size := Vector2(-10 if unit[4] else 10, 12)
		sea.draw_texture_rect(tex, Rect2(pt - Vector2(5, 12), size), false, Color(Color.WHITE, unit[6]))
	for row in ROWS:
		var age := _age(frame.t, row)
		if age >= 0. and age < .42 and (not frame.afloat or row == 0):
			_contact(sea, (frame.contact + Vector2(0, row * 8)).round(), age, frame.ice or frame.afloat)


func _age(t: float, row: int) -> float:
	var delay := .16 if row == 1 else (.31 if row == -1 else 0.)
	var age: float = t - IMPACTS[0] - delay
	for moment in IMPACTS:
		if t - moment - delay >= -.42:
			age = t - moment - delay
	return age


# Follow the coast in small steps. Each rank has a known valid anchor so even
# on single-cell islands a retreat can't leave a walker stranded on water.
func _footing(sea, p: Vector2, anchor: Vector2, wet: bool) -> Vector2:
	while p != anchor and sea._water(Vector2i(p.round())) != wet:
		p = p.move_toward(anchor, 2.)
	return p.round()


# Each exchange has an initiator. The other side braces, then gives ground
# with a short delay. The three files come into contact at different times.
func _motion(t: float, row: int, guard: bool) -> Vector3:
	var age := _age(t, row)
	var reply := t > 1.75 and t < 3. or t > 3.96
	var driving := reply == guard
	var load := smoothstep(-.45, -.27, age) * (1. - smoothstep(-.27, -.11, age))
	var strike := smoothstep(-.26, 0., age) * (1. - smoothstep(.055, .33, age))
	var recoil := smoothstep(.05, .22, age) * (1. - smoothstep(.22, .62, age))
	var gap := 8. + load * (1.7 if driving else .4) - strike * (5. if driving else 2.6)
	gap += recoil * (1. if driving else 3.4)
	return Vector3(gap, strike, recoil if not driving else 0.)


func _rank(sea, frame: Frame, anchor: Vector2, axis: Vector2, start: Vector2,
		team: int, win: float, loss: float, rally: float, guard: bool) -> void:
	var t := frame.t
	var left := axis.x < 0.
	if not frame.ice:
		start = _footing(sea, start, anchor, false)
	var extras := (2 if rally > 0. else 0) if guard else frame.extra
	for n in 4 + extras:
		var reserve := guard and n > 3
		var bearer := n == 3
		var row: int = LANES[n]
		var lag := .095 * n
		if guard and not reserve and t < frame.deploy + lag:
			continue
		var motion := _motion(t, row, guard)
		var gait := frame.clock * (3.25 + .08 * n) + n * .37 + team * .12
		var gap := motion.x if n < 3 else (17. if bearer else 16.)
		gap += .7 * sin(gait * 2.1) * (1. - motion.y)
		var target := frame.contact - axis * gap
		target.y += row * (8.5 if n < 3 else 10.) + .55 * sin(gait)
		if guard:
			# The watch leaves the gate first. Villagers use the same gate,
			# even if the order arrives after the watch has begun retreating.
			var formed := minf(.73, frame.deploy + 2.38)
			var walk := smoothstep(frame.deploy + lag, formed + lag * .55, t)
			if reserve:
				walk = smoothstep(.14 if n == 5 else 0., 1., rally)
				if walk <= 0.:
					continue
			var door := start + Vector2(0., 2.5 * row)
			target = door.lerp(target, walk)
			target.y += sin(walk * PI) * (3. + 2. * row)
			if loss > 0.:
				var back := start + Vector2(-axis.x * (n % 2) * 4., row * 8.)
				target = target.lerp(back, loss * (.8 if bearer else .92))
		else:
			var spread := smoothstep(-.7, .48, t)
			var behind := (8. if bearer else 12. if n > 3 else absf(row) * 4.)
			var file := start - Vector2(axis.x * behind, 0.)
			file.y += row * lerpf(5., 8., spread)
			target = file.lerp(target, smoothstep(.03 * n, .84 + .02 * n, t))
			# The defeated column falls back along its approach. Do not
			# scatter it through the town on a north/south bend.
			if loss > 0.:
				var back := frame.fallback - axis * (n * 1.5)
				back.y += row * 11. + sin(n * 4.) * 2.
				target = target.lerp(back, loss)
		if win > 0.:
			if guard:
				target += axis * win * (12. if bearer else 9.)
			else:
				var destination := frame.contact.lerp(frame.gate, .52)
				var behind := 9. if bearer or n > 3 else absf(row) * 2.
				target = target.lerp(destination - axis * behind + Vector2(0, row * 8.), win)
		# On a narrow beach, first sidestep inland without collapsing the
		# whole file into one point at the water's edge.
		if not frame.ice and sea._water(Vector2i(target.round())):
			var inland := target + Vector2(axis.x * (-8. if guard else 8.), 0)
			if not sea._water(Vector2i(inland.round())):
				target = _footing(sea, target, inland, false)
		var pos := target.round() if frame.ice else _footing(sea, target, anchor, false)
		var opacity := 1. - (1. if guard else .63) * smoothstep(.69 + .04 * (n % 3), 1., loss)
		sea.line(pos + Vector2(-4, 0), pos + Vector2(4, 0), Color("1d292d", .6 * opacity), 2.)
		var walking := t < .81 or loss > .15 or win > .12 or (reserve and rally < .97)
		var step := floori(gait * 2.) % 2 if walking or motion.z > .2 else 0
		var pose := step
		if bearer:
			pose = 4
		elif motion.z > .38 or loss > .16 and loss < .46:
			pose = 3
		elif motion.y > .38 or win > .62 and n == 1:
			pose = 2
		if walking:
			pos.y -= maxf(0., sin(gait * TAU)) * .9
		frame.units.append([pos, team, pose, reserve, left != (loss > .53), guard, opacity])
		if bearer:
			var rise := smoothstep(frame.deploy + .29, minf(.62, frame.deploy + 2.3), t) if guard else 1.
			frame.flags.append([pos, team, axis.x, loss - win * .42, guard, rise])


func _crew(sea, frame: Frame, anchor: Vector2, axis: Vector2, start: Vector2,
		team: int, win: float, loss: float, rally: float, guard: bool) -> void:
	var t := frame.t
	var motion := _motion(t, 0, guard)
	var gap := 9. + (motion.x - 3.) * .82 + 12. * loss - 6. * win
	var deck := frame.contact - axis * gap
	deck.y += sin(frame.clock * 3.5 + axis.x) * .85
	var formed := minf(.85, frame.deploy + 2.5) if guard else .85
	deck = start.lerp(deck, smoothstep(frame.deploy if guard else 0., formed, t))
	deck = _footing(sea, deck, anchor, true)
	frame.add_boat(deck)
	for n in 3:
		var seat := deck - Vector2((n - 1) * axis.x * 6., 0)
		var pose := 2 if motion.y > .55 else (3 if motion.z > .35 or loss > .27 else 0)
		# When the boat wins at a shoreline, the bow reaches the bank and
		# the first two passengers step off. The standard remains on board.
		if not guard and n < 2 and win > 0. and frame.shore.is_finite():
			var landing := frame.shore.lerp(frame.gate, .32) + Vector2(0, 10. * n - 5.)
			landing = _footing(sea, landing, frame.shore, false)
			var step := smoothstep(.16 + .30 * n, .62 + .30 * n, win)
			seat = seat.lerp(landing, step) - Vector2(0, sin(PI * step) * 3.)
			pose = int(frame.clock * 7.) % 2
		frame.units.append([seat, team, 4 if n == 2 else pose, false, (axis.x < 0.) != (loss > .5), guard, 1.])
	var mast := deck - Vector2(6. * axis.x, 0)
	frame.flags.append([mast, team, axis.x, loss - win * .42, guard, 1.])
	if rally > 0.:
		var extra := frame.gate.lerp(deck - axis * 7. + Vector2(0, 12.), rally).round()
		if sea._water(Vector2i(extra)):
			frame.add_boat(extra)
		for dx in [-3, 3]:
			var pos := extra + Vector2(dx, 0)
			frame.units.append([pos, team, int(t * 5) % 2, true, axis.x < 0., true, 1.])


# Widen a frozen crossing under the crowd once. Clip it to the shoreline,
# instead of attaching little moving slabs of ice to individual feet.
func _floe(sea, field: Dictionary) -> void:
	var origin: Vector2 = field.center.round() - Vector2(32, 22)
	if not field.floe:
		var img := Image.create(65, 45, false, Image.FORMAT_RGBA8)
		for y in 45:
			var rim := 28. - maxf(0., absf(y - 22.) - 10.) * 2.1 + sin(y * .81) * 2.
			for x in 65:
				var d := minf(rim - absf(x - 32.), 17. + sin(x * .64) * 1.5 - absf(y - 22.))
				if d < 0. or not sea._water(Vector2i(origin) + Vector2i(x, y)):
					continue
				var glint := d < 1.3 or (x + 3 * y * y) % 43 < 3
				var tone := Color("6fb5ccbd") if (x * 3 + y * 5) % 41 > 11 else Color("9cdbe1ae")
				img.set_pixel(x, y, Color("c9eef3ec") if glint else tone)
		field.floe = ImageTexture.create_from_image(img)
	sea.draw_texture(field.floe, origin)


func _hull(sea, deck: Vector2, t: float) -> void:
	var p := deck.round()
	var swell := roundf(sin(t * 4. + p.y) * 2.)
	sea.line(p + Vector2(-10 + swell, 4), p + Vector2(11 + swell, 4), FOAM)
	sea.draw_texture_rect_region(
		sea.sprites["boat"], Rect2(p - Vector2(9, 2), Vector2(18, 6)), Rect2(0, 14, 18, 6)
	)
	sea.line(p + Vector2(-5 - swell, 6), p + Vector2(4 - swell, 6), Color(FOAM, .65))


func _banner(sea, foot: Vector2, team: int, facing: float, clock: float,
		drop: float, guard: bool, rise: float) -> void:
	# Marchers carry a forked pennant. Towns have a hanging, square-ended
	# standard, which remains recognisable for two countries of similar hue.
	var loss := maxf(0., drop)
	var side := facing if guard else -facing
	var height := lerpf(14., 29. if guard else 26., rise) - 11. * drop
	var angle := side * (loss * 6. + (0. if guard else 2.))
	var furl := smoothstep(.61, .95, loss) if guard else 0.
	if furl >= .98:
		return
	height *= 1. - furl
	var top := (foot + Vector2(angle, -height)).round()
	var dye := _ink(sea, team).lerp(Color("a28f74"), loss * .36)
	sea.line(foot, top, INK, 2.6)
	sea.line(foot, top, Color("bd9257"))
	sea.draw_rect(Rect2(top - Vector2(1, 2), Vector2(2, 2)), Color("f5dc9e"))
	var length := roundi(((10 if guard else 14) - 5. * loss) * (1. - furl))
	if guard:
		sea.line(top, top + Vector2(side * (length + 1), 0), Color("c49d60"), 2.)
	for x in range(1, length + 1):
		var wave := sin(clock * 4.1 - x * .55 + team)
		var bend := wave * x * (.033 if guard else .086)
		var cut := maxi(0, x - length + 3) if not guard else 0
		var p := top + Vector2(x * side, roundf(bend + x * loss * .26))
		var h := 11 if guard else 9
		var face := dye.lerp(INK, .06 * (1. - wave))
		if cut > 0:
			var tail := 5 - cut
			for dy in [0, h - tail]:
				sea.draw_rect(Rect2(p + Vector2(0, dy), Vector2(1, tail)), INK)
				if tail > 2:
					sea.draw_rect(Rect2(p + Vector2(0, dy + 1), Vector2(1, tail - 2)), face)
			continue
		sea.draw_rect(Rect2(p, Vector2(1, h)), INK)
		if x < length:
			sea.draw_rect(Rect2(p + Vector2.DOWN, Vector2(1, h - 2)), face)
			sea.draw_rect(Rect2(p + Vector2.DOWN, Vector2.ONE), dye.lerp(LIGHT, .43))
		if guard and x < length:
			sea.draw_rect(Rect2(p + Vector2(0, 9), Vector2.ONE), Color("d3b771"))
	if loss > .55:
		return
	var center := 5 if guard else 6
	var crest := top + Vector2(center * side - 2, 2 + roundf(loss))
	if team >= 0:
		sea.draw_texture(sea.crests[team], crest)
	else:
		sea.draw_rect(Rect2(crest + Vector2(1, 1), Vector2(3, 4)), INK)
		sea.draw_rect(Rect2(crest + Vector2(0, 1), Vector2(5, 1)), INK)
		sea.draw_rect(Rect2(crest + Vector2(2, 2), Vector2.ONE), LIGHT)


func _contact(sea, p: Vector2, age: float, wet: bool) -> void:
	var u := age / .42
	var hue := FOAM if wet else Color("d9b575")
	for k in 4:
		var dir := -1. if k % 2 else 1.
		var pos := p + Vector2(dir * (2. + (6. + 2. * k) * u), -sin(PI * u) * (2. + k))
		var size := Vector2(2. + floorf(u * 4.), 1. + floorf(u * 3.))
		sea.draw_rect(Rect2(pos.round() - Vector2.ONE, size), Color(hue, .65 * (1. - u)))
		# Loose grit and spray follow a short arc. No full-bright hit flash.
		var arc := Vector2(dir * (1. + (5. + k) * u), -4. - u * (15. + k * 2.) + u * u * 22.)
		var flake := (p + arc).round()
		sea.draw_rect(Rect2(flake, Vector2.ONE), Color(hue.lerp(LIGHT, .36), .83 * (1. - u)))


func _distant(sea, j, home: Vector2, field, f: int, owner: int, t: float, push: float) -> void:
	# The overview pass paints town symbols last. Keep the two pennants just
	# beyond the marker, in screen pixels, without changing the sea transform.
	var px: float = 1. / sea.factor
	var dir := home.direction_to(field.center)
	var p := home + dir * maxf(19. * px, home.distance_to(field.center))
	var age := _age(t, 0)
	var beat := 1. - smoothstep(.0, .33, absf(age))
	var guide: Dictionary = _guides.get(j.b, {})
	if guide and guide.src == j.a and guide.start == j.start:
		# In a local battle the shield already shows who holds the gate.
		# Reuse the same arrow so a short road never grows a second flag.
		var knock := -3. * beat - push * 3. * smoothstep(4.5, 5.85, t)
		var size := .72 if guide.short else 1.
		var pos: Vector2 = guide.point + guide.facing * px * knock
		_arrow(sea, pos, guide.bearing, _ink(sea, f), px * size)
		if beat > .1:
			var spark: Vector2 = pos - guide.facing * (px * 6.)
			sea.draw_circle(spark, px * beat * 2., LIGHT)
		return
	for k in [1, -1]:
		var side: float = -field.axis.x * k
		var dye := _ink(sea, f if k == 1 else owner)
		var lost := maxf(0., -k * push) * smoothstep(4.5, 5.7, t)
		var tip := p + Vector2(side * (4. - 2. * beat + lost * 2.), -6. + lost * 4.) * px
		var left := tip + Vector2(minf(0., side * 7.), 0) * px
		sea.draw_rect(Rect2(tip, Vector2(2, 12 - lost * 4.) * px), INK)
		sea.draw_rect(Rect2(left, Vector2(9, 7) * px), INK)
		sea.draw_rect(Rect2(left + Vector2.ONE * px, Vector2(7, 5) * px), dye)
		sea.draw_rect(Rect2(tip + Vector2(0, 1) * px, Vector2(1, 10 - lost * 4.) * px), LIGHT)
