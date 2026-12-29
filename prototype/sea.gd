extends Node2D
## World in native pixel units. UI and labels are drawn on a second, sharp layer.
const M = preload("res://basin.gd")
const Game = preload("res://game.gd")
const INKS = [Color("ffca56"), Color("80c7eb"), Color("f88879"), Color("86deb1")]
const DARKEST = Color("172e2b")
const WHITE = Color("fff1cd")
var app
var parish = preload("res://parish.gd").new()
var wild = preload("res://wild.gd").new()
var day = preload("res://day.gd").new()
var terrain = preload("res://art/basin.png")
var sprites = {}
var frontier = preload("res://frontier_view.gd").new()
var rings = {}
var masks = []
var wave = []
var paths = {}
# The road curves baked into basin.png by coast.py (seed 623), in edge order.
const BENDS = [
	-7.276,
	-5.272,
	-6.997,
	-1.979,
	-7.248,
	6.077,
	6.669,
	2.564,
	5.698,
	5.793,
	7.063,
	-6.316,
	-3.258,
	-7.061,
	5.58,
	1.156,
	2.365,
	7.718,
	1.715,
	.757,
	2.959,
	-6.298,
	-6.823,
	6.962
]
# Lanes skirt the little islands. Each crossing has one unbroken water section.
const LANES = [4, -19, -17, 0, 0, -24, 0, -23, -26, 0, 0, 1, 0]
const MOORINGS = [
	Vector2(138, 242), Vector2(419, 133), Vector2(774, 245), Vector2(300, 242), Vector2(479, 38)
]
var clock = 0.
var model
var zoom = 1.
var factor = 1.
var focus = Vector2(416, 237)
var hover = -1
var active = -1


func setup(w):
	app = w
	show_behind_parent = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	frontier.setup(terrain, INKS)
	add_child(frontier)
	for radius in [10, 18, 28]:
		rings[radius] = make_ring(radius)
	for k in ["keep", "town", "house"]:
		for i in 4:
			load_sprite(k + str(i))
	for k in ["mill", "tower", "store", "cart", "boat", "beacon", "beacon_cold", "person0", "person1"]:
		load_sprite(k)
	var land = Image.create(terrain.get_width(), terrain.get_height(), false, Image.FORMAT_RGBA8)
	for i in 21:
		masks.append(load("res://art/regions/%d.png" % i).get_image())
		var mask: Image = masks.back()
		mask.convert(Image.FORMAT_RGBA8)
		var id = Image.create(mask.get_width(), mask.get_height(), false, Image.FORMAT_RGBA8)
		id.fill(Color8(i, 0, 0))
		land.blit_rect_mask(
			id, mask, Rect2i(Vector2i.ZERO, mask.get_size()), Vector2i(M.BOUNDS[i]) + Vector2i(150, 150)
		)
	for n in M.EDGES.size():
		cache_path(n, land)
	var r = RandomNumberGenerator.new()
	r.seed = 81
	var img = terrain.get_image()
	wild.setup(self)
	parish.setup(self)
	day.setup(self)
	for i in 1850:
		var pos = Vector2(r.randi_range(-80, 910), r.randi_range(-45, 525))
		var tone = img.get_pixelv(Vector2i(pos) + Vector2i(150, 150))
		if tone.b > tone.r + .17 and tone.g < .65:
			wave.append([pos, r.randf_range(.3, 2.0), r.randf_range(0., 6.28), r.randi_range(1, 5)])


func load_sprite(k):
	sprites[k] = load("res://art/village/" + k + ".png")


func make_ring(radius):
	var height = roundi(radius * .34) + 2
	var img = Image.create(radius * 2 + 1, height * 2 + 1, false, Image.FORMAT_RGBA8)
	for step in 256:
		var v = Vector2.from_angle(step * TAU / 256.) * Vector2(radius, height)
		img.set_pixelv(Vector2i(v.round()) + Vector2i(radius, height), Color.WHITE)
	return ImageTexture.create_from_image(img)


