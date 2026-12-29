extends RefCounted
## Free-standing works, drawn in Sea's world transform. Only icon() uses UI units.
const MILL := 1
const STORE := 2
const FORT := 3
const YARD := 4
const INK := Color("202b2e")
const VACANT := Color("9cb0a9")
const FLAGS := [
	Vector2.ZERO, Vector2(0, -26), Vector2(-5, -17), Vector2(-11, -22), Vector2(-9, -19)
]
const MOORINGS := [
	Vector2(6, 14),
	Vector2(13, 12),
	Vector2(15, 6),
	Vector2(15, -5),
	Vector2(-6, 16),
	Vector2(-11, 13),
	Vector2(1, 17),
	Vector2(13, -12)
]

# Stone from the town walls, oak, terracotta and weathered copper.
const PALETTE := {
	"#": INK,
	"0": Color("394548"),
	"1": Color("536060"),
	"2": Color("7e8275"),
	"3": Color("aca78e"),
	"4": Color("d7c9a3"),
	"5": Color("fbe8b9"),
	"d": Color("382f2a"),
	"b": Color("604435"),
	"o": Color("8f6040"),
	"t": Color("b88753"),
	"h": Color("e4b86f"),
	"p": Color("ffe5af"),
	"r": Color("a84429"),
	"R": Color("d15b2b"),
	"O": Color("ea803b"),
	"g": Color("26515a"),
	"c": Color("367374"),
	"a": Color("53958b"),
	"j": Color("99c8a9"),
	"Y": Color("fff494")
}
const GATEHOUSE := [
	"###.###.###...........###.###.###",
	"#5#.#5#.#3#...........#5#.#5#.#3#",
	"#4###4###2#...........#4###3###2#",
	"#443443321#...........#443434321#",
	"#211211210#...........#211211210#",
	".#0#0#0#0#.............#0#0#0#0#.",
	".#3333321#.###.###.###.#3333321#.",
	".#4#34#31#.#5#.#5#.#4#.#4#43#31#.",
	".#4Y33#21#.#4###3###3#.#3#34Y31#.",
	".#3#34#31##44344333432##4#33#21#.",
	".#4433321#0121121211210#3344321#.",
	".#3434321#233#######322#4433321#.",
	".#4333321#34#5454543#32#3434321#.",
	".#4334321#3#54#####43#2#4333321#.",
	"##4333321##43##btb##32##4433321##",
	"#4#3232320#4##to#to##2#4#3323320#",
	"#4#4333210#3##bb#bb##2#4#4333210#",
	"#3#3343210#4##ot#to##2#3#3343210#",
	"#211121110#3##bo#ob##2#211211110#",
	"#000111000#1##tt#tY##0#000111000#",
	"##############211110#############",
	"............#1333321#............",
	".............#######............."
]

# A copper-roofed keep rises behind the existing curtain wall during the upgrade.
const KEEP := [
	".......#.......",
	"......#p#......",
	"......#O#......",
	".....#hRr#.....",
	"....#hoRrr#....",
	"...#hORRrrr#...",
	"..#hORrRrrrd#..",
	".#hORRRrrrdrd#.",
	"#ttttoooobbbbb#",
	"###############",
	".#55444443322#.",
	".#4##44##33#2#.",
	".#4#Y43#Y32#2#.",
	".#4##33##32#2#.",
	".#54444433222#.",
	".#43333322211#.",
	".#43#3322#221#.",
	".#33#3222#211#.",
	".#33332221111#.",
	".#############."
]

