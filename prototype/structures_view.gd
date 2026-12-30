extends RefCounted
## Free-standing works, drawn in Sea's world transform. Only icon() uses UI units.
const Works = preload("res://works.gd")
const Chronicle = preload("res://chronicle.gd")
const CharterArt = preload("res://charter_art.gd")
const Muster = preload("res://muster.gd")
const INK := Color("202b2e")
const VACANT := Color("9cb0a9")
const FLAGS := [
	Vector2.ZERO, Vector2(0, -26), Vector2(-5, -17), Vector2(-11, -22), Vector2(-9, -19),
	Vector2(0, -23), Vector2(-11, -17), Vector2(-10, -20), Vector2(-2, -17),
	Vector2(-6, -20), Vector2(-9, -24), Vector2(-5, -24)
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

# The mill icon includes fixed sails. In the world the tower and rotor are separate.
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

const MINE := [
	"..........######",
	".........#hhottb#",
	"........#hottotoo#",
	".......#btbbbbbbbb#",
	"........#o##hh##o#",
	"........#h#t33t#t#",
	"........#t#2332#o#",
	"........#o##bb##b#",
	".......#oh#d.t.#ot#",
	".......#th##ot##oo#",
	"......#4#hthhhhooob#####",
	"....##431#oo#t#oo1#43112#",
	"...#432421#4#t#4321033421#",
	"..#4313032#hhttttttob##120#",
	"..#32014#hthhhthhhhtto#00210#",
	".#21322#bbdbbbbbbbbbbbo#13#1#",
	".#44320#ho#dddddddd#tb#211220#",
	"#342110#tt#d######d#oo#120110#",
	"#210200#ot#d######d#to#01100#",
	".#20#0##ho#oo####oo#ob##0#0#",
	"..######bb#bhhttttb#bb######",
	"...#tob#oo#1#2422#1#oo#htb#",
	"..#bobbb##1#222222#1##bbbb#",
	"...######1##########1#####"
]
const MARKET := [
	"....#............#",
	"....#t#....##....#t#",
	"....#o#####ht#####o#",
	"....#hhRRppRRppRRhh#",
	"...#ptOOppOOppOOppOO#...###",
	"...#hhRRppRRppRRppRR####hh#",
	"..#ptOOppOOppOOppOOpp#jjjgg#",
	".#hhRRppRRppRRppRRppRR#jaaac#",
	"#phhRRppRRppRRppRRppRRh#hhggg#",
	"#tttrrhhrrhhrrhhrrhhrrh#caaggg#",
	".##oo##oo##oo##oo##oo##gg##gg#",
	"..#ho#dddd#bbb#dddd#ot#ddooo#",
	"..#to#dppd#YRY#dhhd#tb#hhhtb#",
	"..#to#Yhht#pRp#hhhh#ob#boobb#",
	".#hhhpptttthhhtttthhhto##hth#",
	".#bobobboobobobboobobob#hthh#",
	".#odddbooobdddbooobddd#btbbb#",
	".#bb###bbb#####bbb###bb#bdbd#",
	"..##...###.....###...#######"
]
const BARRACKS := [
	"....#.....##",
	"....#....#Rb#",
	"....#...#ORrr#######",
	"....#..#hOrRRbrrrrrr####",
	"....#.#hROrRrrbRRRRrrrbb#",
	"....##hRORRRRrrbrrrrrRrrb#",
	"....#hRORrRRRrrrbRRRrrRrbb#",
	"...#bbbbbbbbbbbbbbrrrrrrrbb#",
	"....#hpppoohhppp##bbbbbbbbb#",
	"....#tpoo##oopht#442324322#",
	"....#t#h#YY#htot#4#Y##Y#21#",
	"..###thh####hhbt#322122122#",
	"..#h#tttttttttto#322223221#",
	"..#t#t###bb###ot#110010010#",
	"..#t#th#toobh#bt#1#Y##Y#00#",
	".#b##to#ottbo#bo#110010010#",
	".#ht#ot#boYbo#bb#223222221#",
	"#hbh#ob#toobo#ob#001111110#",
	"#obh#11#toobb#11##########",
	".#bo#00#32221#00#....#tb#",
	"..#####244332####....####",
	".......######"
]
const BATTERY := [
	"..........####.....####",
	"..........#54#.....#34#",
	"..........#33#######32#",
	".........#4423223323321#",
	".......##442#322143#2111#",
	"......#54332#Y33332#Y211#",
	".....#433112111122120110#",
	".....####################",
	".####...####....####...####",
	".#54#...#44#....#43#...#33#",
	".#43#####33######32#####32#",
	"#544343334332244333334423321#",
	"#432233233322332212322322312#",
	"#333222111222111123322111221#",
	"#332211###11211###21211###20#",
	"#212311###21211###11120###00#",
	"#222122222231112122211211010#",
	"#320011111110111110100011110#",
	"#111211220110012102211111120#",
	".#0010011001100000011000000#",
	"..#########################"
]
const ACADEMY := [
	"..............#",
	".............#Y#",
	"..............#",
	".............#o#",
	"...........##hjc##",
	"..........#jjjaaac#",
	".........#jjajaacag#",
	"........#jaajaaaccgg#",
	"........#aaajaaacggg#",
	".......#aaccaccgcgggg#",
	".......#gccccgcgggggg#",
	".......#hhhhttthhtoob#",
	"........#45444333321#",
	"........#4#p#4#Y#3#0#",
	"........#44#444#3321#",
	"......####htttttttob####",
	".....#jjcaaoootttbobgcgg#",
	"....#jacaca#4hhttth#gaagg#",
	"...#agggggghhhhhhttooooggg#",
	"...########################",
	"....#55443#433333432#43221#",
	"....#4#p#3#44###4432#3#Y#1#",
	"....#4#h#3#4#tto#432#3#t#1#",
	"....#44433#4#obb#332#32221#",
	"....#32122#4#tbY#332#21211#",
	"....#22111#3#ott#321#11100#",
	"....#######122332211######",
	".........#4433333321#",
	"........#233222222211#",
	".........############"
]
const HARBOR := [
	"......#",
	".....#o#",
	"....#ORr#",
	"...#hOrRr#",
	"..#OORrrrb#",
	"..#bbbbbbb#",
	"...#p#Y#h#",
	"...#Y#Y#Y#",
	"..#ttttoob#",
	"..#########",
	"...#54432#",
	"...#44432#",
	"...#ORRrr#.....#####",
	"...#RRrrr#....#jaagg#######",
	"...#54432#...#jaaggcgacccgg#",
	"...#4#Y21#..#jaacgggagcggcgg#",
	"..#5443321##jaaaggcgggcgggggg#",
	"..#RRRRrrr#hhhhhttttttttoooobb#",
	"..#ORRrrrr####################",
	"..#5443331#htoo#tttoo#hhhtoo#",
	"..#44#Y321#hbbt#ddYbb#tbdtoo#",
	".#433332211#bbo#boobb#tbtbob#",
	".#322233211#ooo#boobb#bbttbb#",
	"#2212221111#htttttththhhhhto#",
	"#0000000000#oooboobooobbboob#",
	".###########db#..##...#db#.##"
]
const GRANARY := [
	".......##",
	"......#ph#",
	".....#phht#",
	"....#hhhttb#",
	"...#phttttob#",
	"..#hhttototob#..###",
	".#hhttototttob##hht#",
	"#httototttotobb#hhtb#",
	".#bbbbbbbbbbbb#hhttob#",
	"..#ppphhhhhtb#hhthtoob#",
	"..#htththtto#hthtototob#",
	"..#htth#Y#to#bbbbbbbbbb#",
	"..#hhtth#hto#pphhhtttob#",
	"..#bbboobbbb#hththtttob#",
	"..#hththotob#hth#Y#htob#",
	"..#httothtob#httththtob#",
	".#tththtttob#bbbbbbbbbb#",
	".#bbbbbbbbbb#htotththob#",
	".#hh######tb#hththtttob#",
	".#to#tooo#ob#hththtttob#",
	".#oo#bboo#ob#bbbbbbbbbb#",
	".#bb#bYtb#bb##htttttbb#",
	".###222221##.#########",
	"..#44333221#..#b#.##",
	"...########....##"
]
const SPIRE := [
	"....#",
	"...#Y#",
	"...#h#",
	"..#hOt#",
	"..#ORr#",
	".#hORrr#",
	".#ORRrr#",
	"#hORRrrb#",
	"#########",
	".#54543#",
	".#4#Y#3#",
	".#44#33#",
	".#32221#",
	".#21110#",
	".#######"
]

# Narrow shores only leave the face of the town hall. These join the
# masonry above the doorstep rather than standing on a separate lot.
const INSETS := [
	[],
	[".....#.....", "....#h#....", "...#hRr#...", "..#hRRrb#..", ".#hRrRrbb#.",
		".#########.", "..#phpbt#..", "..#phhbt#..", ".#thhhtbb#.", ".#ph#htob#.",
		".#hh###ob#.", "#btt#tb#tb#", "#444#ob#21#", ".###ooo###."],
	["...#####...", "..#44533#..", ".#4444332#.", "#433333222#", "#tttttttbb#",
		"#hphphphob#", "#bbbbbbbbb#", ".#htotoob#.", ".#toYtYob#.", "#32boooob1#", "###ooooo###"],
	["###.###.###", "#5###4###2#", "#444433322#", ".#1111111#.", ".#4433321#.",
		".#4#33#21#.", ".#4#33#21#.", ".#4433321#.", ".#33###21#.", "#43#btb#21#",
		".#3#obo#1#.", ".#2#obY#1#.", "#11#obo#10#", "####ooo####"]
]
const ROTOR_STEPS := 24
var _insets := {}
var _buildings: Array[Texture2D] = []
var _rotors: Array[Texture2D] = []
var _planks: Array[Texture2D] = []
var _post: Texture2D
var _skiff: Texture2D
var _mill_body: Texture2D
var _charters := {}
var _keep: Texture2D
var _spire: Texture2D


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
	for motif in [MINE, MARKET, BARRACKS, BATTERY, ACADEMY, HARBOR, GRANARY]:
		_buildings.append(ImageTexture.create_from_image(_pixels(motif)))
	_keep = ImageTexture.create_from_image(_pixels(KEEP))
	_spire = ImageTexture.create_from_image(_pixels(SPIRE))
	_post = ImageTexture.create_from_image(_pixels(["###", "#p#", "#o#", "#b#", "#d#"]))
	_skiff = ImageTexture.create_from_image(
		_pixels(["..#######..", "##ttbttbt##", "#phhhthhhp#", ".#tooboot#.", "..#######.."])
	)
	var board := _pixels(["hhhhhtth", "totoottt", "bbbbdbbb"])
	_planks.append(ImageTexture.create_from_image(board))
	board.rotate_90(CLOCKWISE)
	_planks.append(ImageTexture.create_from_image(board))


func mill_body() -> Texture2D:
	if not _mill_body:
		_mill_body = ImageTexture.create_from_image(_pixels(MILL_BODY))
	return _mill_body


static func annex_offset(home: bool, sides: int) -> Vector2i:
	if not sides:
		return Vector2i.ZERO
	return Vector2i((31 if home else 17) * (1 if sides & 1 else -1), 2)


func annex_body(sea, kind: int, inset: bool) -> Texture2D:
	if not inset:
		if kind == Works.MILL:
			return mill_body()
		return sea.sprites.store if kind == Works.STORE else sea.sprites.tower
	if not _insets.has(kind):
		_insets[kind] = ImageTexture.create_from_image(_pixels(INSETS[kind]))
	return _insets[kind]


# The town annex and the free-standing mill share a single set of sails.
func mill(sea, p: Vector2, now: float, tint := Color.WHITE, turning := true,
		body: Texture2D = null, inset := false) -> void:
	if _rotors.is_empty():
		_prepare_rotors()
	_stamp(sea, body if body else mill_body(), p, tint, 1, 1.)
	var phase := now + p.x * .047 + p.y * .019
	var frame := posmod(floori(phase * 12.), ROTOR_STEPS) if turning else ROTOR_STEPS / 2
	if inset:
		sea.draw_texture_rect(_rotors[frame], Rect2(p - Vector2(7, 16), Vector2(15, 15)), false, tint)
	else:
		sea.draw_texture(_rotors[frame], p - Vector2(13, 30), tint)


# Rasterize one quarter turn, once. No rotating canvases, filtering or subpixel jitter.
func _prepare_rotors() -> void:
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
	var visible := []
	for work in works:
		if sea.visible_world.has_point(work.pos):
			visible.append(work)
	var standards := _standards(visible, sea.detail, now)
	var orders := {}
	if visible and sea.detail >= .82 and sea.app.page == "" and sea.app.running and not sea.app.spectating:
		orders = _production(sea.model, sea.app.me, now)
	for work in visible:
		var progress := 1. - clampf((work.end - now) / maxf(1., work.end - work.start), 0., 1.)
		var tower := 0.
		if work.kind == Works.FORT and work.get("upgrade_end", 0) > 0:
			var duration: float = sea.model.Works.UPGRADE_TIME
			tower = clampf(1. - (work.upgrade_end - now) / duration, 0., 1.)
			if work.get("keep_end", 0) > 0:
				tower += clampf(1. - (work.keep_end - now) / Works.KEEP_TIME, 0., 1.)
		_draw_work(sea, work.kind, work.pos.round(), work.f, work.launch, now, progress, tower, standards.has(work.pos))
		if orders.has(work.pos):
			_workshop(sea, work, orders[work.pos], now)


# Each order belongs to the country. Only one supplied workshop carries
# its activity, even if the camera pans past a dozen interchangeable ones.
# A completed vessel always signals at the actual launch berth.
func _production(g, me: int, now: float) -> Dictionary:
	var sites := {}
	if not g.alive(me):
		return sites
	var lines: Array = g.s.f[me].get("production", [])
	for kind in lines.size():
		var line: Dictionary = lines[kind]
		var finished: int = line.get("finished", -1)
		var fresh := finished >= 0 and now >= finished and now - finished < 2.
		var pending: bool = line.quantity > 0
		if not pending and not fresh:
			continue
		var berths := {}
		if kind == Muster.SHIP:
			for ship in g.s.fleet:
				if ship.f == me and ship.hp > 0 and ship.get("extra", false):
					berths[ship.base] = ship.get("launched", -1)
		for i in g.s.works.size():
			var b: Dictionary = g.s.works[i]
			if b.kind != Muster.PLANTS[kind] or b.f != me or not Works.operational(g, b):
				continue
			var working := pending and not berths.has(i)
			var done: bool = fresh and b.end <= finished and (kind != Muster.SHIP or berths.get(i, -1) == finished)
			if working or done:
				sites[b.pos] = {
					"progress": clampf(1. - (line.end - now) / Muster.SECONDS[kind], 0., 1.) if working else -1.,
					"age": now - finished if done else -1.
				}
				pending = pending and not working
				fresh = fresh and not done
				if not pending and not fresh:
					break
	return sites


func _workshop(sea, work: Dictionary, state: Dictionary, now: float):
	var p: Vector2 = work.pos.round()
	var side := -1. if work.kind == Works.SHIPYARD and work.launch.x < p.x else 1.
	var progress: float = state.progress
	var age: float = state.age
	var lamp := p + Vector2(-5, -11)
	if work.kind == Works.SHIPYARD:
		lamp = p + Vector2(-10. * side, -14)
	elif work.kind == Works.BATTERY:
		lamp = p + Vector2(6, -15)
	var tint := Color("ffcb69")
	var pulse := .5 + .5 * sin(now * 5.)
	if progress >= 1.:
		# A paid order is held at capacity. Leave a steady, low light.
		tint = Color("c98b45")
		pulse = 0.
	elif progress >= 0. and sea.detail >= 1.15:
		if work.kind == Works.SHIPYARD:
			var crane := p + Vector2(12. * side, -13.)
			var hook := crane + Vector2(0, 4 + roundf(sin(progress * TAU * 3.) * 3.))
			sea.line(crane, hook, INK)
			sea.draw_rect(Rect2(hook - Vector2(4, 0), Vector2(8, 3)), INK)
			sea.draw_rect(Rect2(hook - Vector2(3, -1), Vector2(6, 1)), PALETTE.h)
		else:
			# Steam escapes from the rear of the roof while the lamps are on.
			var roof := p + Vector2(6, -19)
			for n in 3:
				var u := fposmod(now * .58 + n / 3., 1.)
				var cloud := roof + Vector2(roundf(u * 6. * sea._side), -roundf(u * 10.))
				sea.draw_rect(Rect2(cloud, Vector2.ONE * (1. + roundf(u * 3.))), Color(PALETTE.p, .66 * (1. - u)))
	if age >= 0.:
		tint = Color("acffe0")
		pulse = 1. - age * .5
		# A brief glint is tied to successful delivery, never to a due date.
		var star := lamp + Vector2(0, -7. - roundf(age * 8.))
		var w := 1. + roundf(2. * sin(age * PI * .5))
		sea.line(star + Vector2.LEFT * w, star + Vector2.RIGHT * w, Color(tint, pulse))
		sea.line(star + Vector2.UP * (w + 1.), star + Vector2.DOWN * (w + 1.), Color(tint, pulse))
		sea.draw_rect(Rect2(star - Vector2.ONE, Vector2(2, 2)), Color(Color.WHITE, pulse))
		if work.kind == Works.SHIPYARD:
			for n in 9:
				var wave: Vector2 = (work.launch + Vector2.from_angle(n * TAU / 9.) * (3. + age * 7.)).round()
				if sea._water(Vector2i(wave)):
					sea.draw_rect(Rect2(wave, Vector2(3, 1)), Color(tint, pulse))
	for radius in [6., 4., 3.]:
		sea.draw_circle(lamp, radius + pulse, Color(tint, .037 + .052 * pulse))
	sea.draw_rect(Rect2(lamp - Vector2(2, 2), Vector2(4, 4)), INK)
	sea.draw_rect(Rect2(lamp - Vector2.ONE, Vector2(2, 2)), tint.lerp(PALETTE.Y, pulse * .35))


# One flag per nearby group, preferring completed forts. Rival colours must
# always remain distinct, even on opposite sides of a narrow border.
func _standards(visible: Array, detail: float, now: float) -> Dictionary:
	var spacing := 92. if detail < 1.2 else 66. if detail < 2.4 else 52.
	var posts := {}
	for fort in [true, false]:
		if not fort and detail < .82:
			break
		for work in visible:
			if (work.kind == Works.FORT) != fort or work.f < 0 or work.end > now:
				continue
			var clear := true
			for p: Vector2 in posts:
				if posts[p] == work.f and p.distance_squared_to(work.pos) < spacing * spacing:
					clear = false
					break
			if clear:
				posts[work.pos] = work.f
	return posts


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
	if kind < Works.MILL or kind >= Works.NAMES.size() or not pos.is_finite() or sea.overview:
		return
	_prepare(sea)
	var p := pos.round()
	var ok := valid and f >= 0
	var tone := Color("b9edb0") if ok else Color("ff8875")
	var tint := Color("bcffdcad") if ok else Color("ff988585")
	var side := -1 if kind in [Works.SHIPYARD, Works.HARBOR] and launch.round().x < p.x else 1
	if kind in [Works.SHIPYARD, Works.HARBOR] and launch.is_finite() and pos.distance_squared_to(launch) >= 1.:
		_dock(sea, p, launch.round(), side, 0., 1., tint, true)
	var tex := mill_body() if kind == Works.MILL else _buildings[kind]
	if f >= 0:
		tex = _charter_body(kind, tex, sea.model.s.f[f])
	if kind == Works.MILL:
		mill(sea, p, 0., tint, false, tex)
	else:
		_stamp(sea, tex, p, tint, side, 1.)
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
	if size <= 0. or kind < Works.MILL or kind >= Works.NAMES.size():
		return
	_prepare(app.sea)
	var tex := _buildings[kind]
	var dims := tex.get_size()
	if kind == Works.FORT and level >= 2:
		var scale := size / 34.
		var crown := (_keep.get_size() * scale).round()
		var anchor := center + Vector2(0., 17. * scale)
		var corner := anchor - Vector2(crown.x * .5, 34. * scale)
		app.draw_texture_rect(_keep, Rect2(corner.round(), crown), false)
		if level == 3:
			for offset in [-16, 7]:
				var top := anchor + Vector2(offset, -33) * scale
				app.draw_texture_rect(_spire, Rect2(top.round(), (_spire.get_size() * scale).round()), false)
		dims = (dims * scale).round()
		var base := anchor - Vector2(dims.x * .5, dims.y)
		app.draw_texture_rect(tex, Rect2(base.round(), dims), false)
		return
	if kind == Works.SHIPYARD:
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


func _charter_body(kind: int, base: Texture2D, country: Dictionary) -> Texture2D:
	var option: int = Chronicle.SITES.find(kind)
	if option < 0 or option not in country.get("charters", []):
		return base
	if not _charters.has(kind):
		_charters[kind] = CharterArt.remodel(self, kind, base)
	return _charters[kind]


func _draw_work(
	sea, kind: int, p: Vector2, f: int, launch: Vector2, now: float, progress: float, tower: float,
	standard: bool
) -> void:
	var side := -1 if kind in [Works.SHIPYARD, Works.HARBOR] and launch.round().x < p.x else 1
	var detailed: bool = sea.detail >= .82
	var tint := Color.WHITE if f >= 0 else VACANT
	var phase := now + p.x * .047 + p.y * .019
	var tex := mill_body() if kind == Works.MILL else _buildings[kind]
	if detailed:
		sea.shade(p, floori(tex.get_width() * .46))
	if kind in [Works.SHIPYARD, Works.HARBOR] and launch.is_finite() and p.distance_squared_to(launch) > 1.:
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
	if f >= 0:
		tex = _charter_body(kind, tex, sea.model.s.f[f])
	if tower > 0.:
		_stamp(sea, _keep, p - Vector2(0, 14), tint, 1, minf(tower, 1.))
		if tower > 1.:
			for offset in [-11, 12]:
				_stamp(sea, _spire, p + Vector2(offset, -18), tint, 1, tower - 1.)
		if (tower < 1. or (tower > 1. and tower < 2.)) and detailed:
			sea.parish.img(sea, "scaff", p + Vector2(13, -7), false, tint)
	if standard:
		var post: Vector2 = CharterArt.POSTS.get(kind, FLAGS[kind]) if tex == _charters.get(kind) else FLAGS[kind]
		var flag: Vector2 = Vector2(0, -34) if tower >= 1. else post * Vector2(side, 1)
		if kind == Works.ACADEMY:
			flag.x = sea.Wind.direction(sea.map_data.seed) * absf(post.x)
		sea.roof_flag(p + flag, f, 9 if kind == Works.FORT else 7, 4 if kind == Works.MILL else 0)
	if kind == Works.MILL:
		mill(sea, p, now, tint, f >= 0, tex)
	else:
		_stamp(sea, tex, p, tint, side, 1.)
	if not detailed or f < 0:
		return
	match kind:
		Works.MILL:
			sea.parish.img(sea, "stack", p + Vector2(-10, 2))
		Works.STORE:
			sea.parish.img(sea, "logs", p + Vector2(-10, 2))
		Works.MINE:
			# The lift returns empty and descends loaded.
			var hook := p + Vector2(4., -15. + roundf(sin(phase) * 3.))
			sea.draw_rect(Rect2(hook - Vector2(2, 1), Vector2(5, 4)), INK)
			sea.draw_rect(Rect2(hook - Vector2(1, 0), Vector2(3, 2)), PALETTE.h if cos(phase) > 0. else PALETTE.b)
			sea.draw_rect(Rect2(p + Vector2(10, -3), Vector2(3, 2)), PALETTE.h)
		Works.MARKET:
			var goods := [PALETTE.R, PALETTE.h, PALETTE.a]
			for i in 3:
				sea.draw_rect(Rect2(p + Vector2(i * 6 - 10, -7), Vector2(4, 2)), goods[i])
		Works.BARRACKS, Works.BATTERY:
			var anchor := p + (Vector2(7, -13) if kind == Works.BARRACKS else Vector2(-1, -8))
			sea.draw_rect(Rect2(anchor, Vector2(4, 6)), INK)
			sea.draw_rect(Rect2(anchor + Vector2(1, 0), Vector2(2, 5)), sea.INKS[f])
		Works.ACADEMY:
			var glint := Color(PALETTE.Y, .4 + .35 * sin(phase * 2.))
			sea.draw_rect(Rect2(p + Vector2(0, -29), Vector2(3, 1)), glint)
			sea.draw_rect(Rect2(p + Vector2(1, -30), Vector2(1, 3)), glint)
		Works.HARBOR:
			var tower_tip := p + Vector2(-8 * side, -19)
			sea.draw_circle(tower_tip, 5., Color("ffda7528"))
			sea.draw_rect(Rect2(tower_tip - Vector2(1, 1), Vector2(2, 2)), PALETTE.Y)
		Works.GRANARY:
			sea.parish.img(sea, "stack", p + Vector2(10, 2))
		Works.FORT:
			var cloth: Color = sea.INKS[f]
			sea.draw_rect(Rect2(p + Vector2(9, -14), Vector2(6, 1)), INK)
			sea.draw_rect(Rect2(p + Vector2(10, -13), Vector2(4, 7)), cloth.darkened(.42))
			sea.draw_rect(Rect2(p + Vector2(10, -13), Vector2(3, 5)), cloth)
			sea.draw_rect(Rect2(p + Vector2(11, -12), Vector2(1, 3)), cloth.lightened(.48))
			sea.draw_rect(Rect2(p + Vector2(11, -8), Vector2(1, 1)), cloth)
	if sea.model.s.f[f].get("era", 0) >= 2:
		# Later settlements lay a stepped stone threshold in front of their workshops.
		for i in 3:
			var corner := p + Vector2(4 * i - 6, i % 2)
			sea.draw_rect(Rect2(corner, Vector2(4, 2)), INK)
			sea.draw_rect(Rect2(corner, Vector2(3, 1)), PALETTE["4"])
	if sea.detail >= 1.35:
		_worker(sea, p, phase, kind, launch)


func _worker(sea, p: Vector2, phase: float, kind: int = 0, launch := Vector2.ZERO) -> void:
	var angle := phase * (1.2 if kind == Works.FORT else 1.7)
	var x := sin(angle)
	var step := int(phase * 5.) % 2 if absf(x) < .95 else 0
	# Both strides share the same ground row. The walk cycle moves the feet.
	var foot := p + Vector2(roundf(x * (11. if kind == Works.FORT else 7.)), 4)
	var left := cos(angle) < 0.
	if kind in [Works.SHIPYARD, Works.HARBOR] and launch.is_finite() and launch.y > p.y:
		foot = p + ((launch - p).limit_length(16.) * (.45 + x * .35)).round()
		left = left != (launch.x < p.x)
	elif sea._water(Vector2i(foot)):
		foot = p
	sea.draw_rect(Rect2(foot - Vector2(2, 0), Vector2(5, 1)), Color("16251f80"))
	if kind in [Works.FORT, Works.BARRACKS, Works.BATTERY]:
		sea.sprite("person" + str(step), foot, Color.WHITE, left)
		return
	# The carrier picks up a sack or a log at the stockpile on the left.
	var skin := 5
	if kind in [Works.MILL, Works.MARKET, Works.GRANARY]:
		skin = 0 if left else 3
	elif kind == Works.ACADEMY:
		skin = 2
	elif kind == Works.STORE and not left:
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
	# A live port has its own vessel. Reserve the stationary skiff for previews.
	if progress < 1. or tint == VACANT or not berth.is_finite() or not ghost:
		return
	var boat := berth + Vector2(0, 2 + roundf(sin(phase * 1.8) * .85))
	if small:
		_stamp(sea, _skiff, boat, tint, side, 1.)
	else:
		sea.sprite("boat", boat, tint, side < 0)