func site_ring(i, f, p):
	var radius = 10 if f < 0 and i != 20 else (28 if i == f * 5 else 18)
	var tex: Texture2D = rings[radius]
	var pos = p - (tex.get_size() * .5).floor()
	draw_texture(tex, pos + Vector2.DOWN, Color(DARKEST, .85))
	draw_texture(tex, pos, Color("ffed9a") if i == active else Color(WHITE, .81))


func path_id(a, b):
	return mini(a, b) * 32 + maxi(a, b)


func cache_path(n, land):
	var e = M.EDGES[n]
	var a: Vector2 = M.SITES[e[0]]
	var b: Vector2 = M.SITES[e[1]]
	var steps = roundi(a.distance_to(b))
	var side = Vector2(a.y - b.y, b.x - a.x).normalized()
	var points = PackedVector2Array()
	var first = -1
	var last = -1
	for j in steps + 1:
		var u = float(j) / steps
		var p = a.lerp(b, u)
		if n < BENDS.size():
			p = (p + Vector2(.5, 1) * (sin(PI * u) * BENDS[n] + sin(3. * PI * u) * 2.)).floor()
		else:
			p = (p + side * sin(PI * u) * LANES[n - BENDS.size()]).round()
			if land.get_pixelv(Vector2i(p) + Vector2i(150, 150)).a == 0:
				if first < 0:
					first = j
				last = j
		points.append(p)
	var route = {
		"from": e[0], "points": points, "first": first, "last": last, "ice": null, "offset": Vector2.ZERO
	}
	if first >= 0:
		cache_ice(route, land)
	paths[path_id(e[0], e[1])] = route


func cache_ice(route, land):
	# Rasterize once, trimming every pixel to the shoreline, even in narrow inlets.
	var pts = route.points
	var lo = Vector2i(pts[route.first].min(pts[route.last])) - Vector2i(15, 15)
	var hi = Vector2i(pts[route.first].max(pts[route.last])) + Vector2i(15, 15)
	var tex = Image.create(hi.x - lo.x, hi.y - lo.y, false, Image.FORMAT_RGBA8)
	for j in range(route.first, route.last + 1):
		var center = Vector2i(pts[j]) - lo
		var radius = 5. + sin(j * .68) * .8 + sin(j * .27) * .65
		for x in range(-10, 11):
			for y in range(-10, 11):
				var p = center + Vector2i(x, y)
				if p.x < 0 or p.y < 0 or p.x >= tex.get_width() or p.y >= tex.get_height():
					continue
				if land.get_pixelv(p + lo + Vector2i(150, 150)).a > 0:
					continue
				var d = sqrt(x * x + y * y)
				var noise = posmod(p.x * 47 + p.y * 13 + p.x * p.y * 11, 79)
				var edge = radius - d + noise * .015
				var c = Color.TRANSPARENT
				if edge > 1.6:
					c = Color("b2e3ea") if posmod(p.x + 3 * p.y, 13) > 3 else Color("c4eef0")
					if posmod(p.x + 2 * p.y + floori(p.x * .38) * 2, 24) < 2:
						c = Color("89c7d8")
					if noise < 5:
						c = Color("f3ffff")
				elif edge > .4:
					c = Color("ecfff9")
				elif edge > -.9:
					c = Color("599db6")
				elif noise < 4 and edge > -3.:
					c = Color("b4e8e9")
				else:
					continue
				var prev = tex.get_pixelv(p)
				if prev.a == 0 or (edge > .4 and prev.r < .4) or edge > 1.6:
					tex.set_pixelv(p, c)
	route.offset = Vector2(lo)
	route.ice = ImageTexture.create_from_image(tex)


func world(q):
	return (q - app.size * .5) / factor + focus


func screen(q):
	return ((q - focus) * factor + app.size * .5).round()


func rescale(p, z):
	var q = world(p)
	zoom = clampf(z, 1, 4.8)
	change()
	focus += q - world(p)
	change()


