extends RefCounted
## Civilian layer. Read only the public march and its short-lived outcome.
## Sea calls paint in world coordinates after the day tint, before the soldiers.

const WELL := 6
const WOOD := 1
const FIELD := 0
const CART := 2
const STALL := 3
const INK := Color("29222b")
const DUSK := Color("93a7c4")
const SHADOW := Color("231f2bae")
const PALETTE := {
	"#": INK,
	"r": Color("973a27"),
	"o": Color("e85826"),
	"a": Color("fe9834"),
	"y": Color("ffdb5b"),
	"w": Color("fff1b3"),
	"s": Color("42363b"),
	"m": Color("685659"),
	"h": Color("907674"),
	"e": Color("bfa094"),
	"f": Color("efb37a"),
	"k": Color("a56142"),
	"b": Color("6a3b2a"),
	"t": Color("bc8247"),
	"l": Color("eac483"),
	"c": Color("fff0c6"),
	"u": Color("4a878c"),
	"d": Color("345367"),
	"v": Color("80c9cc"),
	"i": Color("b4eeef"),
	"x": Color("b24831"),
	"p": Color("ed8050"),
}

var _art := {}
var _yards := {}


func paint(sea) -> void:
	var state: Dictionary = sea.model.s
	var recent: Array = state.get("aftermath", [])
	if sea.overview or (state.jobs.is_empty() and recent.is_empty()):
		_yards.clear()
		return
	var now := clampf(sea.app.now(), state.t, state.t + .99999)
	var scenes := _events(sea, now, recent)
	if scenes.is_empty():
		_yards.clear()
		return
	if _art.is_empty():
		_prepare()
	var live: bool = sea.app.running or sea.app.page == "watch"
	var night: float = sea.day.sky(now).z if live and sea.app.options.day else 0.
	for i in _yards.keys():
		if not scenes.has(i):
			_yards.erase(i)
	for i in scenes:
		var ev: Dictionary = scenes[i]
		var yard := _layout(sea, i, ev.source)
		if not yard.is_empty():
			if ev.has("duration"):
				_alarm(sea, yard, ev.age, ev.duration, now, night)
			else:
				_mend(sea, yard, ev, night)


func _city(sea, i: int, source: int) -> bool:
	var g = sea.model
	return (
		i >= 0
		and i < sea.sites.size()
		and i != g.BEACON
		and source >= 0
		and source < sea.sites.size()
		and source != i
		and g.s.who[i] >= 0
		and not sea.moving.has(i)
		and i in sea.visible_sites
		and not g.s.villages[i].is_empty()
		and sea.parish.solid(sea, i, sea.sites[i])
	)


func _events(sea, now: float, recent: Array) -> Dictionary:
	var g = sea.model
	var scenes := {}
	for j in g.s.jobs:
		if j.kind != g.ATTACK or not j.has("clash") or now < j.clash or now >= j.end:
			continue
		if not _city(sea, j.b, j.a) or g.s.who[j.a] != j.f or g.s.who[j.b] == j.f:
			continue
		scenes[j.b] = {"source": j.a, "age": now - j.clash, "duration": j.end - j.clash}
	# The newest owner supersedes an earlier recovery. A new clash always wins.
	for k in range(recent.size() - 1, -1, -1):
		var r: Dictionary = recent[k]
		var age: float = now - r.time
		if age < 0. or age >= 10. or scenes.has(r.target) or not _city(sea, r.target, r.source):
			continue
		if g.s.who[r.target] != (r.attacker if r.won else r.defender):
			continue
		scenes[r.target] = {
			"source": r.source, "age": age, "won": r.won, "load": r.won and r.get("loot", 0) > 0
		}
	return scenes


