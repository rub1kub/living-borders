extends RefCounted
## The original islands use measured trails. New maps reserve dry or wet patches.
## Distances include tail lengths and the full width of the young following.
const MEADOWS = [
	[134., 183., 186., 0.],
	[553., 609., 168., 8.7],
	[581., 601., 309., 17.1],
	[199., 219., 386., 3.4],
	[678., 703., 374., 10.2]
]
const HARES = [
	[93., 111., 137.],
	[241., 270., 174.],
	[297., 313., 135.],
	[533., 554., 104.],
	[698., 718., 129.],
	[736., 749., 337.],
	[62., 96., 197.],
	[229., 247., 159.]
]
const PONDS = [
	[344., 250., 15., 9.],
	[145., 268., 12., 4.],
	[475., 93., 15., 21.],
	[553., 243., 10., 1.3],
	[395., 339., 15., 28.],
	[783., 90., 8., 16.]
]
# Each surface disturbance stays within 13 × 7 pixels of its centre.
# These coves have room for the full splash, clear of the duck families.
const SHOALS = [
	Vector2(54, 256),
	Vector2(270, 257),
	Vector2(420, 113),
	Vector2(716, 212),
	Vector2(434, 302),
	Vector2(815, 234),
	Vector2(499, 239),
	Vector2(165, 61)
]
# Sheltered forest runs and offshore porpoise paths on the original islands.
const GROVES := [
	Vector2(59, 117), Vector2(259, 138), Vector2(200, 181), Vector2(491, 141),
	Vector2(606, 111), Vector2(693, 109), Vector2(112, 318), Vector2(202, 284),
	Vector2(304, 355), Vector2(501, 318), Vector2(582, 270), Vector2(726, 291)
]
const SOUNDINGS := [
	Vector2(163, 29), Vector2(449, 28), Vector2(242, 447), Vector2(721, 447)
]
const DEN_ROOM := Vector2i(21, 9)
const POD_ROOM := Vector2i(28, 15)
const COLORS = {
	"#": "332920",
	"o": "724329",
	"r": "ae602e",
	"a": "e09246",
	"f": "efbe75",
	"c": "ffe9b5",
	"w": "fffae1",
	"k": "102932",
	"b": "94805b",
	"h": "c4b497",
	"y": "f8bf44",
	"u": "39846b",
	"d": "2c514d",
	"n": "316070",
	"j": "77b9ba",
	"g": "e5774d",
	"s": "abc8ca",
	"l": "83a448"
}
const SHADOW = Color("16251f7d")
const FOAM = Color("b4dbcd96")
const GREEN_WAKE = Color("0f3e4994")
const WING_BEATS = ["up", "glide", "down", "glide"]
var sprites = {}
var rings: Array[Texture2D] = []
var meadows = []
var hares = []
var ponds = []
var ripples = []
var groves = []
var soundings = []
var _blocks := {}
var _feet := -1


func _art(key: String, rows: Array):
	var width = 0
	for row in rows:
		width = maxi(width, row.length())
	var img = Image.create(width, rows.size(), false, Image.FORMAT_RGBA8)
	for y in rows.size():
		for x in rows[y].length():
			var ink = rows[y][x]
			if ink != ".":
				img.set_pixel(x, y, Color(COLORS[ink]))
	sprites[key] = [ImageTexture.create_from_image(img)]
	img.flip_x()
	sprites[key].append(ImageTexture.create_from_image(img))


func setup(sea):
	if sprites.is_empty():
		_make_sprites()
	if sea.classic:
		meadows = MEADOWS
		hares = HARES
		ponds = PONDS
		ripples = SHOALS
		groves = GROVES
		soundings = SOUNDINGS
	else:
		_place_animals(sea)
	_index_animals(sea)
	sea.forest.finish_trails()


