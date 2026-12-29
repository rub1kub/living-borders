extends RefCounted
## One brief encounter at the end of an order. Only game time drives the poses,
## cloth and particles. Nothing here writes to an order or to the simulation.
const INK := Color("182730")
const LIGHT := Color("fff0c1")
const FOAM := Color("bdece1")
const NEUTRAL := Color("e9e1cb")
const ROWS := [-1, 0, 1]
const IMPACTS := [1.04, 2.09, 3.32, 4.48]
const LANES := [-1, 0, 1, 0, 1, -1]

# Right-facing silhouettes, with the same scale and outline as the villagers.
# A normal step, a long step, a shoulder forward, and a stumble.
const HEAD := [
	"..##cc#...", ".#chhc##..", ".#shhhl#..", ".#dddd###.", ".#bfpf#..."
]
const HOOD := [
	"..........", "..####....", ".#bllb#...", "#bbcccb#..", ".#bfpf#..."
]
const POSES := [
	[".#dbff#...", "#dccd###..", "#sch#chc#.", "#scb#cgc#.", ".#bb#scs#.", ".#b#.###..", ".##..##..."],
	[".#dbff#...", ".#ccd###..", "#sch#chc#.", "#scb#cgc#.", "##bb#scs#.", "#b#.#b##..", ".#...##..."],
	["..#dbff#..", ".#scc####.", "#cchc#chc#", "#scbb#cgc#", ".#bbd#scs#", ".#b#..###.", "##...##..."],
	["#dbff#....", ".#dccd#...", ".#hccf###.", "..#sb#chc#", "..#bb#cgc#", ".#b##dscs#", ".##..####."]
]
var _figures := {}
var _fields := {}


class Frame:
	var units := []
	var flags := []
	var afloat := false
	var contact: Vector2
	var t: float
	var ice: bool

	# Sort each gunwale just in front of its passengers, behind nearer crews.
	func add_boat(deck: Vector2) -> void:
		afloat = true
		units.append([deck + Vector2(0, .25)])


func _ink(sea, f: int) -> Color:
	return sea.INKS[f] if f >= 0 else NEUTRAL


func _figure(sea, f: int, pose: int, hood: bool) -> Texture2D:
	var key := (f + 1) * 8 + int(hood) * 4 + pose
	if _figures.has(key):
		return _figures[key]
	var dye := _ink(sea, f)
	var palette := {
		"#": INK, "s": INK.lerp(dye, .40), "c": dye, "h": dye.lerp(LIGHT, .55),
		"l": Color("efda99"), "d": Color("485360"), "b": Color("704030"),
		"p": INK, "f": Color("ffc388"), "g": LIGHT
	}
	var img := Image.create(10, 12, false, Image.FORMAT_RGBA8)
	var shift := 1 if pose == 2 else (-1 if pose == 3 else 0)
	for y in 12:
		var row: String = (HOOD if hood else HEAD)[y] if y < 5 else POSES[pose][y - 5]
		for x in row.length():
			if row[x] != ".":
				var col := x + shift if y < 5 else x
				if col >= 0:
					img.set_pixel(col, y, palette[row[x]])
	_figures[key] = ImageTexture.create_from_image(img)
	return _figures[key]


