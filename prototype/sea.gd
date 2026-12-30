extends Node2D
## World in native pixel units. UI and labels are drawn on a second, sharp layer.
const M = preload("res://basin.gd")
const Game = preload("res://game.gd")
const Heraldry = preload("res://heraldry.gd")
var INKS: Array = Heraldry.PALETTE
var color_order := PackedInt32Array(range(Heraldry.COUNT))
var _colors := PackedInt32Array()
var _flags := []
var banners: Array[Texture2D] = []
const Wind = preload("res://weather.gd")
var _cloth: Array[Texture2D] = []
var _side := 0
const ROOF = [0x502c27ff, 0x823728ff, 0xa84429ff, 0xd15b2bff, 0xea803bff, 0xffba66ff]
# Five rows of five pixels. Each flag keeps a distinct motif when hues look similar.
const CRESTS = [
	[0, 17, 10, 4, 0],
	[0, 14, 10, 14, 0],
	[4, 4, 4, 4, 4],
	[1, 2, 4, 8, 16],
	[4, 14, 4, 21, 14],  # Anchor
	[17, 10, 4, 10, 17],
	[0, 31, 0, 31, 0],
	[4, 14, 31, 4, 4],
	[17, 21, 31, 14, 0],
	[10, 10, 10, 10, 10],
	[4, 4, 31, 4, 4],
	[0, 4, 10, 17, 0],
	[16, 8, 4, 2, 1],
	[21, 31, 14, 10, 27],  # Tower
	[14, 8, 8, 8, 14],
	[17, 0, 4, 0, 17]
]
const BLOCK = 256
const Landscape = preload("res://maps/landscape.gd")
const DARKEST = Color("172e2b")
const WHITE = Color("fff1cd")
var app
var districts = preload("res://districts.gd").new()
var walls = preload("res://walls.gd").new()
var structures = preload("res://structures_view.gd").new()
var battle = preload("res://battle_view.gd").new()
var siege_scene := preload("res://sack_view.gd").new()
var card_style = preload("res://card_style.gd").new()
var _plot_revision := -1
var _match_id := 0
var parish = preload("res://parish.gd").new()
var wild = preload("res://wild.gd").new()
var forest = preload("res://forest.gd").new()
var day = preload("res://day.gd").new()
const CLASSIC_TERRAIN = preload("res://art/basin.png")
const GRID = Vector2i(280, 160)
var world_scale := 1
var cell_size := 3
var world_size := Vector2(840, 480)
var visible_world := Rect2()
var visible_sites := PackedInt32Array()
var _visible_ferries := []
var moving := {}
var overview := false
var detail := 1.0
var edges: Array
var terrain: Texture2D = CLASSIC_TERRAIN
var sites: Array
var map_data
var classic := true
var _coast: Image
var _tiles := PackedByteArray()
var _reserved := {}
var _crossings := {}
var _visible_roads := []
const Surf = preload("res://surf.gd")
const Freight = preload("res://freight.gd")
var surf: Surf
var flotilla = preload("res://fleet_view.gd").new()
var sprites = {}
var frontier = preload("res://frontier_view.gd").new()
var rings = {}
var crests := []
var markers := {}
var _home_frame: ImageTexture
var masks = []
var wave := [] # Visible reflection anchors for Day.
var paths = {}
# Classic ferry lanes skirt the little islands. All land roads use Landscape.path_point.
const LANE_START = 24
const LANES = [4, -19, -17, 0, 0, -24, 0, -23, -26, 0, 0, 1, 0]
var clock = 0.
var model
var zoom = 1.
var factor = 1.
var focus = Vector2(416, 237)
var hover = -1
var active = -1


func sync_identity(game):
	var state: Dictionary = game.s
	var side := int(Wind.direction(game.map_data.seed))
	if _colors == state.colors and _flags == state.flags and side == _side:
		return
	if _colors != state.colors:
		color_order = Heraldry.order(state.colors)
		INKS = Heraldry.inks(state.colors)
		var new_dyes := PackedInt32Array()
		for dye in color_order:
			if dye >= Heraldry.COUNT and not markers.has(dye):
				new_dyes.append(dye)
		if new_dyes:
			for kind in ["keep", "town", "house"]:
				_extra_roofs(kind, new_dyes)
			_make_markers(new_dyes)
	banners.resize(state.flags.size())
	_cloth.resize(state.flags.size())
	for f in state.flags.size():
		var bytes: PackedByteArray = state.flags[f]
		var changed: bool = f >= _flags.size() or _flags[f] != bytes
		if changed:
			banners[f] = Heraldry.texture(bytes)
		if changed or side != _side or _colors[f] != state.colors[f] and bytes.is_empty():
			_cloth[f] = Heraldry.cloth(bytes, INKS[f], CRESTS[f], side)
	_colors = state.colors.duplicate()
	_flags = state.flags.duplicate(true)
	_side = side


func setup(w):
	app = w
	if frontier.get_parent() == self:
		set_world(app.game.map_data)
		return
	show_behind_parent = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	frontier.setup(terrain, INKS)
	add_child(frontier)
	districts.setup(self)
	for radius in [10, 18, 28]:
		rings[radius] = make_ring(radius)
	for k in ["keep", "town", "house"]:
		for i in 4:
			load_sprite(k + str(i))
		_extra_roofs(k)
	_make_markers()
	for k in ["mill", "tower", "store", "cart", "boat", "beacon", "beacon_cold", "person0", "person1"]:
		load_sprite(k)
	_coast = Image.create(terrain.get_width(), terrain.get_height(), false, Image.FORMAT_RGBA8)
	for i in M.BOUNDS.size():
		masks.append(load("res://art/regions/%d.png" % i).get_image())
		var mask: Image = masks.back()
		mask.convert(Image.FORMAT_RGBA8)
		_coast.blit_rect_mask(
			mask, mask, Rect2i(Vector2i.ZERO, mask.get_size()), Vector2i(M.BOUNDS[i]) + Vector2i(150, 150)
		)
	set_world(app.game.map_data)


