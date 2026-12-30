extends RefCounted
## Worktables share the actual work sites, shift clock and shutdowns of
## Hearth. Nothing here is clickable or generates a second kind of income.
const H = preload("res://hearth.gd")
const Season = preload("res://seasons.gd")
const Style = preload("res://card_style.gd")
enum { CORN, ORCHARD, SQUASH, GRAPES, MUSHROOMS, FISH, WINTER }
const RACK := [
	".r...........r.", "tlrrrrrrrrrrrlt", ".t..l..l..l..t.", ".r..c..i..c..r.",
	".r.csc.c.csc.r.", ".r.isc.s.isi.r.", ".r..i.ici.i..r.", "trt..rlllr..trt"
]
const NET := [
	".l........l.", "trlllllllrtt", ".t.r.r.r.rt.", ".tr.r.r.r.t.",
	".t.r.r.r.rt.", ".t..r.r.r.t.", "trt..rir.trt"
]
const SAW := [
	"..t......t..", ".rlt....rlt.", "tlllllllrllt", "trrrrrrrrllt", "#t#t####tt##", ".t.t....t.t."
]
const STONE := [
	"......sssci.", "..cc..ccii#.", ".csi#.i###..", "ci##.scsci#.", "icc#.cii#i#.", "####.#####.."
]
const CHILL := [
	"...sscc.....", "tssscclrrrtt", ".t..r.r..rt.", ".t..p.r..pt.",
	".t..r.p..rt.", ".trrtrrrtrt.", "tt.......tt."
]
const SKIFF := [
	"....ttttttt....", "..trlllrlrlrt..", "trllrtllrtlllrt",
	".trrrtrrtrrrrt.", "...ttttttttt..."
]
const BASKET := ["....ttt....", "...r...t...", "..yp.pypk..", "tlrrrrrrrlt", ".trllrlrrt.", "..ttttttt.."]
const CAT := [".r.r....", ".rrrlrrt", ".gtrlrrt", "flrrlrrt", "..r.r..t"]
const LINEN := [
	["lrrrrrrl", ".ss.cii.", ".cs.cic.", ".cc.ic.."],
	["lrrrrrrl", ".ss.cii.", ".csscci.", "..cc.ic."]
]
const BASKETS := [
	[".y.y...", "kyk...l", "rll..rr", "ttt.rlt"],
	["..c.i..", ".cici..", "rlllllr", ".rtrtr."]
]
const HOUND := [
	[".....l.", ".l..l#t", "trrrr..", ".t..t.."],
	[".......", "....l..", ".rrrl#t", "trrrrt."]
]
const BOWER := [
	"....mmm.kk...", "...myymmmmk..", ".mkymmkyymk..", ".myymkmmkmkk.",
	"kmmkkmmmmkmk.", ".kmkkkmkmkkk.", ".kkjktkkjjk..", "...jjrtjj....",
	"....ttrt.....", ".....rt......", "....ltrt.....", "...rt..tt...."
]
const BEDS := [
	".l......l....l.", "lrlrrllrlrrllrl", ".t...m..t.....t",
	"...myk.ym..mk..", ".mkkl.kyk.mykk.", "..rjrrtjtrjrr..",
	"..lrrlrrlrrl...", ".ky..m.km.ymk..", ".kmkmykkymkkj..",
	".rttrttrttrtr..", "..tttttttttt..."
]
const HEN := [
	["....p.", "l..s#g", ".isss.", "..ic..", "..t.t."],
	["......", "s..p..", ".issi.", "..ic#g", "..tt.."]
]
const YOUNG := [".g.", "glg", ".rt"]
const LAMP := [".#.", "tlt", "#g#", "#w#", "#g#", ".t."]
# The tied roll leaves both uprights and the sill at their original height.
const FOLDED := [
	".t............t.", "tpptrffppfftrppt", ".ttttrrtttrtttt.",
	".r............r.", ".t............t.", ".t............t.",
	".t............t.", ".t............t.", ".t............t.",
	"tllllllllllllllt", ".trrtrrrrrrtrrt.", ".tt..........tt."
]
const SACK := ["..rt..", ".fggl.", "tfllrt", ".tttt."]
const TIMBER := ["tltrlt", "lftrft", "rttltr", "tttttt"]
const QUAY := [
	"tttttt", "issisc", "ccicci", "iitiii", "tttttt", ".lrtt.",
	".tr.t.", ".tt...", ".tt...", "ciccc."
]
const BIRD := [["...##.", "gg#is#", ".#cii.", ".i##..", "..t.t."], ["....##", "...#si", ".#cci.", ".i###.", ".gt.t."]]
const PARCEL := [Color("eec156"), Color("ef6737"), Color("eb9427"), Color("955c99"),
	Color("c9633b"), Color("aedcda"), Color("dca895")]