func change():
	factor = maxf(app.size.x / 864., app.size.y / 486.) * zoom
	var half = app.size * .5 / factor
	var slack = Vector2(maxf(0, 427 - half.x), maxf(0, 249 - half.y))
	var mid = Vector2(416, 237)
	focus = focus.clamp(mid - slack, mid + slack)


func at(p):
	var q = world(p)
	var best = -1
	var score = INF
	for i in 21:
		var v = q - M.SITES[i]
		var d = absf(v.x) * absf(v.x) + pow(maxf(0, absf(v.y + 7) - 7), 2)
		if d < score and d < maxf(23, 42 / factor) ** 2:
			best = i
			score = d
	if best != -1:
		return best
	for i in 21:
		var off = (q - M.BOUNDS[i]).floor()
		if off.x < 0 or off.y < 0 or off.x >= masks[i].get_width() or off.y >= masks[i].get_height():
			continue
		if masks[i].get_pixelv(Vector2i(off)).a > .05:
			return i
	return -1


func line(a, b, col, w = 1.):
	draw_line(a.round(), b.round(), col, w)


func dash(a, b, col, density = 6):
	var dist = a.distance_to(b)
	for j in range(0, int(dist) - 2, density):
		var pt = a.lerp(b, float(j) / dist)
		line(pt, pt + (b - a).normalized() * 2, col)


func sprite(k, pos, tint = Color.WHITE):
	var tex = sprites[k]
	draw_texture(tex, (pos - Vector2(floor(tex.get_width() / 2.), tex.get_height())).round(), tint)


func shade(p, w):
	var c = Color("13262b63")
	draw_rect(Rect2((p + Vector2(-w + 3, -4)).round(), Vector2(2 * w, 5)), c)
	line(p + Vector2(1 - w, 1), p + Vector2(w + 1, 1), c)


func flag(p, team, long_flag):
	var col = INKS[team]
	var height = 15 if long_flag else 11
	var tip = p - Vector2(0, height)
	line(p, tip, DARKEST, 2)
	line(p + Vector2.LEFT, tip + Vector2.LEFT, Color("b79963"))
	draw_rect(Rect2(tip - Vector2(1, 2), Vector2(2, 2)), WHITE)
	var length = 14 if long_flag else 9
	for x in range(1, length + 1):
		var a = Vector2(x, round(sin(x * .48 - clock * 3.) * x * .085))
		var h = (8 if long_flag else 6) - maxi(0, x - length + 3)
		line(tip + a, tip + a + Vector2(0, h), col.darkened(.53), 1)
		line(tip + a, tip + a + Vector2(0, h - 2), col * (.84 + .12 * sin(x * .5 - clock * 3)), 1)
		if x < length - 3:
			line(tip + a, tip + a, col.lightened(.28))
	if long_flag:
		var mark = tip + Vector2(6, 3)
		if team == 0:
			line(mark - Vector2(2, 1), mark + Vector2.DOWN, DARKEST)
			line(mark + Vector2.DOWN, mark + Vector2(2, -1), DARKEST)
		elif team == 1:
			draw_rect(Rect2(mark - Vector2.ONE, Vector2(3, 3)), WHITE)
		elif team == 2:
			line(mark - Vector2(0, 2), mark + Vector2(0, 2), WHITE)
		else:
			line(mark + Vector2(-1, 2), mark + Vector2(1, -2), DARKEST)


func smoke(p):
	for j in 6:
		var t = fposmod(clock * .46 + j / 6. + p.x * .124, 1.)
		var pos = p + Vector2(t * 6 + sin(11 * t + clock * 2.) * 1.4, -12 * t)
		var s = 1 + floor(t * 2.7)
		draw_rect(Rect2(pos.round(), Vector2(s, s)), Color(.94, .93, .77, .53 * (1. - t)))


