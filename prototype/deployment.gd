extends RefCounted
## A seat keeps its identity, team and colour. A reservation only permutes the
## balanced starts chosen by the map. Bots and automatic seats yield to a pick.
const Atlas = preload("res://ui/atlas.gd")
const Heraldry = preload("res://heraldry.gd")
const Rules = preload("res://match_rules.gd")
const CLASSIC = preload("res://art/basin.png")
const L = preload("res://i18n/catalog.gd")
const SIZE := Vector2(840, 480)
const MARKER := 40
var points := PackedVector2Array()
var tiles := PackedByteArray()
var _texture: Texture2D
var _wire := {}
var _marker_area := Rect2()
var _markers := PackedVector2Array()


static func valid(picks: PackedInt32Array, seats: int) -> bool:
	if seats < 2 or seats > Rules.MAX_SEATS or picks.size() > seats:
		return false
	var taken := {}
	for slot in picks:
		if slot == -1:
			continue
		if slot < 0 or slot >= seats or taken.has(slot):
			return false
		taken[slot] = true
	return true


static func order(picks: PackedInt32Array, seats: int) -> Array:
	if not valid(picks, seats):
		return []
	var result := range(seats)
	for seat in picks.size():
		var slot := picks[seat]
		if slot >= 0:
			var other := result.find(slot)
			result[other] = result[seat]
			result[seat] = slot
	return result


static func arranged(starts: Array, picks: PackedInt32Array) -> Array:
	var result := []
	for slot in order(picks, starts.size()):
		result.append(starts[slot])
	return result


static func _points(sites: Array, capitals: Array, scale: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	if not capitals.is_empty():
		for i in capitals:
			out.append(sites[i] / (SIZE * scale))
		out.append(sites[Rules.BEACON] / (SIZE * scale))
	return out


func setup(sites: Array, capitals: Array, scale: int, source: PackedByteArray):
	points = _points(sites, capitals, scale)
	if tiles != source:
		tiles = source
		_texture = null
	_wire.clear()
	_marker_area = Rect2()


func matches(world) -> bool:
	return tiles == world.tiles and points == _points(world.sites, world.capitals, world.scale)


# Only send the preview on admission. The full graph and positions still go
# through the usual map validator once, after the host presses Start.
func preview() -> Dictionary:
	if _wire.is_empty():
		var terrain := tiles.compress(FileAccess.COMPRESSION_ZSTD) if tiles.size() else PackedByteArray()
		_wire = {"points": points, "terrain": terrain}
	return _wire


func read(data: Dictionary, seats: int, classic: bool) -> bool:
	if (
		data.size() != 2 or not data.get("points") is PackedVector2Array
		or data.points.size() != seats + 1 or not data.get("terrain") is PackedByteArray
		or data.terrain.is_empty() != classic or data.terrain.size() > 65536
	):
		return false
	var seen := {}
	for pos in data.points:
		if not pos.is_finite() or not Rect2(0, 0, 1, 1).has_point(pos) or seen.has(pos):
			return false
		seen[pos] = true
	var terrain := PackedByteArray()
	if not classic:
		var size := Rules.BASE_GRID.x * Rules.BASE_GRID.y
		terrain = data.terrain.decompress(size, FileAccess.COMPRESSION_ZSTD)
		if terrain.size() != size:
			return false
		for tile in terrain:
			if tile >= Atlas.SWATCH.size():
				return false
	tiles = terrain
	points = data.points
	_texture = null
	_marker_area = Rect2()
	return true


func _space_free(p: Vector2) -> bool:
	for prev in _markers:
		var d := (p - prev).abs()
		if maxf(d.x, d.y) < MARKER + 2:
			return false
	return true


# Starts close to the shore or to each other keep their real anchor, but get
# separate hit targets. Recompute only on changes of terrain, roster or scale.
func _place(area: Rect2):
	_marker_area = area
	_markers.clear()
	var safe := area.grow(-MARKER * .5)
	for slot in points.size() - 1:
		var anchor := (area.position + area.size * points[slot]).round()
		var p := anchor.clamp(safe.position, safe.end)
		if not _space_free(p):
			var best := INF
			for row in range(0, int(safe.size.y) + 1, 6):
				for col in range(0, int(safe.size.x) + 1, 6):
					var q := safe.position + Vector2(col, row)
					var dist := q.distance_squared_to(anchor)
					if dist < best and _space_free(q):
						p = q
						best = dist
		_markers.append(p)


func draw_map(
	ui, area: Rect2, beacon: bool, picks: PackedInt32Array, me: int, interactive: bool,
	colors := PackedInt32Array()
):
	var a = ui.app
	ui.panel(area.grow(3), a.DARK, a.LINE, 4, false)
	if tiles.is_empty():
		a.draw_texture_rect_region(CLASSIC, ui.box(area), Rect2(150, 150, 840, 480))
	else:
		if not _texture:
			_texture = ImageTexture.create_from_image(Atlas.terrain_image(tiles))
		a.draw_texture_rect(_texture, ui.box(area), false)
	if points.is_empty():
		return
	if area != _marker_area:
		_place(area)
	if beacon:
		var goal := area.position + area.size * points[-1]
		ui.draw_circle(goal, 13., a.DARK, true, -1, true)
		ui.icon("lamp", goal.x, goal.y, 19)
	var positions := order(picks, _markers.size())
	for slot in _markers.size():
		var pt := _markers[slot]
		var anchor := area.position + area.size * points[slot]
		if anchor.distance_squared_to(pt) > 13 * 13:
			ui.draw_line(anchor, pt, a.DARK, 4., true)
			ui.draw_line(anchor, pt, a.BONE, 1.3, true)
			ui.draw_circle(anchor, 3., a.DARK, true, -1, true)
		if me < 0:
			ui.draw_circle(pt, 8., a.DARK, true, -1, true)
			ui.draw_circle(pt, 5., a.BONE, true, -1, true)
			continue
		var seat := positions.find(slot)
		var mine := seat == me
		var reserved := slot in picks
		var hit := Rect2(pt - Vector2.ONE * (MARKER * .5), Vector2.ONE * MARKER)
		var hover: bool = interactive and ui.target(hit, "deploy_" + str(slot))
		var tone: Color = Heraldry.PALETTE[colors[seat]] if seat < colors.size() else a.LOW
		var radius := 17. if mine or hover else 14.
		ui.draw_circle(pt, radius + 2., a.DARK, true, -1, true)
		ui.draw_circle(pt, radius, a.BONE if hover else tone, true, -1, true)
		if not mine and not reserved:
			ui.draw_circle(pt, radius - 2., a.DARK, true, -1, true)
		if mine:
			# Pennant and ring identify your capital independently of colour.
			ui.draw_line(pt + Vector2(0, -27), pt + Vector2(0, -16), a.DARK, 3)
			var tip := pt + Vector2(0, -28)
			a.draw_rect(ui.box(Rect2(tip, Vector2(15, 11))), a.DARK)
			a.draw_rect(ui.box(Rect2(tip + Vector2(2, 2), Vector2(11, 7))), tone)
			a.draw_arc(ui.point(pt), (radius + 2.) * ui.scale, 0., TAU, 32, a.GOLD, 2., true)
		ui.center(pt.x, pt.y + 6, str(slot + 1), 17, a.DARK if mine or reserved else a.BONE, a.bold, 24)