# Use the precise wings drawn by Sea.building. At low detail only the
# keep/town exists. Check the full flame footprint, also on concave shores.
func _layout(sea, i: int, source: int) -> Dictionary:
	var p: Vector2 = sea.sites[i].round()
	var f: int = sea.model.s.who[i]
	var home: bool = i == sea.model.capital(f)
	var wings: bool = sea.detail >= .62
	var side := 1 if sea.sites[source].x <= p.x else -1
	var people: bool = wings and sea.app.options.life and sea.factor >= 1.25
	var well: bool = (
		people and sea.detail >= 1.05 and sea.model.Hearth.stage(sea.model.s.villages[i]) > 0
	)
	var plan = sea.parish.spots[i] if wings else null
	var key := [sea.model.get_instance_id(), p, side, home, wings, people, well]
	var cached: Dictionary = _yards.get(i, {})
	if not cached.is_empty() and is_same(cached.plan, plan) and cached.key == key:
		return cached.layout
	var roofs := PackedVector2Array()
	var candidates := [Vector2(7, -10), Vector2(-14, -7)]
	if home:
		candidates = [Vector2(18, -4), Vector2(-18, -5)] if wings else [Vector2(14, -17)]
	elif not wings:
		candidates.pop_back()
	if side < 0 and wings:
		candidates.reverse()
	for offset in candidates:
		var roof: Vector2 = p + offset
		if sea.parish._dry(sea, roof - Vector2(0, 5), Vector2i(5, 6)):
			roofs.append(roof)
	var y := {}
	if not roofs.is_empty():
		y = {"roofs": roofs, "people": false}
		if people and plan != null:
			_street(sea, i, y, plan, p, well, side, home)
	_yards[i] = {"key": key, "plan": plan, "layout": y}
	return y


func _street(sea, i, y, plan, p: Vector2, well: bool, side: int, home: bool) -> void:
	var roof: Vector2 = y.roofs[0]
	var edge := 1 if roof.x > p.x else -1
	var porch := Vector2(roof.x - 11 * edge, p.y + (9 if home else 6))
	var gate := p + Vector2(0, 6 if home else 4)
	if porch.distance_to(gate) < 6. or not sea.parish._dry(sea, porch, Vector2i(3, 1)):
		porch.x = roof.x + 11 * edge
		if not sea.parish._dry(sea, porch, Vector2i(3, 1)):
			return
	var tap := gate
	if well and plan.marks[WELL].is_finite():
		tap = plan.marks[WELL] + Vector2(0, 3)
	var lane := PackedVector2Array()
	if tap != gate and tap.distance_to(porch) > 7. and sea.parish.solid(sea, i, tap):
		lane = sea.parish._lane(sea, i, tap, porch, false)
	if lane.is_empty() and sea.parish.solid(sea, i, gate):
		lane = sea.parish._lane(sea, i, gate, porch, false)
	if lane.is_empty():
		return
	y.people = true
	y.lane = lane
	y.porch = porch
	y.repair = PackedVector2Array()
	var repair := Vector2(roof.x + 4 * edge, p.y + (4 if home else 1))
	if sea.parish._dry(sea, repair, Vector2i(3, 1)):
		var wood: PackedVector2Array = plan.roads[WOOD]
		if not wood.is_empty() and plan.marks[WOOD].is_finite():
			y.repair = sea.parish._lane(sea, i, wood[2], repair, false)
		if y.repair.is_empty() and sea.parish.solid(sea, i, gate):
			y.repair = sea.parish._lane(sea, i, gate, repair, false)
	y.shelter = PackedVector2Array()
	y.away = PackedVector2Array()
	# Keep evacuees away from the approaching line. A captured load
	# leaves in the opposite direction along an existing, dry road.
	for k in [STALL, WOOD, FIELD, CART]:
		var road: PackedVector2Array = plan.roads[k]
		if road.is_empty() or not plan.marks[k].is_finite():
			continue
		var dest := road[road.size() - 1]
		if dest.distance_squared_to(gate) < 12. * 12.:
			continue
		if (dest.x - p.x) * side > 0.:
			if y.shelter.is_empty() or k == WOOD:
				y.shelter = road
		elif y.away.is_empty():
			y.away = road
	# On the coast the only dry exit can be on the inland side.
	if y.away.is_empty():
		y.away = y.shelter


# Each row is one world pixel tall. Make these textures once, including the
# four footfalls, so there are no image uploads during the loops.
func _sprite(key: String, rows: Array) -> void:
	var image := Image.create(rows[0].length(), rows.size(), false, Image.FORMAT_RGBA8)
	for y in rows.size():
		for x in rows[y].length():
			var c: String = rows[y][x]
			if c != ".":
				image.set_pixel(x, y, PALETTE[c])
	_art[key] = ImageTexture.create_from_image(image)


