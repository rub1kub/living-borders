extends RefCounted
## Two layers around Sea.building(). All coordinates are in native map pixels.
## A country shares its painted layers across settlements, even in a large match.

enum { TRAIL, SHORE, DRIFT, SEED, POST, THICKET, BELL, WAGON, GOLD }
const ORIGIN := Vector2i(46, 54)
const SIZE := Vector2i(92, 74)
const HOUSES := [Vector2i(24, -5), Vector2i(-17, 4), Vector2i(17, 5)]
const FROST := [
	Color("375776"), Color("4d809d"), Color("79acc3"),
	Color("a7d6df"), Color("d5f2ed"), Color("fffdee")
]
const BRASS := [
	Color("703e25"), Color("a45b23"), Color("db862d"),
	Color("f3b540"), Color("ffe17e"), Color("fff6ca")
]
const MOSS := [
	Color("1b4140"), Color("22584a"), Color("438053"),
	Color("71a448"), Color("a9c954"), Color("e1e990")
]
const Deck = preload("res://deck.gd")
const PIGMENTS := [
	FROST, MOSS, BRASS,
	[Color("143b45"), Color("166375"), Color("198496"), Color("48acb7"), Color("80cabe"), Color("d2eadb")],
	[Color("652931"), Color("87352c"), Color("b94733"), Color("d5753a"), Color("eda950"), Color("ffe5aa")],
	[Color("332c53"), Color("574979"), Color("7760a5"), Color("a580bf"), Color("c9a4e1"), Color("fce3e7")],
	[Color("43322f"), Color("674438"), Color("925138"), Color("bd7247"), Color("d89567"), Color("ffe0af")],
	[Color("47352f"), Color("715047"), Color("ac764a"), Color("d9a96b"), Color("ecdaaf"), Color("fff1d8")]
]
const PALETTE := {
	"#": Color("1b2b31"), "t": Color("523831"), "r": Color("99613a"), "l": Color("deb173"),
	"b": BRASS[0], "o": BRASS[2], "g": BRASS[4], "w": BRASS[5],
	"i": FROST[1], "c": FROST[3], "s": FROST[5],
	"j": MOSS[0], "k": MOSS[1], "m": MOSS[2], "a": MOSS[3], "y": MOSS[4],
	"p": Color("db795a"), "f": Color("ffd69e"),
	"v": Color("473366"), "u": Color("9974bd"), "x": Color("ebbdf2")
}
var _countries := {}
var _sources := {}
var _tiles := {}
var _motifs := {}
var _trees := {}
var _cottages := {}


func ground(sea, i: int, f: int, p: Vector2) -> void:
	if f < 0 or sea.overview:
		return
	var look := look_for(sea, f)
	if not look.active:
		return
	var home: bool = i == sea.model.capital(f)
	var plan = sea.parish.spots[i] if sea.detail >= .62 else null
	var frame := _frame(sea, look, home, plan.wings if plan else 0, plan.sides if plan else 3)
	var origin := p.round() - Vector2(ORIGIN)
	if frame.back:
		sea.draw_texture(frame.back, origin)
	# Wide patches sit outside the walls. Keep the shore, orders and selection visible.
	if sea.detail >= .62 and look.beds:
		var dx := 26 if home else 17
		var tint := Color(1, 1, 1, .46) if i == sea.active or i == sea.hover else Color.WHITE
		for sign_x in [-1, 1]:
			var wide: bool = (i % 3 == 2) == (sign_x == -1)
			var q := p.round() + Vector2((dx + (i % 5) - 2) * sign_x, 10 + i % 4 if wide else 6)
			if sea._water(Vector2i(q)) or sea._water(Vector2i(q) + Vector2i((12 if wide else 7) * sign_x, 3)):
				continue
			var bed: Texture2D = look.beds[int(wide)]
			var rect := Rect2(q - bed.get_size() * .5, bed.get_size() * Vector2(sign_x, 1))
			sea.draw_texture_rect(bed, rect, false, tint)


func crown(sea, i: int, f: int, p: Vector2) -> void:
	if f < 0 or sea.overview:
		return
	var look := look_for(sea, f)
	if not look.active:
		return
	var home: bool = i == sea.model.capital(f)
	var plan = sea.parish.spots[i] if sea.detail >= .62 else null
	var sides: int = plan.sides if plan else 3
	var frame := _frame(sea, look, home, plan.wings if plan else 0, sides)
	var b: int = sea.model.s.build[i] if sea.detail >= .62 else 0
	var order = sea.model.job_at(i)
	if order and order.kind == sea.Game.BUILD and sea.detail >= .62:
		b = order.opt
	if not frame.front.has(b):
		frame.front[b] = _front(sea, frame.face, home, b, sides)
	if frame.front[b]:
		sea.draw_texture(frame.front[b], p.round() - Vector2(ORIGIN))
	if sea.app.options.life and (sea.detail >= 1.4 or (look.winter and sea.detail >= .82)):
		_breeze(sea, look, i, p, home)