func set_world(data, ready_image: Image = null):
	map_data = data
	classic = data.classic
	sites = data.sites
	edges = data.edges
	_plot_revision = -1
	_match_id = 0
	world_scale = data.scale
	cell_size = 3 * world_scale
	world_size = Vector2(GRID * cell_size)
	_tiles = data.tiles
	terrain = (
		CLASSIC_TERRAIN
		if classic
		else Landscape.paint(_tiles, sites, data.seed, data.scale, data.edges, ready_image)
	)
	frontier.set_world(terrain, world_scale)
	districts.set_world(self)
	active = -1
	hover = -1
	paths.clear()
	_reserved.clear()
	_crossings.clear()
	moving.clear()
	for n in edges.size():
		cache_path(n)
	if not classic:
		for site in sites:
			_reserve(Rect2i(Vector2i(site) - Vector2i(27, 24), Vector2i(54, 48)))
	if not surf:
		surf = Surf.new()
		add_child(surf)
	surf.setup(self)
	forest.setup(self)
	wild.setup(self)
	parish.setup(self)
	day.setup(self)
	reset_camera()


func sync_plots(game):
	if game == null or game.map_data != map_data:
		return
	if _plot_revision == game.plot_revision and _match_id == game.get_instance_id():
		return
	_plot_revision = game.plot_revision
	_match_id = game.get_instance_id()
	if sites == game.positions and edges.size() == map_data.edges.size() + game.new_roads.size():
		return
	sites = game.positions
	edges = map_data.edges + game.new_roads
	paths.clear()
	_crossings.clear()
	for n in edges.size():
		var e = edges[n]
		if e[1] in game.adj[e[0]]:
			cache_path(n)
	parish.setup(self)
	change()


func region_at(p: Vector2) -> int:
	if classic:
		for i in masks.size():
			var off := Vector2i((p - M.BOUNDS[i]).floor())
			if Rect2i(Vector2i.ZERO, masks[i].get_size()).has_point(off) and masks[i].get_pixelv(off).a > .05:
				return i
		return -1
	if p.x < 0 or p.y < 0 or p.x >= world_size.x or p.y >= world_size.y:
		return -1
	return map_data.regions[floori(p.y / cell_size) * GRID.x + floori(p.x / cell_size)] - 1


func _water(p: Vector2i) -> bool:
	if classic:
		return _coast.get_pixelv(p + Vector2i(150, 150)).a == 0
	if p.x < 0 or p.y < 0 or p.x >= world_size.x or p.y >= world_size.y:
		return true
	return _tiles[p.y / cell_size * GRID.x + p.x / cell_size] == 0


# Check the entire animation footprint, including drift, wakes and following young.
func _clear_patch(p: Vector2i, extent: Vector2i, dry: bool) -> bool:
	var lo := p - extent
	var hi := p + extent
	if dry and (lo.x < 0 or lo.y < 0 or hi.x >= world_size.x or hi.y >= world_size.y):
		return false
	if hi.x < 0 or hi.y < 0 or lo.x >= world_size.x or lo.y >= world_size.y:
		return not dry
	lo = (lo / cell_size).max(Vector2i.ZERO)
	hi = (hi / cell_size).min(GRID - Vector2i.ONE)
	for y in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			if (_tiles[y * GRID.x + x] != 0) != dry:
				return false
	return true


func find_patch(r: RandomNumberGenerator, extent: Vector2i, dry: bool) -> Vector2:
	var limit := GRID * cell_size - extent - Vector2i.ONE
	for attempt in 120:
		var p := Vector2i(r.randi_range(extent.x, limit.x), r.randi_range(extent.y, limit.y))
		if dry and _tiles[p.y / cell_size * GRID.x + p.x / cell_size] not in [1, 2]:
			continue
		if not _clear_patch(p, extent, dry):
			continue
		var area := Rect2i(p - extent, extent * 2 + Vector2i.ONE)
		var free := true
		var block := p / BLOCK
		for other in _reserved.get(block, []):
			if area.intersects(other):
				free = false
				break
		if free and (dry or not _overlaps_crossing(area)):
			_reserve(area)
			return Vector2(p)
	return Vector2.INF


func _reserve(area: Rect2i) -> void:
	# Expand the lookup by the largest moving footprint, then test exact bounds.
	_index_area(_reserved, area.grow(76), area)


func _index_area(index: Dictionary, rect: Rect2i, item) -> void:
	var lo := rect.position / BLOCK
	var hi := rect.end / BLOCK
	for y in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			var block := Vector2i(x, y)
			if not index.has(block):
				index[block] = []
			index[block].append(item)


# Check nearby crossing segments without building a pixel path for every road.
func _overlaps_crossing(area: Rect2i) -> bool:
	var center := Vector2(area.get_center())
	var radius := Vector2(area.size).length() * .5 + 12. + world_scale * 8.
	for route in _crossings.get(area.get_center() / BLOCK, []):
		var closest := Geometry2D.get_closest_point_to_segment(center, route.a, route.b)
		if center.distance_squared_to(closest) <= radius * radius:
			return true
	return false