const COUNTERS := [
	[".t.sc.sss.ci.t.", ".t.ci.scc.ii.t."],
	[".t.ym.aray.ykt.", ".t.kkpmmkpmk.t."],
	[".t.ggg.ggg.g.t.", ".t.b#b.b#b.b.t."],
	[".t..cs.ic.cs.t.", ".t.iiisciiic.t."],
	[".t.ppg.gp.gg.t.", ".t.lrgbogboobt."],
	[".t.x..c..x.u.t.", ".tvuxuucuvxvut."],
	[".t.ii.ci.oor.t.", ".t.ctcii.prr.t."],
	[".t.rrr.lr.ll.t.", ".t.gblbtttrlbt."]
]
var _art := {}


func _stamp(sea, key: String, rows: Array, foot: Vector2, reverse := false):
	var tex: Texture2D = _art.get(key)
	if not tex:
		var width := 0
		for row in rows:
			width = maxi(width, row.length())
		var img := Image.create(width, rows.size(), false, Image.FORMAT_RGBA8)
		for y in rows.size():
			for x in rows[y].length():
				var code: String = rows[y][x]
				if code != ".":
					img.set_pixel(x, y, Style.PALETTE[code])
		tex = ImageTexture.create_from_image(img)
		_art[key] = tex
	var corner := foot.round() - Vector2(tex.get_width() / 2, tex.get_height())
	if reverse:
		sea.draw_texture_rect(tex, Rect2(corner, Vector2(-tex.get_width(), tex.get_height())), false)
	else:
		sea.draw_texture(tex, corner)


func quay(sea, p: Vector2, piers: PackedInt32Array):
	for x in piers:
		_stamp(sea, "quay", QUAY, p + Vector2(x, 4))


# Only the crown sways. The trunk stays planted and all frames fit in one lot.
func garden(sea, p: Vector2, orchard: bool, clock: float, frosty: bool):
	var season := 3 if frosty else Season.season(clock)
	var row := BOWER if orchard else BEDS
	var dye: String = ["f", "y", "p", "s"][season]
	var key := ("orchard" if orchard else "rows") + dye
	var shift := 0
	if orchard and sea.app.options.life and sea.detail > 1.65:
		var wind: float = sea.Wind.wind(clock, sea.map_data.seed, p)
		shift = roundi(wind * (.77 + .22 * sin(clock * 2.5 + p.y)))
	key += str(shift)
	var rows := []
	if not _art.has(key):
		for n in row.size():
			var strip: String = row[n].replace("y", dye)
			if season == 3:
				strip = strip.replace("m", "c")
			if orchard:
				var offset := shift if n < 7 else 0
				strip = ".".repeat(1 + offset) + strip + ".".repeat(1 - offset)
			rows.append(strip)
	sea.line(p - Vector2(5, 0), p + Vector2(6, 0), Color("32252370"), 2)
	_stamp(sea, key, rows, p)


# One brood uses a real level footpath. The chicks turn later than the hen.
func brood(sea, a: Vector2, b: Vector2, clock: float):
	var t := fposmod(clock + a.x * .23 + a.y * .06, 26.)
	if t < 1. or t > 17.:
		return
	for n in 3:
		var time := t - n * .66
		var u := smoothstep(1., 5., time) - smoothstep(11., 15., time)
		if u < .06:
			continue
		var q := a.lerp(b, u).round()
		var turn := (time > 8.) != (b.x < a.x)
		if n:
			var side := 1 if turn else -1
			q += Vector2(side * (1 + n * 2), n - 1 - int(sin(time * 11.) > .64))
			_stamp(sea, "chick", YOUNG, q, turn)
		else:
			var down := int(u == 1. and sin(time * 4.) > .12)
			_stamp(sea, "hen" + str(down), HEN[down], q, turn)