func _place_animals(sea):
	var rng = RandomNumberGenerator.new()
	rng.seed = sea.map_data.seed ^ 623
	meadows = []
	hares = []
	ponds = []
	ripples = []
	for i in MEADOWS.size() * sea.world_scale:
		var dx = rng.randi_range(10, 24)
		var p = sea.find_patch(rng, Vector2i(dx + 10, 18), true)
		if p.is_finite():
			meadows.append([p.x - dx, p.x + dx, p.y, rng.randf_range(0., 31.)])
	for i in HARES.size() * sea.world_scale:
		var dx = rng.randi_range(7, 16)
		var p = sea.find_patch(rng, Vector2i(dx + 4, 10), true)
		if p.is_finite():
			hares.append([p.x - dx, p.x + dx, p.y])
	for i in PONDS.size() * sea.world_scale:
		var dx = rng.randi_range(8, 15)
		var p = sea.find_patch(rng, Vector2i(dx + 9, 12), false)
		if p.is_finite():
			ponds.append([p.x, p.y, dx, rng.randf_range(0., 24.)])
	_place_edges(sea, rng)
	_place_woods(sea, rng)
	# Open sea or custom maps with very little accessible shoreline.
	for i in range(ripples.size(), SHOALS.size() * sea.world_scale):
		var p = sea.find_patch(rng, Vector2i(18, 12), false)
		if p.is_finite():
			ripples.append(p)


# Sample the boundary of two habitats at setup only. On large maps the
# original linear population alone leaves most close-ups empty.
func _place_edges(sea, rng: RandomNumberGenerator):
	var scale: int = sea.world_scale
	var target := 4 * scale * (scale + 1)
	var limit := Vector2i(sea.world_size) - Vector2i.ONE
	var tiles: PackedByteArray = sea.map_data.tiles
	var step: int = sea.cell_size
	for attempt in 120 * scale * scale:
		if hares.size() >= target and ripples.size() >= target:
			break
		var p := Vector2i(rng.randi_range(28, limit.x - 28), rng.randi_range(20, limit.y - 20))
		var tile := p / step
		var kind := tiles[tile.y * sea.GRID.x + tile.x]
		var dry: bool = kind == sea.Landscape.GRASS
		if dry:
			if hares.size() >= target:
				continue
			var near_forest := false
			for delta in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var edge: Vector2i = (p + delta * 18) / step
				if tiles[edge.y * sea.GRID.x + edge.x] == sea.Landscape.FOREST:
					near_forest = true
					break
			if not near_forest:
				continue
		elif kind != sea.Landscape.WATER or ripples.size() >= target:
			continue
		elif sea._clear_patch(p, Vector2i(60, 45), false):
			continue
		if _occupy(sea, p, Vector2i(18, 12), dry, 12):
			if dry:
				hares.append([p.x - 11., p.x + 11., float(p.y)])
			else:
				ripples.append(Vector2(p))


func _occupy(sea, p: Vector2i, extent: Vector2i, dry: bool, gap: int) -> bool:
	if not sea._clear_patch(p, extent, dry):
		return false
	var area := Rect2i(p - extent, extent * 2 + Vector2i.ONE)
	if not dry and sea._overlaps_crossing(area):
		return false
	var margin := area.grow(gap)
	for other in sea._reserved.get(p / sea.BLOCK, []):
		if margin.intersects(other):
			return false
	if dry and not sea.forest.trail(p):
		return false
	sea._reserve(area)
	return true