func load_sprite(k):
	sprites[k] = load("res://art/village/" + k + ".png")


func _extra_roofs(kind: String, dyes := PackedInt32Array(range(4, Heraldry.COUNT))) -> void:
	# Only the six tile colours vary. Keep stone, timber, lamps and alpha intact.
	var base: Image = sprites[kind + "0"].get_image()
	base.convert(Image.FORMAT_RGBA8)
	var tiles := []
	for y in base.get_height():
		for x in base.get_width():
			var tone := ROOF.find(base.get_pixel(x, y).to_rgba32())
			if tone >= 0:
				tiles.append(Vector3i(x, y, tone))
	for f in dyes:
		var ink := Heraldry.tone(f)
		var ramp := [
			Color("202431").lerp(ink, .18),
			Color("202431").lerp(ink, .36),
			Color("202431").lerp(ink, .55),
			ink.darkened(.19),
			ink,
			ink.lerp(WHITE, .57)
		]
		var img := base.duplicate() as Image
		for pos in tiles:
			img.set_pixel(pos.x, pos.y, ramp[pos.z])
		sprites[kind + str(f)] = ImageTexture.create_from_image(img)


func _make_markers(dyes := PackedInt32Array(range(Heraldry.COUNT))) -> void:
	var tower := [
		".....#####.....",
		"####.#www#.####",
		"#ww#.#xxx#.#ww#",
		"#xx###xxx###xx#",
		"#xxxxxxxxxxxxx#",
		"##xxxxxxxxxxx##",
		".#xx#xxxxx#xx#.",
		".#xxxxxxxxxxx#.",
		".#xxx#####xxx#.",
		".#xxx#...#xxx#.",
		".#xxx#...#xxx#.",
		".#############.",
		"....#######....",
		"......###......",
		".......#......."
	]
	var town := [".###.", "#xxx#", "#xxx#", "#xxx#", ".###."]
	var beacon := [
		".....#.....",
		"....#w#....",
		"...#www#...",
		"..#wwwww#..",
		".#########.",
		"...#wxw#...",
		"...#####...",
		"...#xxx#...",
		"..#xxxxx#..",
		"..#xxxxx#..",
		".#########."
	]
	for f in dyes:
		var color := Heraldry.tone(f)
		markers[f] = [_badge(town, color), _badge(tower, color), _badge(beacon, color)]
	if crests:
		return
	# Trace the actual battlements once, including the notch over the gate.
	var halo := Image.create(19, 19, false, Image.FORMAT_RGBA8)
	for y in tower.size():
		for x in tower[y].length():
			if tower[y][x] != ".":
				halo.fill_rect(Rect2i(x, y + 1, 5, 3), Color("fff2cbd9"))
				halo.fill_rect(Rect2i(x + 1, y, 3, 5), Color("fff2cbd9"))
	_home_frame = ImageTexture.create_from_image(halo)
	for f in Heraldry.COUNT:
		var symbol := Image.create(5, 5, false, Image.FORMAT_RGBA8)
		for y in 5:
			for x in 5:
				if CRESTS[f][y] & (16 >> x):
					symbol.set_pixel(x, y, DARKEST)
		crests.append(ImageTexture.create_from_image(symbol))
	markers[-1] = [_badge(town, WHITE), null, _badge(beacon, WHITE)]
	markers[-2] = [null, null, _badge(beacon, Color("788f9b"))]


func _badge(rows: Array, ink: Color) -> ImageTexture:
	var img := Image.create(rows[0].length(), rows.size(), false, Image.FORMAT_RGBA8)
	var palette := {"#": Color("14232b"), "x": ink, "w": WHITE, ".": Color.TRANSPARENT}
	for y in rows.size():
		for x in rows[y].length():
			img.set_pixel(x, y, palette[rows[y][x]])
	return ImageTexture.create_from_image(img)


func make_ring(radius):
	var height = roundi(radius * .34) + 2
	var img = Image.create(radius * 2 + 1, height * 2 + 1, false, Image.FORMAT_RGBA8)
	for step in 256:
		var v = Vector2.from_angle(step * TAU / 256.) * Vector2(radius, height)
		img.set_pixelv(Vector2i(v.round()) + Vector2i(radius, height), Color.WHITE)
	return ImageTexture.create_from_image(img)


func site_ring(i, f, p):
	var radius = 10 if f < 0 and i != Game.BEACON else (28 if i == model.capital(f) else 18)
	var tex: Texture2D = rings[radius]
	var pos = p - (tex.get_size() * .5).floor()
	draw_texture(tex, pos + Vector2.DOWN, Color(DARKEST, .85))
	draw_texture(tex, pos, Color("ffed9a") if i == active else Color(WHITE, .81))


func path_id(a, b):
	return app.game.edge(a, b)


# Endpoints and bounds are cheap even for a thousand roads. Generate geometry
# only when a ship, an order or a visible crossing actually needs it.
func cache_path(n: int):
	var e = edges[n]
	var a: Vector2 = sites[e[0]]
	var b: Vector2 = sites[e[1]]
	var key = path_id(e[0], e[1])
	var route = {
		"from": e[0],
		"to": e[1],
		"a": a,
		"b": b,
		"index": n,
		"steps": maxi(1, roundi(a.distance_to(b))),
		"bounds": Rect2(a, b - a).abs().grow(28 + world_scale * 8),
		"dashes": {},
		"ice": null
	}
	paths[key] = route
	var crossing = n >= LANE_START if classic else map_data.waterways.has(key)
	if app.game.map_data == map_data and not app.game.s.plots.is_empty():
		crossing = app.game.cross(e[0], e[1])
	route.water = crossing
	if crossing and not classic:
		_index_area(_crossings, Rect2i(route.bounds).grow(100), route)