const SHIPWRIGHT := [
	"..........................###",
	".......................###hp#",
	"....................###hhtb##",
	".................###hhtob##t#",
	".....###.........#hhtob##o###",
	"....#hpj#........#tto##o#..b",
	"...#hcgg##########bh##t#...b",
	"...#t##t#jjaaaccg###t#b#...b",
	"..#h#bt#t#ajaggggg#t#hb#...b",
	"..#t#Yb#b#cagaaggg###tb#..###",
	".#h#bdbb#t#ggccggd##hto#..#h#",
	".#t#hbbt#b#accgggd#bhto#...#",
	"#p#tbbobd#t#gggggd#thto#..##",
	"#bbbbbbbbbb#####bb#thto#..#t#",
	".#ho#oo#oh#phtphhd#ohto#...#",
	".#to####ot#dttoobd#t#tb#.....##",
	".#to#bd#ot#b#Y#bbd#ohho#..#.#h#",
	".#to#bd#ot####..#..#..#..#t##o#",
	".#to#bd#ot#ht###t##t##t##htto#",
	"##bd##o#db##phtthtthtthttoob#",
	"#hthhhhhhttt#obbbbttobbbbbd#hh#",
	"#bobbbbbbbobd##############bob#",
	".#bd#.##.#db#.##t#....#t##.#b#",
	".#dd#....#dd#..###....###..#d#"
]

# The village mill has fixed sails. Its moving version needs a clear facade.
const MILL_BODY := [
	"........#",
	".......#h#",
	"......#hrR#",
	"......#OrR#",
	".....#OrRrb#",
	"....#hORRrbb#",
	"...#hOrORbrdb#",
	"..#hOrRORrbbdb#",
	"..#rROROOrrrdb#",
	".#rrrrrRrrbbbbb#",
	".################",
	"..dbbbbttbbbbbd",
	"..#pppphh#hbb3#",
	"..#pppphhYhbo3#",
	"..#pphpph#hbo3#",
	".#pppphhhphboo3#",
	"#httttttttttttob#",
	"#ddddddddddddddd#",
	".#bbbbbbbbbbbob#",
	".#ppphh#h#hhbo3#",
	".#pthh#####hbo3#",
	"#4pph4#obo#4bb3##",
	"#4pph4#tbo#4bb31#",
	"#4phh4#obY#4bb31#",
	"######2ooo2######",
	"#000002222200000#",
	"#################"
]

const ROTOR_STEPS := 24
var _buildings: Array[Texture2D] = []
var _rotors: Array[Texture2D] = []
var _pennants: Array[Texture2D] = []
var _planks: Array[Texture2D] = []
var _post: Texture2D
var _skiff: Texture2D
var _mill_body: Texture2D
var _keep: Texture2D


func _pixels(rows: Array) -> Image:
	var width := 0
	for row in rows:
		width = maxi(width, row.length())
	var image := Image.create(width, rows.size(), false, Image.FORMAT_RGBA8)
	for y in rows.size():
		for x in rows[y].length():
			var key: String = rows[y][x]
			if key != ".":
				image.set_pixel(x, y, PALETTE[key])
	return image


func _prepare(sea) -> void:
	if not _buildings.is_empty():
		return
	_buildings = [
		null,
		sea.sprites.mill,
		sea.sprites.store,
		ImageTexture.create_from_image(_pixels(GATEHOUSE)),
		ImageTexture.create_from_image(_pixels(SHIPWRIGHT))
	]
	_keep = ImageTexture.create_from_image(_pixels(KEEP))
	_post = ImageTexture.create_from_image(_pixels(["###", "#p#", "#o#", "#b#", "#d#"]))
	_skiff = ImageTexture.create_from_image(
		_pixels(["..#######..", "##ttbttbt##", "#phhhthhhp#", ".#tooboot#.", "..#######.."])
	)
	var board := _pixels(["hhhhhtth", "totoottt", "bbbbdbbb"])
	_planks.append(ImageTexture.create_from_image(board))
	board.rotate_90(CLOCKWISE)
	_planks.append(ImageTexture.create_from_image(board))
	# A smaller standard than the town flag. Modulate a common cloth by team colour.
	for bend in [-1, 0, 1]:
		var cloth := Image.create(8, 9, false, Image.FORMAT_RGBA8)
		for x in 8:
			var y: int = 2 + (bend if x >= 5 else 0)
			var height := 5 - maxi(0, x - 3)
			var light := .76 if x == 0 or x == 4 else .88 if x > 4 else 1.
			cloth.fill_rect(Rect2i(x, y - 1, 1, height + 2), Color("364048"))
			cloth.fill_rect(Rect2i(x, y, 1, height), Color(light, light, light))
			cloth.set_pixel(x, y + height - 1, Color("aca592"))
		_pennants.append(ImageTexture.create_from_image(cloth))


