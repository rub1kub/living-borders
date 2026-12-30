extends RefCounted
## The host's match clock is shared by the simulation, spectators and the sky.
const L = preload("res://i18n/catalog.gd")
const LENGTH := 90.
const NAMES := ["spring", "summer", "autumn", "winter"]
const BIOMES := ["plain", "forest", "highlands", "dunes", "marsh", "tundra"]



# The same regional biome used for mine income selects the outcrop. A spring,
# thicket or outcrop is a piece of scenery, never another clickable UI target.
const PALETTE := {
	"a": "203d35", "b": "47653a", "c": "718d40", "d": "adbd59",
	"e": "37362f", "f": "624830", "g": "a37643", "h": "d4ae67",
	"i": "424745", "j": "706a59", "k": "a69c74", "l": "d1c492",
	"m": "d58926", "n": "f2be41", "o": "fff09a", "p": "d45137",
	"q": "295e6b", "r": "338c90", "s": "75cebd", "t": "b9f1cc",
	"u": "39715d", "v": "81a77d", "w": "d4eac3", "x": "b7758d",
	"y": "ffd8c7", "z": "653443"
}
# Bottom two rows of each drawing sit on the ground.
const SKETCHES := [
	[ # Spring welling up between two stones
		"....kkj......c...",
		"...klkij....cb.c.",
		"..djkjijk...bcbb.",
		".cbiiisisq..abaaa",
		".bbaqqrtrrqjkji..",
		".aqrsrstrrrijii..",
		"ajisrrrtssrrrqab.",
		"ijjjsrrqqqrrsabc.",
		".aaakstsssssbb...",
		"...cbbaaaaac.....",
	],
	[ # Fallen log, bracket fungi and wild berries
		"...bdb.....c.....",
		"..dcbc....bdb....",
		".acpbcbb.cdcpb...",
		"..bbabbbabbbba.c.",
		"...aafggfaaaacba.",
		"...fghhgfgghhhfe.",
		".opeeffgfefggghe.",
		"ppphefffffefhgef.",
		".gybaeefffeeeec..",
		".bbacaabaa..ab...",
	],
	[ # Ochre quartz with a yellow seam
		"......kkjj.......",
		".....klkjji......",
		"....klhnjjik.....",
		"...jjknmjjijkk...",
		"..kjjmnijijjkjj..",
		".kjikjijikkjjoj..",
		".jiijjklkjjinnji.",
		"jjjiiijjjjiniiii.",
		".iieeejmniieee.k.",
		"......iei..i.....",
	],
	[ # Dry thorn with acacia shoots
		".......gg........",
		"....f..gh..f.....",
		"...fgf.fg.ff.....",
		"....fgffgfg..d...",
		".....efggf..dcc..",
		".....efgfgcdbab..",
		"..kj..fggfaaba...",
		".kjjijefggeehh...",
		"..jjifefefffgg...",
		".hg..eee..gg.....",
	],
	[ # Reeds, cattails and a pair of lily pads
		"....f.g......p...",
		"..b.gf...c...f...",
		"..cbffcb.b.f.b...",
		".cabbabbcb.bab...",
		"..babauuub.auub..",
		".qaaquuurraurqq..",
		"qrusruurrqqrryrc.",
		".rrqqrsrruuuuvqu.",
		"..rrvuvqqsrrqaa..",
		"....aaauuuraa....",
	],
	[ # Flowering heath between frost-blanched rocks
		".....x...........",
		"....vxv...ww.....",
		"..x.uxu..wvvv....",
		".vvzuuu..vuuv....",
		".uuvuaaiijjuu.x..",
		"..aauujwkijivvv..",
		"..jwvkijjiiuzzx..",
		".iikjjijiiivuuu..",
		"..jjiaaaiiaauaa..",
		"....i.i..aa......",
	],
]
var drawings: Array[Texture2D] = []
var _sites := {}


static func season(t: float) -> int:
	return floori(maxf(0., t) / LENGTH) % NAMES.size()


static func label(t: float) -> String:
	return L.t("seasons." + NAMES[season(t)])


static func biome_name(b: int) -> String:
	return L.t("biomes." + BIOMES[b]) if b >= 0 and b < BIOMES.size() else ""


# Shift the colours across the calendar boundary, avoiding a visible jump.
static func blend(t: float) -> Vector4:
	var current := season(t + 9.)
	var value := smoothstep(0., 18., fposmod(t + 9., LENGTH)) if t >= LENGTH - 9. else 1.
	var w := Vector4.ZERO
	w[current] = value
	w[posmod(current - 1, NAMES.size())] = 1. - value
	return w


