extends RefCounted
## Compact lobby preview. Players pick real cells only after map loading.
const Atlas = preload("res://ui/atlas.gd")
const Rules = preload("res://match_rules.gd")
const CLASSIC = preload("res://art/basin.png")
const SIZE := Vector2(840, 480)
var points := PackedVector2Array()
var tiles := PackedByteArray()
var _texture: Texture2D
var _wire := {}
var schedule := {}


static func _points(sites: Array, capitals: Array, scale: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	if not capitals.is_empty():
		for i in capitals:
			out.append(sites[i] / (SIZE * scale))
		out.append(sites[Rules.BEACON] / (SIZE * scale))
	return out


func setup(sites: Array, capitals: Array, scale: int, source: PackedByteArray, settings := {}):
	schedule = settings.duplicate()
	points = _points(sites, capitals, scale)
	if tiles != source:
		tiles = source
		_texture = null
	_wire.clear()


func matches(world) -> bool:
	return tiles == world.tiles and points == _points(world.sites, world.capitals, world.scale)


# Only send the preview on admission. The full graph and positions still go
# through the usual map validator once, after the host presses Start.
func preview() -> Dictionary:
	if _wire.is_empty():
		var terrain := tiles.compress(FileAccess.COMPRESSION_ZSTD) if tiles.size() else PackedByteArray()
		_wire = {"points": points, "terrain": terrain}
		if schedule:
			_wire.schedule = schedule.duplicate()
	return _wire


# Only custom lobbies need the extra field. Older hosts' ordinary two-key
# previews still describe the standard match.
func read(data: Dictionary, seats: int, classic: bool) -> bool:
	var custom: bool = data.has("schedule")
	if custom:
		var cfg = data.schedule
		if (not cfg is Dictionary or cfg.size() != 3 or not cfg.get("easy") is bool
				or not cfg.get("draw") is int or not cfg.get("peace") is int
				or not Rules.valid_timing(cfg.draw, cfg.peace)):
			return false
	if (
		data.size() != (3 if custom else 2) or not data.get("points") is PackedVector2Array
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
	_wire.clear()
	schedule = data.schedule.duplicate() if custom else {}
	tiles = terrain
	points = data.points
	_texture = null
	return true


func draw_map(ui, area: Rect2, beacon: bool):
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
	if beacon:
		var goal := area.position + area.size * points[-1]
		ui.draw_circle(goal, 13., a.DARK, true, -1, true)
		ui.icon("lamp", goal.x, goal.y, 19)