func _path_point(r, u: float) -> Vector2:
	if not classic or r.index < LANE_START or r.index - LANE_START >= LANES.size():
		return Landscape.path_point(r.a, r.b, r.index, u, world_scale).round()
	var p: Vector2 = r.a.lerp(r.b, u)
	var side: Vector2 = r.a.direction_to(r.b).orthogonal()
	return (p - side * sin(PI * u) * LANES[r.index - LANE_START]).round()


# Keep the ice in short cross-sections, not a texture as large as the bounding
# box of a diagonal crossing. Cut each bank back to water, including islets.
func cache_ice(r):
	var body := PackedVector2Array()
	var rim := PackedVector2Array()
	var flecks := PackedVector2Array()
	var prev := _path_point(r, 0.)
	for j in range(1, r.steps + 1):
		var p := _path_point(r, float(j) / r.steps)
		var normal := prev.direction_to(p).orthogonal()
		prev = p
		if normal == Vector2.ZERO or not _water(Vector2i(p)):
			continue
		var width := 5. + sin(j * .68) * .8 + sin(j * .27) * .65
		var a := p - normal * width
		var b := p + normal * width
		while a.distance_squared_to(p) > .25 and not _water(Vector2i(a.round())):
			a += normal
		while b.distance_squared_to(p) > .25 and not _water(Vector2i(b.round())):
			b -= normal
		rim.append(a.round())
		rim.append(b.round())
		body.append(a.lerp(p, .18).round())
		body.append(b.lerp(p, .18).round())
		if j % 7 < 2:
			flecks.append(a.lerp(p, .35).round())
			flecks.append(p.lerp(b, .38).round())
	r.ice = [rim, body, flecks]


func world(q):
	return (q - app.size * .5) / factor + focus


func screen(q):
	return ((q - focus) * factor + app.size * .5).round()


func rescale(p, z):
	var q = world(p)
	zoom = clampf(z, 1, 4.8 * world_scale)
	change()
	focus += q - world(p)
	change()


func reset_camera():
	zoom = 1.
	focus = Vector2(416, 237) if classic else world_size * .5
	change()
	queue_redraw()


func change():
	zoom = clampf(zoom, 1., 4.8 * world_scale)
	detail = zoom / world_scale
	var view: Vector2 = app.size
	if world_scale > 1:
		# Keep every capital between the top and bottom HUD bands at full
		# extent. Release this inset continuously as the player zooms in.
		var margin = 1.0 - smoothstep(1., 1.75, zoom)
		view -= Vector2(30, 184) * margin
	var fit = view / (Vector2(864, 486) if classic else world_size + Vector2(72, 36))
	var base = minf(fit.x, fit.y)
	factor = maxf(.001, base * zoom)
	var previously_overview := overview
	overview = detail < .4 or factor < .48
	if overview and not previously_overview and app.moving < 0:
		app.selected = -1
	var half = app.size * .5 / factor
	var mid = Vector2(416, 237) if classic else world_size * .5
	var extent = Vector2(427, 249) if classic else mid + Vector2(42, 60)
	var slack = (extent - half).max(Vector2.ZERO) if zoom > 1. else Vector2.ZERO
	focus = focus.clamp(mid - slack, mid + slack)
	frontier.cover(half - terrain.get_size() * .5 + (focus - mid).abs() + Vector2.ONE)
	frontier.texture_filter = (
		CanvasItem.TEXTURE_FILTER_LINEAR if factor < .95 else CanvasItem.TEXTURE_FILTER_NEAREST
	)
	visible_world = Rect2(focus - half, half * 2).grow(85)
	visible_sites.clear()
	for i in sites.size():
		if visible_world.has_point(sites[i]):
			visible_sites.append(i)
	_visible_ferries.clear()
	_visible_roads.clear()
	for route in paths.values():
		if visible_world.intersects(route.bounds):
			_visible_roads.append(route)
			if route.water:
				_visible_ferries.append(route)


# HUDs use the same flag as the map, including the player's own design.
# Use the seat's crest only when no custom cloth was submitted.
func draw_banner(canvas: CanvasItem, f: int, bounds: Rect2):
	if f < 0 or f >= crests.size():
		return
	canvas.draw_rect(bounds.grow(1), DARKEST)
	if f < banners.size() and banners[f]:
		canvas.draw_texture_rect(banners[f], bounds, false)
		return
	canvas.draw_rect(bounds, INKS[f])
	var span := Vector2.ONE * roundf(bounds.size.y * .72)
	canvas.draw_texture_rect(crests[f], Rect2((bounds.get_center() - span * .5).round(), span), false)


func marker_flag(p: Vector2) -> Rect2:
	return Rect2(p.round() + Vector2(-25 if _side < 0 else 7, -12), Vector2(18, 14))


# Only the standard of a standing capital reaches outside the city hit box.
# Let the city under the cursor, if there is one, win before trying the cloth.
func flag_at(p: Vector2) -> int:
	var g = app.game
	# Input can arrive after changing maps but before the first draw.
	# Never read the previous world's cached banner from the new slot.
	if g != model or g.map_data != map_data or sites.size() != g.positions.size():
		return -1
	var q: Vector2 = world(p)
	for f in g.seats:
		var i: int = g.capital(f)
		if g.s.who[i] != f or moving.has(i):
			continue
		var center: Vector2 = g.positions[i]
		if overview:
			if marker_flag(screen(center)).has_point(p):
				return i
		else:
			if parish.standard(self, i, true).box.has_point(q):
				return i
	return -1