# Choose a shoulder of the actual last bend. A straight line between the towns
# can approach a harbour from the opposite side of its curved ferry lane.
func _layout(sea, j, home: Vector2, owner: int) -> Dictionary:
	var route = sea.paths[sea.path_id(j.a, j.b)]
	var u := maxf(.15, 1. - 26. / route.steps)
	var approach: Vector2 = sea.point_on(route, j.a, u)
	var entry := approach
	var delta := entry - home
	var side := signf(delta.x)
	if side == 0.:
		side = 1. if sea._faces_left(route, j.a, u) else -1.
	var keep: bool = j.b == sea.model.capital(owner)
	var edge := 32. if keep else 20.
	if side > 0. and sea.model.s.build[j.b] > 0:
		edge += 10.
	var wide := edge + 22.
	var best := INF
	var center := Vector2.ZERO
	var iced: bool = sea.model.iced(j.a, j.b)
	var axis := Vector2(-side, clampf(-delta.y * .012, -.31, .31))
	# Prefer the approach side, clear of the roof and facing the same terrain
	# across each rank. The lower positions are also useful on narrow islands.
	for offset in [
		Vector2(wide, clampf(delta.y, -18., 19.)), Vector2(wide, 4.),
		Vector2(wide, -10.), Vector2(wide, 17.), Vector2(wide - 8., 25.),
		Vector2(24., 30.), Vector2(12., 32.), Vector2(5., 36.), Vector2(2., 26.)
	]:
		var p: Vector2 = home + Vector2(offset.x * side, offset.y)
		var score := p.distance_to(entry)
		if delta.y < -20. and offset.y > 18.:
			score += 48.
		for k in [-1, 1]:
			var anchor: Vector2 = (p - axis * k * 11.).round()
			var sea_lane: bool = sea._water(Vector2i(anchor))
			for dy in ROWS:
				for dx in [-6, 6]:
					if sea._water(Vector2i(anchor + Vector2(dx, dy * 7))) != sea_lane:
						score += 5.
			if not iced and k > 0 and sea_lane != sea._water(Vector2i(approach)):
				score += 55.
			if sea_lane and k < 0:
				score += 13.
		if score < best:
			center = p
			best = score
	# When the column passes behind the keep, bring it out at the visible
	# corner of the roof. A column approaching the gate keeps its exact path.
	if delta.y < 15. and absf(delta.x) < edge + 5.:
		entry.x = home.x + side * (edge + 5.)
	var gate := home + Vector2(side * (edge - 4.), 15.)
	if center.y < home.y + 18.:
		gate = home + Vector2(side * (edge + 5.), minf(11., delta.y + 14.))
	return {
		"match": sea.model.get_instance_id(), "start": j.start, "a": j.a,
		"center": center, "approach": approach, "entry": entry, "gate": gate,
		"axis": axis, "raised": -1.,
		"lead": 0., "change": -1., "previous": 0., "floe": null
	}


func paint(sea, j) -> void:
	var home: Vector2 = sea.sites[j.b]
	if not sea.visible_world.has_point(home):
		return
	var owner: int = sea.model.s.who[j.b]
	var field: Dictionary = _fields.get(j.b, {})
	if (field.is_empty() or field.match != sea.model.get_instance_id()
			or field.start != j.start or field.a != j.a):
		field = _layout(sea, j, home, owner)
		_fields[j.b] = field
	var t: float = sea.app.now() - j.clash
	var lead := 1. if j.power > sea.model.defence(j.b) else -1.
	# A call during the clash can turn it. Ease out of the old pose, even
	# when the call arrives after one side has already started to withdraw.
	if j.get("militia", false) and field.raised < 0.:
		field.raised = 0. if field.lead == 0. else t
	if lead != field.lead:
		field.previous = field.lead if field.lead != 0. else lead
		field.lead = lead
		field.change = t
	var turn := clampf((t - field.change) / maxf(.15, minf(.82, 5.9 - field.change)), 0., 1.)
	var push := lerpf(field.previous, lead, smoothstep(.12, .9, turn))
	if sea.overview or sea.factor < .92:
		_distant(sea, home, field, j.f, owner, t, push)
		return
	var frame := Frame.new()
	frame.t = t
	frame.ice = sea.model.iced(j.a, j.b)
	if frame.ice:
		_floe(sea, field)
	var pressure := smoothstep(1.25, 3.95, t) * (1. - smoothstep(4.55, 5.65, t))
	frame.contact = field.center + field.axis * (pressure * push * 3.)
	for side in [1, -1]:
		var team: int = j.f if side == 1 else owner
		var axis: Vector2 = field.axis * side
		var anchor: Vector2 = (field.center - axis * 11.).round()
		var loss := maxf(0., -push * side) * smoothstep(4.5, 5.8, t)
		var win := maxf(0., push * side) * smoothstep(4.45, 5.8, t)
		var start: Vector2 = field.entry if side == 1 else field.gate
		# The first frame is anchored at exactly the last convoy pixel, even
		# on northbound roads, where the fight unfolds around a corner.
		if side == 1 and t < .82:
			if not frame.ice:
				start = _footing(sea, start, anchor, sea._water(Vector2i(anchor)))
			start = field.approach.lerp(start, smoothstep(0., .52, t)).round()
			if sea._water(Vector2i(start)) != sea._water(Vector2i(anchor)):
				anchor = start
		var rally := 0.
		if side == -1 and field.raised >= 0.:
			rally = smoothstep(0., minf(1.5, maxf(.2, 5.85 - field.raised)), t - field.raised)
		if not frame.ice and sea._water(Vector2i(anchor)):
			if side == -1:
				start = _footing(sea, anchor - axis * 6., anchor, true)
			_crew(sea, frame, anchor, axis, start, team, win, loss, rally)
		else:
			_rank(sea, frame, anchor, axis, start, team, win, loss, rally)
	_draw_frame(sea, frame, -field.axis.x)


