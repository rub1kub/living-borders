extends RefCounted
## One continuous order, from the first marching step to the verdict. The
## model owns the order, the forecast and the clock, including during pauses.
const INK := Color("182730")
const LIGHT := Color("fff0c1")
const FOAM := Color("bdece1")
const NEUTRAL := Color("e9e1cb")
const ROWS := [-1, 0, 1]
const IMPACTS := [1.05, 2.21, 3.46, 4.49]
# Shared with the audio cue. These are the flashes on the six-second
# battle clock. The landing comes a little later.
const VOLLEY_TIMES := [0.45, 2.40, 4.35]
const FLIGHT := .55
const LANES := [-1, 0, 1, 0, 1, -1, 2, -2]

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
# A deliberate six-pixel silhouette reads more clearly on a whole-map
# view than skipping arbitrary rows of a full-sized walking sprite.
const SMALL_HEAD := [".###..", "#hcc#.", "#cff#.", ".#fp#."]
const SMALL_WATCH := [".###..", "#aaa#.", "#ccch#", ".#ff#."]
const SMALL_HOOD := ["..##..", ".#oo#.", "#ccf#.", ".#ff#."]
const SMALL_BODY := [
	["#ccc#.", "#scc#.", ".#b#..", ".#.#.."],
	["#ccc#.", "#scc#.", ".#b#..", "#...#."],
	[".#cch#", "#sccc#", ".#bb#.", "#..#.."],
	["#ccc#.", "#sccf#", ".#bb#.", ".#..#."],
	["#ccc#.", "#scc#.", "#cbb#.", ".#.#.."]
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
	"......................#####.", ".....................#hgggd#",
	".................####ggggod#", ".............####llag#oabbb#",
	".........####lllaaagg#odbbd#", ".......##hlccaaaaaddg#odbbd#",
	"......#llaccddddddddg#oood##", ".....#aaddccddddd#########..",
	".....#ddddd######...........", ".....#ddd#####..............",
	"......##gggggg#.............", ".....##ghbbhbbg#............",
	"....#c#gbhbhbhg#............", "...#c#gobbhhhbbg#...........",
	"..#cc#ghhhgoghhg#...........", ".#dd##gobbhhhbbg#...........",
	"#gg##.#gbhbhbhg#............", "###...#ggbbhbbg#............",
	".......#gggggg#.............", "........######.............."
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
var _watch := preload("res://front_watch.gd").new()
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
	if a.get("orders") != null and a.orders.hover.has("points") and not a.drag:
		return a.orders.hover.q.cells
	var i: int = sea.active
	var dragging: bool = i >= 0 and a.get("march") != null and a.march.target == i
	if dragging:
		selection = PackedInt32Array()
	var g = sea.model
	if not selection.is_empty() or i < 0 or i >= g.positions.size() or i == g.BEACON or a.page != "":
		return selection
	var owner: int = g.s.who[i]
	if owner < 0 or a.spectating or a.hidden_hud or a.popup or a.builder.active or (not dragging and (a.sketching or a.quote)):
		return selection
	var job: Dictionary = g.job_at(i)
	var f: int = a.me
	var source := -1
	if job:
		if job.kind != g.ATTACK or job.b != i:
			return selection
		f = job.f
		source = job.a
	elif f == owner or g.peace(f, owner):
		return selection
	else:
		source = a.march.source if dragging else -1
		if not dragging and a.get("march_origin") != null:
			source = a.march_origin
		# An explicit origin must match the host's offer. An open flank
		# from a different town cannot validate a blocked road.
		if dragging or source >= 0:
			if (source not in g.adj[i] or not g._network(f).linked[source]
					or not g.front_access.allows(g, f, source, i)):
				return selection
		else:
			source = g.route(f, i)
			if source < 0:
				return selection
	return gains(g, i, f, source)


func gains(g, i: int, f: int, source: int) -> PackedInt32Array:
	var key := [g.get_instance_id(), i, g.s.who[i], f, source, g.s.land_rev, g.plot_revision]
	if key != _district_key:
		_district_key = key
		_district = g.frontier.capture_preview(g, i, f, source)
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
	var unit := 1. # World distance per illustrated pixel, enlarged on small screens.
	var tiny := false
	var rear: Vector2
	var across := Vector2.DOWN
	var pixel := 1.
	var cart := {}
	var advantage := 0.

	# Lower the standard under pressure without furling it. It can still
	# rise again if the watch or a second column actually makes it in time.
	func standard(at: Vector2, team: int, facing: float, guard: bool, rise: float,
			win: float, loss: float) -> void:
		var edge := .43 * (advantage if guard else -advantage)
		# On a diagonal road one bearer may stand a full row higher.
		# Compare the flags from the same ground line during the clash.
		var slope := clampf((at.y - contact.y) / unit, -10., 10.)
		rise += slope / (24. if guard else 21.) * absf(advantage)
		flags.append([at, team, facing, loss - win * .42 + edge, guard, rise, false])

	# Sort each gunwale just in front of its passengers, behind nearer crews.
	func add_boat(deck: Vector2) -> void:
		afloat = true
		units.append([deck + Vector2(0, .25)])


func _ink(sea, f: int) -> Color:
	return sea.INKS[f] if f >= 0 else NEUTRAL


func _figure(sea, f: int, pose: int, hood: bool, guard := false, tiny := false) -> Texture2D:
	var shade: int = sea.color_order[f] if f >= 0 else -1
	var key := (shade + 1) * 32 + int(tiny) * 16 + (10 if hood else 5 if guard else 0) + pose
	if _figures.has(key):
		return _figures[key]
	var dye := _ink(sea, f).lerp(Color("cbb897"), .08)
	var palette := {
		"#": INK, "s": INK.lerp(dye, .52), "c": dye, "h": dye.lerp(LIGHT, .45),
		"l": Color("efda99"), "d": Color("485360"), "b": Color("704030"),
		"a": Color("acbdb4"), "o": Color("bf7840"), "p": INK, "f": Color("f6bb85"),
		"g": LIGHT if not hood else Color("b2764d")
	}
	var img := Image.create(6 if tiny else 10, 8 if tiny else 12, false, Image.FORMAT_RGBA8)
	var shift := 1 if pose == 2 else (-1 if pose == 3 else 0)
	var hat := HOOD if hood else WATCH if guard else HEAD
	if tiny:
		hat = SMALL_HOOD if hood else SMALL_WATCH if guard else SMALL_HEAD
	var body: Array = SMALL_BODY[pose] if tiny else POSES[pose]
	for y in img.get_height():
		var row: String = hat[y] if y < hat.size() else body[y - hat.size()]
		for x in row.length():
			if row[x] != ".":
				var col := x + shift if y < hat.size() else x
				if col >= 0 and col < img.get_width():
					img.set_pixel(col, y, palette[row[x]])
	if guard and not tiny and not hood and pose != 4:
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
	if bronze:
		palette.l = Color("aabfc4")
		palette.a = Color("637386")
		palette.d = Color("374457")
		palette.g = Color("e1a84e")
		palette.o = Color("aa5d30")
		palette.b = Color("442f2f")
	var rows: Array = BRONZE if bronze else CANVAS + WHEELS
	var img := Image.create(rows[0].length(), rows.size(), false, Image.FORMAT_RGBA8)
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			if row[x] != ".":
				img.set_pixel(x, y, palette[row[x]])
	_wagons[key] = ImageTexture.create_from_image(img)
	return _wagons[key]


# Sample an interval instead of testing for one exact animation frame.
# A late frame still sees the smoke, the arc or the landing. Seeking and
# pausing use the same deterministic poses as normal play.
func _volley_age(t: float) -> float:
	for beat in VOLLEY_TIMES:
		var age: float = t - beat
		if age >= -.000001 and age < 1.47:
			return maxf(0., age)
	return -1.


func _train(sea, j, frame: Frame, stage: Dictionary, route, progress: float, push: float) -> void:
	var side: float = stage.axis.x
	var from: Vector2 = sea.sites[j.a]
	var gun: bool = j.get("guns", 0) > 0
	var scale := frame.unit
	var base: Vector2 = stage.center + Vector2(-side * (44. if gun else 38.), 6. - stage.axis.y * 13.) * scale
	if absf(base.x - from.x) < 31. and base.y < from.y + 15. and base.y > from.y - 44.:
		# On very short roads, park clear of the roof at the departure end.
		base.y = maxf(base.y, from.y + (18. if gun else 13.))
	var loss := maxf(0., -push) * smoothstep(4.47, 5.85, frame.t)
	var pos := base - Vector2(side * 13. * loss * scale, 0)
	if frame.t < 0.:
		var rear := maxf(0., progress - 26. * scale / maxf(1., route.steps * stage.stop))
		var point := _column(sea, j, stage, route, rear)
		pos = point.lerp(base, smoothstep(.58, 1., progress))
		if progress < .84:
			side = -1. if sea._faces_left(route, j.a, rear * stage.stop) else 1.
	var afloat: bool = not frame.ice and sea._water(Vector2i(pos.round()))
	pos /= scale
	if afloat:
		pos.y += sin(frame.clock * 3.5 + side)
	elif frame.t < 0. or loss > 0.:
		pos.y -= absf(sin(frame.clock * 6.)) * .8
	frame.cart = {
		"pos": pos.round(), "side": side, "team": j.f, "gun": gun, "wet": afloat,
		"opacity": 1. - .68 * loss, "age": _volley_age(frame.t) if gun else -1.,
		"landing": (stage.center / scale + stage.axis * 6. - Vector2(0, 2)).round()
	}


func _draw_train(sea, cart: Dictionary, clock: float):
	var tex := _wagon(sea, cart.team, cart.gun)
	var size := tex.get_size()
	var pos: Vector2 = cart.pos
	if cart.age >= 0.:
		var kick := smoothstep(0., .065, cart.age) * (1. - smoothstep(.115, .52, cart.age))
		pos -= Vector2(cart.side * 4., 1.) * kick
		pos = pos.round()
	var w := size.x * .5
	if not cart.wet:
		sea.line(pos - Vector2(w - 3., 0), pos + Vector2(w - 4., 0), Color(INK, .57 * cart.opacity), 2.)
	size.x *= cart.side
	sea.draw_texture_rect(tex, Rect2(pos - Vector2(w, size.y), size), false, Color(Color.WHITE, cart.opacity))
	if cart.wet:
		_hull(sea, pos, clock)
	if cart.age >= 0.:
		_volley(sea, cart, pos)


# Pixel puffs get softer and drift up as the bright centre cools. All
# particles are analytical. No emitters, timers or per-tick history.
func _cloud(sea, origin: Vector2, age: float, side: float, wet: bool):
	if age < 0. or age >= .9:
		return
	var fade := 1. - smoothstep(.16, .9, age)
	for n in 6:
		var u := clampf((age - n * .027) * 1.74, 0., 1.)
		if u == 0.:
			continue
		var offset := Vector2((side * 8. + cos(n * 2.5) * 7.) * u, -(7. + n * 3.5) * u)
		var r := 1. + roundf(u * (3. + n % 3))
		var p := (origin + offset).round()
		var tone := FOAM if wet else Color("a39a8b").lerp(Color("fff2d9"), u)
		sea.draw_rect(Rect2(p - Vector2(r, r - 1.), Vector2(2. * r, 2. * r - 1.)), Color(tone, fade * .74))
		if r > 1.:
			sea.draw_rect(Rect2(p - Vector2(r - 1., r), Vector2(2. * r - 2., 2.)), Color(tone.lightened(.3), fade * .64))


func _volley(sea, cart: Dictionary, current: Vector2):
	var age: float = cart.age
	var side: float = cart.side
	var edge := Vector2(side * 14., -16.)
	var start: Vector2 = cart.pos + edge
	var target: Vector2 = cart.landing
	_cloud(sea, start, age, side, false)
	if age < .24:
		var fade := 1. - smoothstep(.055, .24, age)
		var tip := current + edge
		var gold := Color("ffac43", fade)
		var white := Color("fff2b3", fade)
		for k in 3:
			var p := tip + Vector2(side * (1. + k * 3.), -k)
			var h := 4. - absf(k - 1.) * 2.
			sea.draw_rect(Rect2(p - Vector2(2, h), Vector2(5, 2. * h)), gold)
			sea.draw_rect(Rect2(p - Vector2(1, h - 1.), Vector2(3, 2. * h - 2.)), white)
		for k in 4:
			var spark := tip + Vector2(side * (4. + k * 2.), -2. + (k % 2 * 2 - 1) * (4. + k)) * (.6 + age * 4.)
			sea.draw_rect(Rect2(spark.round(), Vector2(2, 1)), white)
	if age < FLIGHT:
		for n in range(3, -1, -1):
			var u := maxf(0., age / FLIGHT - n * .043)
			var p := (start.lerp(target, u) - Vector2(0., 24. * 4. * u * (1. - u))).round()
			if n:
				sea.draw_rect(Rect2(p - Vector2.ONE, Vector2(2., 2.)), Color(LIGHT, .9 - n * .19))
			else:
				sea.draw_rect(Rect2(p - Vector2.ONE, Vector2(3., 3.)), INK)
				sea.draw_rect(Rect2(p, Vector2.ONE), LIGHT)


func _landing(sea, frame: Frame) -> void:
	var age: float = frame.cart.age - FLIGHT
	var p: Vector2 = frame.cart.landing
	var wet := frame.ice or frame.afloat
	if age < .21:
		var fade := 1. - smoothstep(.05, .21, age)
		var colour := FOAM if wet else Color("edb15a")
		var size := Vector2(5. + roundf(age * 27.), 3.)
		sea.draw_rect(Rect2(p - size, size * 2.), Color(colour, .75 * fade))
		sea.draw_rect(Rect2(p - Vector2(3, 4), Vector2(6, 5)), Color(LIGHT, fade))
	_cloud(sea, p, age, frame.cart.side * .4, wet)
	if age < .42:
		_contact(sea, p, age, wet)
		for n in 7:
			var dir := Vector2.from_angle((n * .14 - .92) * PI)
			var chip := dir * (age * 57. + 4.) + Vector2.DOWN * age * age * 55.
			var tint := FOAM if wet else LIGHT if n % 2 else Color("cc873e")
			sea.draw_rect(Rect2(p + chip.round(), Vector2(2., 2.)), Color(tint, 1. - age / .42))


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
	_watch.draw(sea, self)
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
	# A guide is only the track under the army. Every visible order gets
	# actual troops, even when the number of long trails is capped.
	for n in range(mini(slots, focus.size()) - 1, -1, -1):
		var job = focus[n][1]
		var lane = focus[n][2]
		var reverse: Dictionary = game.job_at(job.a)
		var pair: bool = reverse.get("kind", -1) == game.ATTACK and reverse.a == job.b
		_guides[job.b] = _route(sea, job, lane, pair)
	_return_watch(sea)


func _route(sea, j, r, pair: bool) -> Dictionary:
	var now: float = sea.app.now()
	var clash: float = j.get("clash", j.end - 6)
	var travel := clampf((now - j.start) / maxf(1., clash - j.start), 0., 1.)
	var target: Vector2 = sea.sites[j.b]
	var source: Vector2 = sea.sites[j.a]
	var owner: int = sea.model.s.who[j.b]
	var field := _battlefield(sea, j, target, owner, now < clash)
	var stage := _stage(sea, j, field)
	var px: float = 1. / sea.factor
	if pair:
		# Keep each column on its own side until the end of the march.
		field.paired = true
	if field.get("paired", false):
		stage.offset = source.direction_to(target).orthogonal() * minf(13. * stage.unit, r.steps * .32)
	var point := _column(sea, j, stage, r, travel)
	var bearing := _column(sea, j, stage, r, maxf(0., travel - .055)).direction_to(
		_column(sea, j, stage, r, minf(1., travel + .055)))
	if bearing.is_zero_approx():
		bearing = stage.axis.normalized()
	var length: float = r.steps * stage.stop * sea.factor
	# The track joins the actual first rank. Fade it into the scenery at
	# contact so the city, the handlers and the two standards stand out.
	var strength := 1. - smoothstep(-.12, .75, now - clash)
	var first := minf(.3, maxf(8., 15. * sea.factor) / maxf(1., length))
	if strength > .02 and length > 20.:
		var dye := _ink(sea, j.f)
		var route := PackedVector2Array()
		var future := PackedVector2Array()
		var samples := clampi(ceili((1. - first) * length / 5.), 2, 112)
		for k in samples + 1:
			var u := lerpf(first, 1., float(k) / samples)
			var p := _column(sea, j, stage, r, u)
			if u <= travel:
				route.append(p)
			else:
				future.append(p)
		if route and route[-1] != point:
			route.append(point)
		if future and travel >= first:
			future.insert(0, point)
		var w := clampf(px, .55, 10.)
		_track(sea, route, future, dye, w, strength, now - j.start)
	return {"src": j.a, "start": j.start, "home": target, "guard": owner, "point": point,
		"bearing": bearing, "small": stage.unit > 1., "incoming": owner == sea.app.me}


# A single moving point of colour, following the curve ahead of the
# column. Its tapered head reads in a still frame, including at a bend.
func _track(sea, past: PackedVector2Array, ahead: PackedVector2Array,
		dye: Color, w: float, strength: float, elapsed: float):
	if past.size() > 1:
		sea.draw_polyline(past, Color(INK, strength * .59), w * 3.4, true)
		sea.draw_polyline(past, Color(dye, strength * .91), w * 1.65, true)
	if ahead.size() < 2:
		return
	if ahead.size() % 2:
		ahead.remove_at(ahead.size() - 1)
	sea.draw_multiline(ahead, Color(INK, .62 * strength), w * 3.1, true)
	sea.draw_multiline(ahead, Color(dye.lerp(LIGHT, .42), .85 * strength), w * 1.5, true)
	if ahead.size() < 6:
		return
	var phase := fposmod(elapsed / 1.85, 1.)
	var u := lerpf(2., ahead.size() - 1., phase)
	var n := mini(floori(u), ahead.size() - 2)
	var p := ahead[n].lerp(ahead[n + 1], u - n)
	var axis := ahead[n - 1].direction_to(ahead[n + 1])
	if axis == Vector2.ZERO:
		return
	var width := w / clampf(sea.get_viewport_transform().x.x, .65, 1.)
	var tip := p + axis * (5.6 * width)
	var tail := p - axis * (4.5 * width)
	var side := axis.orthogonal() * (4. * width)
	var a := strength * smoothstep(0., .13, phase) * (1. - smoothstep(.84, 1., phase))
	var head := PackedVector2Array([tail + side, tip, tail - side, p - axis * width])
	sea.draw_colored_polygon(head, Color(dye.lerp(LIGHT, .38), a))
	head.append(head[0])
	sea.draw_polyline(head, Color(INK, a * .9), width, true)


func _deploy(duration: float) -> float:
	return -clampf(duration * .6, .75, 4.35)


# Reuse the last poses of the winning side, but only after a public result.
# This also works for spectators, who cannot read either private report.
func _return_watch(sea) -> void:
	var game = sea.model
	var now: float = sea.app.now()
	for i in range(game.s.aftermath.size() - 1, -1, -1):
		var report: Dictionary = game.s.aftermath[i]
		var age: float = now - report.time
		if age > 2.1:
			break
		var frame := _returning(sea, report, now)
		if frame:
			_draw_frame(sea, frame)


func _returning(sea, report: Dictionary, now: float) -> Frame:
	var age: float = now - report.time
	var game = sea.model
	if age < 0. or age >= 2.1 or report.defender < 0:
		return null
	var taken: bool = report.won
	var winner: int = report.attacker if taken else report.defender
	var town: int = report.target
	var field: Dictionary = _fields.get(town, {})
	if (field.get("end", -1) != report.time or field.match != game.get_instance_id()
			or field.a != report.source or game.s.who[town] != winner or field.winner != winner
			or game.job_at(town) or not field.has("watch") or not sea.visible_world.has_point(field.gate)):
		return null
	var frame := Frame.new()
	frame.clock = now
	frame.t = -8.
	var stage := _stage(sea, {"a": field.a, "b": town}, field)
	frame.unit = stage.unit
	frame.tiny = stage.tiny
	frame.pixel = stage.pixel
	var deck := Vector2.INF
	for n in field.watch.size():
		var unit = field.watch[n]
		var lag := mini(7, n)
		var u := smoothstep(lag * .06, 1.58 + lag * .07, age)
		if u > .98:
			continue
		var start: Vector2 = stage.center + (unit[0] - field.last_center) * (frame.unit / field.last_unit)
		var dest: Vector2 = stage.gate
		if taken:
			dest = dest.lerp(sea.sites[town] + Vector2.DOWN * (6. * frame.unit), .78)
		var pos := start.lerp(dest, u)
		pos.y += sin(PI * u) * (lag - 1.5) * 1.6 * frame.unit
		var wet: bool = not field.ice and frame.unit == 1. and sea._water(Vector2i(pos.round()))
		if wet:
			deck = pos
		var left := dest.x < start.x
		var opacity := 1. - smoothstep(.6, 1., u)
		var pose := 4 if unit[2] == 4 else int(now * 6. + n) % 2
		frame.units.append([pos, unit[1], pose, unit[3], left, not taken, opacity])
		if pose == 4 and u < .89:
			var fold := smoothstep(.33 if taken else .0, .9, u)
			frame.flags.append([pos, unit[1], -1. if left else 1., -.42 + 1.42 * fold, not taken, 1. - fold, false])
	if deck.is_finite():
		frame.add_boat(deck)
	return frame if frame.units else null


# Positions stay in world space. Enlarge only the last few paces and the
# figures when a town shrinks to its overview marker. This also accounts for
# canvas stretch, e.g. a 1440x840 canvas displayed on a 960x540 screen.
func _stage(sea, j, field: Dictionary) -> Dictionary:
	var screen: float = sea.factor * clampf(sea.get_viewport_transform().x.x, .4, 1.)
	if screen >= 1.:
		return field
	var cached: Dictionary = field.get("stage", {})
	if cached.get("screen") == screen:
		return cached
	var display := .65 + .35 * smoothstep(.15, .48, screen)
	var unit := display / maxf(.001, screen)
	var home: Vector2 = sea.sites[j.b]
	var source: Vector2 = sea.sites[j.a]
	var axis: Vector2 = field.axis
	var radius := 32. if j.b == sea.model.capital(sea.model.s.who[j.b]) else 27.
	var span := source.distance_to(home) / unit
	var tight := 1. - smoothstep(25., 62., span)
	# On the shortest roads the two city markers can be closer than one
	# rank is wide. March around the shoulder instead of over the source.
	var shift := Vector2(-axis.x * (radius - 6. * tight), 2. + 16. * tight)
	var center: Vector2 = field.center + shift * (unit - 1.)
	# At a shore keep the boat on water and the watch on the landward
	# shoulder. Sample a few alternatives only when the zoom changes.
	var left_wet: bool = sea._water(Vector2i(field.center - axis * 11.))
	var right_wet: bool = sea._water(Vector2i(field.center + axis * 11.))
	var best := INF
	var chosen := center
	for dy: float in [0., -12., 12., -26., 26.]:
		var option := center + Vector2.DOWN * dy * (unit - 1.)
		var score := absf(dy) * .26
		for k: float in [-1., 1.]:
			var wet := left_wet if k < 0. else right_wet
			var base := option + axis * (k * 11. * unit)
			for y: float in [-11., 0., 11.]:
				if sea._water(Vector2i(base + Vector2.DOWN * y * unit)) != wet:
					score += 3. if wet else 7.
		if score < best:
			best = score
			chosen = option
		if score == 0.:
			break
	center = chosen
	var gate: Vector2 = field.gate + Vector2(-axis.x * (radius - 19.), 4.) * (unit - 1.)
	var assembly: Vector2 = center + field.assembly - field.center - axis * (unit - 1.) * (14. - tight * 6.)
	var back := assembly - axis * 10. * unit
	var stop := clampf(1. - home.distance_to(assembly) / maxf(1., span * unit), .18, field.stop)
	var limit := maxf(.06, 1. - 32. / maxf(1., span * stop))
	var stage := {
		"screen": screen, "unit": unit, "tiny": display < .82, "pixel": 1. / display, "center": center,
		"gate": gate, "assembly": assembly.round(), "back": back,
		"stop": stop, "limit": limit, "axis": axis
	}
	field.stage = stage
	return stage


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
	# A dry approach stops on the defending district's edge. Keep the
	# harbour layout for crossings and the gate for cramped roads.
	var border := _watch.contact(sea, route, j.a, owner)
	if border.is_finite() and origin.distance_to(border) > 41. and home.distance_to(border) > edge:
		var face := border.direction_to(home)
		var line := Vector2(signf(face.x) if absf(face.x) > .16 else -side, clampf(face.y * .8, -.62, .62))
		if not sea._water(Vector2i(border - line * 17.)) and not sea._water(Vector2i(border + line * 17.)):
			center = border
			axis = line
			side = -line.x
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
	return {
		"match": sea.model.get_instance_id(), "start": j.start, "a": j.a,
		"center": center, "approach": approach, "gate": gate,
		"assembly": assembly, "back": road_back, "stop": stop, "limit": limit,
		"axis": axis, "raised": -INF, "unit": 1., "tiny": false, "pixel": 1.,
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
	var magnitude := 3.8 + .95 * minf(absf(outlook.gap), 3.)
	if lead != field.lead or field.pressure != magnitude:
		field.old_pressure = field.pressure if field.lead != 0. else magnitude
		field.pressure = magnitude
		field.previous = field.lead if field.lead != 0. else lead
		field.lead = lead
		field.change = t
	var duration := clampf(5.96 - field.change, .055, .48)
	var turn := smoothstep(.0, duration, t - field.change)
	return lerpf(field.previous, lead, turn)


# The host's final forecast includes orders still on the road. The two
# formations only give ground to troops that have actually reached them.
func _balance(g, j: Dictionary) -> Dictionary:
	var state: Dictionary = g.forecast(j.b, j.power, j.end)
	var counter: Dictionary = j.get("counter", {})
	if counter and not counter.get("joined", false):
		state.power = j.power
	if j.has("relief"):
		state.defence -= g.Relief.present(j, j.end) - g.Relief.present(j, g.s.t)
	state.gap = state.power - state.defence
	state.wins = state.gap > 0
	return state


func _battlefield(sea, j, home: Vector2, owner: int, marching: bool) -> Dictionary:
	var field: Dictionary = _incoming.get(j.b, {}) if marching else _fields.get(j.b, {})
	if not _matches(field, sea, j):
		if not marching and _matches(_incoming.get(j.b, {}), sea, j):
			field = _incoming[j.b]
			_incoming.erase(j.b)
		else:
			field = _layout(sea, j, home, owner)
		if marching:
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
	# A column from the other side of town can be in view long before
	# either the attackers or their destination enters the camera.
	var incoming: bool = _watch.on_screen(sea, j, now)
	if not incoming and not sea.visible_world.intersects(route.bounds):
		return
	var owner: int = sea.model.s.who[j.b]
	var field := _battlefield(sea, j, home, owner, marching)
	var stage := _stage(sea, j, field)
	if not incoming and not marching and not sea.visible_world.grow(48. * stage.unit).has_point(stage.center) and not sea.visible_world.has_point(home):
		return
	var frame := Frame.new()
	frame.unit = stage.unit
	frame.tiny = stage.tiny
	frame.pixel = stage.pixel
	frame.clock = now
	frame.extra = 0 if j.get("opt", 0) == sea.Game.SIEGE else clampi(j.get("opt", 0), 0, 2)
	frame.deploy = _deploy(clash - j.start)
	var t := now - clash
	if not marching:
		t = 6. * t / maxf(.001, j.end - clash)
	frame.t = t
	var progress := clampf((now - j.start) / maxf(.001, clash - j.start), 0., 1.)
	var column: Vector2 = stage.assembly
	if marching:
		column = _column(sea, j, stage, route, progress)
		if not incoming and not sea.visible_world.has_point(column) and not sea.visible_world.has_point(home):
			return
	frame.rear = column - field.axis * 11. * frame.unit
	if marching:
		var stride := 11. * frame.unit / maxf(1., route.steps * stage.stop)
		var rear := _column(sea, j, stage, route, maxf(0., progress - stride))
		frame.rear = rear.lerp(frame.rear, smoothstep(.74, 1., progress))
		if progress < .86 and rear != column:
			var across := rear.direction_to(column).orthogonal()
			if across.y < 0.:
				across = -across
			frame.across = across.lerp(Vector2.DOWN, smoothstep(.52, .86, progress)).normalized()
	# forecast.militia describes a possible counter. Only an actual call in
	# the public order brings out villagers. A fort due this turn is already
	# included in forecast.wins, just as it is when the host resolves the job.
	if j.get("militia", false) and not is_finite(field.raised):
		field.raised = maxf(frame.deploy + 1.22, minf(0., t)) if field.lead == 0. else t
	var push := 0.
	if not marching:
		push = _pressure(field, _balance(sea.model, j), t)
	frame.ice = sea.model.iced(j.a, j.b)
	if frame.ice and t > -1. and frame.unit == 1.:
		_floe(sea, field)
	var pressure := smoothstep(.35, 2.18, t) * (1. - smoothstep(4.65, 5.9, t))
	frame.advantage = push * smoothstep(.16, 1.15, t) * (1. - smoothstep(4.45, 5.66, t))
	var strength := lerpf(field.old_pressure, field.pressure, smoothstep(0., .72, t - field.change))
	var surge: float = _watch.surge(j, now) if not marching else 0.
	frame.contact = stage.center + field.axis * ((pressure * push * strength + surge) * frame.unit)
	frame.gate = stage.gate
	frame.fallback = stage.back
	var shore: Vector2 = (field.center + field.axis * 11.).round()
	if not sea._water(Vector2i(shore)):
		frame.shore = stage.center + field.axis * (11. * frame.unit)
	for side in [1, -1]:
		var guard: bool = side == -1
		if guard and t < frame.deploy:
			continue
		var team: int = owner if guard else j.f
		var axis: Vector2 = field.axis * side
		var anchor: Vector2 = (stage.center - axis * (11. * frame.unit)).round()
		var footing: Vector2 = (field.center - axis * 11.).round()
		var start: Vector2 = stage.gate if guard else column
		if not guard and marching and progress < stage.limit:
			axis.x = -1. if sea._faces_left(route, j.a, progress * stage.stop) else 1.
		if not guard and t <= 0.:
			anchor = start
			if frame.unit == 1. or progress < stage.limit:
				footing = anchor
		var loss := maxf(0., -push * side) * smoothstep(4.48, 5.85, t)
		var win := maxf(0., push * side) * smoothstep(4.44, 5.82, t)
		var rally := 0.
		if guard and is_finite(field.raised):
			rally = smoothstep(0., clampf(5.94 - field.raised, .06, 1.26), t - field.raised)
		if not frame.ice and sea._water(Vector2i(footing)):
			if frame.unit > 1.:
				anchor = _footing(sea, anchor, footing, true, frame.unit)
			if guard:
				start = _footing(sea, stage.gate, anchor, true, frame.unit)
			_crew(sea, frame, anchor, axis, start, team, win, loss, rally, guard)
		else:
			if not frame.ice and frame.unit > 1. and sea._water(Vector2i(anchor)):
				anchor = _footing(sea, anchor, footing, false, frame.unit)
			_rank(sea, frame, anchor, axis, start, team, win, loss, rally, guard)
	if j.has("relief") or j.has("counter"):
		_watch.reinforcements(sea, self, j, frame, stage, progress, push)
	if j.get("siege", 0) > 0:
		_train(sea, j, frame, stage, route, progress, push)
	_draw_frame(sea, frame)
	if t >= 4.5 and owner >= 0 and j.b != sea.model.BEACON:
		field.winner = j.f if field.lead > 0. else owner
		field.watch = frame.units.filter(func(unit): return unit.size() > 1 and unit[1] == field.winner)
		field.end = j.end
		field.ice = frame.ice
		field.last_center = stage.center
		field.last_unit = frame.unit


func _draw_frame(sea, frame: Frame) -> void:
	# All animated parts share a pixel grid, including the two halves of a
	# crossing. Restore Sea's exact transform for the next job and the HUD.
	var origin := Vector2.ZERO
	if frame.unit != 1.:
		origin = (sea.app.size * .5 - sea.focus * sea.factor).round()
		var physical: Vector2 = sea.get_viewport_transform().get_scale()
		var snapped := (origin * physical).round() / physical
		sea.draw_set_transform(snapped, 0., Vector2.ONE * (sea.factor * frame.unit))
	if frame.cart:
		_draw_train(sea, frame.cart, frame.clock)
	var contact := frame.contact / frame.unit
	var wet := frame.ice or frame.afloat
	for row in ROWS:
		var age := _age(frame.t, row)
		if age >= 0. and age < .69 and (not frame.tiny and not frame.afloat or row == 0):
			_dust(sea, contact + Vector2(0, row * 10), age, row, wet)
	for flag in frame.flags:
		_banner(sea, flag[0] / frame.unit, flag[1], flag[2], frame.clock, flag[3], flag[4], flag[5], flag[6])
	frame.units.sort_custom(func(a, b): return a[0].y < b[0].y)
	for unit in frame.units:
		var pt: Vector2 = (unit[0] / (frame.unit * frame.pixel)).round() * frame.pixel
		if unit.size() == 1:
			_hull(sea, pt, frame.clock)
			continue
		var tex := _figure(sea, unit[1], unit[2], unit[3], unit[5], frame.tiny)
		var size := tex.get_size() * frame.pixel
		var start := pt - size * Vector2(.5, 1.)
		if unit[4]:
			size.x = -size.x
		sea.draw_texture_rect(tex, Rect2(start, size), false, Color(Color.WHITE, unit[6]))
	for row in ROWS:
		var age := _age(frame.t, row)
		if age >= 0. and age < .42 and (not frame.tiny and not frame.afloat or row == 0):
			_contact(sea, (contact + Vector2(0, row * 10)).round(), age, wet)
	if frame.cart and frame.cart.age >= FLIGHT:
		_landing(sea, frame)
	if frame.unit != 1.:
		sea.draw_set_transform(origin, 0., Vector2.ONE * sea.factor)


# A soft rolling cloud behind the first rank, then just a few bright grains
# in front of their steps. The centre stays clear enough to see who yields.
func _dust(sea, pos: Vector2, age: float, row: int, wet: bool):
	var u := age / .69
	var alpha := smoothstep(0., .14, u) * (1. - smoothstep(.17, 1., u))
	var base := Color("81c6ca") if wet else Color("9a7049")
	var light := FOAM if wet else Color("efd8a4")
	for side in [-1., 1.]:
		for k in 3:
			var t := maxf(0., u - k * .06)
			var offset := Vector2(side * (k * 2. + t * (10. + k * 3.)), 1. - (6. + k * 4. + row) * t)
			var width := 3. + roundf(5. * t)
			var at := (pos + offset - Vector2.ONE * (width * .5)).round()
			var tint := base.lerp(light, .38 + t * .62)
			sea.draw_rect(Rect2(at, Vector2(width + 2., width)), Color(tint, alpha * .54))


func _age(t: float, row: int) -> float:
	var delay := .16 if row == 1 else (.31 if row == -1 else 0.)
	var age: float = t - IMPACTS[0] - delay
	for moment in IMPACTS:
		if t - moment - delay >= -.42:
			age = t - moment - delay
	return age


# Follow the coast in small steps. Each rank has a known valid anchor so even
# on single-cell islands a retreat can't leave a walker stranded on water.
func _footing(sea, p: Vector2, anchor: Vector2, wet: bool, scale := 1.) -> Vector2:
	while p != anchor and sea._water(Vector2i(p.round())) != wet:
		p = p.move_toward(anchor, 2. * scale)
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
	var scale := frame.unit
	var ground := not frame.ice
	if ground:
		start = _footing(sea, start, anchor, false, scale)
	var regulars := 4 if frame.tiny else 6
	var extras := (2 if rally > 0. else 0) if guard else frame.extra
	for n in regulars + extras:
		var reserve := guard and n >= regulars
		var bearer := n == 3
		var row: int = LANES[n]
		var lag := .11 * n
		if guard and not reserve and t < frame.deploy + lag:
			continue
		# The second rank follows the advance a fraction later and closes
		# gaps on recoil. Only figures at the front make the full lunge.
		var motion := _motion(t - (.13 if n >= 3 else 0.), clampi(row, -1, 1), guard)
		var gait := frame.clock * (3.25 + .08 * n) + n * .37 + team * .12
		var gap := motion.x if n < 3 else 18. + (motion.x - 8.) * .46
		if absi(row) == 2:
			gap -= 4.
		gap += .65 * sin(gait * 2.1) * (1. - motion.y)
		var target := frame.contact + (Vector2(0, row * 10. + .55 * sin(gait)) - axis * gap) * scale
		var walk := 1.
		if guard:
			var formed := minf(.55, frame.deploy + 2.85)
			walk = smoothstep(frame.deploy + lag, formed + lag * .55, t)
			if reserve:
				walk = smoothstep(.14 if n == regulars + 1 else 0., 1., rally)
				if walk <= 0.:
					continue
			var door := start + Vector2(0., 1.5 * row * scale)
			target = door.lerp(target, walk)
			target.y += sin(walk * PI) * (4. + 1.75 * row) * scale
			if loss > 0.:
				var back := start + Vector2(-axis.x * (n % 2) * 4., row * 7.) * scale
				target = target.lerp(back, loss * (.8 if bearer else .94))
		else:
			# The second file rounds the same bend as the leader. Fan out
			# before impact, regroup along the approach if driven back.
			var spread := smoothstep(-1.25, .4, t)
			var column := start if n < 3 else frame.rear
			var march := column + frame.across * row * lerpf(8., 10., spread) * scale
			march.x -= axis.x * absf(row) * 2. * scale
			target = march.lerp(target, smoothstep(.025 * n, .81 + .017 * n, t))
			if loss > 0.:
				var back := frame.fallback - axis * ((n % 3 * 1.4 + (10. if n >= 3 else 0.)) * scale)
				back.y += (row * 11. + sin(n * 4.) * 2.) * scale
				target = target.lerp(back, loss)
		if win > 0.:
			if guard:
				target += axis * win * (12. if bearer else 9.) * scale
			else:
				var destination := frame.contact.lerp(frame.gate, .6)
				var behind := 11. if n >= 3 else absf(row) * 2.
				target = target.lerp(destination + (Vector2(0, row * 10.) - axis * behind) * scale, win)
		if ground and sea._water(Vector2i(target.round())):
			var inland := target + Vector2(axis.x * (-8. if guard else 8.) * scale, 0)
			if not sea._water(Vector2i(inland.round())):
				target = _footing(sea, target, inland, false, scale)
			else:
				target = _footing(sea, target, anchor, false, scale)
		var pos := target.round() if ground else target
		var opacity := smoothstep(0., .15, walk) * (1. - (1. if guard else .74) * smoothstep(.68 + .04 * (n % 3), 1., loss))
		if opacity < .015:
			continue
		sea.draw_rect(Rect2(pos - Vector2(4, 1) * scale, Vector2(9, 2) * scale), Color("1d292d", .64 * opacity))
		var walking := (walk < .99 if guard else t < .81) or loss > .15 or win > .12
		var pose := floori(gait * 2.) % 2 if walking or motion.z > .2 else 0
		if bearer:
			pose = 4
		elif motion.z > .38 or loss > .16 and loss < .46:
			pose = 3
		elif motion.y > .38 and n < 3 or win > .62 and n == 1:
			pose = 2
		if walking:
			# Two staggered heels leave a little dust along the road. Keep
			# footfall effects out of the crowded whole-map view.
			if n in [4, 5] and ground and scale == 1. and (not guard or loss > .1 or walk < .85):
				var u := fposmod(gait, 1.)
				var trail := pos - Vector2(axis.x * (3. + 5. * u) * (-1. if loss > .53 else 1.), 2. * u)
				var width := 2. + floorf(u * 3.)
				sea.draw_rect(Rect2(trail.round(), Vector2(width, 2.)), Color("e4ca93", .54 * (1. - u) * opacity))
			pos.y -= maxf(0., sin(gait * TAU)) * 1.16 * scale
		frame.units.append([pos, team, pose, reserve, left != (loss > .53), guard, opacity])
		if bearer:
			frame.standard(pos, team, axis.x, guard, walk, win, loss)


func _crew(sea, frame: Frame, anchor: Vector2, axis: Vector2, start: Vector2,
		team: int, win: float, loss: float, rally: float, guard: bool) -> void:
	var t := frame.t
	var scale := frame.unit
	var motion := _motion(t, 0, guard)
	var gap := 9. + (motion.x - 3.) * .82 + 12. * loss - 6. * win
	var deck := frame.contact - axis * gap * scale
	deck.y += sin(frame.clock * 3.5 + axis.x) * .85 * scale
	var formed := minf(.85, frame.deploy + 2.5) if guard else .85
	deck = start.lerp(deck, smoothstep(frame.deploy if guard else 0., formed, t))
	deck = _footing(sea, deck, anchor, true, scale)
	frame.add_boat(deck)
	for n in 3:
		var seat := deck - Vector2((n - 1) * axis.x * 6. * scale, 0)
		var pose := 2 if motion.y > .55 else (3 if motion.z > .35 or loss > .27 else 0)
		# When the boat wins at a shoreline, the bow reaches the bank and
		# the first two passengers step off. The standard remains on board.
		if not guard and n < 2 and win > 0. and frame.shore.is_finite():
			var landing := frame.shore.lerp(frame.gate, .32) + Vector2(0, (10. * n - 5.) * scale)
			landing = _footing(sea, landing, frame.shore, false, scale)
			var step := smoothstep(.16 + .30 * n, .62 + .30 * n, win)
			seat = seat.lerp(landing, step) - Vector2(0, sin(PI * step) * 3.)
			pose = int(frame.clock * 7.) % 2
		frame.units.append([seat, team, 4 if n == 2 else pose, false, (axis.x < 0.) != (loss > .5), guard, 1.])
	var mast := deck - Vector2(6. * axis.x * scale, 0)
	frame.standard(mast, team, axis.x, guard, 1., win, loss)
	if rally > 0.:
		var extra := frame.gate.lerp(deck + (Vector2(0, 12.) - axis * 7.) * scale, rally).round()
		if sea._water(Vector2i(extra)):
			frame.add_boat(extra)
		for dx in [-3, 3]:
			var pos := extra + Vector2(dx * scale, 0)
			frame.units.append([pos, team, int(frame.clock * 5) % 2, true, axis.x < 0., true, 1. - loss])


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
		drop: float, guard: bool, rise: float, support := false) -> void:
	var loss := maxf(0., drop)
	var furl := smoothstep(.5, .99, loss)
	if furl > .97:
		return
	var side := -facing
	var lift := lerpf(15., 39. if guard else 36., rise) - 12. * drop
	var top := (foot + Vector2(side * (loss * 7. + (0. if guard else 2.)), -lift * (1. - furl))).round()
	var dye := _ink(sea, team)
	sea.line(foot, top, INK, 2.6)
	sea.line(foot, top, Color("bd9257"))
	sea.draw_rect(Rect2(top - Vector2(1, 2), Vector2(2, 2)), Color("f5dc9e"))
	# Reuse the pre-rendered waving cloth from the actual profile. Its
	# artwork is never mirrored, even when the column marches to the left.
	if team >= 0 and team < sea.banners.size() and sea.banners[team]:
		var step := floori(fposmod(clock * 4.1 + team, TAU) * sea.Heraldry.FRAMES / TAU)
		var frame := Vector2(sea.Heraldry.FRAME)
		var dims := frame * (1. - furl) * (.68 if support else .9 if guard else 1.)
		var origin := top + Vector2(-dims.x if side < 0. else 0., -2.)
		sea.draw_texture_rect_region(sea._cloth[team], Rect2(origin, dims),
			Rect2(Vector2(step * frame.x, 0), frame))
		sea.draw_rect(Rect2(top + Vector2(-1, 0), Vector2(2, dims.y * .7)), dye)
		return
	# A square standard above the city watch and a forked travelling
	# pennant. A few broad folds keep the colour clear at overview scale.
	var length := roundf((10. if support else 14.) * (1. - furl))
	var height := 8. if support else 12. if guard else 10.
	var wave := sin(clock * 4.1 + team)
	var x := top.x - length if side < 0. else top.x
	var rect := Rect2(x, top.y, length, height)
	sea.draw_rect(rect, INK)
	if length < 4.:
		return
	sea.draw_rect(rect.grow(-1.), dye)
	sea.draw_rect(Rect2(x + 1., top.y + 1., length - 2., 1.), dye.lerp(LIGHT, .48))
	if guard:
		sea.draw_rect(Rect2(x + 1., top.y + height - 2., length - 2., 1.), Color("d3b771"))
		sea.draw_rect(Rect2(x - 1., top.y - 1., length + 2., 1.), Color("bd9257"))
	else:
		for k in (4 if support else 5):
			var tip := top + Vector2(side * (length + k - (1. if side > 0. else 0.)), roundf(wave * k * .39))
			var h := (4 if support else 5) - k
			sea.draw_rect(Rect2(tip, Vector2(1, h)), INK)
			sea.draw_rect(Rect2(tip + Vector2.DOWN * (height - h), Vector2(1, h)), INK)
			if h > 2:
				sea.draw_rect(Rect2(tip + Vector2.DOWN, Vector2(1, h - 2)), dye)
				sea.draw_rect(Rect2(tip + Vector2.DOWN * (height - h + 1), Vector2(1, h - 2)), dye)
	var fold := top + Vector2(side * roundf(length * (.69 + .1 * wave)) - 1., 1.)
	sea.draw_rect(Rect2(fold, Vector2(2, height - 2.)), Color(INK, .15))
	if loss < .6:
		var crest := (rect.get_center() - Vector2(2.5, 2.5)).round()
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