func at(p):
	var q = world(p)
	var best = -1
	var score = maxf(29, 42 / factor) ** 2
	for i in visible_sites:
		if i == Game.BEACON and not app.game.s.beacon:
			continue
		if i != Game.BEACON and app.game.s.who[i] < 0 and not app.game.job_at(i):
			continue
		var v = q - sites[i]
		if v.x * v.x >= score:
			continue
		var dy = maxf(0, absf(v.y + 7) - 7)
		var d = v.x * v.x + dy * dy
		if d < score:
			best = i
			score = d
	return best


func line(a, b, col, w = 1.):
	draw_line(a.round(), b.round(), col, w)


func sprite(k, pos, tint = Color.WHITE, left := false):
	var tex: Texture2D = sprites[k]
	var origin: Vector2 = (pos - Vector2(floor(tex.get_width() * .5), tex.get_height())).round()
	if k == "cart":
		forest.draw(tex, origin, roundi(pos.y), left)
	elif left:
		draw_texture_rect(tex, Rect2(origin, Vector2(-tex.get_width(), tex.get_height())), false, tint)
	else:
		draw_texture(tex, origin, tint)


func shade(p, w):
	var c = Color("13262b63")
	draw_rect(Rect2((p + Vector2(-w + 3, -4)).round(), Vector2(2 * w, 5)), c)
	line(p + Vector2(1 - w, 1), p + Vector2(w + 1, 1), c)


func _fly(tip: Vector2, world_pos: Vector2, f: int, size: float):
	if f < 0 or f >= _cloth.size():
		return
	var gust := absf(Wind.wind(clock, map_data.seed, world_pos))
	var phase: float = clock * 3.65 + gust * .75 - _side * world_pos.x * .025 - world_pos.y * .017
	var step := floori(fposmod(phase, TAU) * Heraldry.FRAMES / TAU) % Heraldry.FRAMES
	var frame := Vector2(Heraldry.FRAME)
	var top := tip + Vector2(0. if _side > 0 else -frame.x, -3.) * size
	draw_texture_rect_region(_cloth[f], Rect2(top, frame * size), Rect2(frame.x * step, 0., frame.x, frame.y))


func flag(p, team, long_flag):
	var tip: Vector2 = (p - Vector2(0, 15 if long_flag else 11)).round()
	line(p, tip, DARKEST, 2)
	line(p + Vector2.LEFT, tip + Vector2.LEFT, Color("b79963"))
	draw_rect(Rect2(tip - Vector2(1, 2), Vector2(2, 2)), WHITE)
	_fly(tip, p, team, 1. if long_flag else .6)
	draw_rect(Rect2(tip - Vector2(1, 0), Vector2(1, 12 if long_flag else 7)), INKS[team])


func roof_flag(p: Vector2, f: int, height := 8, lift := 0):
	var tip := p - Vector2(0, height + lift)
	draw_rect(Rect2(tip + Vector2(-.5, -1), Vector2(1, height + lift + 2)), DARKEST)
	_fly(tip, p, f, height / 19.)
	draw_rect(Rect2(tip + Vector2(-.5, -1), Vector2(1, 1)), INKS[f])


func smoke(p):
	if detail < .9:
		return
	var gust := Wind.wind(clock, map_data.seed, p)
	var phase: float = clock * .42 + p.x * .124 + p.y * .093
	for j in 5:
		var age := fposmod(phase + j * .2, 1.)
		var drift := age * (gust * (4. + age * 10.) + sin(phase * 3. - age * 8.))
		var pos: Vector2 = p + Vector2(drift, -age * 12.)
		var size := 1 + floori(age * 3.)
		draw_rect(Rect2(pos.round(), Vector2(size + 1, size)), Color(.94, .93, .80, .43 * (1. - age)))


func building(i, f, p):
	var home = i == model.capital(f)
	var key = str(color_order[f])
	shade(p, 20 if home else 13)
	if detail < .62:
		sprite(("keep" if home else "town") + key, p)
		parish.banner(self, i, f, home)
		return
	var quiet: bool = model.s.villages[i].alert < 0
	var b = model.s.build[i]
	var job = model.job_at(i)
	var plan = parish.spots[i]
	var annex: int = job.opt if job and job.kind == Game.BUILD else b
	parish.annexes(self, i, p, f, home, key, annex)
	if home:
		sprite("keep" + key, p)
		if quiet and plan:
			if plan.wings & 1:
				smoke(p + Vector2(22, -19))
			if plan.hall_site and model.s.f[f].era % 8 == 5:
				smoke(p + Vector2(-19, -27))
	else:
		sprite("town" + key, p)
		if quiet:
			smoke(p + Vector2(6, -17))
	parish.banner(self, i, f, home)
	var site: Vector2 = p + Vector2(31 if home else 17, 2)
	if job and job.kind == Game.BUILD and parish.solid(self, i, site):
		var tex: Texture2D = (
			structures.mill_body() if job.opt == Game.Works.MILL
			else sprites.store if job.opt == Game.Works.STORE else sprites.tower
		)
		var corner := site - Vector2(floorf(tex.get_width() * .5), tex.get_height())
		var progress: float = (app.now() - job.start) / maxf(1., job.end - job.start)
		parish.raise_frame(self, tex, Rect2(corner.round(), tex.get_size()), progress)
		return
	if b > 0:
		if b == Game.Works.MILL:
			structures.mill(self, site.round(), clock)
		else:
			sprite("store" if b == Game.Works.STORE else "tower", site)
	if model.s.f[f].cards[8] and b > 0:
		for k in 4:
			var t = fposmod(clock * .55 + k * .25, 1)
			draw_rect(
				Rect2((p + Vector2(12 + 4 * k, -18 - 10 * t)).round(), Vector2.ONE), Color(1, .82, .3, 1. - t)
			)


