extends RefCounted
## Visual masonry only. The area bonus remains entirely in Works.
## Call in the world transform, behind the towns and structures.
const RIM := [
	Vector2i(-14, 12),
	Vector2i(-20, 5),
	Vector2i(-20, -6),
	Vector2i(-14, -14),
	Vector2i(14, -14),
	Vector2i(20, -6),
	Vector2i(20, 5),
	Vector2i(14, 12),
	Vector2i(5, 14),
	Vector2i(-5, 14)
]
const ORIGIN := Vector2i(26, 32)
const MARGIN := Vector2i(6, 17)
const SHADOW := Color("17292965")
const PALETTE := {
	"#": Color("202b2e"),
	"0": Color("394548"),
	"1": Color("536060"),
	"2": Color("7e8275"),
	"3": Color("aca78e"),
	"4": Color("d7c9a3"),
	"5": Color("fbe8b9"),
	"b": Color("543829"),
	"t": Color("a27042"),
	"h": Color("edb668"),
	"g": Color("ffda7d")
}

# A snapshot of finished forts. The drawing cache never retains a match or its state.
var _match_id := -1
var _land_rev := -1
var _window := Rect2()
var _area := Rect2()
var _rows: Array[PackedByteArray] = []
var _forts := []
var _links: Array[Vector2i] = []
var _spans := {}
var _yards := {}
var _blocks: Image
var _walk: Image
var _towers: Array[Image] = []
var _gate: Image


func draw(sea) -> void:
	if sea.overview:
		return
	var view: Rect2 = sea.visible_world
	_sync(sea.model, view)
	if _forts.is_empty():
		return
	if not _blocks:
		_prepare()
	for pair in _links:
		var a = _forts[pair.x]
		var b = _forts[pair.y]
		if not Rect2(a.pos, b.pos - a.pos).abs().grow(16).intersects(view):
			continue
		_span(sea, a, b)
	for fort in _forts:
		if view.has_point(fort.pos):
			_yard(sea, fort)


func _sync(g, view: Rect2) -> void:
	var s = g.s
	var id: int = g.get_instance_id()
	if id != _match_id:
		_spans.clear()
		_yards.clear()
	# Keep a full link length beyond the scrolling margin. This catches edges
	# crossing the view even when both ends are off screen on a large map.
	var width: float = 2. * g.Works.fort_radius(g, 3)
	var changed := id != _match_id or not _window.encloses(view)
	if changed or _window.get_area() > view.grow(width).get_area():
		changed = true
		_window = view.grow(width * .4)
		_area = _window.grow(width + 26.)
		_match_id = id
		_rows.clear()
	# Fresh network snapshots can replace dictionaries at the same tick.
	# Compare the actual render fields, including completion and level transitions.
	var n := 0
	for b in s.works:
		if b.kind != g.Works.FORT or not _area.has_point(b.pos) or b.f < 0 or b.end > s.t:
			continue
		var rank: int = g.Works.level(g, b)
		if n == _forts.size():
			_forts.append(null)
		var prev = _forts[n]
		if changed or not prev or prev.pos != b.pos or prev.f != b.f or prev.rank != rank:
			changed = true
			_forts[n] = {
				"pos": b.pos,
				"f": b.f,
				"rank": rank,
				"radius": g.Works.fort_radius(g, rank),
				"mask": -1
			}
		n += 1
	if _forts.size() != n:
		_forts.resize(n)
		changed = true
	if not changed and s.land_rev == _land_rev:
		return
	# The world can have millions of cells changing far from these forts.
	# Compare the local rows in native code before retracing many corridors.
	if n >= 12:
		var dirty := _land_changed(g)
		if not changed and not dirty:
			_land_rev = s.land_rev
			return
	else:
		_rows.clear()
	if s.land_rev != _land_rev:
		for fort in _forts:
			fort.mask = -1
		_land_rev = s.land_rev
	_connect(g, width)


func _land_changed(g) -> bool:
	var grid = g.frontier.grid
	var land: PackedByteArray = g.s.land
	var lo := Vector2i((_area.position / grid.STEP).floor()).max(Vector2i.ZERO)
	var hi := Vector2i((_area.end / grid.STEP).ceil()).min(Vector2i(grid.W, grid.H))
	var changed := _rows.is_empty()
	if changed:
		_rows.resize(hi.y - lo.y)
	for y in range(lo.y, hi.y):
		var offset: int = y * grid.W
		var row := land.slice(offset + lo.x, offset + hi.x)
		if changed or row != _rows[y - lo.y]:
			changed = true
			_rows[y - lo.y] = row
	return changed