func building(i, f, p):
	var home = i == f * 5
	var key = str(f)
	shade(p, 20 if home else 13)
	if home:
		for pos in [Vector2(-23, -6), Vector2(24, -5), Vector2(-17, 4), Vector2(17, 5)]:
			sprite("house" + key, p + pos)
		sprite("keep" + key, p)
		flag(p - Vector2(3, 38), f, true)
		smoke(p + Vector2(22, -19))
		smoke(p + Vector2(-21, -19))
	else:
		sprite("house" + key, p + Vector2(-12, 2))
		sprite("town" + key, p)
		flag(p - Vector2(7, 22), f, false)
		smoke(p + Vector2(6, -17))
	var b = model.s.build[i]
	if b > 0:
		var an = p + Vector2(31 if home else 17, 2)
		sprite(["", "mill", "store", "tower"][b], an)
		if b == 1:
			var ax = an + Vector2(0, -17)
			for n in 4:
				var vec = Vector2.from_angle(clock * .82 + n * PI / 2)
				line(ax, ax + vec * 11, Color("4a3729"))
				line(ax + vec * 4, ax + vec * 11, Color("e7d3a5"), 2)
	if model.s.f[f].cards[8] and b > 0:
		for k in 4:
			var t = fposmod(clock * .55 + k * .25, 1)
			draw_rect(
				Rect2((p + Vector2(12 + 4 * k, -18 - 10 * t)).round(), Vector2.ONE), Color(1, .82, .3, 1. - t)
			)


func bridge(h):
	var r = paths[path_id(h.a, h.b)]
	if r.ice:
		draw_texture(r.ice, r.offset)


func point_on(r, a, u):
	return r.points[roundi((u if a == r.from else 1. - u) * (r.points.size() - 1))]


func track(r, a, c, strong = false):
	var pts = r.points
	for j in range(2, pts.size() - 3, 5 if strong else 7):
		if strong:
			line(pts[j], pts[j + 3], Color("152523c4"), 2.5)
		line(pts[j], pts[j + 3], c)
	if not strong:
		return
	for u in [.42, .72]:
		var tip = point_on(r, a, u)
		var dir = (tip - point_on(r, a, u - .09)).normalized()
		var side = Vector2(dir.y, -dir.x)
		for dx in [-1, 1]:
			var tail = tip - dir * 5 + side * dx * 3.5
			line(tail, tip, DARKEST, 4)
			line(tail, tip, c, 2)


func walking_town(p, j, u):
	var phase = app.now() * 5.4
	var lift = smoothstep(0., .12, minf(u, 1. - u))
	var deck = p - Vector2(0, lift * (11. + sin(phase * 2.) * 1.1))
	shade(p, 14)
	for d in [-1, 1]:
		var hip = deck + Vector2(d * 7, -1)
		var knee = hip + Vector2(7 * d, 3 + sin(phase) * d) * lift
		var foot = p + Vector2(12 * d + cos(phase) * 4, -maxf(0, sin(phase) * d) * 4) * lift
		for pair in [[hip, knee], [knee, foot]]:
			line(pair[0], pair[1], Color("362a25"), 4)
			line(pair[0], pair[1], Color("bd8249"), 2)
		draw_rect(Rect2(knee.round() - Vector2(1, 1), Vector2(3, 3)), Color("f6cf7b"))
		line(foot - Vector2(2, 0), foot + Vector2(3, 0), DARKEST, 2)
	line(deck - Vector2(13, 0), deck + Vector2(13, 0), Color("3f3025"), 3)
	sprite("town" + str(j.f), deck)
	flag(deck - Vector2(7, 22), j.f, false)


func convoy(j):
	var r = paths[path_id(j.a, j.b)]
	var u = clampf((app.now() - j.start) / (j.end - j.start), 0, 1)
	var idx = roundi((u if j.a == r.from else 1. - u) * (r.points.size() - 1))
	var p = r.points[idx]
	if j.kind == Game.MOVE:
		walking_town(p, j, u)
		return
	var at_sea = idx >= r.first and idx <= r.last and not model.iced(j.a, j.b)
	if at_sea:
		line(p - Vector2(9, 0), p + Vector2(9, 0), Color("b5e7de"))
		sprite("boat", p + Vector2(0, 1))
		flag(p - Vector2(3, 15), j.f, false)
	elif j.kind == Game.ATTACK:
		for n in 3:
			sprite("person" + str((int(app.now() * 7) + n) % 2), p + Vector2((n - 1) * 4, n % 2 * 3))
		flag(p + Vector2(1, -7), j.f, false)
	else:
		sprite("cart", p)
		flag(p - Vector2(3, 7), j.f, false)