func look_for(sea, f: int) -> Dictionary:
	var g = sea.model
	var p: Dictionary = g.s.f[f]
	var cached = _countries.get(f)
	var era: int = p.get("era", 0)
	var choices: int = p.get("choices", -1)
	var game_id: int = g.get_instance_id()
	# Even a 540-town map shares just one set of textures per country.
	# The public choice counter also advances on duplicates. Never rescan
	# hundreds of cards in a per-district draw call.
	if cached and cached.game_id == game_id and cached.era == era and cached.choices == choices:
		return cached
	var cards: Array = p.cards
	var scores := [0, 0, 0, 0, 0, 0, 0, 0]
	var sets := [0, 0, 0, 0, 0, 0, 0, 0]
	var signature := PackedInt64Array()
	signature.resize(Deck.PATHS.size())
	var n := PackedInt32Array()
	n.resize(9)
	for k in int(cards.size() / 3):
		var route := Deck.path(k)
		var layer := Deck.rank(cards, k)
		sets[route] += layer
		scores[route] += layer * 3
		if layer:
			signature[route] += (k + 1) * layer
		for j in 3:
			var copies: int = cards[k * 3 + j]
			scores[route] += copies
			if route < 3:
				n[route * 3 + j] = mini(3, n[route * 3 + j] + copies)
	var theme := -1
	var best: int = scores.max()
	# Ties stay temperate without always favouring the first listed path.
	# Use only public match data. The last pick is private on remote peers.
	if best > 0:
		theme = 0
		var preferred := -1
		for route in range(1, scores.size()):
			if scores[route] != best:
				continue
			var priority := hash([g.map_data.seed, f, route, signature[route]])
			if theme == 0 or priority > preferred:
				theme = route
				preferred = priority
	var level := mini(3, sets[theme]) if theme >= 0 else 0
	# A second tradition works the market district. A single off-path
	# choice needn't repaint a mature kingdom, but two are always visible.
	var support := -1
	for path in scores.size():
		if path == theme or scores[path] == 0 or (scores[path] == 1 and best >= 6):
			continue
		if support < 0 or scores[path] > scores[support] or (
			scores[path] == scores[support] and hash([f, path, signature[path]]) > hash([f, support, signature[support]])
		):
			support = path
	var white := theme == 0 and level > 0
	var hint := n.find(maxi(n[0], maxi(n[1], n[2]))) if theme == 0 else -1
	for route in 3:
		if route != theme or (route == 0 and not white):
			for j in 3:
				n[route * 3 + j] = 0
	# A second, completed path can leave a detail without eclipsing
	# the main silhouette or repainting every tree.
	if theme != 1 and sets[1] and scores[1] * 2 >= best:
		n[SEED] = 1
	if theme != 2 and sets[2] and scores[2] * 2 >= best:
		n[GOLD] = 1
	var ink: Color = sea.INKS[f]
	var paint := PALETTE.duplicate()
	paint.merge({"D": ink.darkened(.62), "C": ink.darkened(.19), "H": ink.lerp(BRASS[5], .3)})
	var look := {
		"game_id": game_id, "choices": choices, "era": era, "theme": theme, "level": level,
		"support": support, "motif": posmod(signature[theme] / 8, 3) if theme >= 0 else 0,
		"n": n, "hint": hint, "paint": paint, "frames": {}, "active": theme >= 0 or era > 0,
		"winter": level if white else 0, "grove": level if theme == 1 else 0,
		"assembly": level if theme == 2 else 0
	}
	var frost := _cover(n, TRAIL, look.winter)
	var leaves := _cover(n, SEED, look.grove)
	var brass := _cover(n, BELL, look.assembly)
	if theme in [4, 6]:
		brass = maxf(brass, .15 + .11 * level)
	elif theme in [3, 7]:
		leaves = maxf(leaves, .06 + .05 * level)
	look.radius = 41. + 54. * maxf(frost, maxf(leaves, brass))
	look.climate = Color(frost, leaves, brass, (f + 1.) / 16.)
	look.sets = (1 << theme) if level else 0
	look.beds = _beds(look)
	_countries[f] = look
	return look


func _cover(counts: PackedInt32Array, first: int, tier: int) -> float:
	if tier:
		return .85 + .05 * tier
	var copies := 0
	var kinds := 0
	for k in range(first, first + 3):
		copies += counts[k]
		kinds += int(counts[k] > 0)
	return .19 * kinds + .05 * copies


# All countries can share these small district variants. Keep the original
# door, wall, timber outlines and chimney instead of tinting the whole sprite.
func cottage(sea, sets: int, kind: int, original: Texture2D) -> Texture2D:
	if not sets:
		return original
	var key := sets * 5 + kind
	if _cottages.has(key):
		return _cottages[key]
	var tex: Texture2D = sea.sprites.house0 if kind == 4 else original
	var img := tex.get_image()
	img.convert(Image.FORMAT_RGBA8)
	if img.has_mipmaps():
		img.clear_mipmaps()
	var palette: Array = BRASS
	for k in PIGMENTS.size():
		if sets & (1 << k):
			palette = PIGMENTS[k]
			break
	for x in img.get_width():
		var depth := 0
		for y in range(roundi(img.get_height() * .6)):
			var color := img.get_pixel(x, y)
			if color.a == 0. or color.v < .26:
				continue
			var step := clampi(roundi((color.v - .29) * 7.), 0, 5)
			if sets & 1:
				step = maxi(step, 4 if depth == 0 else 2)
			img.set_pixel(x, y, palette[step])
			depth += 1
	_cottages[key] = ImageTexture.create_from_image(img)
	return _cottages[key]


func tree(sea, sets: int, wide: bool) -> Texture2D:
	var key := (sets & 3) * 2 + int(wide)
	if not _trees.has(key):
		var oak: bool = sets & 2 and wide
		var canopy: Array = sea.Landscape.OAK if oak else sea.Landscape.PINE
		var colors := PackedColorArray()
		for hex in sea.Landscape.CROWNS[4 if sets & 1 else 2 if oak else 1]:
			colors.append(Color(hex))
		if sets & 1:
			colors[3] = FROST[3]
			colors[4] = FROST[5]
			if sets & 2:
				colors[2] = MOSS[2]
		var img: Image = sea.Landscape._tree(canopy, colors, 12 if wide else 9)
		_trees[key] = ImageTexture.create_from_image(img)
	return _trees[key]


func _frame(sea, look: Dictionary, home: bool, wings := 7, sides := 3) -> Dictionary:
	var detailed: bool = sea.detail >= .62
	var key := int(home) * 2 + int(detailed) + (wings * 4 if home and detailed else 0) + sides * 32
	if not look.frames.has(key):
		var surface := Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
		_skyline(surface, look, home, detailed)
		# Unsupported wings disappear behind the centre of the town hall.
		if not sides & 1:
			surface.fill_rect(Rect2i(ORIGIN.x, 0, SIZE.x - ORIGIN.x, SIZE.y), Color.TRANSPARENT)
		if not sides & 2:
			surface.fill_rect(Rect2i(0, 0, ORIGIN.x, SIZE.y), Color.TRANSPARENT)
		var back := ImageTexture.create_from_image(surface) if not surface.is_invisible() else null
		look.frames[key] = {"back": back, "face": _facade(sea, look, home, detailed, wings, sides), "front": {}}
	return look.frames[key]