func market(sea, plan: Dictionary, q: Vector2, v: Dictionary, tick: float, dusk: float):
	if v.alert >= 0 or H.stage(v) == 0:
		sea.draw_texture_rect_region(sea.parish.art.market,
			Rect2(q - Vector2(8, 5), Vector2(16, 5)), Rect2(0, 8, 19, 6))
		if v.alert >= 0:
			return
	elif plan.stranded:
		_stamp(sea, "folded", FOLDED, q)
	else:
		if plan.theme >= 0:
			stall(sea, plan, q, tick)
		else:
			sea.parish.img(sea, "market", q)
		var glow: float = dusk * plan.lit
		if glow > .08:
			var point := q + Vector2(-6, -3)
			_stamp(sea, "lantern", LAMP, point)
			sea.day._glow(sea, point + Vector2.UP * 2, 15, .68 * glow)
	# Hearth dispatches up to two parcels of each kind every 15 seconds.
	# Keep the excess here until it really leaves, even after reopening.
	for k in 2:
		var held: int = v.gifts[k] - (0 if plan.stranded else 2)
		if held <= 0:
			continue
		for row in (2 if plan.stranded and held > 2 else 1):
			var foot := q + Vector2(3 if k else -3, -2 - 3 * row)
			if not plan.stranded:
				foot += Vector2(1, 1)
			_stamp(sea, "timber" if k else "sack", TIMBER if k else SACK, foot)


# A marsh is not necessarily on a coast. Sample rays from the actual farm,
# once per street plan. Do not count an off-map cell as a fishing ground.
func harvest(sea, p: Vector2, biome: int, salt: int) -> int:
	if p.is_finite():
		var bounds := Rect2(Vector2.ZERO, sea.world_size)
		for step in 12:
			var dir := Vector2.from_angle(TAU * step / 12.)
			for radius in [19., 39., 61.]:
				var q: Vector2 = p + dir * radius
				if bounds.has_point(q) and sea._water(Vector2i(q)):
					return FISH
	match biome:
		1: return MUSHROOMS
		3: return GRAPES
		4: return ORCHARD
		5: return WINTER
	return posmod(salt / 64, 3)


func field(sea, q: Vector2, crop: int, phase: float, tick: float):
	if crop == FISH:
		# An upturned skiff under repairs, with three cross thwarts.
		_stamp(sea, "skiff", SKIFF, q + Vector2(0, 7))
		return
	var winter := Season.season(tick) == 3 or crop == WINTER
	var top := Color("bccccc") if winter else Color("9eb54d")
	for n in 4:
		var base := q + Vector2(-6 + n * 3, 5 + n % 2 * 2)
		var age := fposmod(phase - (.32 + n * .07), 1.)
		var ready := age > .57
		var height := 3 if age > .32 else 1
		sea.line(base - Vector2(1, 0), base + Vector2(3, 0), Color("704933"), 2)
		match crop:
			ORCHARD, GRAPES:
				sea.line(base, base - Vector2(0, 6), Color("60412e"))
				if n < 3:
					sea.line(base - Vector2(0, 5), base + Vector2(4, -5), Color("916541"))
				sea.draw_rect(Rect2(base - Vector2(1, 5), Vector2(4, 2)), Color("48633b"))
				sea.draw_rect(Rect2(base - Vector2(1, 6), Vector2(3, 1)), top)
				if ready:
					var fruit := Color("813f67") if crop == GRAPES else Color("d85b31")
					sea.draw_rect(Rect2(base + Vector2(1, -4), Vector2(2, 2)), fruit)
			MUSHROOMS:
				sea.draw_rect(Rect2(base + Vector2(0, -height), Vector2(1, height)), Color("edd496"))
				var cap := base - Vector2(1, height)
				sea.draw_rect(Rect2(cap, Vector2(3, 1)), Color("b5482d" if ready else "a97648"))
				sea.draw_rect(Rect2(cap + Vector2(1, -1), Vector2.ONE), Color("f6bb76"))
			_:
				sea.draw_rect(Rect2(base - Vector2(1, 2), Vector2(4, 1)), Color("416538"))
				sea.draw_rect(Rect2(base - Vector2(1, height), Vector2(2, 1)), top)
				if ready:
					sea.draw_rect(Rect2(base - Vector2(0, 2), Vector2(2, 2)), Color("e89834"))


