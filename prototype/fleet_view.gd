extends RefCounted
## The bow faces right in the broadside stamps. Upright end views keep the
## sails above the deck when following a north/south channel.
const Fleet = preload("res://fleet.gd")
const INK := Color("202b2e")
const PALETTE := {
	"#": INK, "d": Color("3c2e2a"), "b": Color("70462f"), "o": Color("99613a"),
	"t": Color("bd8651"), "h": Color("ecc27a"), "g": Color("ffd767"),
	"w": Color("fff2cc"), "p": Color("eadab1"), "s": Color("b6b694"),
	"v": Color("718988"), "a": Color("9acdbb"), "r": Color("b84c30")
}
const MERCHANT := [
	"..........#",
	".........#h##",
	".........#tCC##",
	".........#t###",
	".......###t#",
	"......#pwwth#",
	".....#ppwpthw#",
	"....#ppwwpthwp#",
	"...#pswwppthppp#",
	"...#swwppsthopps#",
	"..#sppppssht#sppp#",
	"..#ssssvvvbt##svvv#",
	"...#######otb######..#",
	".####htth#ob#hth#..##g#",
	"#thhttttooooooootttht#",
	".#toobbbboooobbtotob#",
	"..#Cccccccccccccccb#",
	"...#doboobbbobbbbd#",
	"....##############"
]
const CUTTER := [
	".............#",
	"............#g###",
	"............#tCCc###",
	"............#t######",
	"......#.....#t#",
	".....#h#..###t##",
	".....#to##hhttthh#",
	"....##t#pwwLLCwwps#",
	"...#Lct#wpLLCwwppss#",
	"..#CLct#pwLCCwpppss#",
	".#CLcct#wwLCwwppsss#...#",
	".#LLcct#ppLCwpwpssv#..#t#",
	".#Lcctt#ppCcwwppssv#..#hh#",
	"..####t##vCcvssvv##..#hpp#",
	"..#h#tt#d##tbt##b#..#tppss#",
	"#######d####ot#d#####hhh####.##",
	"#htbttoobdbdobbbttttttttth##hg#",
	".#tCCccCCccCCccCCccCCccCCcchh#",
	".#o#gh##gh##gh##gh##gh##gh#o#",
	"..#d##dd##dd##dd##dd##dd###",
	"...#bbbbbbbbbbbbbbbbbbbd#",
	"....####################"
]
const AT_SEA := [
	"......#",
	".....#g#",
	".....#t#",
	"....#otb#",
	"...#htoto#",
	"..#hCtCcoo#",
	"..#hCCCcbo#",
	".##hhtttob##",
	".#hCCCCccco#",
	".#hphtttoob#",
	"#hhhhhtttttt#",
	"#wwwwppppsss#",
	"#pwwwwppppss#",
	"#ppwwpppppss#",
	".#sppppppsv#",
	".#svsssvssv#",
	"..###ht####",
	"..#ottttoo#",
	"..#hgg###o#",
	"...#bobb#o#",
	"....#ddd##",
	".....###"
]
const INBOUND := [
	"....#####",
	"...#hhhto#",
	"..#tCcccco#",
	"..#obbbbbo#",
	".#ho###bbob#",
	".#ht#tg#bob#",
	"#hhhttthhhht#",
	"#wwwwppppsss#",
	"#pwwwwppppss#",
	"#ppwwpppppss#",
	".#sppppppsv#",
	".#svsssvssv#",
	".####ht#####",
	".#otttttoob#",
	"..#hCCccco#",
	"..#g#Ccc#g#",
	"...#b#h#b#",
	"...#othto#",
	"....#oto#",
	".....#g#",
	".....#t#",
	"......#"
]
var _hulls := {}


