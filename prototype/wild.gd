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
const RIPPLES = [
	Vector2(51, 254),
	Vector2(277, 249),
	Vector2(422, 115),
	Vector2(721, 212),
	Vector2(392, 338),
	Vector2(793, 248),
	Vector2(531, 243),
	Vector2(451, 91)
]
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
	"g": "e5774d"
}
const SHADOW = Color("16251f7d")
const FOAM = Color("b4dbcd96")
const GREEN_WAKE = Color("0f3e4994")
var sprites = {}
var shallow = []
var meadows = []
var hares = []
var ponds = []
var ripples = []
var _blocks := {}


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
	shallow.clear()
	if not sea.classic:
		_place_animals(sea)
		_index_animals(sea)
		return
	meadows = MEADOWS
	hares = HARES
	ponds = PONDS
	ripples = RIPPLES
	# A family changes its routes only within measured channels. Keep a
	# second shallow-water test to avoid drawing fish over narrow capes.
	var image = sea.terrain.get_image()
	for site in RIPPLES:
		var width = 2
		for test in range(3, 24):
			var ok = true
			for side in [-1, 1]:
				for h in range(-4, 5):
					var color = image.get_pixelv(Vector2i(site) + Vector2i(150 + test * side, 150 + h))
					if color.b < color.r + .15:
						ok = false
						break
			if not ok:
				break
			width = test
		shallow.append(width)
	_index_animals(sea)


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
		var p = sea.find_patch(rng, Vector2i(dx + 7, 10), false)
		if p.is_finite():
			ponds.append([p.x, p.y, dx, rng.randf_range(0., 24.)])
	for i in RIPPLES.size() * sea.world_scale:
		var dx = rng.randi_range(12, 23)
		var p = sea.find_patch(rng, Vector2i(dx, 12), false)
		if p.is_finite():
			ripples.append(p)
			shallow.append(dx)


func _make_sprites():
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
	_art("leap", ["..bb..", "...hh.", ".hhb#h", "whbb..", "#...#."])
	_art("duck", ["......kk.", ".....kuk.", ".....kuky", "k....cw..", ".oohbbo..", "..wcck..."])
	_art("dive", [".k....", "..kbo.", "...bco", "..b#ko"])
	_art("chick", ["..o.", ".yyg", "byb."])
	_art("jump", ["....kkj.", "k..jjjnk", ".njgccc.", "k..c...."])
	_art("school", ["....j..", "n.jjjnn", ".nnnn..", "n......"])


func _blit(sea, key: String, pos: Vector2, left: bool, tint = Color.WHITE):
	var t = sprites[key][int(left)]
	sea.draw_texture(t, (pos - Vector2(t.get_width() * .5, t.get_height())).round(), tint)


func _ground(sea, pt: Vector2, w: float):
	sea.line(pt - Vector2(w, 0), pt + Vector2(w + 1, 0), SHADOW, 1.4)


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
	var grazer = idx != 1 and idx != 3
	var pose = "stag" if not grazer else "doe"
	pose += str(1 + step if walking else 0)
	if not walking and grazer and local > travel + .7 and local < 14.2:
		pose = "eat"
	_ground(sea, pos, 4.)
	_blit(sea, pose, pos + Vector2(0, -step if walking else 0), reverse)
	if idx in [0, 1, 2]:
		var behind = smoothstep(0., travel, local - .55)
		var x = lerpf(animal[0], animal[1], 1. - behind if reverse else behind)
		# The fawn circles its mother while she grazes and follows her
		# departure, rather than teleporting to the other side on each turn.
		var around = smoothstep(11., 14., local)
		var offset = lerpf(-5., 5., around) * (-1. if reverse else 1.)
		var q = Vector2(x + offset, animal[2] + 3 + cos(t * 1.3) + 2. * sin(around * PI))
		var jump = sin(PI * fposmod(t * 2.7, 1.)) if local < travel + .8 else 0.
		_ground(sea, q, 2.)
		_blit(sea, "kid1" if jump > .5 else "kid0", q + Vector2.UP * jump, reverse)