func bridge(h):
	var r = paths[path_id(h.a, h.b)]
	if not visible_world.intersects(r.bounds):
		return
	if r.ice == null:
		cache_ice(r)
	if r.ice[0].is_empty():
		return
	draw_multiline(r.ice[0], Color("e3fff7"), 2.4)
	draw_multiline(r.ice[1], Color("99d4e4"), 2.)
	if not r.ice[2].is_empty():
		draw_multiline(r.ice[2], Color("ccf0ee"), 1.)


func point_on(r, a, u):
	return _path_point(r, u if a == r.from else 1. - u)


func track(r, a, c, strong = false):
	if not visible_world.intersects(r.bounds):
		return
	var stride := clampi(ceili(.8 / detail), 1, world_scale)
	var key = stride if strong else 0
	if not r.dashes.has(key):
		var points := PackedVector2Array()
		var length := 3 * stride
		for j in range(2, r.steps + 1 - length, (5 if strong else 7) * stride):
			var p := _path_point(r, float(j) / r.steps)
			if not strong and not classic and not _water(Vector2i(p)):
				continue
			var q := _path_point(r, float(j + length) / r.steps)
			if not strong and not classic and not _water(Vector2i(q)):
				continue
			points.append(p)
			points.append(q)
		r.dashes[key] = points
	var pts: PackedVector2Array = r.dashes[key]
	if pts.is_empty():
		return
	if strong:
		draw_multiline(pts, Color("152523c4"), 2.5 * stride)
	draw_multiline(pts, c, stride)
	if not strong:
		return
	for u in [.42, .72]:
		var tip = point_on(r, a, u)
		var dir = (tip - point_on(r, a, u - .09)).normalized()
		var side = Vector2(dir.y, -dir.x)
		for dx in [-1, 1]:
			var tail = tip - dir * 5 * stride + side * dx * 3.5 * stride
			line(tail, tip, DARKEST, 4 * stride)
			line(tail, tip, c, 2 * stride)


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
	sprite("town" + str(color_order[j.f]), deck)
	flag(deck - Vector2(7, 22), j.f, false)


# The road is pixel-snapped. Record only sustained turns, halfway through any
# vertical stretch. Reversing a trip then follows exactly the same bends.
# All four sprites face right in the art. A turn at 0 means start facing left.
func _road_turns(r) -> PackedFloat32Array:
	var turns := PackedFloat32Array()
	var steps := mini(r.steps, 64)
	var extreme := _path_point(r, 0.).x
	var first := 0
	var last := 0
	var heading := 0.
	for i in range(1, steps + 1):
		var x := _path_point(r, float(i) / steps).x
		var dx := x - extreme
		if dx == 0.:
			last = i
			continue
		if signf(dx) != heading:
			if absf(dx) < 2.:
				continue
			if heading != 0.:
				turns.append((first + last) * .5 / steps)
			elif dx < 0.:
				turns.append(0.)
			heading = signf(dx)
		first = i
		last = i
		extreme = x
	if heading == 0. and (r.b.x < r.a.x or (r.b.x == r.a.x and r.b.y < r.a.y)):
		turns.append(0.)
	return turns


func _faces_left(r, start: int, u: float) -> bool:
	if not r.has("turns"):
		r.turns = _road_turns(r)
	var left: bool = start != r.from
	var t := 1. - u if left else u
	for turn in r.turns:
		if t < turn:
			break
		left = not left
	return left


func _arrival(j) -> int:
	if j.kind == Game.SETTLE:
		# A founding order includes both the trip and building on the new plot.
		return j.start + maxi(1, roundi((j.end - j.start) * .54))
	return j.end


func convoy(j):
	var r = paths[path_id(j.a, j.b)]
	var stop := _arrival(j)
	if j.kind == Game.SETTLE and app.now() >= stop:
		return
	var u = clampf((app.now() - j.start) / maxf(1., stop - j.start), 0, 1)
	if not visible_world.intersects(r.bounds):
		return
	var p = point_on(r, j.a, u)
	var vehicle := Freight.ROAD
	if not overview and j.kind != Game.MOVE:
		vehicle = Freight.transfer(self, r, j.a, u, j.f)
		if vehicle == Freight.RELAY:
			return
	if not visible_world.has_point(p):
		return
	if overview:
		var half = Vector2.ONE * 2.5 / factor
		draw_rect(Rect2(p - half, half * 2.), DARKEST)
		draw_rect(Rect2(p - half * .6, half * 1.2), INKS[j.f])
		return
	if j.kind == Game.MOVE:
		walking_town(p, j, u)
		return
	var left := _faces_left(r, j.a, u)
	if vehicle == Freight.SEA:
		line(p - Vector2(9, 0), p + Vector2(9, 0), Color("b5e7de"))
		sprite("boat", p + Vector2(0, 1), Color.WHITE, left)
		flag(p + Vector2(1 if left else -1, -15), j.f, false)
	else:
		sprite("cart", p, Color.WHITE, left)
		flag(p + Vector2(4 if left else -3, -7), j.f, false)


