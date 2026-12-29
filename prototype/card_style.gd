extends RefCounted
## Two layers around Sea.building(). All coordinates are in native map pixels.
## A country shares its painted layers across settlements, even in a large match.

enum { TRAIL, SHORE, DRIFT, SEED, POST, THICKET, BELL, WAGON, GOLD }
const ORIGIN := Vector2i(46, 54)
const SIZE := Vector2i(92, 74)
const HOUSES := [Vector2i(-23, -6), Vector2i(24, -5), Vector2i(-17, 4), Vector2i(17, 5)]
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
const PALETTE := {
	"#": Color("1b2b31"), "t": Color("523831"), "r": Color("99613a"), "l": Color("deb173"),
	"b": BRASS[0], "o": BRASS[2], "g": BRASS[4], "w": BRASS[5],
	"i": FROST[1], "c": FROST[3], "s": FROST[5],
	"j": MOSS[0], "k": MOSS[1], "m": MOSS[2], "a": MOSS[3], "y": MOSS[4],
	"p": Color("db795a"), "f": Color("ffd69e")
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
	var frame := _frame(sea, look, home)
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
	var frame := _frame(sea, look, home)
	var b: int = sea.model.s.build[i] if sea.detail >= .62 else 0
	var order = sea.model.job_at(i)
	if order and order.kind == sea.Game.BUILD and sea.detail >= .62:
		b = order.opt
	if not frame.front.has(b):
		frame.front[b] = _front(sea, frame.face, home, b)
	if frame.front[b]:
		sea.draw_texture(frame.front[b], p.round() - Vector2(ORIGIN))
	if sea.app.options.life and (sea.detail >= 1.4 or (look.winter and sea.detail >= .82)):
		_breeze(sea, look, i, p, home)


func look_for(sea, f: int) -> Dictionary:
	var cards = sea.model.s.f[f].cards
	var cached = _countries.get(f)
	if cached and cached.cards == cards:
		return cached
	# These are stages of the artwork only. Never iterate once per card copy.
	var n := PackedInt32Array()
	for k in 9:
		n.append(clampi(cards[k], 0, 3))
	if cached and n == cached.n:
		cached.cards = cards.duplicate()
		return cached
	var ink: Color = sea.INKS[f]
	var paint := PALETTE.duplicate()
	paint.merge({"D": ink.darkened(.62), "C": ink.darkened(.19), "H": ink.lerp(BRASS[5], .3)})
	var look := {
		"cards": cards.duplicate(), "n": n, "paint": paint, "frames": {},
		"active": n.count(0) != 9,
		"winter": mini(3, sea.model.family(f, 0)),
		"grove": mini(3, sea.model.family(f, 1)),
		"assembly": mini(3, sea.model.family(f, 2))
	}
	# A first card tints the inner yard. Complete sets spread along the
	# neighbourhoods. The artwork saturates without limiting card gameplay.
	var frost := _cover(n, TRAIL, look.winter)
	var leaves := _cover(n, SEED, look.grove)
	var brass := _cover(n, BELL, look.assembly)
	look.radius = 41. + 54. * maxf(frost, maxf(leaves, brass))
	look.climate = Color(frost, leaves, brass, (f + 1.) / 16.)
	look.sets = int(look.winter > 0) + 2 * int(look.grove > 0) + 4 * int(look.assembly > 0)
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
	for x in img.get_width():
		var depth := 0
		for y in range(roundi(img.get_height() * .6)):
			var color := img.get_pixel(x, y)
			if color.a == 0. or color.v < .26:
				continue
			var step := clampi(roundi((color.v - .29) * 7.), 0, 5)
			var palette := MOSS if sets & 2 else BRASS
			if sets & 4 and (depth >= 3 or x % 5 == 1):
				palette = BRASS
			if sets & 1 and (depth < 2 or sets == 1 or step > 3):
				palette = FROST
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


func _frame(sea, look: Dictionary, home: bool) -> Dictionary:
	var detailed: bool = sea.detail >= .62
	var key := int(home) * 2 + int(detailed)
	if not look.frames.has(key):
		var surface := Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
		_skyline(surface, look, home, detailed)
		var back := ImageTexture.create_from_image(surface) if not surface.is_invisible() else null
		look.frames[key] = {"back": back, "face": _facade(sea, look, home, detailed), "front": {}}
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


func _roofs(sea, home: bool, detailed: bool) -> Array:
	# Sample the six original shingle shades once, in the same occlusion order
	# as Sea.building. A window or chimney in front always cuts out the tile.
	var key := int(home) * 2 + int(detailed)
	if _tiles.has(key):
		return _tiles[key]
	var img := Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
	if detailed:
		for foot in HOUSES if home else [Vector2i(-12, 2)]:
			_place(img, _source(sea, "house0"), foot)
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


func _facade(sea, look: Dictionary, home: bool, detailed: bool) -> Image:
	var img := Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
	var n: PackedInt32Array = look.n
	var snow := n[TRAIL] + n[SHORE]
	var leaves := n[THICKET]
	var gold := n[GOLD]
	if snow or leaves or gold:
		for tile: Vector4i in _roofs(sea, home, detailed):
			var shade := tile.z
			var capped: bool = tile.w <= n[TRAIL] or shade >= 4 or n[SHORE]
			var color: Color
			if snow and capped and not (gold and shade <= 2 and tile.w > 0):
				color = FROST[mini(5, shade + int(n[SHORE] >= 2))]
			elif gold:
				# Brass cornices still peek through a heavy snowpack.
				var shine := int(gold > 1 and shade >= 3) + int(gold == 3 and shade == 1)
				color = BRASS[mini(5, shade + shine)]
			elif leaves:
				color = MOSS[shade]
			else:
				continue
			img.set_pixel(ORIGIN.x + tile.x, ORIGIN.y + tile.y, color)
	_trim(img, look, home, detailed)
	if not home:
		# Leave the full sweep of the town flag free above the tallest finial.
		img.fill_rect(Rect2i(ORIGIN + Vector2i(-8, -36), Vector2i(12, 10)), Color.TRANSPARENT)
		img.fill_rect(Rect2i(ORIGIN + Vector2i(-8, -35), Vector2i(2, 13)), Color.TRANSPARENT)
	return img


func _front(sea, face: Image, home: bool, b: int) -> ImageTexture:
	var img := face
	if b:
		img = face.duplicate()
		var obstacle := _source(sea, ["", "mill", "store", "tower"][b])
		var at := ORIGIN + Vector2i(31 if home else 17, 2)
		var dst := at - Vector2i(obstacle.get_width() / 2, obstacle.get_height())
		var blank := Image.create(obstacle.get_width(), obstacle.get_height(), false, Image.FORMAT_RGBA8)
		img.blit_rect_mask(blank, obstacle, Rect2i(Vector2i.ZERO, obstacle.get_size()), dst)
		if b == 1:
			# Rotating blades must remain in front at every angle.
			for y in range(-12, 13):
				var half := ceili(sqrt(144 - y * y))
				img.fill_rect(Rect2i(at.x - half, at.y - 17 + y, 2 * half + 1, 1), Color.TRANSPARENT)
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


func _skyline(img: Image, look: Dictionary, home: bool, detailed: bool) -> void:
	var n: PackedInt32Array = look.n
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


func _trim(img: Image, look: Dictionary, home: bool, detailed: bool) -> void:
	var n: PackedInt32Array = look.n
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
		_tent(img, look, -29 if home else -20, 1)
		if n[WAGON] > 1:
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
	var snow := n[TRAIL] + n[SHORE]
	var petals := n[SEED] + int(look.grove)
	if not (snow or petals):
		return
	var span := (61 if home else 48) if look.winter else (34 if home else 23)
	var height := (60 if home else 49) if look.winter else (43 if home else 29)
	var t: float = sea.clock
	var flakes := (12 if sea.detail >= 1.4 else 7) if look.winter else mini(7, 2 + snow + petals)
	for j in flakes:
		var phase := fposmod(t * (.10 + .011 * (j % 3)) + i * .173 + j * .367, 1.)
		var x := sin(j * 4.4 + i) * span + sin(phase * 8. + j) * 3. + 5. * phase
		var floor_y := float((j * 23 + i) % 61 - 11) if look.winter else 0.
		var q := p + Vector2(x, floor_y + (phase - 1.) * height)
		if absf(x) < 8. or (look.winter and sea._water(Vector2i(q))):
			continue
		var c: Color = FROST[5] if snow and (not petals or j % 2) else PALETTE.f
		c.a = .78 * smoothstep(0., .19, phase) * (1. - smoothstep(.69, 1., phase))
		sea.draw_rect(Rect2(q.round(), Vector2.ONE), c)
