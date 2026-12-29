extends RefCounted
## Immutable for one match. Ownership and roads are kept separate from the terrain.
const Basin = preload("res://basin.gd")
const Layout = preload("res://maps/placement.gd")
const Generator = preload("res://maps/generator.gd")
const W = 280
const H = 160
const REAL = ["world", "europe", "mediterranean", "japan", "america"]
const TYPES = [
	"classic", "world", "europe", "mediterranean", "japan", "america", "wall", "anthill", "islands", "random"
]
var scale := 1
var classic = true
var edges: Array = Basin.EDGES
var kind = "classic"
var name = ""
var seed = 623
var density = 55
var sites: Array = Basin.SITES
var tiles = PackedByteArray()
var regions = PackedByteArray()
var waterways = {}


static func make_tiles(key: String, value: int, amount: int) -> PackedByteArray:
	if key in REAL:
		var img = load("res://maps/geography/" + key + ".png").get_image()
		img.convert(Image.FORMAT_L8)
		var mask: PackedByteArray = img.get_data()
		for i in mask.size():
			mask[i] = int(mask[i] > 127)
		return Generator.biomes(mask, value)
	return Generator.make(key, value, amount)


func configure(
	key: String, value: int, title: String, canvas: PackedByteArray, positions: Array = []
) -> bool:
	if canvas.size() != W * H:
		return false
	if positions.is_empty():
		positions = Layout.arrange(canvas, value, key)
	if positions.size() != Layout.SITE_COUNT:
		return false
	var step := Layout.STEP
	var used = {}
	for pos in positions:
		if not pos is Vector2 or not pos.is_finite() or not Rect2(0, 0, W * step, H * step).has_point(pos):
			return false
		var k = floori(pos.x / step) + W * floori(pos.y / step)
		if used.has(k) or not canvas[k] or canvas[k] > 5:
			return false
		used[k] = true
	scale = Layout.WORLD_SCALE
	classic = false
	name = title
	kind = key
	seed = value
	tiles = canvas.duplicate()
	sites = positions.duplicate()
	edges = _roads()
	regions.resize(W * H)
	regions.fill(0)
	for idx in tiles.size():
		if not tiles[idx]:
			continue
		var p = (Vector2(idx % W, idx / W) + Vector2(0.5, 0.5)) * step
		# Reserve a small footprint for the central objective only.
		var nearest = 20
		var d = 0. if sites[20].distance_squared_to(p) < 18 * 18 else INF
		for i in sites.size():
			if i == 20:
				continue
			var distance = sites[i].distance_squared_to(p)
			if distance < d:
				d = distance
				nearest = i
		regions[idx] = nearest + 1
	waterways.clear()
	for pair in edges:
		var a = pair[0]
		var b = pair[1]
		var count = ceili(sites[a].distance_to(sites[b]) / 2.)
		for n in range(1, count):
			var p = sites[a].lerp(sites[b], n / float(count))
			if not tiles[floori(p.y / step) * W + floori(p.x / step)]:
				waterways[mini(a, b) * 64 + maxi(a, b)] = true
				break
	return true


# Preserve the four initial approaches to the Beacon. Each outlying town
# connects to two older sites, so no island can form a separate road network.
func _roads() -> Array:
	var links := Basin.EDGES.duplicate()
	for i in range(21, sites.size()):
		var first := -1
		var second := -1
		var best := INF
		var runner_up := INF
		for j in i:
			if j == 20:
				continue
			if (
				kind == "wall"
				and (sites[j].x < W * Layout.STEP * 0.5) != (sites[i].x < W * Layout.STEP * 0.5)
			):
				continue
			var dist: float = sites[i].distance_squared_to(sites[j])
			if dist < best:
				second = first
				runner_up = best
				first = j
				best = dist
			elif dist < runner_up:
				second = j
				runner_up = dist
		if first >= 0:
			links.append([first, i])
		if second >= 0:
			links.append([second, i])
	return links


func to_wire() -> Dictionary:
	if classic:
		return {}
	return {"name": name, "seed": seed, "kind": kind, "tiles": tiles, "sites": PackedVector2Array(sites)}


func load_wire(payload: Dictionary) -> bool:
	if payload.is_empty():
		return classic
	return configure(payload.kind, payload.seed, payload.name, payload.tiles, Array(payload.sites))