func _place_woods(sea, rng: RandomNumberGenerator):
	groves = []
	soundings = []
	var scale: int = sea.world_scale
	var land_count := 9 * scale * scale
	var pod_count := 2 * scale * scale
	var bound := Vector2i(sea.world_size) - Vector2i.ONE
	var tiles: PackedByteArray = sea.map_data.tiles
	for attempt in 184 * scale * scale:
		if groves.size() >= land_count and soundings.size() >= pod_count:
			break
		var p := Vector2i(rng.randi_range(30, bound.x - 30), rng.randi_range(18, bound.y - 18))
		var tile: Vector2i = p / sea.cell_size
		var kind := tiles[tile.y * sea.GRID.x + tile.x]
		if kind == sea.Landscape.FOREST and groves.size() < land_count:
			if _occupy(sea, p, DEN_ROOM, true, 6):
				groves.append(Vector2(p))
		elif kind == sea.Landscape.WATER and soundings.size() < pod_count:
			if _occupy(sea, p, POD_ROOM, false, 18):
				soundings.append(Vector2(p))


func _make_sprites():
	# Heads face right in the source stamps, including both swimming poses.
	_art("fox0", [
		".........o.o..", ".........rar..", ".........akrc.",
		".....orraarcc#", "wfaorraaarrc..", ".craorrrrcc...",
		"....#o...o....", "....#....#....",
	])
	_art("fox1", [
		".........o.o..", ".........rar..", "cc.......akrc.",
		".fao.orraarcc#", "..rorraaarrc..", "....orrrrcc...",
		"....o....oo...", "...#......#...",
	])
	_art("sniff", [
		".c...........", ".wfo.orro.o.o", "..rarraaarrar",
		"....orrrroarc", "....oo...orkc", "....#....#..#",
	])
	_art("boar0", [
		"....###..k.#.", "...#obbooo##.", ".##obhbboooo.",
		"#.#obbbbo#oko", ".##ooooo#oocg", "...#####o#c..",
		"...#....#....", "...k....k....",
	])
	_art("boar1", [
		"....###..k.#.", "...#obbooo##.", ".##obhbboooo.",
		"#.#obbbbo#oko", ".##ooooo#oocg", "...#####o#c..",
		"..o.....oo...", "..k......k...",
	])
	_art("root", [
		"....###......", "...#obbooo#..", ".##obhbboo##.",
		"#.#obbbbo#oo#", ".##ooooo#ooko", "...#####o#ocg",
		"...k....k.c..",
	])
	_art("piglet", [
		"...oo.o.", "..rahroo", ".ororr#b", ".#booofg", "..#..#.."
	])
	_art("owl0", [
		"....##......", "....obh.....", "...#ohb.....",
		"...#bbc.oo..", "...#ohbcchh.", "ohboohbckfc.",
		".#obbooby#..", "...k.k......"
	])
	_art("owl1", [
		"........oo..", "...ooohbchh.", "ohboohbckfc.",
		".#obbooby#..", "...#bbc.....", "...#ohb.....",
		"....obb.....", ".....o......"
	])
	_art("fin", [
		"......n.....", ".....dn.....", "....dnnsj...", "..nnnnnnsnk.", "nddddnnnnnns"
	])
	_art("porpoise", [
		"......n......", ".....dn......", "....ndnsjj...",
		"...dnnnnsns..", "..dnsjjsnnks.", ".ndjsccwwsssj",
		".dnsc........", "nd...........", "nnn.........."
	])
	_art("dive_in", [
		".n...........", "nnn....n.....", ".nd...nn.....",
		"..dnnnnns....", "...nnsjnns...", ".....sswnnns.",
		"........wskns", "..........swj"
	])
	_art("calf", ["...n....", "..dnjs..", ".dnnsnk.", "ndsswwns"])
	var high = [
		".......b.b..b",
		".......b.b.bb",
		"........b.bb.",
		"........h.b..",
		".......o.ro..",
		"........rakr.",
		"........rrof#",
		"..ooooo.orc..",
		".#aaaarorc...",
		"coraarrroc...",
		"#orroooooc...",
		".oo#..oo....."
	]
	var doe = [
		".............",
		".............",
		".............",
		".............",
		".......o..o..",
		"........rakr.",
		"........rrof#",
		"..ooooo.orc..",
		".#aaaarorc...",
		"coraarrroc...",
		"#orroooooc...",
		".oo#..oo....."
	]
	var grazing = [
		".............",
		".............",
		".............",
		".............",
		".............",
		".............",
		".............",
		"..ooooo......",
		".#aaaaroo....",
		"coraarrraa..o",
		"#orrooooorrro",
		".oo#..oo.oakf"
	]
	var legs = [
		["..#....o.....", ".#.....#....."],
		[".o.....#.....", "#.......#...."],
		["..o...o......", "...#..#......"]
	]
	for step in 3:
		_art("stag" + str(step), high + legs[step])
		_art("doe" + str(step), doe + legs[step])
	_art("eat", grazing + ["..#....o...o#", ".#.....#....."])
	_art("kid0", ["......o.", ".....raf", "....orkf", "oraafro.", "crafro..", ".o..o...", ".#..#..."])
	_art("kid1", ["......o.", ".....raf", "....orkf", "oraafro.", "crafro..", ".o..o...", "#....#.."])
	_art("hare", ["..h.b.", "..h.b.", ".bbhh.", ".hhb#h", "chbbb.", ".#..#."])
	_art("nibble", [".hbb..", ".bbhh.", "chbb#h", ".#..#h"])
	_art("leap", ["..bb..", "...hh.", ".hhb#h", "whbb..", "#...#."])
	_art("clover", ["..f....", ".cgw..c", "l.d..lg", ".udllud", "..dudu."])
	_art("open", ["#g.g#", "cy#yc", ".g#g.", ".f.f."])
	_art("fold", [".c.", ".gy", ".#."])
	_art("duck", ["......kk.", ".....kuk.", ".....kuky", "k....cw..", ".oohbbo..", "..wcck..."])
	_art("dive", [".k....", "..kbo.", "...bco", "..b#ko"])
	_art("chick", ["..o.", ".yyg", "byb."])
	_art("jump", ["....kkj.", "k..jjjnk", ".njgccc.", "k..c...."])
	_art("school", ["j..jj..", ".jswskj", "n.kkkn."])
	# Every unflipped profile travels right. Keep the bill and tail in the
	# same place through the wing strokes, including the level glide.
	var body = ["w..sssswwkgga", ".sswwwwws....", "s..nnss......"]
	_art("up", ["..k", "...ns", "....sw", "....sww", ".....swwkk"] + body + ["", "", ""])
	_art("glide", ["", "", "", ".knsss", "...swwwwkk"] + body + ["", "", ""])
	_art("down", ["", "", "", "", "........kk"] + body + ["...sww", "..ns", ".k"])
	_art("plunge", ["s..k...", ".ssw...", ".swww..", ".snswk.", "..kswkg", "...n.g."])
	_art("catch", ["..ks", ".sj.", "j..j"])
	for radius in range(2, 10):
		var h := roundi(radius * .35)
		var img := Image.create(2 * radius + 1, 2 * h + 1, false, Image.FORMAT_RGBA8)
		for i in 64:
			var offset := Vector2.from_angle(i * TAU / 64.) * Vector2(radius, h)
			img.set_pixelv(Vector2i(radius, h) + Vector2i(offset.round()), Color.WHITE)
		rings.append(ImageTexture.create_from_image(img))