func _draw_frame(sea, frame: Frame, wind: float) -> void:
	for flag in frame.flags:
		_banner(sea, flag[0], flag[1], wind, frame.t, flag[2])
	frame.units.sort_custom(func(a, b): return a[0].y < b[0].y)
	for unit in frame.units:
		var pt: Vector2 = unit[0].round()
		if unit.size() == 1:
			_hull(sea, pt, frame.t)
			continue
		var tex := _figure(sea, unit[1], unit[2], unit[3])
		var size := Vector2(-10 if unit[4] else 10, 12)
		sea.draw_texture_rect(tex, Rect2(pt - Vector2(5, 12), size), false)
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


func _rank(sea, frame: Frame, anchor: Vector2, axis: Vector2, start: Vector2,
		team: int, win: float, loss: float, rally: float) -> void:
	var t := frame.t
	var left := axis.x < 0.
	if not frame.ice:
		start = _footing(sea, start, anchor, false)
	for n in (6 if rally > 0. else 4):
		var reserve := n > 3
		var row: int = LANES[n]
		var age := _age(t, row)
		var hit := smoothstep(-.34, -.015, age) * (1. - smoothstep(.04, .32, age))
		var kick := smoothstep(.04, .19, age) * (1. - smoothstep(.19, .52, age))
		var gap := 8. + 1.1 * sin(6. * t + n + axis.x) - 4. * hit + 2. * kick
		if n >= 3:
			gap = 15. + 1.5 * sin(4. * t + axis.x) - hit * 2.
		var fall := loss * (7. + (n % 3) * 3.)
		var pos := frame.contact - axis * (gap + fall - 8. * win)
		pos.y += row * (8. + 4. * loss) + sin(5. * t + n) * .8
		var arrival := smoothstep(.04 * n, .8 + .06 * n, t)
		if reserve:
			arrival = smoothstep(.16 if n == 5 else 0., 1., rally)
		if arrival < 1.:
			var behind := 7. if n == 3 else absf(row) * 2.
			var spacing := Vector2(-axis.x * behind, row * (13. if reserve else 5.))
			if n < 4:
				var column := Vector2((n - 1) * 4, n % 2 * 3) if n < 3 else Vector2.ZERO
				spacing = column.lerp(spacing, smoothstep(0., .46, t))
			var spawn := start + spacing
			if not frame.ice:
				spawn = _footing(sea, spawn, start, false)
			pos = spawn.lerp(pos, arrival)
		pos = pos.round() if frame.ice else _footing(sea, pos, anchor, false)
		sea.line(pos + Vector2(-4, 0), pos + Vector2(4, 0), Color("1d292d99"), 2.)
		var step := int(t * (7.5 + .35 * n) + n) % 2
		var pose := 2 if hit > .57 else (3 if kick > .45 or loss > .25 and loss < .65 else step)
		pos.y -= step if arrival < 1. or loss > .4 or win > .1 else 0
		frame.units.append([pos, team, pose, reserve, left != (loss > .62)])
		if n == 3:
			frame.flags.append([pos, team, loss - win * .3])


func _crew(sea, frame: Frame, anchor: Vector2, axis: Vector2, start: Vector2,
		team: int, win: float, loss: float, rally: float) -> void:
	var t := frame.t
	var age := _age(t, 0)
	var hit := smoothstep(-.41, 0., age) * (1. - smoothstep(.03, .44, age))
	var gap := 12.5 - 3.8 * hit + 4. * (1. - smoothstep(0., .98, t)) + 10. * loss - 5. * win
	var deck := frame.contact - axis * gap + Vector2(0, sin(t * 4. + axis.x) * .85)
	if sea._water(Vector2i(start)):
		deck = start.lerp(deck, smoothstep(0., .82, t))
	deck = _footing(sea, deck, anchor, true)
	frame.add_boat(deck)
	for n in 3:
		var seat := deck - Vector2((n - 1) * axis.x * 6., 0)
		var pose := 2 if hit > .7 else (3 if age > .1 and age < .33 or loss > .3 else 0)
		frame.units.append([seat, team, pose, false, axis.x < 0.])
	frame.flags.append([deck - Vector2(6. * axis.x, 0), team, loss - win * .3])
	if rally > 0.:
		var extra := (deck - axis * (19. - 12. * rally) + Vector2(0, 11.)).round()
		if sea._water(Vector2i(extra)):
			frame.add_boat(extra)
		for dx in [-3, 3]:
			frame.units.append([extra + Vector2(dx, 0), team, int(t * 5) % 2, true, axis.x < 0.])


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