func setup() -> void:
	_sites.clear()
	if not drawings.is_empty():
		return
	for rows in SKETCHES:
		var image := Image.create(rows[0].length(), rows.size(), false, Image.FORMAT_RGBA8)
		for y in rows.size():
			for x in rows[y].length():
				var ink: String = rows[y][x]
				if ink != ".":
					image.set_pixel(x, y, Color(PALETTE[ink]))
		drawings.append(ImageTexture.create_from_image(image))


func _dry(sea, p: Vector2i) -> bool:
	if not sea.classic:
		return sea._clear_patch(p, Vector2i(9, 5), true)
	for dy in [-5, 0, 5]:
		for dx in [-9, -4, 0, 4, 9]:
			if sea._water(p + Vector2i(dx, dy)):
				return false
	return true


func _locate(sea, i: int, pos: Vector2, b: int) -> Vector2:
	# Cluster the ore by a genuine rock cell, not on a nearby beach.
	if b == 2 and not sea.classic:
		var step: int = sea.cell_size
		var center := Vector2i(pos) / step
		var best := Vector2.INF
		var distance := INF
		for dy in range(-6, 7):
			for dx in range(-6, 7):
				var tile := center + Vector2i(dx, dy)
				if not Rect2i(Vector2i.ZERO, sea.GRID).has_point(tile):
					continue
				if sea.map_data.tiles[tile.y * sea.GRID.x + tile.x] != sea.Landscape.ROCK:
					continue
				var q := Vector2(tile * step) + Vector2.ONE * (step * .5)
				var score := absf(q.distance_to(pos) - 42.)
				if score < distance and _dry(sea, Vector2i(q)):
					best = q.round()
					distance = score
		if best.is_finite():
			return best
	# The classic coast is painted by hand, so use the nearby foothills.
	if sea.classic and b == 2 and i in [6, 11, 14] and pos == sea.map_data.sites[i]:
		return {6: Vector2(716, 97), 11: Vector2(748, 377), 14: Vector2(591, 337)}[i]
	for n in 16:
		var offset := Vector2.from_angle(i * 4.19 + 2.39996 * n) * (41. + n % 3 * 5.)
		var p := (pos + offset).round()
		if _dry(sea, Vector2i(p)):
			return p
	return Vector2.INF


func mark(sea, i: int) -> Array:
	var pos: Vector2 = sea.sites[i]
	if not _sites.has(i) or _sites[i][0] != pos:
		var b: int = sea.model.biome(i)
		_sites[i] = [pos, b, _locate(sea, i, pos, b)]
	return _sites[i]


func paint(sea, w: Vector4, t: float) -> void:
	if sea.overview or sea.detail < .55:
		return
	var alpha := smoothstep(.55, .93, sea.detail)
	for i in sea.visible_sites:
		if i == sea.Game.BEACON:
			continue
		var feature := mark(sea, i)
		var b: int = feature[1]
		var point: Vector2 = feature[2]
		if not point.is_finite():
			continue
		var corner := point - Vector2(8, 6)
		sea.draw_texture(drawings[b], corner, Color(Color.WHITE, alpha))
		if not sea.app.options.life:
			continue
		var u := fposmod(.33 * t + i * .62, 1.)
		if b == 0 or b == 4:
			var ripple := point + Vector2(-1, roundf(u * 3.) - 1.)
			sea.draw_rect(Rect2(ripple, Vector2(3, 1)), Color("d5f7d9", alpha * .7 * sin(u * PI)))
		if b == 2:
			sea.draw_rect(Rect2(point - Vector2(2, 3), Vector2(1, 2)), Color("ffeb90", alpha * sin(u * PI)))
		if sea.detail >= 1.15 and b != 3:
			_leaves(sea, point, t + i * 2.63, w)


func _leaves(sea, center: Vector2, t: float, w: Vector4):
	var amount := .68 * w.x + .91 * w.z
	if amount < .02:
		return
	var ink := Color("ffe1c8").lerp(Color("e58b37"), w.z)
	for j in 6:
		var phase := fposmod(t * (.093 + .014 * (j % 3)) + j * .31, 1.)
		var sway := sin(t * .85 + j * 1.57)
		var side := (j - 2.5) * 13. + phase * 11. + 4. * sway
		var pos := center + Vector2(side, -34. + 37. * phase + sin(j * 4.) * 13.)
		var light := smoothstep(.05, .25, phase) * (1. - smoothstep(.73, .94, phase))
		var wide := 2 if w.z > .35 and sway > .15 else 1
		sea.draw_rect(Rect2(pos.round(), Vector2(wide, 1)), Color(ink, amount * light))