func _draw():
	if not is_instance_valid(app):
		return
	model = app.game
	if not model:
		return
	var t = clock
	var s = model.s
	var origin_px = (app.size * .5 - focus * factor).round()
	frontier.position = origin_px
	frontier.scale = Vector2.ONE * factor
	frontier.sync(model, app.claim_preview, zoom)
	draw_set_transform(origin_px, 0., Vector2.ONE * factor)
	for w in wave:
		var phase = w[2] + t * w[1]
		var light = sin(phase)
		if light > .12:
			var q = w[0] + Vector2(sin(phase * .8) * 2, cos(.9 * phase))
			line(q, q + Vector2(w[3], 0), Color(.62, .83, .76, light * (.36 - .0025 * app.options.soft)))
	if app.options.life:
		wild.paint(self)
	parish.begin(self)
	for i in range(24, M.EDGES.size()):
		var e = M.EDGES[i]
		var emph = active in e
		track(paths[path_id(e[0], e[1])], e[0], Color("fff0c2bf") if emph else Color("ebf6e45c"))
	for h in s.bridges:
		bridge(h)
	for a in MOORINGS:
		var q = a + Vector2(cos(clock * .19 + a.x) * 9, sin(clock * 2 + a.y))
		line(q - Vector2(9, 0), q + Vector2(10, 0), Color("acd8ce90"))
		sprite("boat", q)
	if active >= 0:
		var origin = model.route(app.me, active)
		if origin >= 0 and s.who[active] != app.me:
			track(paths[path_id(origin, active)], origin, Color("ffdf87"), true)
	var moving = []
	for j in s.jobs:
		if j.a != j.b:
			if j.kind == Game.MOVE:
				moving.append(j.a)
			track(paths[path_id(j.a, j.b)], j.a, INKS[j.f], true)
	for i in 21:
		var p = M.SITES[i]
		var f = s.who[i]
		if i == hover or i == active:
			site_ring(i, f, p)
		if i in moving:
			shade(p, 10)
			continue
		if i == 20:
			shade(p, 12)
			sprite("beacon" if s.t >= Game.OPEN else "beacon_cold", p)
			if f >= 0:
				flag(p + Vector2(14, -6), f, true)
		elif f >= 0:
			parish.yard(self, i, true)
			building(i, f, p)
			parish.yard(self, i, false)
		else:
			var j = model.job_at(i)
			if j and j.kind == 0 and app.now() > j.start + 4:
				parish.img(self, "scaff", p)
			line(p + Vector2(-4, 1), p + Vector2(5, 1), Color("705739"), 2)
			line(p + Vector2(0, -7), p, DARKEST, 2)
			line(p + Vector2(-3, -6), p + Vector2(3, -6), Color("6e4834"), 4)
			line(p + Vector2(-3, -7), p + Vector2(3, -7), Color("d9ab6d"), 2)
		if i < 20 and f >= 0 and i != f * 5 and i in model.adj[f * 5] and model.alive(f):
			var travel = fposmod(app.now() + i * .41, 15.) / 15.
			if travel < .93:
				var q = point_on(paths[path_id(i, f * 5)], i, travel / .93)
				sprite("cart", q)
	parish.finish(self)
	for j in s.jobs:
		if j.a != j.b:
			convoy(j)
	if app.options.day:
		day.paint(self)
	for k in 13 if app.options.life else 0:
		var pt = Vector2(
			fposmod(t * 11 + k * 172, 1020) - 80, 105 + sin(k * 3.31 + t * .3) * 11 + fposmod(k * 97, 285)
		)
		var y = round(sin(k * 6 + t * 5) * 2)
		for v in [-1, 1]:
			line(pt, pt + Vector2(v * 3, y), Color("fffaebd8"))