# Use a minimum spanning forest. Only look in neighbouring bins, and test the
# expensive land corridor after cheaper distance, country and cycle checks.
func _connect(g, width: float) -> void:
	_links.clear()
	if _forts.size() < 2:
		return
	var bins := {}
	var choices: Array[Vector3] = []
	var parent := PackedInt32Array()
	for i in _forts.size():
		parent.append(i)
		var a = _forts[i]
		var cell := Vector2i((a.pos / width).floor())
		for y in range(cell.y - 1, cell.y + 2):
			for x in range(cell.x - 1, cell.x + 2):
				var key := Vector3i(x, y, a.f)
				if not bins.has(key):
					continue
				for j in bins[key]:
					var b = _forts[j]
					var d: float = a.pos.distance_squared_to(b.pos)
					var reach: float = a.radius + b.radius
					if d > 0. and d <= reach * reach:
						choices.append(Vector3(d, j, i))
		var key := Vector3i(cell.x, cell.y, a.f)
		if not bins.has(key):
			bins[key] = []
		bins[key].append(i)
	choices.sort()
	# Intersecting segments have midpoints no more than one bin apart.
	bins.clear()
	for candidate in choices:
		var pair := Vector2i(int(candidate.y), int(candidate.z))
		var root_a := _root(parent, pair.x)
		var root_b := _root(parent, pair.y)
		if root_a == root_b:
			continue
		var a = _forts[pair.x]
		var b = _forts[pair.y]
		if not g.Works.can_link(g, a.f, a.pos, b.pos):
			continue
		var cell := Vector2i(((a.pos + b.pos) * .5 / width).floor())
		if _crosses(bins, cell, pair):
			continue
		if not bins.has(cell):
			bins[cell] = []
		bins[cell].append(pair)
		_links.append(pair)
		parent[root_b] = root_a


func _root(parent: PackedInt32Array, i: int) -> int:
	while i != parent[i]:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i


func _crosses(bins: Dictionary, cell: Vector2i, pair: Vector2i) -> bool:
	var a: Vector2 = _forts[pair.x].pos
	var b: Vector2 = _forts[pair.y].pos
	for y in range(cell.y - 1, cell.y + 2):
		for x in range(cell.x - 1, cell.x + 2):
			var key := Vector2i(x, y)
			if not bins.has(key):
				continue
			for other in bins[key]:
				if pair.x == other.x or pair.x == other.y or pair.y == other.x or pair.y == other.y:
					continue
				var c: Vector2 = _forts[other.x].pos
				var d: Vector2 = _forts[other.y].pos
				if Geometry2D.segment_intersects_segment(a, b, c, d) != null:
					return true
	return false


# Small pixel stamps. Light comes from the upper left, as on the gatehouse.
func _stone(rows: Array) -> Image:
	var img := Image.create(rows[0].length(), rows.size(), false, Image.FORMAT_RGBA8)
	for y in rows.size():
		for x in rows[y].length():
			var key: String = rows[y][x]
			if key != ".":
				img.set_pixel(x, y, PALETTE[key])
	return img


func _prepare() -> void:
	_blocks = _stone(
		[
			"####################",
			"44445334444534344445",
			"23222232223222222322",
			"34433343343333434334",
			"23332233332333223332",
			"11011101101110111011",
			"10000100011101001110"
		]
	)
	# A view down the length of the parapet. Stagger the two rows of
	# crenellations so they stay distinct on a north-south wall.
	_walk = _stone(
		[
			".#43231#.",
			"##43321#.",
			"#5#3221#.",
			"#4#3321##",
			"##4332#4#",
			".#4322#3#",
			".#33231##",
			"##43221#.",
			"#5#3321#.",
			"#4#2231##",
			"##4332#4#",
			".#4322#3#"
		]
	)
	_towers = [
		_stone(
			[
				"##.#.##",
				"#5###3#",
				"#43331#",
				"#21210#",
				".#332#.",
				".#4#1#.",
				".#3g1#.",
				"#43321#",
				"#21110#",
				"#######"
			]
		),
		_stone(
			[
				"....g....",
				"...###...",
				"..#4tb#..",
				".#httbb#.",
				"#########",
				"#5444332#",
				"#2112110#",
				".#43331#.",
				".#4#3#1#.",
				".#3g3g1#.",
				".#42331#.",
				"#4333211#",
				"#1111010#",
				"#########"
			]
		),
		_stone(
			[
				"....g....",
				"...#h#...",
				"..#ghb#..",
				".#hhtbb#.",
				"#htbbbbt#",
				"#########",
				"#5444332#",
				"#4#gg#31#",
				"#4#tt#31#",
				"#3333221#",
				"#3211121#",
				"#3211011#",
				"#########"
			]
		)
	]
	_gate = _stone(
		[
			"###.###.###",
			"#5###5###3#",
			"#443343332#",
			"#212112110#",
			".#43###31#.",
			".#4#btb#1#.",
			".#g#t#t#g#.",
			".#3#b#b#1#.",
			"##3#t#h#1##",
			"#21#b#b#10#",
			"###21111###"
		]
	)


func _stamp(img: Image, tile: Image, foot: Vector2i) -> void:
	var size := tile.get_size()
	var pos := foot - Vector2i(size.x / 2, size.y - 1)
	img.fill_rect(Rect2i(pos.x + 1, foot.y, size.x + 1, 2), SHADOW)
	img.blit_rect_mask(tile, tile, Rect2i(Vector2i.ZERO, size), pos)


