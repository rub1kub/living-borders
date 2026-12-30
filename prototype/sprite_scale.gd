extends RefCounted
## One unit is one world pixel. A doorway takes one standing adult, the
## smallest roof clears two. Zoom changes the camera, never the foot line.
const PERSON := Vector2(5, 6)
const GUARD := Vector2i(5, 7)
const CART := Vector2i(12, 7)
const LOT := Vector2i(8, 8)
const PROPS := {
	"wagon": Vector2(10, 6), "logs": Vector2(9, 5), "stack": Vector2(10, 9),
	"hive": Vector2(6, 6), "well": Vector2(9, 10), "market": Vector2(16, 12),
	"fire0": Vector2(5, 5), "fire1": Vector2(5, 5), "fire2": Vector2(5, 5)
}


static func bounds(foot: Vector2, size: Vector2) -> Rect2:
	return Rect2(foot.round() - Vector2(floorf(size.x * .5), size.y), size)


# Register a few important source pixels once. Uniform scaling can drop
# a hoof, the rear wheel, a window mullion or the neck of a chimney.
static func _sample(tex: Texture2D, cols: Array, rows: Array) -> Texture2D:
	var src := tex.get_image()
	var dst := Image.create(cols.size(), rows.size(), false, Image.FORMAT_RGBA8)
	for y in rows.size():
		for x in cols.size():
			dst.set_pixel(x, y, src.get_pixel(cols[x], rows[y]))
	return ImageTexture.create_from_image(dst)


static func cart(tex: Texture2D) -> Texture2D:
	return _sample(tex, [0, 1, 2, 3, 4, 6, 7, 10, 11, 12, 13, 14], [0, 1, 2, 4, 5, 7, 8])


static func guard(tex: Texture2D) -> Texture2D:
	return _sample(tex, range(GUARD.x), [0, 1, 3, 4, 5, 7, 8])


# Extend the timber walls rather than stretching the roof, chimney or sill.
# The town variant keeps its original roof colours, including card palettes.
static func house(tex: Texture2D, town: bool) -> Texture2D:
	if town:
		return _sample(tex, [0, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 16, 17],
			[1, 2, 3, 4, 5, 7, 8, 9, 10, 11, 12, 13, 14, 14, 15, 16])
	return _sample(tex, range(tex.get_width()), [0, 1, 2, 3, 4, 5, 6, 7, 8, 8, 9, 9, 10, 11])