func _stamp(img: Image, x: int, y: int, rows: Array, paint: Dictionary = PALETTE) -> void:
	# Only the three cloth swatches differ by country. Reuse the other motifs.
	var key := [rows, paint.get("C")]
	var stamp: Image = _motifs.get(key)
	if not stamp:
		var width := 0
		for row: String in rows:
			width = maxi(width, row.length())
		stamp = Image.create(width, rows.size(), false, Image.FORMAT_RGBA8)
		for v in rows.size():
			var row: String = rows[v]
			for u in row.length():
				if row[u] != ".":
					stamp.set_pixel(u, v, paint[row[u]])
		_motifs[key] = stamp
	img.blit_rect_mask(stamp, stamp, Rect2i(Vector2i.ZERO, stamp.get_size()), ORIGIN + Vector2i(x, y))


func _bar(img: Image, x: int, y: int, w: int, h: int, color: Color) -> void:
	img.fill_rect(Rect2i(ORIGIN.x + x, ORIGIN.y + y, w, h), color)


func _source(sea, sprite: String) -> Image:
	if not _sources.has(sprite):
		var img: Image = sea.sprites[sprite].get_image()
		img.convert(Image.FORMAT_RGBA8)
		_sources[sprite] = img
	return _sources[sprite]


func _place(img: Image, src: Image, foot: Vector2i) -> void:
	var corner := ORIGIN + foot - Vector2i(src.get_width() / 2, src.get_height())
	img.blit_rect_mask(src, src, Rect2i(Vector2i.ZERO, src.get_size()), corner)


func _roofs(sea, home: bool, detailed: bool, wings: int) -> Array:
	# Sample the six original shingle shades once, in the same occlusion order
	# as Sea.building. A window or chimney in front always cuts out the tile.
	var key := int(home) * 2 + int(detailed) + (wings * 4 if home and detailed else 0)
	if _tiles.has(key):
		return _tiles[key]
	var img := Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
	if detailed and home:
		# Local halls on the left carry their own crown and card colours.
		for j in HOUSES.size():
			if wings & (1 << j):
				_place(img, _source(sea, "house0"), HOUSES[j])
	_place(img, _source(sea, "keep0" if home else "town0"), Vector2i.ZERO)
	var tiles := []
	for x in range(-32, 33):
		var depth := 0
		for y in range(-40, 0):
			var idx: int = sea.ROOF.find(img.get_pixel(ORIGIN.x + x, ORIGIN.y + y).to_rgba32())
			if idx >= 0:
				tiles.append(Vector4i(x, y, idx, depth))
				depth += 1
			else:
				depth = 0
	_tiles[key] = tiles
	return tiles


func _facade(sea, look: Dictionary, home: bool, detailed: bool, wings: int, sides: int) -> Image:
	var img := Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
	var n: PackedInt32Array = look.n
	var snow := n[TRAIL] + n[SHORE]
	var leaves := n[THICKET]
	var gold := n[GOLD]
	var regional: bool = look.theme >= 3
	var rimed: bool = look.theme == 0 and not look.winter
	if snow or leaves or gold or regional or rimed or look.support >= 0:
		for tile: Vector4i in _roofs(sea, home, detailed, wings):
			var shade := tile.z
			var capped: bool = tile.w <= n[TRAIL] or shade >= 4 or n[SHORE]
			var color: Color
			if look.support >= 0 and tile.w == 0 and shade >= 2:
				# A thin second glaze along the sun-facing edges of existing
				# roof tiles. It never turns the entire country into winter.
				color = PIGMENTS[look.support][mini(5, shade + 1)]
			elif rimed and (tile.w < 2 or shade >= 4):
				color = FROST[clampi(shade, 1, 4)]
			elif snow and capped and not (gold and shade <= 2 and tile.w > 0):
				color = FROST[mini(5, shade + int(n[SHORE] >= 2))]
			elif regional and (not gold or tile.w > 1):
				color = PIGMENTS[look.theme][shade]
			elif gold:
				# Brass cornices still peek through a heavy snowpack.
				var shine := int(gold > 1 and shade >= 3) + int(gold == 3 and shade == 1)
				color = BRASS[mini(5, shade + shine)]
			elif leaves:
				color = MOSS[shade]
			else:
				continue
			img.set_pixel(ORIGIN.x + tile.x, ORIGIN.y + tile.y, color)
	_trim(img, look, home, detailed, sides)
	if not home:
		# Leave the full sweep of the town flag free above the tallest finial.
		img.fill_rect(Rect2i(ORIGIN + Vector2i(-8, -36), Vector2i(12, 10)), Color.TRANSPARENT)
		img.fill_rect(Rect2i(ORIGIN + Vector2i(-8, -35), Vector2i(2, 13)), Color.TRANSPARENT)
	return img


func _front(sea, face: Image, home: bool, b: int, sides := 3) -> ImageTexture:
	var img := face
	if b >= 1 and b <= 3:
		img = face.duplicate()
		var obstacle: Image = sea.structures.annex_body(sea, b, not sides).get_image()
		var at: Vector2i = ORIGIN + sea.structures.annex_offset(home, sides)
		var dst := at - Vector2i(obstacle.get_width() / 2, obstacle.get_height())
		var blank := Image.create(obstacle.get_width(), obstacle.get_height(), false, Image.FORMAT_RGBA8)
		img.blit_rect_mask(blank, obstacle, Rect2i(Vector2i.ZERO, obstacle.get_size()), dst)
		if b == 1:
			var radius := 13 if sides else 7
			at.y -= 17 if sides else 9
			for y in range(-radius, radius + 1):
				var half := floori(sqrt((radius + .5) ** 2 - y * y))
				img.fill_rect(Rect2i(at.x - half, at.y + y, 2 * half + 1, 1), Color.TRANSPARENT)
	return ImageTexture.create_from_image(img) if not img.is_invisible() else null