# No free-roaming pet or extra simulation. Each visitor stays on the same
# checked plot, out of the worker's way, and ducks back behind the produce.
func visitor(sea, q: Vector2, plan: Dictionary, tick: float, dusk: float):
	var t := tick + q.x * .08 + q.y * .17
	var height := roundf(sin(t * 2.))
	if dusk > .48:
		var glow := (.45 + .4 * sin(t * 1.72)) * dusk
		var moth := q + Vector2(5 * sin(t * .84), -3 + 2. * cos(t * 1.57)).round()
		sea.draw_rect(Rect2(moth, Vector2.ONE), Color(Color("fde56c"), glow))
		return
	var phase := fposmod(t, 20.)
	if phase > 11.:
		return
	var along := smoothstep(0., 2., phase) * (1. - smoothstep(9., 11., phase))
	var p := q + Vector2(4., roundf(7. * along) - 2.)
	if plan.crop == FISH:
		_stamp(sea, "cat", CAT, p)
		sea.line(p + Vector2(2, -2), p + Vector2(4, height - 4), Style.PALETTE.r)
	elif plan.crop in [CORN, SQUASH, WINTER]:
		var peck := int(fposmod(t, 1.86) < .47)
		_stamp(sea, "bird" + str(peck), BIRD[peck], p)
	elif along > .1:
		p += Vector2(roundf(3 * sin(t)) - 4, height - 6)
		sea.draw_rect(Rect2(p, Vector2(1, 2)), Color("763f2b"))
		for dx in [-1, 1]:
			sea.draw_rect(Rect2(p + Vector2(dx, roundf(sin(t * 13.))), Vector2(1, 2)), Color("fcbb57"))


# Keep domestic details inside the same checked 17-pixel lot as the house.
# Textures are shared across villages, wind and daylight are local.
func porch(sea, q: Vector2, lot: int, crop: int, tick: float, dusk: float):
	var t := tick + q.x * .09 + q.y * .18
	match lot % 7:
		0:
			var nap := int(dusk > .32 or fposmod(t, 13.) < 9.)
			_stamp(sea, "hound" + str(nap), HOUND[nap], q + Vector2(-4, 2))
			if not nap:
				sea.draw_rect(Rect2(q + Vector2(-7, -1 + roundf(sin(t * 9.))), Vector2.ONE), Style.PALETTE.l)
		2:
			var catch := int(crop == FISH)
			_stamp(sea, "porch" + str(catch), BASKETS[catch], q + Vector2(5, 1))
		4:
			if dusk >= .35:
				return
			var wind: float = absf(sea.Wind.wind(tick, sea.map_data.seed, q))
			var raised := int(wind + .22 * sin(t * 3.) > .65)
			_stamp(sea, "linen" + str(raised), LINEN[raised], q + Vector2(-4, -1))


func stall(sea, plan: Dictionary, q: Vector2, tick: float):
	var path: int = plan.support if plan.support >= 0 else plan.theme
	var art = sea.parish.borough
	var roof: Texture2D = art.texture(art.ROOFS.size() + path, 0, art.MATERIALS.size() + path)
	sea.draw_texture_rect_region(roof, Rect2(q - Vector2(7, 12), Vector2(15, 8)), Rect2(0, 0, 15, 8))
	var key := "counter" + str(path)
	if not _art.has(key):
		var rows: Array = COUNTERS[path].duplicate()
		rows.append_array(["#llrllllllllrr#", ".ttt#ttttt#ttt."])
		_stamp(sea, key, rows, q)
	else:
		_stamp(sea, key, [], q)
	if sea.detail < 1.5 or not sea.app.options.life:
		return
	# A single moving item at a counter, small enough to leave the door visible.
	var phase := tick * 2.1 + q.x * .18
	if path == 5:
		var mote := q + Vector2(roundf(sin(phase) * 4.), -13. + roundf(cos(phase)))
		sea.draw_rect(Rect2(mote, Vector2(1, 2)), Color("f5c8f4"))
	elif path == 6:
		sea.draw_rect(Rect2(q + Vector2(3, -3), Vector2(2, 1)), Color("ffcf6a") if sin(phase) > .2 else Color("e36233"))
	else:
		var sway := roundf(sin(phase) * sea.Wind.wind(tick, sea.map_data.seed, q))
		sea.line(q + Vector2(6, -5), q + Vector2(6 + sway, -2), Style.PIGMENTS[path][4])