# Rasterize one quarter turn, once. No rotating canvases, filtering or subpixel jitter.
func _prepare_mill() -> void:
	_mill_body = ImageTexture.create_from_image(_pixels(MILL_BODY))
	for i in ROTOR_STEPS:
		var image := Image.create(27, 27, false, Image.FORMAT_RGBA8)
		var axis := Vector2.from_angle(i * PI * .5 / ROTOR_STEPS)
		for y in range(-13, 14):
			for x in range(-13, 14):
				var pixel := Vector2(x, y)
				var along := roundi(axis.dot(pixel))
				var across := roundi(axis.cross(pixel))
				if absi(across) > absi(along):
					var swap := along
					along = across
					across = -swap
				across *= signi(along)
				along = absi(along)
				var c := Color.TRANSPARENT
				if absi(x) <= 1 and absi(y) <= 1:
					c = PALETTE.h if x == 0 and y == 0 else INK
				elif across == 0 and along <= 13:
					c = INK
				elif along >= 4 and along <= 12 and across > 0 and across <= 3:
					c = PALETTE.d if across == 3 else PALETTE.p if across == 1 else PALETTE.h
					if along == 4 or along == 12:
						c = PALETTE.b
				if c.a > 0:
					image.set_pixel(x + 13, y + 13, c)
		_rotors.append(ImageTexture.create_from_image(image))


func paint(sea) -> void:
	if sea.overview:
		return
	var works: Array = sea.model.s.get("works", [])
	if works.is_empty():
		return
	_prepare(sea)
	var now: float = sea.app.now()
	var window: Rect2 = sea.visible_world
	for work in works:
		if not window.has_point(work.pos):
			continue
		var progress := 1. - clampf((work.end - now) / maxf(1., work.end - work.start), 0., 1.)
		var tower := 0.
		if work.kind == FORT and work.get("upgrade_end", 0) > 0:
			var duration: float = sea.model.Works.UPGRADE_TIME
			tower = clampf(1. - (work.upgrade_end - now) / duration, 0., 1.)
		_draw_work(sea, work.kind, work.pos.round(), work.f, work.launch, now, progress, tower)


func fort_area(
	sea, pos: Vector2, radius: float, towns: PackedInt32Array, supplied: bool, ready: bool,
	extension := 0.
) -> void:
	if not sea.visible_world.grow(maxf(radius, extension)).has_point(pos):
		return
	# Keep the terrain visible inside the ring. Stroke width tracks the screen,
	# so zooming into a town does not turn the perimeter into a wide solid band.
	var scale := clampf(sea.get_viewport_transform().get_scale().x, .64, 1.)
	var unit := 1. / maxf(.5, sea.factor * scale)
	var tint := Color("a5ddbf") if ready else Color("f0d08d") if supplied else Color("b8bcb6")
	sea.draw_circle(pos, radius, Color(tint, .11 if supplied else .045))
	sea.draw_arc(pos, radius, 0., TAU, 128, Color(INK, .42), unit * 4., true)
	sea.draw_arc(pos, radius, 0., TAU, 128, Color(tint, .86), unit * 1.8, true)
	if extension > radius:
		var marks := PackedVector2Array()
		for n in 64:
			marks.append(pos + Vector2.from_angle(TAU * n / 64.) * extension)
			marks.append(pos + Vector2.from_angle(TAU * (n + .55) / 64.) * extension)
		sea.draw_multiline(marks, Color("e7c785cc"), 2. * unit, true)
	var icon: Texture2D = sea.app.icons["guard"]
	var span := clampf(21. * unit, 9., 23.)
	for i in towns:
		var town: Vector2 = sea.model.positions[i]
		if not sea.visible_world.has_point(town):
			continue
		var badge := (town + Vector2(16., 3.)).round()
		sea.draw_arc(town, 19., .62, PI - .62, 24, Color(tint, .9), unit * 2.5, true)
		sea.draw_circle(badge, span * .63, INK, true, -1., true)
		sea.draw_circle(badge, span * .63, tint, false, unit * 1.5, true)
		var size := icon.get_size() * span / maxf(icon.get_width(), icon.get_height())
		sea.draw_texture_rect(icon, Rect2((badge - size * .5).round(), size.round()), false)