func _blit(sea, key: String, pos: Vector2, left: bool, tint = Color.WHITE):
	var t: Texture2D = sprites[key][int(left)]
	var origin := (pos - Vector2(t.get_width() * .5, t.get_height())).round()
	if _feet >= 0:
		sea.forest.draw(t, origin, _feet)
		_feet = -1
	else:
		sea.draw_texture(t, origin, tint)


func _ground(sea, pt: Vector2, w: float):
	_feet = roundi(pt.y)
	sea.forest.shadow(pt, w)


func _graze(sea, animal, idx: int, t: float):
	var phase = fposmod(t + animal[3], 31.)
	var reverse = phase >= 15.5
	var local = fmod(phase, 15.5)
	var d = animal[1] - animal[0]
	var travel = clampf(d / 5.8, 4., 8.)
	var progress = smoothstep(0., travel, local)
	var pos = Vector2(
		lerpf(animal[0], animal[1], 1. - progress if reverse else progress),
		animal[2] + sin(progress * TAU + idx) * 1.8
	)
	var walking = local < travel
	var step = int(t * 5.5) % 2
	var family := idx % MEADOWS.size()
	var grazer = family != 1 and family != 3
	var pose = "stag" if not grazer else "doe"
	pose += str(1 + step if walking else 0)
	if not walking and grazer and local > travel + .7 and local < 14.2:
		pose = "eat"
	_ground(sea, pos, 4.)
	_blit(sea, pose, pos + Vector2(0, -step if walking else 0), reverse)
	if family in [0, 1, 2]:
		var behind = smoothstep(0., travel, local - .55)
		var x = lerpf(animal[0], animal[1], 1. - behind if reverse else behind)
		# The fawn circles its mother while she grazes and follows her
		# departure, rather than teleporting to the other side on each turn.
		var around = smoothstep(11., 14., local)
		var offset = lerpf(-5., 5., around) * (-1. if reverse else 1.)
		var q = Vector2(x + offset, animal[2] + 3 + 2. * sin(around * PI))
		var jump = sin(PI * fposmod(t * 2.7, 1.)) if local < travel + .8 else 0.
		_ground(sea, q, 2.)
		var looks_back: bool = local >= 14.1
		_blit(sea, "kid1" if jump > .5 else "kid0", q + Vector2.UP * jump, reverse != looks_back)