# The same breadth-first supply tree that funds a town determines its next
# stop. Visit edges, not just towns, so a long road stays busy mid-screen.
func _traffic(s):
	var routes := {}
	for route in _visible_roads:
		var a: int = route.from
		var b: int = route.to
		var f: int = s.who[a]
		if f < 0 or s.who[b] != f or moving.has(a) or moving.has(b):
			continue
		if not routes.has(f):
			routes[f] = model._network(f).via
		var via: PackedInt32Array = routes[f]
		if via[a] == b:
			_shuttle(a, b)
		elif via[b] == a:
			_shuttle(b, a)


func _shuttle(i: int, home: int):
	if model.s.villages[i].alert >= 0 or model.s.villages[home].alert >= 0:
		return
	# A 15-second leg includes a short stop to unload at either end.
	var trip := fposmod(app.now() + i * .41, 30.)
	var travel := fposmod(trip, 15.) / 15.
	var r = paths[path_id(i, home)]
	var start := i if trip < 15. else home
	var u := minf(1., travel / .93)
	var vehicle := Freight.transfer(self, r, start, u)
	if vehicle == Freight.RELAY or travel >= .93:
		return
	var q = point_on(r, start, u)
	sprite("boat" if vehicle == Freight.SEA else "cart", q, Color.WHITE, _faces_left(r, start, u))


func _town_dots(s) -> PackedInt32Array:
	# At continent scale, many town centres can be closer than a flag's
	# width. Thin only quiet foreign dots. World-aligned bins stay put during
	# a pan and never affect city picking, territory or the actual orders.
	var dots := PackedInt32Array()
	var sparse: bool = factor * get_viewport_transform().get_scale().x < .17
	const BIN := 256.
	var taken := {}
	var orders := {}
	if sparse:
		for j in s.jobs:
			orders[j.a] = true
			orders[j.b] = true
		for f in model.seats:
			var seat: int = model.capital(f)
			if s.who[seat] == f:
				taken[Vector2i(sites[seat] / BIN)] = true
		if s.beacon:
			taken[Vector2i(sites[Game.BEACON] / BIN)] = true
	for i in visible_sites:
		var f: int = s.who[i]
		if i == Game.BEACON or i in moving or i == model.capital(f):
			continue
		if i != active and i != hover:
			if f < 0:
				continue
			if sparse and f != app.me and i not in orders:
				var key := Vector2i(sites[i] / BIN)
				if key in taken:
					continue
				taken[key] = true
		dots.append(i)
	return dots


func _draw_overview(s):
	# Screen-sized silhouettes remain legible even on a 7,560-pixel map.
	# Draw the objectives last so a neighbouring town cannot hide a capital.
	draw_set_transform(Vector2.ZERO, 0., Vector2.ONE)
	# At the widest zoom a neighbour can be as little as ten pixels away.
	# Paint all cloth first so no flag can cover another city's marker.
	for f in model.seats:
		var i: int = model.capital(f)
		if s.who[i] != f or not visible_world.has_point(sites[i]):
			continue
		var mast: Vector2 = screen(sites[i]).round() + Vector2(_side * 8, -10)
		draw_rect(Rect2(mast - Vector2(1, 1), Vector2(2, 13)), DARKEST)
		draw_rect(Rect2(mast - Vector2(0, 1), Vector2(1, 12)), INKS[f])
		_fly(mast, sites[i], f, .75)
	for i in _town_dots(s):
		_draw_marker(i, s.who[i], 0)
	for f in model.seats:
		var i = model.capital(f)
		if s.who[i] == f and visible_world.has_point(sites[i]):
			_draw_marker(i, f, 1)
	if s.beacon and visible_world.has_point(sites[Game.BEACON]):
		_draw_marker(Game.BEACON, s.who[Game.BEACON] if s.t >= model.open_at else -2, 2)


func _draw_marker(i: int, f: int, kind: int) -> void:
	var tex: Texture2D = markers[color_order[f] if f >= 0 else f][kind]
	var pos: Vector2 = screen(sites[i])
	var home: bool = kind == 1 and f == app.me
	var size := tex.get_size()
	if home:
		# Keep the home castle readable even with the smallest interface.
		var side := maxf(size.x, roundf(11. / get_viewport_transform().get_scale().x))
		size = Vector2.ONE * side
	var rect := Rect2((pos - size * .5).round(), size)
	if home:
		draw_texture_rect(_home_frame, rect.grow(roundf(size.x * 2. / 15.)), false)
	if i == hover or i == active:
		draw_rect(rect.grow(3), DARKEST, false, 3.)
		draw_rect(rect.grow(3), WHITE, false, 1.)
	draw_texture_rect(tex, rect, false)