func preview(sea, kind: int, pos: Vector2, f: int, valid: bool, launch: Vector2) -> void:
	if kind < MILL or kind > YARD or not pos.is_finite() or sea.overview:
		return
	_prepare(sea)
	var p := pos.round()
	var ok := valid and f >= 0
	var tone := Color("b9edb0") if ok else Color("ff8875")
	var tint := Color("bcffdcad") if ok else Color("ff988585")
	var side := -1 if kind == YARD and launch.round().x < p.x else 1
	if kind == YARD and launch.is_finite() and pos.distance_squared_to(launch) >= 1.:
		_dock(sea, p, launch.round(), side, 0., 1., tint, true)
	_stamp(sea, _buildings[kind], p, tint, side, 1.)
	# Construction draws the exclusion circle. Keep only a small sign at its centre.
	if ok:
		var tick := PackedVector2Array([p - Vector2(3, 0), p + Vector2(-1, 2), p + Vector2(3, -2)])
		sea.draw_polyline(tick, INK, 3.5)
		sea.draw_polyline(tick, tone, 1.5)
	else:
		for color in [INK, tone]:
			for dx in [-3, 3]:
				var d := Vector2(dx, 3)
				sea.line(p - d, p + d, color, 3. if color == INK else 1.5)


func icon(app, kind: int, center: Vector2, size: float, level := 1) -> void:
	if size <= 0. or kind < MILL or kind > YARD:
		return
	_prepare(app.sea)
	var tex := _buildings[kind]
	var dims := tex.get_size()
	if kind == FORT and level == 2:
		var scale := size / 34.
		var crown := (_keep.get_size() * scale).round()
		var anchor := center + Vector2(0., 17. * scale)
		var corner := anchor - Vector2(crown.x * .5, 34. * scale)
		app.draw_texture_rect(_keep, Rect2(corner.round(), crown), false)
		dims = (dims * scale).round()
		var base := anchor - Vector2(dims.x * .5, dims.y)
		app.draw_texture_rect(tex, Rect2(base.round(), dims), false)
		return
	if kind == YARD:
		# Leave room for the sail beside the hoist even on the smallest menu.
		var unit := size / 40.
		var top := center - Vector2(20, 14) * unit
		app.draw_texture_rect(tex, Rect2(top.round(), (dims * unit).round()), false)
		var boat: Texture2D = app.sea.sprites.boat
		app.draw_texture_rect(
			boat,
			Rect2((top + Vector2(22, 8) * unit).round(), (boat.get_size() * unit).round()),
			false
		)
		return
	dims = (dims * size / maxf(dims.x, dims.y)).round()
	app.draw_texture_rect(tex, Rect2((center - dims * .5).round(), dims), false)


# Build up complete rows from the sill. Mirroring keeps the crane above the water.
func _stamp(sea, tex: Texture2D, p: Vector2, tint: Color, side: int, fraction: float) -> void:
	var dims := tex.get_size()
	var height := maxf(1., floorf(dims.y * fraction))
	var origin := p - Vector2(floorf(dims.x * .5), height)
	var bounds := Rect2(origin, Vector2(dims.x * side, height))
	if fraction >= 1.:
		sea.draw_texture_rect(tex, bounds, false, tint)
	else:
		var src := Rect2(0., dims.y - height, dims.x, height)
		sea.draw_texture_rect_region(tex, bounds, src, tint)