# All raster work is at native resolution, once per distinct segment shape.
func _masonry(img: Image, a: Vector2i, b: Vector2i, rank: int) -> void:
	if a.y > b.y:
		var swap := a
		a = b
		b = swap
	var v := b - a
	var n := maxi(absi(v.x), v.y)
	if n < 1:
		return
	var height := 5 + rank
	var step := Vector2(v) / n
	var start := Vector2(a)
	if absi(v.x) * 3 < v.y * 2:
		var face := Vector2i(3, height - 1)
		for i in n + 1:
			var p := Vector2i((start + step * i).round()) - face
			img.fill_rect(Rect2i(p + Vector2i(3, 1), Vector2i(7, 2)), SHADOW)
			img.blit_rect_mask(_walk, _walk, Rect2i(0, i % 12, 9, 1), p - Vector2i.RIGHT)
		img.blit_rect(_blocks, Rect2i(0, 0, 7, height - 1), b - face)
		img.fill_rect(Rect2i(b.x - 3, b.y, 7, 1), PALETTE["#"])
		return
	for i in n + 1:
		var p := Vector2i((start + step * i).round())
		img.fill_rect(Rect2i(p.x - 1, p.y + 1, 5, 2), SHADOW)
		img.blit_rect(_blocks, Rect2i(i % 16, 0, 4, height - 1), p - Vector2i(2, height - 1))
		img.fill_rect(Rect2i(p.x - 2, p.y, 4, 1), PALETTE["#"])
	for i in range(0, n + 1, 5):
		var p := Vector2i((start + step * i).round()) - Vector2i(2, height + 1)
		img.fill_rect(Rect2i(p, Vector2i(4, 4)), PALETTE["#"])
		img.fill_rect(Rect2i(p + Vector2i(1, 1), Vector2i(2, 2)), PALETTE["3"])
		img.fill_rect(Rect2i(p + Vector2i(1, 1), Vector2i(2, 1)), PALETTE["5"])


func _yard(sea, fort) -> void:
	var g = sea.model
	var p: Vector2 = fort.pos.round()
	if fort.mask < 0:
		fort.mask = 0
		for i in RIM.size():
			var a := p + Vector2(RIM[i])
			var b := p + Vector2(RIM[(i + 1) % RIM.size()])
			if g.Works.can_link(g, fort.f, a, b):
				fort.mask |= 1 << i
	if not fort.mask:
		return
	var key := Vector3i(fort.mask, fort.rank, fort.f)
	if not _yards.has(key):
		var img := Image.create(54, 52, false, Image.FORMAT_RGBA8)
		for i in RIM.size():
			if fort.mask & (1 << i):
				_masonry(img, ORIGIN + RIM[i], ORIGIN + RIM[(i + 1) % RIM.size()], fort.rank)
		for i in [2, 5, 0, 7]:
			var before: int = (i + RIM.size() - 1) % RIM.size()
			if not (fort.mask & (1 << i) and fort.mask & (1 << before)):
				continue
			var tower: Vector2i = ORIGIN + RIM[i]
			_stamp(img, _towers[fort.rank - 1], tower)
			img.fill_rect(Rect2i(tower.x - 1, tower.y - 3, 2, 2), sea.INKS[fort.f])
		if fort.mask & (1 << 8):
			_stamp(img, _gate, ORIGIN + Vector2i(0, 14))
		_yards[key] = ImageTexture.create_from_image(img)
	sea.draw_texture(_yards[key], p - Vector2(ORIGIN))


func _span(sea, a, b) -> void:
	var dir: Vector2 = (b.pos - a.pos).normalized()
	# Stop inside each courtyard rim. Leave the path to its gate open.
	var trim := 1. / maxf(absf(dir.x) / 18., absf(dir.y) / 12.)
	trim = minf(trim, a.pos.distance_to(b.pos) * .45)
	var start := Vector2i((a.pos + dir * trim).round())
	var finish := Vector2i((b.pos - dir * trim).round())
	var delta := finish - start
	var rank := mini(a.rank, b.rank)
	var key := Vector3i(delta.x, delta.y, rank)
	var origin := start.min(finish) - MARGIN
	if not _spans.has(key):
		var img := Image.create(delta.abs().x + 13, delta.abs().y + 35, false, Image.FORMAT_RGBA8)
		_masonry(img, start - origin, finish - origin, rank)
		var count := floori(delta.length() / (32. if rank == 3 else 36. if rank == 2 else 46.))
		for i in count:
			var pt := Vector2(start - origin) + Vector2(delta) * (i + 1.) / (count + 1.)
			_stamp(img, _towers[rank - 1], Vector2i(pt.round()))
		_spans[key] = ImageTexture.create_from_image(img)
	sea.draw_texture(_spans[key], Vector2(origin))