func _beds(look: Dictionary) -> Array:
	var n: PackedInt32Array = look.n
	if not (n[TRAIL] or n[SEED]):
		return []
	var img := Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
	if n[TRAIL]:
		for y in range(-5, 6):
			var half := 14 - roundi(.32 * y * y) + y % 2
			_bar(img, -half, y, 2 * half, 1, Color("9fc3cc86"))
		_stamp(img, -12, -5, [
			".....sssss...sss........",
			"..ssssssssssssssssc.....",
			"sssssccssssssssssccss...",
			".cccssssssccsssscsssssc.",
			"...csssssssssscscsssccc.",
			"..ssssscccssssssscccii..",
			"....cccissssssssssssssc.",
			"..........cccccsssscc...",
			".......c......cii...cc.."
		])
		# Parallel runners follow the bend of the snowbank.
		for x in range(2, 21):
			var y := 3 - roundi(.026 * (x - 16) * (x - 16))
			for dy in [-3, 0]:
				_bar(img, x - 12, y + dy, 1, 1, FROST[2])
		if n[TRAIL] > 1:
			_stamp(img, 3, 2, ["...sssss..", "ssccccssssc", ".iicc...cc."])
	if n[SEED]:
		for j in range(4 + n[SEED]):
			var x := -13 + j * 3
			var y := -5 + j % 3 - n[SEED]
			_stamp(img, x, y, [
				".gg..", "gowg.", ".ogg.", "y.a.y", ".amy.", "kamym", "jkkkj"
			])
		_stamp(img, -8, -1, ["..y..yf..yy...y", ".ayfaymmawammam", "mkkmamjkjkkjkkj"])
		_stamp(img, -6, 2, ["..lt...lt...lt.", "rrrrrrrrrrrrrt.", "..tt...tt...tt."])
	var wide := img.get_region(Rect2i(ORIGIN - Vector2i(15, 9), Vector2i(30, 16)))
	img.fill(Color.TRANSPARENT)
	if n[TRAIL]:
		_stamp(img, -9, -3, [
			"...ccsssss..cc....", ".csccsssssccsss...", "csssssssccsscssssc",
			"..iccscssssscccci.", ".....iccccci...cc.", "....c..i..c......."
		])
	if n[SEED]:
		_stamp(img, -7, -4, [
			"...g....fw....", "..gwoya.gp..g.", ".ymafyamayygw.", "yammmkamyyamma",
			"mkmkmmkkkamkmk", ".jjjkjj.jkjkj."
		])
	var low := img.get_region(Rect2i(ORIGIN - Vector2i(9, 4), Vector2i(18, 8)))
	return [ImageTexture.create_from_image(low), ImageTexture.create_from_image(wide)]


func _ice(img: Image, x: int, base: int, h: int, width: int, lean: int) -> void:
	# One long sunlit face and a shorter blue facet broken by a diagonal seam.
	for j in h:
		var t := float(j) / h
		var mid := x + roundi(lean * (1. - t))
		var r := floori(width * t)
		var y := base - h + j
		_bar(img, mid - r - 1, y, 2 * r + 3, 1, FROST[0])
		_bar(img, mid - r, y, r + 1, 1, FROST[4] if j < h * .64 else FROST[3])
		if r:
			_bar(img, mid + 1, y, r, 1, FROST[1] if j > h * .45 else FROST[2])
			_bar(img, mid + r, y, 1, 1, FROST[2])
		_bar(img, mid - r, y, 1, 1, FROST[5])


func _bough(img: Image, x: int, y: int, look: Dictionary) -> void:
	_stamp(img, x, y, [
		".....yyaaa.....", "...ayaaayamm...", "..yyamammamkk..",
		"ayamammmkmmaam.", "yammmkkmyammakj", "amkamammamkmkkj",
		"mmmmmkmkkmkkjj.", ".kjkkjkkkjjk...", "...j..jj..j...."
	])
	if look.n[SEED]:
		_stamp(img, x + 2, y + 1, ["...wg...f", ".pf.o..gp", ".g...p..."])
	if look.winter:
		_stamp(img, x + 1, y, ["....sssss..", "..sscccccs.", ".sc..c...cc"])
	if look.grove:
		_stamp(img, x + 8, y + 7, ["j", "t", "g", "w", "o"])


func _arbor(img: Image, look: Dictionary, home: bool, detailed: bool) -> void:
	var n: PackedInt32Array = look.n
	var old: int = look.grove
	var x := (-24 if home else -16) if detailed else (-17 if home else -10)
	var y := (-33 if home else -22) - maxi(n[THICKET], n[POST]) * 2 - old
	if n[THICKET]:
		# A bent trunk with a heavy west limb and trailing tendrils.
		for h in range(6, -y):
			var dx := x + roundi(sin(h * .4) * 1.5)
			_bar(img, dx - 3, -h, 7, 1, MOSS[0])
			_bar(img, dx - 2, -h, 3, 1, PALETTE.t)
			_bar(img, dx - 2, -h, 1, 1, PALETTE.r)
		for j in 10:
			_bar(img, x - j, y + 13 - j, 4, 2, PALETTE.t)
			_bar(img, x - j, y + 13 - j, 2, 1, PALETTE.r)
		_bough(img, x - 13, y, look)
		_bough(img, x - 6, y - 4, look)
		if n[THICKET] > 1 or old:
			_bough(img, x - 2, y + 1, look)
		for j in n[THICKET] + 1:
			_bar(img, x - 11 + j * 2, y + 6, 1, 3 + (j * 5) % 7, MOSS[1])
	if old:
		_bough(img, x + 4, y - 8, look)
		_bough(img, x - 6, y - 10, look)
		_bough(img, x - 15, y - 6, look)
	if n[POST]:
		# A high dovecote with its own copper weather vane.
		var post := x - 4 if n[THICKET] else x
		var top := y - 1 if n[THICKET] else y - 5
		if not n[THICKET]:
			_bar(img, post - 2, y, 5, -y, PALETTE.t)
			_bar(img, post - 1, y, 1, -y, PALETTE.l)
			_bough(img, post - 10, y + 5, look)
			if n[POST] > 1:
				_bough(img, post - 4, y + 2, look)
		_stamp(img, post - 6, top, [
			"......g......", ".....#t......", "....#HgC#....",
			"...#HHCCC#...", "..#HwCCCDD#..", ".#HCCCgCCDD#.",
			"##ttttttttt##", "..#ltllrlr#..", "..#l##lr#r#..",
			"..#l##lr#r#..", ".#llllrrrrt#.", "..#r#ttt#r#.."
		], look.paint)
		_stamp(img, post - 9, top + 2, ["...ssg", "s.sc#.", ".scc..", "..o..."])