func _prepare() -> void:
	var tongues := [
		[".....o...", "....ao...", "....a....", "....ao...", "..o.ya.o.", "..oaya.o."],
		["......o..", ".........", "...o.a...", "...oao...", "...aya...", ".o.ayaa.."],
		[".........", ".....o...", "..o..a...", "....oa...", ".o..aya..", ".oaayao.."],
		[".........", "...o.....", "...o..o..", ".o.ao....", ".o.ya.o..", ".aaya.ao."],
		[".........", "......o..", ".....o...", "....aa.o.", "..o.ya.o.", "..oayaa.."],
		[".....o...", "....o....", "...oa..o.", "...ao....", "...ayo...", ".oaayaoo."],
	]
	var cores := [
		[".raayyao.", ".oaywyao.", ".raywwyr.", "..oywyo..", "...rar..."],
		[".oayyaao.", ".rayyyao.", ".raywyao.", "..oywyr..", "...rao..."],
		[".oaayyao.", ".ryyyyao.", ".oywyyar.", "..oywyo..", "...oar..."],
	]
	for n in tongues.size():
		_sprite("flame" + str(n), tongues[n] + cores[n % 3])
	_sprite("curl", ["..o..", "..ao.", ".oy.o", ".aya.", "oywy.", ".oaor"])
	_sprite(
		"puff",
		[
			"...eee....",
			"..ehhhe...",
			".hhmmmhee.",
			"hmmmsmmmh.",
			"hmmsssssmm",
			".mssssssm.",
			"...sssm..."
		]
	)
	_sprite("coal", ["..ss..s..", ".smbssms.", "ssbbsbss#", ".##ss##.."])
	_sprite("patch", ["....ll.", "..llbt#", "llbtl#.", "tbl#...", "l#....."])
	_sprite(
		"ladder",
		[
			"t#..t#",
			"lllll#",
			"tb##t#",
			"tb..t#",
			"lllll#",
			"tb##t#",
			"tb..t#",
			"lllll#",
			"tb##t#",
			"bb..b#"
		]
	)
	_sprite("bucket", ["..##..", ".#..#.", "#viiv#", "#tuud#", ".#td#.", ".###.."])
	_sprite("bundle", ["..#l#..", ".#lpb#.", "#pxlxx#", "#xlclb#", "#bblbb#", ".#####."])
	_sprite("purse", ["..#l#..", "..#b#..", ".#tyt#.", "#lyyat#", "#yayat#", "#ttbb#.", ".####.."])
	_sprite("board", ["........l#", ".....lllt#", "..llltbb#.", "lltbb#....", "bb#......."])
	_sprite("mallet", [".####", ".shms", "..tt.", "..b.."])
	var walker := [
		"..####..",
		".#LLLH#.",
		"#HLLLL#.",
		".#bkcf#.",
		".#bkf#f#",
		"..#HHb#.",
		".#LHcLf#",
		".#HHl#.."
	]
	var steps := [
		[".##b#b#.", ".#b..##.", "##....##"],
		["..#b##..", ".##.b#..", "....##.."],
		["..#b#b#.", ".##..b#.", "##...##."],
		["..##b#..", "..#b.##.", "..##...."],
	]
	for n in 4:
		for style in ["uv", "xp", "tl"]:
			var rows := []
			for row in walker:
				rows.append(row.replace("L", style[1]).replace("H", style[0]))
			_sprite(style + str(n), rows + steps[n])


func _stamp(sea, key: String, foot: Vector2, flip: bool, tint: Color) -> void:
	var tex: Texture2D = _art[key]
	var size := tex.get_size()
	var corner := (foot - Vector2(floorf(size.x * .5), size.y)).round()
	if flip:
		size.x *= -1.
	sea.draw_texture_rect(tex, Rect2(corner, size), false, tint)