func _bunnies(sea, patch, idx: int, t: float, close: float, night: float):
	var leg := 6.6 + fposmod(idx * 1.71, 3.8)
	var cycle := fposmod(t + 2.718 * idx, 2. * leg)
	var left := cycle >= leg
	var local := fmod(cycle, leg)
	var leaps = clampi(roundi((patch[1] - patch[0]) / 8.), 2, 5)
	var stage = minf(leaps, local * 1.8)
	var u = fmod(stage, 1.)
	var h = sin(PI * minf(1., u * 1.5))
	var pct = (floor(stage) + smoothstep(0, .67, u)) / leaps
	var pos = Vector2(lerpf(patch[0], patch[1], 1. - pct if left else pct), patch[2] + sin(pct * PI) * 2)
	if close > 0.:
		var clover := Vector2((patch[0] + patch[1]) * .5, patch[2] + 4)
		_blit(sea, "clover", clover, idx % 2 == 0, Color(Color.WHITE, close))
		# The middle bound flushes the butterfly. It settles again before the next pass.
		var age: float = local - (leaps * .5 - .55) / 1.8
		if night < 1.:
			var flight := clampf(age / (2.8 + .17 * (idx % 5)), 0., 1.)
			var lift := sin(flight * PI)
			var dx := lift * (7. + 3. * sin(flight * TAU)) * (-1. if left else 1.)
			var dy := lift * (-11. + 1.5 * sin(flight * TAU * 3.))
			var spread := flight > 0. and flight < 1. and fmod(age * 3.2, 1.) < .59
			_blit(
				sea, "open" if spread else "fold", clover + Vector2(dx, dy - 4),
				left, Color(Color.WHITE, close * (1. - night))
			)
		if night > 0.:
			_fireflies(sea, clover, t + idx * 5.2, close * night)
	_ground(sea, pos, 1.7)
	var eating: bool = stage == leaps and local > 3. and local < leg - .85 and fmod(local, 2.3) > .6
	_blit(sea, "leap" if h > .2 else ("nibble" if eating else "hare"), pos + Vector2.UP * (h * 3), left)


