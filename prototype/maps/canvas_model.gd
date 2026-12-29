extends RefCounted

enum Terrain { SEA, MEADOW, FOREST, MOUNTAINS, SAND, SNOW }

const W := 280
const H := 160
const COUNT := W * H
const BOUNDS := Rect2i(0, 0, W, H)
const HISTORY_LIMIT := 40

var tiles := PackedByteArray()
var _undo: Array[PackedByteArray] = []
var _redo: Array[PackedByteArray] = []
var _before := PackedByteArray()
var _last: Vector2i
var _brush: int
var _radius: int


func _init() -> void:
	tiles.resize(COUNT)


func reset(data: PackedByteArray) -> void:
	tiles = data.duplicate()
	tiles.resize(COUNT)
	_before = PackedByteArray()
	_undo.clear()
	_redo.clear()


func begin_stroke(cell: Vector2i, brush: int, radius: int) -> void:
	end_stroke()
	if brush < Terrain.SEA or brush > Terrain.SNOW or radius < 0:
		return
	_before = tiles.duplicate()
	_last = cell
	_brush = brush
	_radius = radius
	_stamp(cell)


func stroke_to(cell: Vector2i) -> void:
	if _before.is_empty() or cell == _last:
		return
	for point in Geometry2D.bresenham_line(_last, cell):
		if point != _last:
			_stamp(point)
	_last = cell


func _stamp(cell: Vector2i) -> void:
	var top := maxi(0, cell.y - _radius)
	var bottom := mini(H - 1, cell.y + _radius)
	for y in range(top, bottom + 1):
		var dy := y - cell.y
		var span := floori(sqrt(_radius * _radius - dy * dy))
		var left := maxi(0, cell.x - span)
		var right := mini(W - 1, cell.x + span)
		for i in range(y * W + left, y * W + right + 1):
			tiles[i] = _brush


func end_stroke() -> void:
	if _before.is_empty():
		return
	if _before != tiles:
		_record(_before)
	_before = PackedByteArray()


func fill(cell: Vector2i, brush: int) -> void:
	end_stroke()
	if not BOUNDS.has_point(cell) or brush < Terrain.SEA or brush > Terrain.SNOW:
		return
	var start := cell.y * W + cell.x
	var original := tiles[start]
	if original == brush:
		return
	_record(tiles.duplicate())
	# Mark on enqueue. Only shared edges connect cells, never diagonal corners.
	var queue := PackedInt32Array([start])
	tiles[start] = brush
	var head := 0
	while head < queue.size():
		var i := queue[head]
		head += 1
		var x := i % W
		if x > 0 and tiles[i - 1] == original:
			tiles[i - 1] = brush
			queue.append(i - 1)
		if x < W - 1 and tiles[i + 1] == original:
			tiles[i + 1] = brush
			queue.append(i + 1)
		if i >= W and tiles[i - W] == original:
			tiles[i - W] = brush
			queue.append(i - W)
		if i < COUNT - W and tiles[i + W] == original:
			tiles[i + W] = brush
			queue.append(i + W)


func _record(snapshot: PackedByteArray) -> void:
	_undo.append(snapshot)
	if _undo.size() > HISTORY_LIMIT:
		_undo.pop_front()
	_redo.clear()


func _restore(source: Array[PackedByteArray], target: Array[PackedByteArray]) -> bool:
	end_stroke()
	if source.is_empty():
		return false
	target.append(tiles.duplicate())
	tiles = source.pop_back()
	return true


func undo() -> bool:
	return _restore(_undo, _redo)


func redo() -> bool:
	return _restore(_redo, _undo)