func _bunnies(sea, patch, idx: int, t: float):
	var cycle = fposmod(t + 2.718 * idx, 15.)
	var left = cycle >= 7.5
	var leaps = clampi(roundi((patch[1] - patch[0]) / 8.), 2, 5)
	var stage = minf(leaps, fmod(cycle, 7.5) * 1.8)
	var u = fmod(stage, 1.)
	var h = sin(PI * minf(1., u * 1.5))
	var pct = (floor(stage) + smoothstep(0, .67, u)) / leaps
	var pos = Vector2(lerpf(patch[0], patch[1], 1. - pct if left else pct), patch[2] + sin(pct * PI) * 2)
	_ground(sea, pos, 1.7)
	_blit(sea, "leap" if h > .2 else "hare", pos + Vector2.UP * (h * 3), left)


func _float(sea, pt: Vector2, dir: int, w: float):
	sea.line(pt + Vector2(-w, 0), pt + Vector2(w, 0), GREEN_WAKE)
	for j in [-1, 1]:
		sea.line(pt + Vector2(-dir * w * .8, j), pt + Vector2(-dir * w * 1.8, 2 * j), FOAM)


func _flock(sea, pond, t: float):
	var a = (t + pond[3]) * .26
	var center = Vector2(pond[0], pond[1])
	var pos = center + Vector2(pond[2] * sin(a), cos(a) * 2.5)
	var left = cos(a) < 0.
	var dive = cos(a) > .27 and cos(a) < .62 and sin(a) > 0.
	_float(sea, pos, -1 if left else 1, 3.)
	_blit(sea, "dive" if dive else "duck", pos, left)
	# Ducklings trace the parent's previous positions, taking more than
	# one stride to catch up after the turn.
	for i in range(1, 4):
		var b = a - i * .44
		var q = center + Vector2(pond[2] * sin(b), cos(b) * 3.3 + sin(t * 1.9 + i) * .8)
		_float(sea, q, -1 if cos(b) < 0 else 1, 1.3)
		_blit(sea, "chick", q, cos(b) < 0)


func _pool(sea, q: Vector2, idx: int, t: float):
	if shallow[idx] < 8:
		return
	var a = t * .37 + idx * 1.62
	for k in 4:
		var b = a + k * .29
		var pos = q + Vector2((shallow[idx] - 5) * sin(b), cos(a) * 2.3 + sin(t * 1.45 + k * 2) * 1.25)
		_blit(sea, "school", pos, cos(b) < 0, Color(1., 1., .9, .33 + .22 * cos(k + t * 1.3)))
	var p = fposmod(t + idx * 6., 48.)
	if p < .74:
		var u = p / .74
		var fish = q + Vector2((u - .5) * 11, -sin(PI * u) * 7)
		_blit(sea, "jump", fish, false)
	if p < 1.7:
		var wave = (p - .74) if p >= .74 else p
		var crest = q + Vector2(5 if p >= .74 else -5, 0)
		var x = wave * 5 + 1
		for z in [-1, 1]:
			sea.line(
				crest + Vector2(z * x, -1),
				crest + Vector2(z * x * .85, 1),
				Color(.9, 1., .92, (1. - wave) * .9)
			)
			if wave < .32:
				sea.line(crest, crest + Vector2(z * 2, -sin(wave * 9) * 3), FOAM)


func _index_animals(sea):
	_blocks.clear()
	var groups = [meadows, hares, ponds, ripples]
	for group in groups.size():
		for i in groups[group].size():
			var item = groups[group][i]
			var pos: Vector2 = item if group == 3 else Vector2(item[0], item[1 if group == 2 else 2])
			var block = Vector2i(pos) / sea.BLOCK
			if not _blocks.has(block):
				_blocks[block] = []
			_blocks[block].append([pos, group, i])


func paint(sea):
	var t = sea.clock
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
						_bunnies(sea, hares[i], i, t)
					2:
						_flock(sea, ponds[i], t)
					3:
						_pool(sea, ripples[i], i, t)