func _fireflies(sea, base: Vector2, t: float, opacity: float):
	for i in 3:
		var u := fposmod(t * .19 + i / 3. + .08 * sin(t * .41 + i), 1.)
		var glow := opacity * smoothstep(.04, .31, u) * (1. - smoothstep(.34, .67, u))
		if glow < .02:
			continue
		var p := base + Vector2(8 * (i - 1) + 3 * sin(t * .85 + i), -6. - u * 13.)
		sea.draw_rect(Rect2(p.round() - Vector2.ONE, Vector2(3, 3)), Color(1., .93, .29, .29 * glow))
		sea.draw_rect(Rect2(p.round(), Vector2.ONE), Color(.98, 1., .52, glow))


func _float(sea, pt: Vector2, velocity: float, w: float):
	sea.line(pt + Vector2(-w, 0), pt + Vector2(w, 0), GREEN_WAKE)
	if absf(velocity) < .24:
		return
	var dir := signf(velocity)
	var foam := Color(FOAM, FOAM.a * absf(velocity))
	for j in [-1, 1]:
		sea.line(pt + Vector2(-dir * w * .8, j), pt + Vector2(-dir * w * 1.8, 2 * j), foam)


func _flock(sea, pond, t: float, close: float):
	var pace: float = .21 + pond[2] * .004
	var a: float = (t + pond[3]) * pace
	var center = Vector2(pond[0], pond[1])
	var pos = center + Vector2(pond[2] * sin(a), cos(a) * 3.5)
	var left = cos(a) < 0.
	var dip := (fposmod(a, TAU) - .86) / pace
	if close > 0. and dip >= 0. and dip < 1.6:
		_ring(sea, center + Vector2(pond[2] * sin(.86) + 3, 2), dip / 1.6, close * .55)
	_float(sea, pos, cos(a), 3.)
	_blit(sea, "dive" if dip >= 0. and dip < 1.1 else "duck", pos, left)
	# Spread the chicks around the bend so their bills don't stack on the adult.
	for i in range(1, 4):
		var b := a - i * .57
		var q = center + Vector2(pond[2] * sin(b), cos(b) * 4.3)
		_float(sea, q, cos(b), 1.3)
		_blit(sea, "chick", q, cos(b) < 0)


func _ring(sea, pos: Vector2, age: float, strength: float):
	if age < 0. or age >= 1. or strength <= 0.:
		return
	var tex := rings[floori(age * rings.size())]
	var tone := Color("b6e7dd", strength * (1. - age) * .78)
	sea.draw_texture(tex, pos.round() - (tex.get_size() * .5).floor(), tone)


func _splash(sea, q: Vector2, age: float, strength: float):
	if age < 0. or age >= 1.85 or strength <= 0.:
		return
	_ring(sea, q, age / 1.5, strength)
	_ring(sea, q, (age - .35) / 1.5, strength * .53)
	if age < .4:
		var u := age / .4
		for side in [-1., 1.]:
			var p := q + Vector2(side * (1. + 4. * u), -4. * sin(PI * u))
			sea.draw_rect(Rect2(p.round(), Vector2.ONE), Color(.81, .98, .91, strength))


# A short glide, a folded-wing dive, then several strokes to lift the catch.
# The tip of the bill meets the water at age zero in both directions.
func _tern(sea, q: Vector2, age: float, dir: float, strength: float):
	if age <= -3.4 or age >= 3.1 or strength <= 0.:
		return
	var fade := smoothstep(-3.4, -2.6, age) * (1. - smoothstep(2.2, 3.1, age))
	var tint := Color(Color.WHITE, strength * fade)
	var beat: String = WING_BEATS[floori((age + 4.) * 10.) % 4]
	var pos: Vector2
	if age < -.6:
		var approach := (-age - .6) / 2.8
		pos = q + Vector2(-dir * (10. + 40. * approach), -17. + 6. * approach * approach)
		if age > -1.6:
			beat = "glide"
	elif age < .1:
		var dive := clampf(1. + age / .6, 0., 1.)
		pos = q + Vector2(-dir * (10. - 8. * dive), -17. + 18. * dive * dive)
		beat = "plunge"
	else:
		var rise := (age - .1) / 3.
		pos = q + Vector2(dir * (-2. + 9. * rise + 44. * rise * rise), 1. - 23. * (1. - (1. - rise) ** 3))
		if age > 1.8:
			beat = "glide"
		_blit(sea, "catch", pos + Vector2(5. * dir, -2), dir < 0, tint)
	_blit(sea, beat, pos, dir < 0, tint)