func _belfry(img: Image, look: Dictionary, x: int, y: int) -> void:
	# Open timbers above a stone plinth. A taller belfry exposes extra bays.
	_bar(img, x - 6, y + 19, 13, -y - 20, PALETTE["#"])
	for j in range(y + 19, -7, 7):
		_stamp(img, x - 5, j, [
			"lrtttlrtttr", "lrgrrlrrrtb", "lr#ttlrr#tb", "lr##llr##tb",
			"lr#r#lrr#tb", "lrrttlrtrtb", "trrrrtttttt"
		])
	_stamp(img, x - 6, -7, [
		"#lllllrrrrrt#", "#ltttltttrrt#", "#lrgrrt##trt#", "#rlrrrt##tbt#",
		"#llrlrr##tbt#", "#ttttttttttt#", ".###########."
	])
	_stamp(img, x - 8, y, [
		"........g........", ".......gwb.......", "........b........",
		".......#g#.......", "......#HwC#......", ".....#HHCCD#.....",
		"....#HHCggCD#....", "...#HHgCCCCDD#...", ".##HggCCCCCDDD##.",
		"#llggggggggoooob#", ".##ttttttttttt##.", "..#l#...b...#r#..",
		"..#r#..ggo..#t#..", "..#l#.gwgob.#r#..", "..#l#.gwgob.#r#..",
		"..#r#gggggoo#t#..", "..#l#oooobbb#r#..", "..#r#...o...#t#..",
		".#lllllrrrrrrrt#.", "..#ttttttttttt#.."
	], look.paint)
	if look.assembly:
		_stamp(img, x - 9, y + 1, [
			"b.....#wgggo#.....b", "og...#wggoooo#...go", ".ggggggggggooooooo.",
			"..bbbbbbboobbbbbb..", "......#HHCCD#......"
		], look.paint)
	if look.winter:
		_stamp(img, x - 7, y + 7, ["...ss.....cc...", "ssscc......sscc"])


# A first card brings the workshop. A completed set changes the other
# side of the skyline as well, clear of the flag and the front gate.
func _hall(img: Image, look: Dictionary, home: bool) -> void:
	if look.level <= 0 or look.theme < 3:
		return
	var x := 24 if home else 15
	var y: int = (-40 if home else -31) - mini(3, look.era / 2) - look.level
	match look.theme:
		3:
			# Square sails and shrouds, kept distinct from the match beacon.
			_bar(img, x - 1, y + 16, 3, -y - 16, PALETTE.t)
			_stamp(img, x - 8, y - 1, [
				"........l........", "........lgCCCCCH.", "........lHHCCD...",
				"........lDDD.....", "..#lllllglllll#..", "...isssslsccci...",
				"..issssslscccii..", "..issssclccccii..", ".isssscclccciiii.",
				".iicccciliiiiii..", "#ttlllllgllllltt#", "..issssslscccci..",
				".isssssslsccccii.", ".issssscliccccii.", "iisssscclcccciiii",
				"iicccciiliiiiiiii", "...i...#l#...i...", "....i..#l#..i....",
				".....i.#l#.i.....", "..#rrlllllllrr#..", "...tobbbbbbbot..."
			], look.paint)
		4:
			# A roofed trading gallery, hung with twin red lanterns.
			_bar(img, x - 6, y + 12, 13, -y - 15, PALETTE.t)
			for j in [-5, 0, 5]:
				_bar(img, x + j, y + 12, 1, -y - 15, PALETTE.l)
			_stamp(img, x - 8, y, [
				"........g........", "......#gwo#......", ".....#ogooo#.....",
				"....#gggoooo#....", "...#gpprrorro#...", "..#gprrbrbrbro#..",
				".#ggggggggggoo#..", "#llltlllttltlllt#", "..#..lgggl...#...",
				".gpg.lfffl..gpg..", ".pop.lgogl..pop..", "..r..lgggl...r...",
				".llllloooooollll.", "..ttttttttttttt.."
			])
		5:
			# The violet stone floats above an open pair of brass arms.
			_bar(img, x - 3, y + 17, 7, -y - 18, PALETTE.v)
			_bar(img, x - 2, y + 17, 2, -y - 18, PALETTE.u)
			_stamp(img, x - 8, y - 2, [
				"........s........", ".......sxc.......", "......sxuuv......",
				".....sxxuuuv.....", "....sxxuuuuvv....", ".....xxuuuvv.....",
				"......cuuvv......", "..g....cuu....g..", ".g......i......o.",
				".g.............o.", "..g...........o..", "..go.........oo..",
				"...go...c...ob...", "....og.csc.gob...", ".....ggcicgo.....",
				".....#loool#.....", "....gllgggllo....", "....#ttttttt#...."
			])
		6:
			# A clock loft, with its hands visible inside the toothed rim.
			_bar(img, x - 4, y + 13, 9, -y - 14, PALETTE.t)
			_bar(img, x - 3, y + 13, 4, -y - 14, PALETTE.r)
			_stamp(img, x - 8, y, [
				".......lll.......", "...ll..lrr..ll...", "..llrllgggllrrl..",
				"..rllgggoggglrr..", "...lgfffffffgl...", "..lgfftfffffogl..",
				".llgffftffffogl..", "llogffffttttggoll", "rrlgfffftfffoglrr",
				"..lgfffffffoggl..", "..rllgffffogllr..", "...olggggggglo...",
				"..ollrllllllrlo..", "..orr..rrr..rro..", ".......ttt......."
			])
		7:
			# A felt pavilion with a woven border and wind-blown streamers.
			_bar(img, x, y, 1, 17, PALETTE.t)
			_bar(img, x - 7, y + 16, 15, -y - 17, PALETTE.r)
			_stamp(img, x - 9, y - 1, [
				".........g.........", ".........lgpppppp..", ".........looorr....",
				".........lgfff.....", ".........l.........", ".......#trt#.......",
				".....#lflllrt#.....", "...#ffgffllolrt#...", "..#fffglfffolllrt..",
				".#fffglllflollllrt.", "#grrrrggrrrgggrrrr#", "#ggllggllggllggllg#",
				".lwwwwwwfffffffllr.", ".liiiicciicciiiitr.", ".lffllggllggllfltr.",
				".lfrrrggllgglrrltr.", ".ltrttttttttttttrr."
			])
			if look.level > 1:
				_tent(img, look, x + 4, 3)