func _banner(sea, foot: Vector2, team: int, side: float, t: float, drop: float) -> void:
	var color := _ink(sea, team)
	var top := (foot + Vector2(side * maxf(0., drop) * 6., -28. + 12. * drop)).round()
	sea.line(foot, top, INK, 3.)
	sea.line(foot, top, Color("ce9b58"))
	sea.draw_rect(Rect2(top - Vector2(1, 2), Vector2(2, 2)), LIGHT)
	var length := 13 - roundi(maxf(0., drop) * 3.)
	for x in range(1, length + 1):
		var wave := sin(t * 5. - x * .52 + side)
		var p := top + Vector2(x * side, roundf(wave * .08 * x + x * drop * .23))
		var notch := maxi(0, x - length + 3)
		sea.draw_rect(Rect2(p, Vector2(1, 10 - notch)), INK)
		if x < length:
			sea.draw_rect(Rect2(p + Vector2.DOWN, Vector2(1, 7 - notch)), color * (.95 + .05 * wave))
			sea.draw_rect(Rect2(p + Vector2.DOWN, Vector2.ONE), color.lerp(LIGHT, .52))
	var crest := top + Vector2(4 if side > 0. else -8, 2 + roundf(drop))
	if team >= 0:
		sea.draw_texture(sea.crests[team], crest)
	else:
		sea.draw_rect(Rect2(crest + Vector2(1, 1), Vector2(3, 4)), INK)
		sea.draw_rect(Rect2(crest + Vector2(0, 1), Vector2(5, 1)), INK)
		sea.draw_rect(Rect2(crest + Vector2(2, 2), Vector2.ONE), LIGHT)


func _contact(sea, p: Vector2, age: float, wet: bool) -> void:
	var u := age / .42
	var hue := FOAM if wet else Color("edc890")
	for k in 4:
		var dir := -1. if k % 2 else 1.
		var pos := p + Vector2(dir * (2. + (6. + 2. * k) * u), -sin(PI * u) * (2. + k))
		var size := Vector2(2. + floorf(u * 4.), 1. + floorf(u * 3.))
		sea.draw_rect(Rect2(pos.round() - Vector2.ONE, size), Color(hue, .77 * (1. - u)))
		if age < .25:
			var v := age / .25
			var arc := Vector2(dir * (1. + (5. + k) * v), -6. - v * (14. + k * 3.) + v * v * 14.)
			var spark := (p + arc).round()
			sea.draw_rect(Rect2(spark + Vector2(0, 1), Vector2.ONE), Color("eb8a38", 1. - v))
			sea.draw_rect(Rect2(spark, Vector2.ONE), Color(LIGHT, 1. - v * v))
	if age < .085:
		sea.draw_rect(Rect2(p - Vector2(1, 8), Vector2(2, 4)), LIGHT)
		sea.draw_rect(Rect2(p - Vector2(2, 7), Vector2(4, 1)), LIGHT)


func _distant(sea, home: Vector2, field, f: int, owner: int, t: float, push: float) -> void:
	# The overview pass paints town symbols last. Keep the two pennants just
	# beyond the marker, in screen pixels, without changing the sea transform.
	var px: float = 1. / sea.factor
	var dir := home.direction_to(field.center)
	var p := home + dir * maxf(19. * px, home.distance_to(field.center))
	var age := _age(t, 0)
	var beat := 1. - smoothstep(.0, .33, absf(age))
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
	if age > 0. and age < .16:
		sea.draw_rect(Rect2(p - Vector2(0, 3) * px, Vector2(2, 5) * px), LIGHT)
		sea.draw_rect(Rect2(p - Vector2(1, 1) * px, Vector2(4, 1) * px), LIGHT)