func _scatter(age: float) -> float:
	return smoothstep(-.08, .38, age) * (1. - smoothstep(.65, 2.8, age))


func _pool(sea, q: Vector2, idx: int, t: float, close: float, night: float):
	var interval := 13. + fposmod(idx * 3.23, 6.)
	var local := t + idx * 7.37 - 4.
	var pass_id := roundi(local / interval)
	var age := local - pass_id * interval
	var hunt := (pass_id + idx) % 2 == 0
	var dir := 1. if (pass_id + idx) & 2 else -1.
	var activity := close * (1. - night)
	var scatter := activity * _scatter(age) if hunt else 0.
	# Compare two samples of the same path, including the escape, so the fish
	# never swim tail first. Works on the first frame after panning or pausing.
	var previous := activity * _scatter(age - .03) if hunt else 0.
	for k in 4:
		var b := local * TAU / interval - k * .54
		var side := 1. if k % 2 else -1.
		var radius := 7. if k % 2 else 3.8
		var x := lerpf(radius * sin(b), side * 9., scatter)
		var y := (k - 1.5) * (1.7 + .45 * scatter) + .55 * cos(b * 2.)
		var before := lerpf(radius * sin(b - .03 * TAU / interval), side * 9., previous)
		var left := x < before if x != before else side < 0.
		var alpha := .32 + .17 * close + .1 * sin(b + k) - .13 * night
		_blit(sea, "school", q + Vector2(x, y), left, Color(1., 1., .92, alpha))
	if hunt:
		_tern(sea, q, age, dir, activity)
		_splash(sea, q, age, activity)
	elif absf(age) < 2.3:
		var u := (age + .36) / .72
		if u >= 0. and u < 1.:
			var fish := q + Vector2(dir * (u - .5) * 8., -sin(PI * u) * 6.)
			_blit(sea, "jump", fish, dir < 0, Color(Color.WHITE, 1. - night))
		_splash(sea, q - Vector2(4. * dir, 0), age + .36, activity * .54)
		_splash(sea, q + Vector2(4. * dir, 0), age - .36, activity)


# A fox stops mid-stride to scent the trail. Boar forage in pairs and the
# piglet circles the adult before the return, keeping a continuous path.
func _woodland(sea, patch: Vector2, i: int, t: float, close: float, night: float):
	var interval := 13. + .43 * (i % 4)
	var cycle := fposmod(t + i * 5.61, 2. * interval)
	var left := cycle >= interval
	var age := fmod(cycle, interval)
	var facing := -1. if left else 1.
	var sow := i % 2 == 1
	var progress := smoothstep(0., 7., age)
	var step := age < 7.
	if not sow:
		progress = .5 * (smoothstep(0., 3., age) + smoothstep(4.4, 6.55, age))
		step = age < 3. or (age >= 4.4 and age < 6.55)
	var dx := (progress * 18. - 9.) * facing
	var p := patch + Vector2(dx, sin(progress * PI) * 1.3)
	var gait := int(t * (3.65 if sow else 5.8)) % 2
	var pose := ("boar" if sow else "fox") + str(gait if step else 0)
	if not step and age < interval - 1. and fmod(age, 3.5) > .8:
		pose = "root" if sow else "sniff"
	_ground(sea, p, 4.)
	_blit(sea, pose, p - Vector2(0, gait if step else 0), left)
	if sow:
		var follow := smoothstep(0., 7., age - .85)
		var turn := smoothstep(interval - 4., interval - 1., age)
		var x := (follow * 18. - 9. + lerpf(-5., 5., turn)) * facing
		var q := patch + Vector2(x, 3. + 1.4 * sin(PI * turn))
		_ground(sea, q, 2.)
		var hop := sin(t * 11.) * .55 if age < 7.6 else 0.
		_blit(sea, "piglet", q - Vector2(0, hop), left)
	if close * night <= .02:
		return
	if i % 3 == 0:
		var phase := t * .45 + 1.84 * i
		var perch := patch + Vector2(14. * sin(phase), -13. - 3. * cos(phase * 2.))
		var wing := int(t * 3.65) % 2 if cos(phase * 3.) < .45 else 0
		_blit(sea, "owl" + str(wing), perch, cos(phase) < 0., Color(Color.WHITE, close * night))
	else:
		_fireflies(sea, patch, t + .77 * i, close * night)