func _landmark(img: Image, look: Dictionary, home: bool, detailed: bool) -> void:
	var tier: int = look.level
	var lift := mini(4, int(look.era / 2))
	var x := (-22 if home else -14) if detailed else (-17 if home else -11)
	var y := (-30 if home else -21) - lift - tier
	var paint: Dictionary = look.paint
	_hall(img, look, home)
	match look.theme:
		0:
			if not tier:
				match look.hint:
					0:
						_stamp(img, x - 6, y, [
							"......c......", ".....sci.....", "....sscii....",
							"...sscccii...", "..sscccciii..", ".ssccccciiii.",
							"iicciciccicii", ".iicciccici..", "..iiccicii..."
						])
						_bar(img, x - 3, y + 9, 6, 11, PALETTE.i)
					1:
						_stamp(img, x - 5, y, [
							".....s....", "....sci...", "....ici...", "...sscci..",
							"..sscicii.", "..sccicci.", ".sccciicii", "sscccciici", "..iicici.."
						])
						_bar(img, x - 2, y + 9, 4, 9, PALETTE.i)
					2:
						_ice(img, x, y + 17, 22, 4, 3)
						_ice(img, x - 2, y + 17, 15, 3, -4)
		3:
			# Rigging and a lateen sail above the roofs of a maritime town.
			_bar(img, x, y - 7, 2, 6 - y, PALETTE.t)
			_bar(img, x, y - 6, 1, 6 - y, PALETTE.l)
			_stamp(img, x - 8, y - 7, [
				"........gCCCCH", "........gHCC.", "........l", ".......sls",
				"......sclic", ".....sscliic", "....swscliicc", "...swsscliiicc",
				"..swsssclisccic", ".swssscclisccii.", "swwssscclisssccci", "cicccicilccccicci"
			], paint)
			if tier:
				_bar(img, x - 4, y + 7, 10, -y - 9, PALETTE["#"])
				for j in range(y + 7, -6, 5):
					_bar(img, x - 3, j, 8, 4, PALETTE.c if j % 2 else PALETTE.i)
				_stamp(img, x - 5, y + 3, ["glllllllllg", "#t#lwwg#bt#", ".#t#ggg#t#.", "#lllllllll#"])
		4:
			# The counting house keeps its gilded, tiered roof above the market.
			_bar(img, x - 5, y + 6, 12, -y - 8, PALETTE.t)
			for j in range(y + 9, -6, 6):
				_stamp(img, x - 5, j, ["lffrlffrlrrt", "lgbrlgbrlbbt", "lrrrlrrrlrrt", "lllllllllllt"])
			_stamp(img, x - 8, y - 5, [
				"........g........", ".......lwg.......", ".......lgl.......", "......gpppo......",
				".....glpfppo.....", "....glfrpppro....", ".g.gllfrrrrppo.g.", ".ggllfogoggppoog.",
				"#ggggggggggggggg#", ".#ttbbbbbbbbttt#.", "..#lggglggglbt#.."
			])
			if tier:
				_stamp(img, x - 9, y + 6, [".#gppppgoooppprg#.", ".ggffrrrrrrrrrpog.", "wggggggggggggggggw"])
		5:
			# A glass observatory with a suspended crystal and a brass ring.
			_bar(img, x - 3, y + 5, 8, -y - 8, Color("483861"))
			_bar(img, x - 2, y + 5, 2, -y - 8, Color("aa84c6"))
			_stamp(img, x - 7, y - 5, [
				".......w.......", "......wsc......", ".....wscci.....", "......cci......",
				".......i.......", "...............", "....#gggggo....", "..#gHCCCCCDo#..",
				".#gHHHHCCCCDo#.", ".gHHHHCCCCCDDo.", "#ggggggggggggg#", "..ttllwwwlltt.."
			], paint)
			if tier:
				_stamp(img, x - 10, y - 6, [
					"......g..............", "...gg............og..", ".gg...............og.",
					"g...................o", "g..................go", ".gg..............ogg.",
					"...ggg.........ogg...", "......gggggggooo....."
				])
		6:
			# A kiln, chimney caps and narrow warm windows.
			for chimney in range(1 + int(tier > 0) + int(home and tier > 1)):
				var dx := x + chimney * 6
				var dy := y + chimney * 4
				_bar(img, dx - 2, dy, 6, -dy - 2, PALETTE["#"])
				for j in range(dy, -6, 3):
					_bar(img, dx - 1, j, 4, 2, PALETTE.r)
					_bar(img, dx - 1, j, 1, 2, PALETTE.l)
				_stamp(img, dx - 3, dy - 2, ["#lllllg#", ".#bbbt#.", ".#grob#."])
			_stamp(img, x - 6, -13, [
				"....##g##....", "..##ggggg##..", ".#ltrrrroob#.", "#lrbbbbbbobbo",
				"tg#lwwg#gffg#", "tl#rrrb#rrrb#", "tlllllllllllt"
			])
		7:
			# Stacked canvas awnings, a rooftop pennant and a saddle tent.
			_bar(img, x, y, 1, -y, PALETTE.t)
			_stamp(img, x, y, ["gllllggggg", "gHCCCCCH.", "gDDDD....", "g........"], paint)
			if tier:
				_tent(img, look, x - 2, -6)
	if look.era > 0:
		var v := (15 if home else 9) + int(detailed) * 7
		var h: int = (-24 if home else -16) - look.era % 8
		_bar(img, v, h, 1, -h, PALETTE.t)
		_stamp(img, v, h, ["gCCCCH", "gHHCC.", "gDD..."], paint)
		if look.era >= 2:
			_bar(img, v - 3, h + 5, 7, -h - 8, PALETTE["#"])
			for j in range(h + 6, -6, 4):
				_stamp(img, v - 2, j, ["icicb", "igigb", "ccicb"])
			_stamp(img, v - 4, -5, ["#ccccicc#", "#itbblti#", "#itbbcli#", "ttttttttt", "........."])
			_stamp(img, v - 4, h + 3, ["####l####", "#g#lgl#g#", "#llllllg#"])
			match look.era % 8:
				3:
					_stamp(img, v - 4, h - 2, ["....g....", "...sg....", "..swg....", ".sswgc...", "ssswgci..", "lllllllg."])
				4:
					_stamp(img, v - 4, h - 1, ["....g....", "..gccig..", ".gscciiib", "#gllgllg#", "##bbbbb##"])
				5:
					_stamp(img, v - 3, h - 2, ["#ll.#ll", "bro.bro", "lot.lot", "bro.bro", "lot.lot"])
				6:
					_stamp(img, v - 4, h, ["...glg...", ".ggooog..", "gCCCDDDgg", "HHCCDDDDg", "glllllllg"], paint)
				7:
					_stamp(img, v - 4, h - 3, ["....w....", "....g....", "g.giwig.g", ".ggiwigg.", "..ogigo..", "...gog..."])