func _stamp(sea, f: int, trade: bool, end: int) -> Texture2D:
	var key := Vector3i(f, int(trade), end)
	if not _hulls.has(key):
		var pixels: Array = (
			MERCHANT if trade else CUTTER
		) if end == 0 else AT_SEA if end < 0 else INBOUND
		var colors := PALETTE.duplicate()
		var cloth: Color = sea.INKS[f]
		colors.merge({"C": cloth, "L": cloth.lightened(.36), "c": cloth.darkened(.32)})
		var width := 0
		for row in pixels:
			width = maxi(width, row.length())
		var image := Image.create(width, pixels.size(), false, Image.FORMAT_RGBA8)
		for y in pixels.size():
			for x in pixels[y].length():
				var pixel: String = pixels[y][x]
				if pixel != ".":
					if end and not trade and x in [5, 6, 7] and pixel in "wpsv":
						pixel = "C" if x < 7 else "c"
					image.set_pixel(x, y, colors[pixel])
		_hulls[key] = ImageTexture.create_from_image(image)
	return _hulls[key]


# Length interpolation on the previous tick's polyline avoids cutting across a
# headland even when the client receives just one update per second.
static func sample(ship: Dictionary, phase: float) -> Vector4:
	var trail: PackedVector2Array = ship.trail
	var at: Vector2 = ship.p
	var direction: Vector2 = ship.face
	if trail.size() > 1:
		var length := 0.
		for i in range(1, trail.size()):
			length += trail[i - 1].distance_to(trail[i])
		var left := length * clampf(phase, 0., 1.)
		for i in range(1, trail.size()):
			var delta := trail[i] - trail[i - 1]
			var section := delta.length()
			if section > 0. and (left <= section or i == trail.size() - 1):
				direction = delta / section
				at = trail[i - 1] + direction * minf(left, section)
				break
			left -= section
	return Vector4(at.x, at.y, direction.x, direction.y)

func _wake(sea, p: Vector2, heading: Vector2, moving: bool, phase: float) -> void:
	var across := heading.orthogonal()
	if not moving:
		across = Vector2.RIGHT
	for i in (3 if moving else 1):
		var age := fposmod(phase * .75 + i / 3., 1.)
		var foam := Color(.78, .95, .87, .58 * (1. - age))
		var center := p - heading * (age * 18. + 2.) if moving else p
		for side in [-1., 1.]:
			var point: Vector2 = center + across * side * (6. + age * 5.)
			if sea._water(Vector2i(point)):
				var trail: Vector2 = -heading * 6. + across * side * 3. if moving else across * side * 4.
				sea.line(point, point + trail, foam, 1.5)


func _draw_hull(sea, ship: Dictionary, p: Vector2, direction: Vector2, tick: float) -> void:
	var end := int(signf(direction.y)) if absf(direction.y) > 1.5 * absf(direction.x) else 0
	var left := end == 0 and direction.x < 0.
	var texture := _stamp(sea, ship.f, ship.trade, end)
	var size := texture.get_size()
	if end != 0 and ship.trade:
		size = (size * .82).round()
	var phase: float = tick + ship.base * .37
	if sea.detail >= .8:
		_wake(sea, p, direction, ship.trail.size() > 1, phase)
	var keel := Vector2(-floorf(size.x * .5), -size.y + (size.y * .4 if end else 2.))
	var corner := (p + keel + Vector2(0., sin(phase * 2.) * .85)).round()
	var rect := Rect2(corner, Vector2(-size.x if left else size.x, size.y))
	var tint := Color("dfc8ad") if ship.hp * 2 <= ship.hull else Color.WHITE
	sea.draw_texture_rect(texture, rect, false, tint)
	if ship.trade and ship.cargo > 0:
		var load := p + (Vector2(0., -1.) if end else Vector2(5. if left else -5., -5.))
		sea.draw_rect(Rect2(load + Vector2(-2, -1), Vector2(5, 3)), INK)
		sea.draw_rect(Rect2(load + Vector2(-1, -1), Vector2(3, 2)), PALETTE.g)
	if ship.hp * 2 <= ship.hull and sea.detail >= .9:
		for i in 3:
			var u := fposmod(tick + i / 3., 1.)
			var smoke := p + Vector2(u * 5., -5. - u * 12.)
			sea.draw_rect(Rect2(smoke.round(), Vector2(3, 3)), Color(INK, .55 * (1. - u)))