func worksite(sea, plan: Dictionary, job: int, q: Vector2, v: Dictionary, clock: float) -> bool:
	var open: bool = v.alert < 0 and sea.app.options.life and sea.detail >= 1.45
	if open and job == 0 and sea.detail >= 2.:
		visitor(sea, q, plan, clock, sea.parish.dusk)
	if job == 0 and plan.crop == FISH:
		_stamp(sea, "catch", RACK, q)
		if open:
			var sway := roundf(sea.Wind.wind(clock, sea.map_data.seed, q) * sin(clock * 2.4))
			for x in [-3, 0, 3]:
				sea.line(q + Vector2(x, -5), q + Vector2(x + sway, -2), Color("f0deb6"))
	elif job == 0 and plan.crop == WINTER:
		_stamp(sea, "winter", CHILL, q)
	elif job == 0 and plan.crop != CORN:
		_stamp(sea, "basket", BASKET, q)
	elif job == 1 and plan.biome == 1:
		_stamp(sea, "saw", SAW, q)
		var cut: float = H.phase(v, 1, clock)
		var slide := roundf(sin(clock * 8.) * 2.) if open and cut >= .32 and cut < .57 else 0.
		sea.line(q + Vector2(slide - 3, -4), q + Vector2(slide + 4, -6), Color("cbd6c8"))
	elif job == 2 and plan.biome == 2:
		_stamp(sea, "stone", STONE, q)
	elif job == 2 and plan.crop == FISH:
		_stamp(sea, "net", NET, q)
	else:
		return false
	return true


func hands(sea, plan: Dictionary, job: int, beat: float, side: int, hand: Vector2) -> bool:
	var lift := roundf(sin(beat * TAU))
	if job == 7:
		var p := hand + Vector2(-1, -1)
		sea.draw_rect(Rect2(p, Vector2(3, 2)), Style.PALETTE.t)
		sea.draw_rect(Rect2(p, Vector2(3, 1)), PARCEL[plan.crop])
	elif job == 0 and plan.crop == FISH:
		sea.line(hand, hand + Vector2(3 * side, lift - 2), Color("ead18d"))
		sea.line(hand + Vector2(3 * side, lift - 2), hand + Vector2(3 * side, 0), Color("92c7c0"))
	elif job == 1 and plan.biome == 1:
		sea.line(hand - Vector2(side, 0), hand + Vector2((2 + lift) * side, -1), Color("d6af71"))
	elif job == 2 and plan.biome == 2:
		var head := hand + Vector2(side * 2, 2 * lift - 1)
		sea.line(hand, head, Color("704636"))
		sea.draw_rect(Rect2(head - Vector2(1, 0), Vector2(3, 2)), Color("86908b"))
		if beat > .24 and beat < .50:
			sea.draw_rect(Rect2(head + Vector2(side * roundf(beat * 7), -2), Vector2.ONE), Color("dbca9c"))
	elif job == 2 and plan.crop == FISH:
		sea.line(hand, hand + Vector2(2 * side, lift - 2), Color("ecd59e"))
		sea.line(hand + Vector2(2 * side, lift - 2), hand + Vector2(3 * side, 1), Color("bb9061"))
	elif job == 3 and plan.theme >= 0:
		var path: int = plan.support if plan.support >= 0 else plan.theme
		var tip := hand + Vector2(side, lift)
		var shade: Color = Style.PIGMENTS[path][4]
		sea.line(hand - Vector2(side, 0), tip, Color("e6b882"))
		sea.draw_rect(Rect2(tip + Vector2(0, -1), Vector2(2, 2)), shade)
		if path == 6 and lift > 0:
			sea.draw_rect(Rect2(tip + Vector2(2 * side, -2), Vector2.ONE), Color("ffbd52"))
	else:
		return false
	return true