func _plot_roads(s):
	if s.plots.is_empty():
		return
	for i in visible_sites:
		if s.who[i] < 0 or i == Game.BEACON:
			continue
		for j in model.adj[i]:
			if j <= i or s.who[j] != s.who[i] or j == Game.BEACON:
				continue
			if not (s.plots.has(i) or s.plots.has(j)) or model.cross(i, j):
				continue
			var route = paths[path_id(i, j)]
			if not route.has("trail"):
				var trail := PackedVector2Array()
				var steps := maxi(3, ceili(route.steps / 8.))
				for n in steps + 1:
					trail.append(_path_point(route, float(n) / steps))
				route.trail = trail
			draw_polyline(route.trail, Color("604e3888"), 3.)
			draw_polyline(route.trail, Color("cfad77d5"), 1.8)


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
	app.layers.sync(self)
	frontier.sync(model, battle.preview(self), zoom)
	draw_set_transform(origin_px, 0., Vector2.ONE * factor)
	surf.sync(self, origin_px)
	forest.begin(self)
	day.ground(self)
	if app.options.life and detail >= .6 and not overview:
		wild.paint(self)
	parish.begin(self)
	if not overview:
		_plot_roads(s)
	for path in _visible_ferries if active >= 0 or detail >= .8 else []:
		if s.who[path.from] < 0 or s.who[path.to] < 0:
			continue
		var emph = active == path.from or active == path.to
		if not emph and detail < .8:
			continue
		track(path, path.from, Color("fff0c2bf") if emph else Color("ebf6e45c"))
	for h in s.bridges:
		bridge(h)
	flotilla.draw(self)
	if active >= 0 and model.job_at(active).get("kind", -1) != Game.ATTACK:
		var origin: int = model.route(app.me, active)
		if app.page == "" and app.get("march") != null:
			var base: int = app.march.source if app.march.source >= 0 else app.march_origin
			if base >= 0:
				origin = base if (base in model.adj[active] and model._network(app.me).linked[base]
					and model.front_access.allows(model, app.me, base, active)) else -1
		if origin >= 0 and s.who[active] != app.me:
			track(paths[path_id(origin, active)], origin, Color("ffdf87"), true)
	if active >= 0 and not overview and app.get("combat") != null:
		app.combat.preview_help(self, active)
	moving.clear()
	for j in s.jobs:
		if j.a != j.b and j.kind != Game.ATTACK:
			if j.kind == Game.MOVE:
				moving[j.a] = true
			track(paths[path_id(j.a, j.b)], j.a, INKS[j.f], true)
	districts.sync(origin_px)
	if not overview:
		walls.draw(self)
	for i in visible_sites if not overview else []:
		var p = sites[i]
		var f = s.who[i]
		if (not s.beacon and i == Game.BEACON) or (i != Game.BEACON and f < 0 and not model.job_at(i)):
			continue
		if i == hover or i == active:
			site_ring(i, f, p)
		if i in moving:
			shade(p, 10)
			continue
		if i == 20:
			shade(p, 12)
			sprite("beacon" if s.t >= model.open_at else "beacon_cold", p)
			if f >= 0:
				flag(p + Vector2(14, -6), f, true)
		elif f >= 0:
			card_style.ground(self, i, f, p)
			if detail >= .62:
				parish.yard(self, i, true)
			building(i, f, p)
			if detail >= .62:
				parish.yard(self, i, false)
			card_style.crown(self, i, f, p)
		else:
			var j = model.job_at(i)
			if j and j.kind == Game.SETTLE and app.now() >= _arrival(j) and detail >= .62:
				var tex: Texture2D = sprites["town" + str(color_order[j.f])]
				var corner: Vector2 = p - Vector2(floorf(tex.get_width() * .5), tex.get_height())
				var start := _arrival(j)
				var progress: float = (app.now() - start) / maxf(1., j.end - start)
				parish.raise_frame(self, tex, Rect2(corner.round(), tex.get_size()), progress)
				continue
			line(p + Vector2(-4, 1), p + Vector2(5, 1), Color("705739"), 2)
			line(p + Vector2(0, -7), p, DARKEST, 2)
			line(p + Vector2(-3, -6), p + Vector2(3, -6), Color("6e4834"), 4)
			line(p + Vector2(-3, -7), p + Vector2(3, -7), Color("d9ab6d"), 2)
	if app.options.life and detail >= .62 and not overview:
		_traffic(s)
	parish.finish(self)
	structures.paint(self)
	model.nomads.draw(self)
	if app.options.day:
		day.paint(self)
	if not overview and app.options.life and detail >= .8 and parish.dusk < .75:
		_flight(t)
	siege_scene.paint(self)
	battle.routes(self)
	for j in s.jobs:
		if j.kind == Game.ATTACK:
			battle.paint(self, j)
		elif j.a != j.b:
			convoy(j)
	if app.page == "":
		app.builder.preview(self)
	if overview:
		_draw_overview(s)


# A few staggered flocks glide during lulls. A leader and its followers
# share one course but rest their wings on different beats.
func _flight(t: float):
	for k in 7 * world_scale:
		var side := -1 if k % 3 == 1 else 1
		var phase := t * .26 + k * 3.31
		var x := fposmod(side * t * (10 + k % 5) + k * 271, world_size.x + 180) - 90
		var y := 84 + sin(phase) * 16 + fposmod(k * 197, world_size.y - 161)
		var lead := Vector2(x, y)
		if not visible_world.has_point(lead):
			continue
		var plumage := Color("ffeecdcb") if k % 3 != 1 else Color("453f36b8")
		for j in (3 if k % 3 == 0 else 1):
			var p := (lead + Vector2(-side * j * 10, j * 5 + sin(phase * 2. + j) * 2)).round()
			var beat := phase * 19. + j * 2.6
			var flap := roundf(sin(beat) * 2.) if sin(phase * 2. + j) > -.32 else -1.
			for wing in [-1, 1]:
				var tip := p + Vector2(wing * 3, flap)
				line(p, tip, plumage)
				if detail > 2.:
					line(tip, tip + Vector2(wing, 1), Color("3b4148aa"))
			draw_rect(Rect2(p, Vector2(2, 1)), plumage)