func _fire(
	sea, roof: Vector2, t: float, age: float, wind: float, light: float, night: float, small: bool
) -> void:
	if light <= 0.:
		return
	var bias := 1 if wind >= 0. else -1
	var frame := floori(t * 7.) % 6
	var tip := roof + Vector2(bias, -4 if small else -7)
	var flicker := .9 + .1 * sin(t * 8.)
	sea.day._glow(sea, tip, 12 if small else 17, (.31 + night * .48) * light * flicker)
	var count := 3 if small else 5
	for k in count:
		var rise := fposmod(age * .56 + float(k) / count, 1.)
		if rise > age * .56:
			continue
		var drift := wind * (rise * rise * 14. + rise * 3.) + sin(9. * rise + k) * 1.5
		var q := tip + Vector2(drift, -rise * (15. if small else 21.))
		var alpha := .61 * light * (1. - smoothstep(.32, 1., rise))
		var smoke := Color.WHITE.lerp(DUSK, night)
		smoke.a = alpha
		_stamp(sea, "puff", q, k % 2 == 0, smoke)
		if not small and sea.factor >= 1.5 and k % 2 == 0:
			var ember := q + Vector2(sin(t * 5. + k) * 3., -3.)
			sea.draw_rect(Rect2(ember.round(), Vector2.ONE), Color("ffbe58", alpha * 1.4))
	var key := "curl" if small or light < .45 else "flame" + str(frame)
	_stamp(sea, key, roof, wind < 0., Color(Color.WHITE, light))
	if small and frame % 3 != 0:
		_stamp(sea, "curl", roof + Vector2(-bias * 2, 1), wind > 0., Color(Color.WHITE, light * .7))


func _walk(lane: PackedVector2Array, amount: float) -> Vector2:
	var a := lane[0].distance_to(lane[1])
	var b := lane[1].distance_to(lane[2])
	var along := (a + b) * clampf(amount, 0., 1.)
	if along < a:
		return lane[0].lerp(lane[1], along / a)
	return lane[1].lerp(lane[2], (along - a) / maxf(.01, b))


func _person(
	sea,
	pos: Vector2,
	left: bool,
	style: String,
	item: String,
	stride: float,
	tint: Color,
	lift := 0.
) -> void:
	var step := floori(stride * 9.) % 4 if stride > 0. else 1
	var foot := pos.round()
	var sign_x := -1 if left else 1
	if item != "mallet":
		sea.draw_rect(Rect2(foot + Vector2(-3, 0), Vector2(7, 1)), Color(SHADOW, .6 * tint.a))
	var body := foot + Vector2(0, step % 2 - 1)
	_stamp(sea, style + str(step), body, left, tint)
	var hand := body + Vector2(sign_x * 3, -3)
	match item:
		"bucket":
			hand += Vector2(sign_x * (1. + lift), 2. - lift * 4.)
		"mallet":
			hand += Vector2(sign_x * (1. + lift), 1. - lift * 4.)
		"board":
			hand += Vector2(-sign_x * 2, -1)
		"bundle", "purse":
			hand += Vector2(-sign_x * 7, -2)
			if item == "purse":
				tint = tint.lerp(Color(Color.WHITE, tint.a), .68)
	hand = hand.round()
	_stamp(sea, item, hand, left, tint)
	sea.draw_rect(Rect2(hand + Vector2(-sign_x, -2), Vector2(2, 1)), PALETTE.f * tint)


func _water(sea, porch: Vector2, roof: Vector2, shift: int, phase: float) -> void:
	var hand := porch + Vector2(shift * 5, -8)
	for k in 9:
		var u := (phase - .47 - k * .013) / .19
		if u < 0. or u > 1.35:
			continue
		var q := hand.lerp(roof, u)
		q.y -= 4. * u * (1. - u) * (5. + (k % 3))
		q.x += u * (k % 3 - 1) * 1.8
		var tint: Color = PALETTE.i if k % 2 else PALETTE.v
		sea.draw_rect(Rect2(q.round(), Vector2(1, 1 if u > 1. else 2)), tint)


