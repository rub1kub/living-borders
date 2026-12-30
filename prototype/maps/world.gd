extends RefCounted
## Immutable for one match. Ownership and roads are kept separate from the terrain.
const Basin = preload("res://basin.gd")
const Starts = preload("res://maps/starts.gd")
const Layout = preload("res://maps/placement.gd")
const Generator = preload("res://maps/generator.gd")
const Rules = preload("res://match_rules.gd")
const Routes = preload("res://maps/routes.gd")
const W = 280
const H = 160
const REAL = ["world", "europe", "mediterranean", "japan", "america"]
const STANDARD = [
	"classic", "world", "europe", "mediterranean", "japan", "america", "wall", "anthill", "islands", "random"
]
const LANDFORMS = Generator.Landforms.TYPES
const TYPES = STANDARD + LANDFORMS
var scale := 1
var classic = true
var edges: Array = Basin.EDGES
var kind = "classic"
var name = ""
var seed = 623
var density = 55
var sites: Array = Basin.SITES
var tiles = PackedByteArray()
var capitals: Array
var regions := PackedInt32Array()
var waterways = {}


func _init(seats: int = 4):
	capitals = Rules.classic_starts(seats)
	assert(not capitals.is_empty(), "The original bay has 2–4 starting locations")


static func edge(a: int, b: int) -> int:
	return Routes.edge(a, b)


static func make_tiles(key: String, value: int, amount: int) -> PackedByteArray:
	if key == "classic":
		# The hand-painted original stays intact at scale one. The other
		# sizes reuse the same shore outline with independent settlement sites.
		var mask = preload("res://land_grid.gd").new()
		var base = PackedByteArray()
		base.resize(W * H)
		for i in W * H:
			base[i] = int(mask.site(i) >= 0 or mask.center(i).distance_to(Basin.SITES[Rules.BEACON]) < 27.)
		return Generator.biomes(base, value)
	if key in REAL:
		var img = load("res://maps/geography/" + key + ".png").get_image()
		img.convert(Image.FORMAT_L8)
		var mask: PackedByteArray = img.get_data()
		for i in mask.size():
			mask[i] = int(mask[i] > 127)
		return Generator.biomes(mask, value)
	return Generator.make(key, value, amount)


func configure(
	key: String,
	value: int,
	title: String,
	canvas: PackedByteArray,
	positions: Array = [],
	size_scale: int = 3,
	seats: int = 4
) -> bool:
	if (
		(key == "classic" and size_scale == 1)
		or (key not in TYPES and key != "custom")
		or canvas.size() != W * H
	):
		return false
	if not Rules.valid(size_scale, 1, seats - 1):
		return false
	if positions.is_empty():
		positions = Layout.arrange(canvas, value, key, size_scale)
	if not _valid_positions(canvas, positions, size_scale):
		return false
	var roads := Routes.build(positions, size_scale, key)
	var ferries := Routes.crossings(positions, canvas, size_scale, roads)
	var starts := Starts.new(positions, canvas, size_scale, key, roads, ferries).pick(seats)
	if starts.size() != seats:
		return false
	scale = size_scale
	capitals = starts
	classic = false
	name = title
	kind = key
	seed = value
	tiles = canvas.duplicate()
	sites = positions.duplicate()
	edges = roads
	waterways = ferries
	_regions()
	return true


static func _valid_positions(canvas: PackedByteArray, positions: Array, size_scale: int) -> bool:
	if positions.size() != Rules.towns(size_scale) + 1:
		return false
	var step := size_scale * Rules.CELL
	var bounds := Rect2(0, 0, W * step, H * step)
	var used := {}
	for pos in positions:
		if not pos is Vector2 or not pos.is_finite() or not bounds.has_point(pos):
			return false
		var cell: Vector2 = Vector2(pos / step).floor()
		if pos != (cell + Vector2(0.5, 0.5)) * step:
			return false
		var idx := int(cell.x) + W * int(cell.y)
		if used.has(idx) or not canvas[idx] or canvas[idx] > 5:
			return false
		used[idx] = true
	return true