# A porpoise surfaces silently, arches out of the sea and slips back under
# with a wake. Its calf follows a beat later on the same leg.
func _pod(sea, patch: Vector2, i: int, t: float, close: float):
	var interval := 11. + i % 5
	var cycle := fposmod(t + i * 4.321, 2. * interval)
	var left := cycle >= interval
	var age := fmod(cycle, interval)
	var dir := -1. if left else 1.
	for k in 2:
		var u := (age - .94 * k) / 7.
		if u <= 0. or u >= 1.:
			continue
		var light := smoothstep(0., .14, u) * (1. - smoothstep(.78, .98, u))
		var p := patch + Vector2(dir * (u - .5) * 34., k * 4.)
		var leap := clampf((u - .32) / .23, 0., 1.)
		var height := sin(leap * PI) * (6. - k * 3.)
		var pose := "fin"
		if k == 1:
			pose = "calf"
		elif height > .5:
			pose = "porpoise" if leap <= .59 else "dive_in"
		if height < 1. and light > .28:
			_float(sea, p, dir * light, 3.7 - k)
		_blit(sea, pose, p + Vector2(0, 2. - height), left, Color(Color.WHITE, light))
		var entry := patch + Vector2(dir * 1.7, k * 4.)
		_splash(sea, entry, (u - .55) * 7., close * (.78 - k * .35))


func _index_animals(sea):
	_blocks.clear()
	var groups = [meadows, hares, ponds, ripples, groves, soundings]
	for group in groups.size():
		for i in groups[group].size():
			var item = groups[group][i]
			var pos: Vector2 = item if group >= 3 else Vector2(item[0], item[1 if group == 2 else 2])
			var block = Vector2i(pos) / sea.BLOCK
			if not _blocks.has(block):
				_blocks[block] = []
			_blocks[block].append([pos, group, i])


func paint(sea):
	# Game time also freezes on pause and follows the host or spectator speed.
	var t: float = sea.app.now()
	var close := smoothstep(1., 1.8, sea.detail)
	var night := 0.
	if sea.app.options.day and (sea.app.running or sea.app.page == "watch"):
		night = sea.day.sky(t).z
	var lo = Vector2i(sea.visible_world.position) / sea.BLOCK
	var hi = Vector2i(sea.visible_world.end) / sea.BLOCK
	for y in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			var block = Vector2i(x, y)
			if not _blocks.has(block):
				continue
			for animal in _blocks[block]:
				if not sea.visible_world.has_point(animal[0]):
					continue
				var i = animal[2]
				match animal[1]:
					0:
						_graze(sea, meadows[i], i, t)
					1:
						_bunnies(sea, hares[i], i, t, close, night)
					2:
						_flock(sea, ponds[i], t, close)
					3:
						_pool(sea, ripples[i], i, t, close, night)
					4:
						_woodland(sea, groves[i], i, t, close, night)
					5:
						_pod(sea, soundings[i], i, t, close)
