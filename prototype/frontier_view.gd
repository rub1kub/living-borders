extends Sprite2D
## Country borders and the pending claim share the terrain's native pixel grid.
## Ownership always uses 3x3 world pixels per cell, independently of the biome grid.
const BASE_SIZE := Vector2i(280, 160)
const Forest = preload("res://forest.gd")
const SHADER := """
shader_type canvas_item;
""" + Forest.SHADER + """
uniform sampler2D holdings : filter_nearest, repeat_disable;
uniform sampler2D pending : filter_nearest, repeat_disable;
uniform vec4 inks[16] : source_color;
uniform float overview = 1.0;
uniform int layer = 0;
const int cell_size = 3;
uniform bool preview = false;
uniform vec4 seasons = vec4(1.0, 0.0, 0.0, 0.0);

float cell(sampler2D grid, ivec2 p) {
	if (any(lessThan(p, ivec2(0))) || any(greaterThanEqual(p, textureSize(grid, 0)))) {
		return 0.0;
	}
	return texelFetch(grid, p, 0).r;
}

// Distances are measured inside the holding. Even a one-cell island never
// adds a pixel to the neighbouring colour or covers a free strip of land.
bool different(sampler2D grid, ivec2 p, ivec2 local, float id, int extent) {
	ivec2 lo = (ivec2(cell_size - 1 + extent) - local) / cell_size;
	ivec2 hi = (local + ivec2(extent)) / cell_size;
	return cell(grid, p - ivec2(lo.x, 0)) != id || cell(grid, p + ivec2(hi.x, 0)) != id ||
		   cell(grid, p - ivec2(0, lo.y)) != id || cell(grid, p + ivec2(0, hi.y)) != id;
}

vec2 rim(sampler2D grid, ivec2 p, ivec2 local, float id, int stroke) {
	if (stroke > 1) {
		bool edge = different(grid, p, local, id, stroke);
		bool inner = !edge && different(grid, p, local, id, stroke * 2);
		return vec2(float(edge), float(inner));
	}
	ivec2 hi = ivec2(cell_size - 1) - local;
	bool left = cell(grid, p + ivec2(-1, 0)) != id;
	bool right = cell(grid, p + ivec2(1, 0)) != id;
	bool top = cell(grid, p + ivec2(0, -1)) != id;
	bool bottom = cell(grid, p + ivec2(0, 1)) != id;
	bool edge = (local.x == 0 && left) || (hi.x == 0 && right) ||
				(local.y == 0 && top) || (hi.y == 0 && bottom);
	ivec2 d = local - ivec2(1);
	if (!edge && d.x != 0 && d.y != 0) {
		edge = cell(grid, p + d) != id;
	}
	bool shade = (local.x == stroke && left) || (hi.x == stroke && right) ||
				 (local.y == stroke && top) || (hi.y == stroke && bottom);
	return vec2(float(edge), float(shade));
}

void fragment() {
	vec2 texel = UV / TEXTURE_PIXEL_SIZE;
	vec2 size = 1.0 / TEXTURE_PIXEL_SIZE;
	vec2 footprint = fwidth(UV);
	ivec2 pixel = ivec2(floor(texel)) - ivec2(150);
	if (any(lessThan(texel, vec2(0.0))) || any(greaterThanEqual(texel, size))) {
		// Reflect only the offshore strip. Tall or wide screens see more sea
		// without stretching a continent or losing the edge of the map.
		float band = size.x > 1200.0 ? 138.0 : 52.0;
		vec2 lo = abs(mod(texel + band, 2.0 * band) - band);
		vec2 hi = size - abs(mod(size - texel + band, 2.0 * band) - band);
		vec2 sample_px = mix(texel, lo, lessThan(texel, vec2(0.0)));
		sample_px = mix(sample_px, hi, greaterThanEqual(texel, size));
		vec2 outside = max(-texel, max(texel - size, vec2(0.0)));
		if (outside.x == 0.0) {
			sample_px.x = mod(sample_px.x + outside.y * .63, size.x);
		} else if (outside.y == 0.0) {
			sample_px.y = mod(sample_px.y + outside.x * .37, size.y);
		}
		COLOR = texture(TEXTURE, sample_px * TEXTURE_PIXEL_SIZE);
		float falloff = smoothstep(0.0, band * 4.0, max(outside.x, outside.y));
		COLOR.rgb = mix(COLOR.rgb, vec3(.062, .19, .275), falloff * .7);
	} else if (all(greaterThanEqual(pixel, ivec2(0)))) {
		int depth = 0;
		// Average tiny crowns and rocks when several terrain pixels occupy
		// one screen pixel. Claims and borders below stay pixel-sharp.
		if (footprint.x > 1.65 * TEXTURE_PIXEL_SIZE.x) {
			vec2 delta = footprint * .27;
			COLOR = (texture(TEXTURE, UV + delta) + texture(TEXTURE, UV - delta)
				+ texture(TEXTURE, UV + vec2(delta.x, -delta.y))
				+ texture(TEXTURE, UV - vec2(delta.x, -delta.y))) * .25;
		} else if (forest_air.w > 0.0) {
			ivec2 branch_px = foliage(texel - vec2(150.), depth);
			if (branch_px.x != pixel.x) {
				COLOR = texelFetch(TEXTURE, branch_px + ivec2(150), 0);
			}
		}
		// Recolour foliage before claims. Sand, surf, snow and team inks keep their hue.
		vec3 base = COLOR.rgb;
		float leaf = smoothstep(0.045, 0.21, base.g - base.b) * smoothstep(-0.115, 0.055, base.g - base.r);
		float crown = smoothstep(0.025, 0.12, base.g - base.r);
		vec3 gold = mix(vec3(0.17, -0.058, -0.06), vec3(0.36, -0.084, -0.08), crown);
		vec3 hoarfrost = vec3(0.58, 0.62, 0.68) * base.g + vec3(0.20, 0.25, 0.26);
		vec3 tint = vec3(0.087, 0.015, -0.046) * seasons.y + 0.79 * gold * seasons.z;
		COLOR.rgb += leaf * (tint + 0.60 * seasons.w * (hoarfrost - base));
		COLOR.rgb = leaf_light(COLOR.rgb, base, seasons, depth);
		ivec2 p = pixel / cell_size;
		ivec2 d = pixel - p * cell_size;
		// Actual texture pixels per display pixel, including UI scaling, aspect
		// ratio and the margin around a fully zoomed-out continent.
		float span = footprint.x / TEXTURE_PIXEL_SIZE.x;
		int stroke = max(1, int(floor(span + .5)));
		float id = cell(holdings, p);
		vec3 shade = vec3(0.055, 0.13, 0.14);
		bool political = layer == 1 || layer == 4;
		if (layer == 5) {
			// Muted ground leaves the marching colours and the towns legible.
			float value = dot(COLOR.rgb, vec3(.24, .64, .12));
			float ground = smoothstep(-.02, .06, COLOR.g - COLOR.b);
			COLOR.rgb = mix(COLOR.rgb, vec3(value) * vec3(.60, .74, .76), .67 * ground);
		} else if (political) {
			float value = dot(COLOR.rgb, vec3(0.26, 0.62, 0.12));
			COLOR.rgb = mix(COLOR.rgb, vec3(value) * vec3(.74, .88, .92), .62);
		} else if (span > 2.0) {
			// Distant terrain recedes gently behind the colours of the countries.
			float value = dot(COLOR.rgb, vec3(.26, .62, .12));
			COLOR.rgb = mix(COLOR.rgb, vec3(value) * vec3(.86, .94, .98), .26 * smoothstep(2., 8., span));
		}
		if (id > 0.0) {
			vec3 ink = inks[clamp(int(round(id * 255.0)) - 1, 0, 15)].rgb;
			vec2 line = rim(holdings, p, d, id, stroke);
			float distant = smoothstep(4., 11., span);
			float weight = political ? .61 : mix(.045, mix(.125, .29, distant), overview);
			COLOR.rgb = mix(COLOR.rgb, ink, layer == 5 ? .29 : weight);
			COLOR.rgb = mix(COLOR.rgb, shade, line.y * mix(.20, .39 - .21 * distant, overview));
			COLOR.rgb = mix(COLOR.rgb, ink, line.x * mix(.62, .98 - .19 * distant, overview));
		}
		if (preview && cell(pending, p) > 0.0) {
			vec2 line = rim(pending, p, d, 1.0, stroke);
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
var _world_scale := 1
var _size := Vector2i.ZERO


func setup(terrain: Texture2D, inks: Array) -> void:
	texture = terrain
	centered = false
	region_enabled = true
	region_filter_clip_enabled = false
	offset = Vector2(-150, -150)
	show_behind_parent = true
	_paint.shader = Shader.new()
	_paint.shader.code = SHADER
	material = _paint
	_paint.set_shader_parameter("inks", PackedColorArray(inks))
	set_world(terrain, 1)


func set_world(terrain: Texture2D, world_scale: int) -> void:
	texture = terrain
	cover(Vector2.ZERO)
	_world_scale = world_scale
	var size := BASE_SIZE * world_scale
	if size != _size:
		_size = size
		_pixels.resize(_size.x * _size.y)
		var blank := Image.create(_size.x, _size.y, false, Image.FORMAT_R8)
		_holdings = ImageTexture.create_from_image(blank)
		_pending = ImageTexture.create_from_image(blank)
		_paint.set_shader_parameter("holdings", _holdings)
		_paint.set_shader_parameter("pending", _pending)
	_selection.clear()
	_paint.set_shader_parameter("preview", false)
	_zoom = 0.0
	_match_id = 0


func set_layer(index: int, colors: PackedColorArray):
	_paint.set_shader_parameter("layer", index)
	_paint.set_shader_parameter("inks", colors)


func set_seasons(weights: Vector4) -> void:
	_paint.set_shader_parameter("seasons", weights)


func cover(padding: Vector2) -> void:
	var extra := padding.ceil().max(Vector2.ZERO)
	offset = Vector2(-150, -150) - extra
	region_rect = Rect2(-extra, texture.get_size() + extra * 2.)


func sync(game, selection: PackedInt32Array, zoom: float) -> void:
	var state: Dictionary = game.s
	var rev: int = state.get("land_rev", -1)
	if _revision != rev or _match_id != game.get_instance_id():
		var land: PackedByteArray = state.get("land", PackedByteArray())
		if land.size() == _pixels.size():
			_holdings.update(Image.create_from_data(_size.x, _size.y, false, Image.FORMAT_R8, land))
		else:
			_holdings.update(Image.create(_size.x, _size.y, false, Image.FORMAT_R8))
		_revision = rev
		_match_id = game.get_instance_id()
	if zoom != _zoom:
		var detail := zoom / _world_scale
		_paint.set_shader_parameter("overview", 1.0 - smoothstep(1.15, 2.4, detail))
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
		if index >= 0 and index < _pixels.size():
			_pixels[index] = 255
	_pending.update(Image.create_from_data(_size.x, _size.y, false, Image.FORMAT_R8, _pixels))