func _embroidery(img: Image, look: Dictionary, home: bool, detailed: bool, sides: int) -> void:
	var y := -13 if home else -8
	match look.theme:
		0:
			if not look.winter:
				_stamp(img, -6, y, ["sc.c..ss....c", "i.....c.....c"])
		3:
			_stamp(img, -7, y, ["giiicccgccccicg", ".gciiig.giiicg.", "..gggg...gggg.."])
		4:
			_stamp(img, -7, y - 1, ["gffwrrfffrrwffg", "gppwppwppppwppg", "bggrggbgggrggtb"])
			if detailed and look.level:
				_stamp(img, -11, 0, ["..oog..lgggg..olggg..", ".bbbrl#rroob##brrobb.", ".tlllot#llllot#llllot"])
		5:
			_stamp(img, -5, y, ["...csssc...", "..cisssic..", ".cicigicic.", "cic..i..cic"])
		6:
			_stamp(img, -7, y - 1, ["lgggggllggggggl", "t#glg#tt#gllg#t", "t#rrr#tt#rrrp#t"])
		7:
			_stamp(img, -7, y - 1, ["glwllgllwlgllwg", "CCCHCDCCCCHCDDC", ".DD..g.CC..DD.."], look.paint)
			if detailed and sides & 2:
				_tent(img, look, -26 if home else -19, 3)
	if detailed and look.era >= 3:
		_stamp(img, (14 if home else 8) - 1, y + 3, ["glg", "bob", "tlt", "twb", "bbb"])


func _skyline(img: Image, look: Dictionary, home: bool, detailed: bool) -> void:
	var n: PackedInt32Array = look.n
	_landmark(img, look, home, detailed)
	# Each completed family leaves a different approach to the gate.
	if detailed:
		if look.winter:
			_stamp(img, -12, -1, [
				"cccssssccsssssssscccsscc", "cssssssssssssscscssssssc",
				"iccscsscccccsssssscccci.", "..iccccc..icccccc..ccc..",
				"...c..........ccss..c...", "...............cc......."
			])
		if look.grove:
			for x in [-14, 6]:
				_stamp(img, x, 0, ["..wg..y.", ".ygmyfam", "aymmaymk", "mkkjkkkj", ".jj..j.."])
		if look.assembly:
			_stamp(img, -6, 0, ["..tggllggt..", ".tllrrllrrt.", ".gttttttttg.", "tlllrllrllrt", "gttrtttrttog"])
	if n[POST] or n[THICKET]:
		_arbor(img, look, home, detailed)
	if n[DRIFT]:
		var x := 10 if home else 5
		var y := -16 if home else -8
		var height := 17 + n[DRIFT] * 3 + int(home) * 3
		_ice(img, x + 5, y, height - 4, 5, 7)
		_ice(img, x, y, height, 5, 2)
		_ice(img, x - 2, y, height - 7, 4, -3)
		if n[DRIFT] > 1 or look.winter:
			_ice(img, -x - 2, y, height - 2, 5, -4)
	if n[BELL]:
		var x := 15 if home else 9
		var y := (-44 if home else -35) - n[BELL] - int(look.assembly)
		if n[DRIFT]:
			x += 6 if home else 4
		_belfry(img, look, x, y)


func _tent(img: Image, look: Dictionary, x: int, y: int) -> void:
	_stamp(img, x - 10, y - 16, [
		"..........g..........", ".........#b#.........", "........#lgo#........",
		"......##HwgCD##......", "....##HHwwgCCCD##....", "...#HHHwwlgCCCCDD#...",
		".##HHHwwlgrCCCDDDDD#.", "#llggggggggggggoooot#", ".#wHCClHHwHDCCClCD#..",
		"..#lDDlC#tt#DCClD#...", "..#lCCl##rt##DClD#...", "..#lCDl#....#DClD#...",
		".##llllrrrrrrrrrtt##.", "..#ttggttttttggtt#...", "...#grg#....#grg#....",
		"...#rtr#....#rtr#....", "....###......###....."
	], look.paint)
	if look.winter:
		_stamp(img, x - 7, y - 11, ["...ss.....c...", "sssc.......scc"])