func _alarm(sea, y, age: float, duration: float, now: float, night: float) -> void:
	var u := age / duration
	var phase := fposmod(2. * u, 1.)
	var roof: Vector2 = y.roofs[0]
	var wind: float = sea.Wind.wind(now, sea.map_data.seed, roof)
	var heat := smoothstep(0., .08, u) * (1. - smoothstep(.83, 1., u))
	var damp := 0.
	if y.people:
		damp = smoothstep(.61, .72, phase) * (1. - smoothstep(.74, 1., phase))
	_stamp(sea, "coal", roof, false, Color(Color.WHITE, .75 * smoothstep(0., .15, u)))
	_fire(sea, roof, now, age, wind, heat * (1. - .72 * damp), night, false)
	if y.roofs.size() > 1:
		var delay := duration * .26
		var sparks := smoothstep(.26, .41, u) * (1. - smoothstep(.62, .87, u))
		_fire(sea, y.roofs[1], now + .4, age - delay, wind, sparks, night, true)
	if not y.people:
		return
	var tint := Color.WHITE.lerp(DUSK, night * .68)
	tint.a = smoothstep(0., .06, u) * (1. - smoothstep(.94, 1., u))
	var returning := phase > .72
	var run := 1. - (phase - .72) / .28 if returning else minf(1., phase / .45)
	var pos := _walk(y.lane, run)
	var shift := 1 if roof.x > y.porch.x else -1
	var left: bool = (y.lane[0].x > y.porch.x) != returning if run < 1. else shift < 0
	var lift := smoothstep(.43, .49, phase) * (1. - smoothstep(.59, .72, phase))
	_person(sea, pos, left, "uv", "bucket", age if run < 1. else 0., tint, lift)
	if phase > .47 and phase < .8:
		_water(sea, y.porch, roof, shift, phase)
	if not y.shelter.is_empty():
		var away := clampf((u - .05) / .56, 0., 1.)
		tint.a = smoothstep(.01, .08, u) * (1. - smoothstep(.85, 1., away))
		if tint.a > 0.:
			var to_left: bool = y.shelter[0].x < y.shelter[2].x
			_person(sea, _walk(y.shelter, 1. - away), to_left, "xp", "bundle", age, tint)


func _carpenter(
	sea, path: PackedVector2Array, roof: Vector2, age: float, u: float, tint: Color
) -> void:
	if path.is_empty() or u >= 1.:
		return
	tint.a = smoothstep(.03, .17, u) * (1. - smoothstep(.87, 1., u))
	if u < .28:
		var to_left := path[0].x > path[2].x
		_person(sea, _walk(path, u / .28), to_left, "tl", "board", age, tint)
		return
	var left := path[2].x > roof.x
	var boards := tint
	boards.a = smoothstep(.28, .34, u) * (1. - smoothstep(.88, .98, u))
	_stamp(sea, "ladder", path[2], left, boards)
	boards.a = smoothstep(.36, .45, u) * (1. - smoothstep(.76, .94, u))
	_stamp(sea, "patch", roof + Vector2(0, 1), left, boards)
	var climb := smoothstep(.28, .41, u) * (1. - smoothstep(.79, .93, u))
	var foot := path[2]
	foot.y = lerpf(foot.y, roof.y + 4., climb)
	var tap := fposmod(age * 1.8, 1.)
	var lift := smoothstep(.12, .57, tap) * (1. - smoothstep(.85, 1., tap))
	_person(sea, foot, left, "tl", "mallet", 0., tint, lift * climb)
	if climb > .99 and tap < .32:
		var chip := roof + Vector2((-1 if left else 1) * (2. + tap * 8.), tap * 15.)
		sea.draw_rect(Rect2(chip.round(), Vector2.ONE), PALETTE.l * tint)


func _mend(sea, y, ev: Dictionary, night: float) -> void:
	# No fire or smoke after the job disappears. The charred spot gets
	# patched over. A repelled raid has a shorter repair and the family returns.
	var roof: Vector2 = y.roofs[0]
	var age: float = ev.age
	var u: float = age / (9.5 if ev.won else 7.5)
	if u >= 1.:
		return
	var tint := Color.WHITE.lerp(DUSK, night * .8)
	tint.a = .75 * (1. - smoothstep(.35, .84, u))
	_stamp(sea, "coal", roof, false, tint)
	if not y.people:
		return
	_carpenter(sea, y.repair, roof, age, u, tint)
	if ev.won and not ev.load:
		return
	var lane: PackedVector2Array = y.away if ev.won else y.shelter
	if lane.is_empty():
		return
	var away := (age - .25) / 3.8 if ev.won else (age - 2.) / 4.2
	if away > 0. and away < 1.:
		tint.a = smoothstep(0., .13, away) * (1. - smoothstep(.84, 1., away))
		_person(
			sea,
			_walk(lane, away),
			lane[2].x < lane[0].x,
			"xp",
			"purse" if ev.won else "bundle",
			age,
			tint
		)