func _regions():
	# Nearest village per scanline. Squared distances share an x*x term,
	# leaving a lower envelope of lines, sorted by the village's longitude.
	# This avoids testing every land tile against hundreds of sites.
	var step := scale * Rules.CELL
	var ordered := PackedInt64Array()
	for i in sites.size():
		if i != Rules.BEACON:
			ordered.append(floori(sites[i].x / step) * Routes.KEY_STRIDE + i)
	ordered.sort()
	var ids := PackedInt32Array()
	var offsets := PackedFloat64Array()
	var begin := PackedFloat64Array()
	ids.resize(sites.size())
	offsets.resize(sites.size())
	begin.resize(sites.size())
	regions.resize(W * H)
	regions.fill(0)
	var beacon: Vector2 = sites[Rules.BEACON]
	for y in H:
		var ordinate: float = (y + 0.5) * step
		var last := -1
		for item in ordered:
			var i := item % Routes.KEY_STRIDE
			var p: Vector2 = sites[i]
			var offset := p.x * p.x + (p.y - ordinate) * (p.y - ordinate)
			if last >= 0 and sites[ids[last]].x == p.x:
				if offsets[last] <= offset:
					continue
				last -= 1
			var cut := -INF
			while last >= 0:
				cut = (offset - offsets[last]) / (2. * (p.x - sites[ids[last]].x))
				if cut > begin[last]:
					break
				last -= 1
			last += 1
			ids[last] = i
			offsets[last] = offset
			begin[last] = cut if last else -INF
		var nearest := 0
		for x in W:
			var idx := y * W + x
			if not tiles[idx]:
				continue
			var abscissa: float = (x + 0.5) * step
			while nearest < last and begin[nearest + 1] < abscissa:
				nearest += 1
			var here := Vector2(abscissa, ordinate)
			var id := ids[nearest]
			var d := beacon.distance_squared_to(here)
			if d < 18 * 18 and d < here.distance_squared_to(sites[id]):
				id = Rules.BEACON
			regions[idx] = id + 1


func to_wire() -> Dictionary:
	if classic and capitals.size() == 4:
		return {}
	var data := {"kind": kind, "scale": scale, "capitals": PackedInt32Array(capitals)}
	if not classic:
		data.merge({"name": name, "seed": seed, "tiles": tiles, "sites": PackedVector2Array(sites)})
	return data


static func valid_wire(payload: Variant) -> bool:
	if not payload is Dictionary:
		return false
	if payload.is_empty():
		return true
	if not payload.has_all(["kind", "scale", "capitals"]):
		return false
	if not payload.kind is String or not payload.scale is int or not payload.capitals is PackedInt32Array:
		return false
	var seats: int = payload.capitals.size()
	if not Rules.valid(payload.scale, 1, seats - 1):
		return false
	if payload.kind == "classic" and payload.scale == 1:
		return (
			payload.size() == 3
			and payload.scale == 1
			and Array(payload.capitals) == Rules.classic_starts(seats)
		)
	if payload.kind not in TYPES and payload.kind != "custom":
		return false
	if payload.size() != 7 or not payload.has_all(["name", "seed", "tiles", "sites"]):
		return false
	if (
		not payload.name is String
		or not payload.seed is int
		or payload.name.length() > 256
		or payload.name.is_absolute_path()
	):
		return false
	if not payload.tiles is PackedByteArray or payload.tiles.size() != W * H:
		return false
	if not payload.sites is PackedVector2Array or payload.sites.size() != Rules.towns(payload.scale) + 1:
		return false
	for k in payload.tiles:
		if k > 5:
			return false
	var used := {}
	for i in payload.capitals:
		if i < 0 or i == Rules.BEACON or i >= payload.sites.size() or used.has(i):
			return false
		used[i] = true
	return _valid_positions(payload.tiles, Array(payload.sites), payload.scale)


func load_wire(payload: Dictionary) -> bool:
	if not valid_wire(payload):
		return false
	if payload.is_empty() or (payload.kind == "classic" and payload.scale == 1):
		if not classic:
			return false
		capitals = Rules.classic_starts(4 if payload.is_empty() else payload.capitals.size())
		return true
	if not configure(
		payload.kind,
		payload.seed,
		payload.name,
		payload.tiles,
		Array(payload.sites),
		payload.scale,
		payload.capitals.size()
	):
		return false
	return Array(payload.capitals) == capitals