func _standard(img: Image, look: Dictionary, x: int, y: int, length: int) -> void:
	_bar(img, x - 2, y + 1, 5, length, PALETTE["#"])
	_bar(img, x - 1, y + 1, 3, length, look.paint.C)
	_bar(img, x - 1, y + 1, 1, length, look.paint.H)
	_stamp(img, x - 3, y, ["gllggog", ".tDDDt.", ".#HgC#.", ".#gwg#.", ".#CgC#."], look.paint)
	_stamp(img, x - 2, y + length, ["#ggo#", ".#o#.", "..b.."])


func _trim(img: Image, look: Dictionary, home: bool, detailed: bool, sides: int) -> void:
	var n: PackedInt32Array = look.n
	_embroidery(img, look, home, detailed, sides)
	var eave := -14 if home else -8
	var side := 15 if home else 10
	if n[SHORE]:
		for sign_x in [-1, 1]:
			var x: int = sign_x * side - 5
			var y := -20 if home else eave - 1
			if home and sign_x == 1:
				y += 1
			if not home and sign_x == -1:
				x += 3
				y -= 5
			_stamp(img, x, y, ["sssccsssc", "iciicccii", ".c..s.i..", "....c...."])
			if n[SHORE] > 1:
				_bar(img, x + 1, y + 2, 1, n[SHORE], FROST[4])
	if look.winter:
		# Deep winter turns the small turret roofs into glass pinnacles.
		_ice(img, -17 if home else -7, -21 if home else -14, (13 if home else 9) + look.winter, 5 if home else 3, 0)
		if home:
			_ice(img, 15, -20, 12 + look.winter, 5, 0)
	if n[GOLD]:
		for tip in [Vector2i(-17, -28), Vector2i(15, -27)] if home else [Vector2i(-7, -21)]:
			if look.winter:
				tip.y -= 4
			_stamp(img, tip.x - 3, tip.y - 4, [
				"...g...", "..gwb..", "...b...", "..#go..", ".#wgob.", "#gggoob"
			])
		if n[GOLD] >= 2 or look.assembly:
			_stamp(img, -6, eave - 1, ["b....gwg....b", "oggggogooooob", ".b..bbgbb..b."])
	if n[THICKET] or n[SEED]:
		var y := eave + 1
		for sign_x in [-1, 1]:
			var x: int = sign_x * (side - 1) - 4
			_stamp(img, x, y, ["..yy.ayma", "aymammmay", "mkmjkmkkj", ".j..jk..."])
			if n[THICKET]:
				_stamp(img, x, y + 3, ["..m.k....", "..j.am...", "....k....", "....ma..."])
			if n[SEED]:
				_stamp(img, x, y - 1, [".fw..g..w", ".gp..wp.p", ".....o..."])
		if n[SEED] and not look.assembly:
			_stamp(img, -6, eave - 3, [
				"..a..gfy.y...", ".yawgpgagfya.", "yammaymaymmay", "mkjkkjjkjmmkj"
			])
	if n[BELL]:
		_standard(img, look, -6 if home else -4, eave + 1, (5 if home else 3) + n[BELL])
		if n[BELL] > 1 or look.assembly:
			_standard(img, look, 5 if home else 4, eave + 1, (5 if home else 3) + n[BELL])
	if not detailed:
		if n[WAGON]:
			_tent(img, look, -21 if home else -14, 2)
		return
	if n[WAGON]:
		if sides & 2:
			_tent(img, look, -29 if home else -20, 1)
		if n[WAGON] > 1 and sides & 1:
			_tent(img, look, 24 if home else 17, 4)
		if n[WAGON] > 2 or look.assembly or not n[SEED]:
			_stamp(img, -6, eave - 2, [
				"....gwwwg....", "..#HHCwgCD#..", "#HHCClwgCCCD#",
				"gllllgggggoob", ".gwg..w..gog."
			], look.paint)
	elif n[DRIFT]:
		_ice(img, -25 if home else -19, 2, 9 + n[DRIFT], 3, -3)
		_ice(img, -22 if home else -16, 2, 6, 2, 1)


func _breeze(sea, look: Dictionary, i: int, p: Vector2, home: bool) -> void:
	var n: PackedInt32Array = look.n
	var icy: bool = look.winter > 0
	var petals := n[SEED] + int(look.grove)
	if not (icy or petals):
		return
	# Magic motes rise from the ice, while local snow falls from the sky.
	var span := (53 if home else 37) if icy else (34 if home else 23)
	var height := (34 if home else 25) if icy else (43 if home else 29)
	var t: float = sea.clock
	var motes := (9 if sea.detail >= 1.4 else 5) if icy else mini(7, 2 + petals)
	for j in motes:
		var phase := fposmod(t * (.10 + .011 * (j % 3)) + i * .173 + j * .367, 1.)
		var x := sin(j * 4.4 + i) * span + sin(phase * 8. + j) * 3. + 5. * phase
		var y := float((j * 23 + i) % 29 - 4) - phase * height if icy else (phase - 1.) * height
		var q := p + Vector2(x, y)
		if absf(x) < 8. or (icy and sea._water(Vector2i(q))):
			continue
		var c: Color = Color("aceaff") if icy else PALETTE.f
		c.a = .79 * smoothstep(0., .25, phase) * (1. - smoothstep(.69, 1., phase))
		sea.draw_rect(Rect2(q.round(), Vector2.ONE), c)
		if icy and j % 2 == 0:
			sea.draw_rect(Rect2(q.round() + Vector2.DOWN, Vector2.ONE), Color(FROST[2], c.a * .7))