func _clash(sea, from: Vector2, to: Vector2, phase: float) -> void:
	var u := clampf(phase * 2.2, 0., 1.)
	if u < 1.:
		var dot := (from.lerp(to, u) - Vector2(0, sin(u * PI) * 5.)).round()
		sea.draw_rect(Rect2(dot - Vector2.ONE, Vector2(3, 3)), INK)
		sea.draw_rect(Rect2(dot, Vector2.ONE), PALETTE.w)
		if u < .45:
			sea.draw_circle(from, 5. - u * 8., PALETTE.g)
	else:
		var age := (phase - .45) / .55
		for n in 7:
			var ray := Vector2.from_angle(n * TAU / 7.)
			var tip := to + ray * (3. + 8. * age)
			sea.line(tip, tip + ray * 3., Color(PALETTE.w, 1. - age), 1.5)


func _receipt(sea, ship: Dictionary, p: Vector2, now: float) -> void:
	var age: float = now - ship.paid_on
	if (
		ship.pay <= 0 or age >= 1.8 or not sea.app.options.floaters or sea.app.hidden_hud
		or (ship.f != sea.app.me and sea.app.page != "watch")
	):
		return
	var pos := p - Vector2(9, 22. + 11. * age)
	var alpha := 1. - smoothstep(1.3, 1.8, age)
	var ink := Color(PALETTE.w, alpha)
	var icon: Texture2D = sea.app.icons.gold
	var span := clampf(22. / sea.factor, 8., 19.)
	sea.draw_texture_rect(icon, Rect2(pos.round(), Vector2.ONE * span), false, ink)
	var caption := "+" + str(ship.pay)
	var pen := (pos + Vector2(span, span * .85)).round()
	var size := roundi(span)
	sea.draw_string_outline(sea.app.bold, pen, caption, HORIZONTAL_ALIGNMENT_LEFT, -1., size, 2, Color(INK, alpha))
	sea.draw_string(sea.app.bold, pen, caption, HORIZONTAL_ALIGNMENT_LEFT, -1., size, ink)


func draw(sea) -> void:
	var s = sea.model.s
	var now: float = sea.clock
	var phase := clampf(now - s.t, 0., 1.)
	for ship in s.get("fleet", []):
		if not sea.visible_world.has_point(ship.p):
			continue
		var pose := sample(ship, phase)
		var p := Vector2(pose.x, pose.y).round()
		var direction := Vector2(pose.z, pose.w)
		if sea.overview:
			# At country scale, show our convoys and active encounters only.
			if ship.hp > 0 and (ship.f == sea.app.me or ship.has("shot")):
				var unit: float = 1. / sea.factor
				var col: Color = PALETTE.g if ship.trade else sea.INKS[ship.f]
				sea.draw_circle(p, 3.3 * unit, INK)
				sea.draw_circle(p, 2.2 * unit, col)
				sea.line(p, p + direction * 5. * unit, col, unit * 1.6)
			continue
		if ship.hp == 0:
			var elapsed: float = now - ship.until + Fleet.REBUILD
			if elapsed < 1.8:
				for i in 6:
					var plank := p + Vector2.from_angle(i * TAU / 6.) * (2. + elapsed * 6.)
					sea.line(plank, plank + Vector2(3, -1), Color(PALETTE.t, 1. - elapsed / 1.8), 2.)
			continue
		if sea.app.builder.picked == ship.base:
			sea.draw_arc(p, 18., .15, TAU - .15, 48, Color(PALETTE.w, .8), 1.2, true)
		_draw_hull(sea, ship, p, direction, now)
		if ship.has("shot"):
			_clash(sea, p, ship.shot, phase)
		_receipt(sea, ship, p, now)