func _draw_work(
	sea, kind: int, p: Vector2, f: int, launch: Vector2, now: float, progress: float, tower: float
) -> void:
	var side := -1 if kind == YARD and launch.round().x < p.x else 1
	var detailed: bool = sea.detail >= .82
	var tint := Color.WHITE if f >= 0 else VACANT
	var phase := now + p.x * .047 + p.y * .019
	var tex := _buildings[kind]
	if detailed:
		sea.shade(p, floori(tex.get_width() * .46))
	if kind == YARD and launch.is_finite() and p.distance_squared_to(launch) > 1.:
		_dock(sea, p, launch.round(), side, phase, progress, tint, false)
	if progress < 1.:
		_stamp(sea, tex, p, tint, side, .09 + progress * .88)
		var frame := p + Vector2(roundf(progress * 8. - 4.), 1)
		sea.parish.img(sea, "scaff", frame, false, tint)
		if detailed:
			sea.parish.img(sea, "logs", p + Vector2(-10, 3), false, tint)
		if f >= 0 and sea.detail >= 1.1:
			_worker(sea, p, phase)
		return
	if tower > 0.:
		_stamp(sea, _keep, p - Vector2(0, 14), tint, 1, tower)
		if tower < 1. and detailed:
			sea.parish.img(sea, "scaff", p + Vector2(13, -7), false, tint)
	if f >= 0:
		var flag: Vector2 = Vector2(0, -34) if tower >= 1. else FLAGS[kind] * Vector2(side, 1)
		_flag(sea, p + flag, sea.INKS[f], phase)
	if kind == MILL and detailed and f >= 0:
		if _rotors.is_empty():
			_prepare_mill()
		_stamp(sea, _mill_body, p, tint, 1, 1.)
		var frame := floori(phase * 12.) % ROTOR_STEPS
		sea.draw_texture(_rotors[frame], p - Vector2(13, 30))
	else:
		_stamp(sea, tex, p, tint, side, 1.)
	if not detailed or f < 0:
		return
	match kind:
		MILL:
			sea.parish.img(sea, "stack", p + Vector2(-10, 2))
		STORE:
			sea.parish.img(sea, "logs", p + Vector2(-10, 2))
		FORT:
			var cloth: Color = sea.INKS[f]
			sea.draw_rect(Rect2(p + Vector2(9, -14), Vector2(6, 1)), INK)
			sea.draw_rect(Rect2(p + Vector2(10, -13), Vector2(4, 7)), cloth.darkened(.42))
			sea.draw_rect(Rect2(p + Vector2(10, -13), Vector2(3, 5)), cloth)
			sea.draw_rect(Rect2(p + Vector2(11, -12), Vector2(1, 3)), cloth.lightened(.48))
			sea.draw_rect(Rect2(p + Vector2(11, -8), Vector2(1, 1)), cloth)
	if sea.detail >= 1.35:
		_worker(sea, p, phase, kind, launch)


func _flag(sea, p: Vector2, color: Color, phase: float) -> void:
	var tip := p - Vector2(0, 10)
	sea.draw_rect(Rect2(tip, Vector2(2, 11)), INK)
	sea.draw_rect(Rect2(tip, Vector2(1, 10)), PALETTE.t)
	sea.draw_rect(Rect2(tip - Vector2(0, 1), Vector2(2, 2)), PALETTE.p)
	var fold := 1 + roundi(sin(phase * 3.))
	sea.draw_texture(_pennants[fold], tip + Vector2.RIGHT, color)


func _worker(sea, p: Vector2, phase: float, kind: int = 0, launch := Vector2.ZERO) -> void:
	var angle := phase * (1.2 if kind == FORT else 1.7)
	var x := sin(angle)
	var step := int(phase * 5.) % 2 if absf(x) < .95 else 0
	var foot := p + Vector2(roundf(x * (11. if kind == FORT else 7.)), 4 + step)
	var left := cos(angle) < 0.
	if kind == YARD and launch.is_finite() and launch.y > p.y:
		foot = p + ((launch - p).limit_length(16.) * (.45 + x * .35)).round()
		left = left != (launch.x < p.x)
	elif sea._water(Vector2i(foot)):
		foot = p
	sea.draw_rect(Rect2(foot - Vector2(3, 0), Vector2(7, 1)), Color("16251f80"))
	if kind == FORT:
		sea.sprite("person" + str(step), foot, Color.WHITE, left)
		return
	# The carrier picks up a sack or a log at the stockpile on the left.
	var skin := 5
	if kind == MILL:
		skin = 0 if left else 3
	elif kind == STORE and not left:
		skin = 4
	sea.parish.img(sea, "villager%d_%d" % [skin, step], foot, left)


