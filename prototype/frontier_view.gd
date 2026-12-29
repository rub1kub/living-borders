extends Sprite2D
## Country borders and the pending claim share the terrain's native pixel grid.
## A changed map uploads 44,800 bytes. Moving the camera never rebuilds a contour.
const WIDTH := 280
const HEIGHT := 160
const COUNT := WIDTH * HEIGHT
const SHADER := """
shader_type canvas_item;
uniform sampler2D holdings : filter_nearest, repeat_disable;
uniform sampler2D pending : filter_nearest, repeat_disable;
uniform vec4 inks[4] : source_color;
uniform float overview = 1.0;
uniform bool preview = false;

float cell(sampler2D grid, ivec2 p) {
	if (any(lessThan(p, ivec2(0))) || any(greaterThanEqual(p, textureSize(grid, 0)))) {
		return 0.0;
	}
	return texelFetch(grid, p, 0).r;
}

// A one-pixel inner rim and a shaded pixel behind it. Corners also test
// the diagonal, keeping stepped lines continuous at concave turns.
vec2 rim(sampler2D grid, ivec2 p, ivec2 d, float id) {
	bool left = cell(grid, p + ivec2(-1, 0)) != id;
	bool right = cell(grid, p + ivec2(1, 0)) != id;
	bool top = cell(grid, p + ivec2(0, -1)) != id;
	bool bottom = cell(grid, p + ivec2(0, 1)) != id;
	bool edge = (d.x < 0 && left) || (d.x > 0 && right) ||
				(d.y < 0 && top) || (d.y > 0 && bottom);
	if (d.x != 0 && d.y != 0) {
		edge = edge || cell(grid, p + d) != id;
	}
	bool shade = (d.x == 0 && (left || right)) || (d.y == 0 && (top || bottom));
	return vec2(float(edge), float(shade));
}

void fragment() {
	ivec2 pixel = ivec2(floor(UV / TEXTURE_PIXEL_SIZE)) - ivec2(150);
	if (all(greaterThanEqual(pixel, ivec2(0)))) {
		ivec2 p = pixel / 3;
		ivec2 d = pixel - p * 3 - ivec2(1);
		float id = cell(holdings, p);
		vec3 shade = vec3(0.055, 0.13, 0.14);
		if (id > 0.0) {
			vec3 ink = inks[clamp(int(round(id * 255.0)) - 1, 0, 3)].rgb;
			vec2 line = rim(holdings, p, d, id);
			COLOR.rgb = mix(COLOR.rgb, ink, mix(0.045, 0.125, overview));
			COLOR.rgb = mix(COLOR.rgb, shade, line.y * mix(0.20, 0.43, overview));
			COLOR.rgb = mix(COLOR.rgb, ink, line.x * mix(0.62, 0.98, overview));
		}
		if (preview && cell(pending, p) > 0.0) {
			vec2 line = rim(pending, p, d, 1.0);
			COLOR.rgb = mix(COLOR.rgb, vec3(1.0, 0.94, 0.63), 0.27);
			COLOR.rgb = mix(COLOR.rgb, shade, line.y * 0.55);
			COLOR.rgb = mix(COLOR.rgb, vec3(1.0, 1.0, 0.88), line.x);
		}
	}
}
"""

var _paint := ShaderMaterial.new()
var _holdings: ImageTexture
var _pending: ImageTexture
var _pixels := PackedByteArray()
var _selection := PackedInt32Array()
var _revision := -1
var _match_id := 0
var _zoom := 0.0


func setup(terrain: Texture2D, inks: Array) -> void:
	texture = terrain
	centered = false
	offset = Vector2(-150, -150)
	show_behind_parent = true
	_paint.shader = Shader.new()
	_paint.shader.code = SHADER
	material = _paint
	_pixels.resize(COUNT)
	var blank := Image.create(WIDTH, HEIGHT, false, Image.FORMAT_R8)
	_holdings = ImageTexture.create_from_image(blank)
	_pending = ImageTexture.create_from_image(blank)
	_paint.set_shader_parameter("inks", PackedColorArray(inks))
	_paint.set_shader_parameter("holdings", _holdings)
	_paint.set_shader_parameter("pending", _pending)


func sync(game, selection: PackedInt32Array, zoom: float) -> void:
	var state: Dictionary = game.s
	var rev: int = state.get("land_rev", -1)
	if _revision != rev or _match_id != game.get_instance_id():
		var land: PackedByteArray = state.get("land", PackedByteArray())
		if land.size() == COUNT:
			_holdings.update(Image.create_from_data(WIDTH, HEIGHT, false, Image.FORMAT_R8, land))
		else:
			_holdings.update(Image.create(WIDTH, HEIGHT, false, Image.FORMAT_R8))
		_revision = rev
		_match_id = game.get_instance_id()
	if zoom != _zoom:
		_paint.set_shader_parameter("overview", 1.0 - smoothstep(1.15, 2.4, zoom))
		_zoom = zoom
	if selection == _selection:
		return
	# The input tool may modify its packed array in place between frames.
	_selection = selection.duplicate()
	_paint.set_shader_parameter("preview", not selection.is_empty())
	if selection.is_empty():
		return
	_pixels.fill(0)
	for index in selection:
		if index >= 0 and index < COUNT:
			_pixels[index] = 255
	_pending.update(Image.create_from_data(WIDTH, HEIGHT, false, Image.FORMAT_R8, _pixels))