# The launch is a centre point. On a bend, one end of a moored hull can still
# run aground. Check the whole waterline and leave the workshop silhouette free.
func _berth(sea, p: Vector2, tip: Vector2, side: int) -> Vector2:
	var turn := Vector2(side, -1 if tip.y < p.y else 1)
	for offset in MOORINGS:
		var q: Vector2 = tip + offset * turn
		if absf(q.x - p.x) < 23. and q.y > p.y - 22. and q.y < p.y + 19.:
			continue
		if _afloat(sea, Vector2i(q), 9, 5):
			return q
	return Vector2.INF


func _afloat(sea, q: Vector2i, w: int, h: int) -> bool:
	for x in [0, -w, w]:
		if not sea._water(q + Vector2i(x, -h)) or not sea._water(q + Vector2i(x, h)):
			return false
	return sea._water(q)


func _dock(
	sea,
	p: Vector2,
	tip: Vector2,
	side: int,
	phase: float,
	progress: float,
	tint: Color,
	ghost: bool
) -> void:
	var span := tip - p
	var length := span.length()
	if length < 1. or length > 48.:
		return
	var berth := _berth(sea, p, tip, side)
	var small := not berth.is_finite()
	if small:
		# A shallow inlet may only have room for a boat without a mast.
		for offset in [Vector2(-10, 5), Vector2(10, 5), Vector2(0, 9), Vector2(0, -9)]:
			var q: Vector2 = tip + offset
			if (
				(absf(q.x - p.x) > 19. or q.y > p.y + 5. or q.y < p.y - 23.)
				and _afloat(sea, Vector2i(q), 5, 2)
			):
				berth = q
				break
	if berth.is_finite():
		span += (berth - tip) * .36
	var pier := (p + span * minf(progress * 1.8, 1.)).round()
	var widthwise := absf(span.x) > absf(span.y)
	if sea.detail < .8 or ghost:
		sea.line(p, pier, Color(INK, tint.a), 6.)
		sea.line(p, pier, PALETTE.t * tint, 4.)
	else:
		var board := _planks[int(widthwise)]
		var count := ceili(maxf(absf(pier.x - p.x), absf(pier.y - p.y)) / 3.)
		for i in range(1, count + 1):
			var corner := (p.lerp(pier, float(i) / count) - board.get_size() * .5).round()
			sea.draw_rect(Rect2(corner + Vector2(1, 2), board.get_size()), Color("10303f88"))
			sea.draw_texture(board, corner, tint)
	var axis := Vector2(0, 3) if widthwise else Vector2(3, 0)
	for post in [pier - axis, pier + axis]:
		sea.draw_texture(_post, post - Vector2(1, 4), tint)
	if progress < 1. or tint == VACANT or not berth.is_finite():
		return
	var boat := berth + Vector2(0, 2 + roundf(sin(phase * 1.8) * .85))
	if sea.detail >= .8 and not ghost:
		var bow := boat - Vector2(signf(boat.x - pier.x) * (4 if small else 7), 4)
		sea.line(pier + axis - Vector2(0, 2), bow, PALETTE.b)
		for i in 3:
			var u := fposmod(phase * .52 + i / 3., 1.)
			var start := berth + Vector2(-9. + 3. * i + 2. * sin(phase + i), 1. + u * 5.)
			sea.draw_rect(
				Rect2(start.round(), Vector2(11 - 2 * i, 1)), Color(.72, .92, .85, .8 * (1. - u))
			)
	if small:
		_stamp(sea, _skiff, boat, tint, side, 1.)
	else:
		sea.sprite("boat", boat, tint, side < 0)
