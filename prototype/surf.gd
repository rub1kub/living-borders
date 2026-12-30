extends Sprite2D
## A single water pass underneath units, ferry lanes and sky reflections.
## The shoreline field is in terrain cells, never in full-resolution map pixels.
const Weather = preload("res://weather.gd")
const PAD := 10
const MARGIN := Vector2(preload("res://maps/landscape.gd").MARGIN)
const SURFACE := """
shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

uniform sampler2D land : filter_nearest, repeat_disable;
uniform sampler2D depth_map : filter_linear, repeat_disable;
uniform sampler2D swells : filter_linear, repeat_enable;
uniform vec2 origin;
uniform float cell_size;
uniform float land_step;
uniform float padding;
uniform vec2 drift;
uniform vec2 heading;
uniform vec3 swell_time;
uniform float breeze;
uniform float strength;
uniform float close_up;

float sample_wave(vec2 p) {
	return texture(swells, p / vec2(textureSize(swells, 0))).r;
}

float depth_at(vec2 uv) {
	return max(0.0, texture(depth_map, uv).r * (255. / 4.) - cell_size * .5);
}

void fragment() {
	// Fixed native pixels keep the foam attached to a headland during a pan.
	vec2 pixel = floor(UV / TEXTURE_PIXEL_SIZE) + 0.5;
	vec2 p = pixel - origin;
	ivec2 cell = ivec2(floor(p / land_step));
	ivec2 size = textureSize(land, 0);
	vec3 base = COLOR.rgb;
	// The logical mask protects claims. The paint test also protects sloping
	// beaches, projected cliffs and the extra islets in the hand-drawn bay.
	if ((all(greaterThanEqual(cell, ivec2(0))) && all(lessThan(cell, size)) &&
			texelFetch(land, cell, 0).r > 0.0) ||
			base.b - base.r < .145 || base.g - base.r < .108) {
		discard;
	}
	vec2 depth_uv = (p / cell_size + padding) / vec2(textureSize(depth_map, 0));
	float d = depth_at(depth_uv);
	vec2 edge = min(pixel, 1. / TEXTURE_PIXEL_SIZE - pixel);
	float fade = strength * smoothstep(1., 26., min(edge.x, edge.y));

	// Broad moving shadows, followed by brief groups of silver facets. The
	// ripple and its envelope travel at different speeds in the same wind.
	float swell = sample_wave(p * vec2(.105, .24) - drift);
	float gust = smoothstep(.49, .72, swell);
	vec4 sea = vec4(0.);
	sea = mix(sea, vec4(.035, .165, .24, 1.), smoothstep(.49, .79, 1. - swell) * .17);
	sea = mix(sea, vec4(.23, .56, .57, 1.), gust * (.095 + .05 * breeze));
	if (close_up > 0. && gust > 0. && d > 4.) {
		float chop = sample_wave(p * vec2(.76, 3.35) - drift * 1.95);
		float facet = sample_wave(p * vec2(1.6, 4.7) + drift.yx * 1.27);
		float silver = smoothstep(.60, .75, chop) * gust * smoothstep(4., 15., d);
		float sparkle = .36 + .64 * smoothstep(.40, .68, facet);
		sea = mix(sea, vec4(.73, .88, .81, 1.), silver * close_up * sparkle * (.38 + .16 * breeze));
	}

	if (d < 20.) {
		// Look upwind along this shore. Offshore depth increases on an exposed
		// beach, decreases in the lee, and falls again behind a barrier island.
		vec2 ray = heading / (cell_size * vec2(textureSize(depth_map, 0)));
		float slope = (depth_at(depth_uv - ray * 8.) - depth_at(depth_uv + ray * 8.)) * .09;
		float fetch = smoothstep(2., 19., depth_at(depth_uv - ray * 25.));
		float open = smoothstep(-.5, .85, slope) * (.31 + .69 * fetch);
		// Refract two incoming wave trains towards the local shore normal.
		// Distance alone would make every beach on the map break in unison.
		float along = dot(p, heading);
		float across = dot(p, vec2(-heading.y, heading.x));
		float bank = sample_wave(p * .20 + drift * .24);
		float eddy = sample_wave(p * .73 - drift * .43);
		float lace = sample_wave(p * 2.47 + drift * .57);
		float group = sin(swell_time.z - along * .045 + across * .033 + bank);
		float chop = sin(swell_time.y - along * .21 - across * .087 + d * .49);
		float phase = d * .39 - along * .17 + across * .041 + swell_time.x;
		float roll = mod((phase + (bank - .5) * 2.9 + .48 * chop + .55 * group +
			(eddy - .5) * 1.25 + (lace - .5) * .54) * 1.909859 + 5., 12.) - 5.;
		float shallows = 1. - smoothstep(3., 20., d);
		float arc = smoothstep(.36, .65, eddy * .55 + swell * .45);
		float lift = shallows * smoothstep(0., 2.5, d) * (.84 + .24 * breeze) * (.42 + arc * .58);
		lift *= (.14 + 1.05 * open) * (.71 + .29 * group);
		float face = 1. - smoothstep(.0, 2.25, abs(roll + 1.15));
		float lip = 1. - smoothstep(.20, 1.16, abs(roll));
		float trail = smoothstep(.08, .85, roll) * (1. - smoothstep(.85, 3.85, roll));
		float bubbles = smoothstep(.48, .75, lace);
		sea = mix(sea, vec4(.13, .58, .55, 1.), shallows * (.14 + .19 * bank));
		sea = mix(sea, vec4(.04, .26, .33, 1.), face * lift * .32);
		sea = mix(sea, vec4(.38, .79, .71, 1.), (trail * .56 + lip) * lift * .52);
		float foam = lift * (lip * (.26 + .32 * arc + .19 * bubbles) + trail * bubbles * .57);
		sea = mix(sea, vec4(.87, .96, .84, 1.), min(.94, foam));
	}
	COLOR = sea * fade;
}
"""

var _paint := ShaderMaterial.new()
var _window := Rect2i()
var _stars := {}


func _init():
	show_behind_parent = true
	centered = false
	offset = -MARGIN
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_paint.shader = Shader.new()
	_paint.shader.code = SURFACE
	material = _paint
	var noise := FastNoiseLite.new()
	noise.seed = 817
	noise.frequency = .105
	noise.fractal_octaves = 3
	var swells := noise.get_seamless_image(192, 192, false, false, .25)
	_paint.set_shader_parameter("swells", ImageTexture.create_from_image(swells))


func setup(sea):
	visible = false
	texture = sea.terrain
	_stars.clear()
	_window = Rect2i()
	sea.wave.clear()
	var land: Image
	if sea.classic:
		var coast := BitMap.new()
		coast.create_from_image_alpha(sea._coast, .001)
		land = coast.convert_to_image()
	else:
		land = Image.create_from_data(sea.GRID.x, sea.GRID.y, false, Image.FORMAT_R8, sea._tiles)
	_paint.set_shader_parameter("land", ImageTexture.create_from_image(land))
	_paint.set_shader_parameter("origin", Vector2.ZERO if sea.classic else MARGIN)
	_paint.set_shader_parameter("land_step", 1. if sea.classic else float(sea.cell_size))
	_paint.set_shader_parameter("cell_size", float(sea.cell_size))
	if sea.classic:
		land.resize(land.get_width() / 3, land.get_height() / 3, Image.INTERPOLATE_NEAREST)
	# One quarter of a native pixel per step, even on the largest map.
	_paint.set_shader_parameter("depth_map", ImageTexture.create_from_image(_depth(land, sea.cell_size)))
	_paint.set_shader_parameter("padding", float(PAD))


# Two chamfer sweeps measure the distance to the nearest land cell, including
# shores along the map boundary. No GPU readback or per-frame coastline scans.
static func _depth(land: Image, step: int) -> Image:
	var cols := land.get_width()
	var rows := land.get_height()
	var stride := cols + 2 * PAD
	var h := rows + 2 * PAD
	var cells := land.get_data()
	var depth := PackedByteArray()
	depth.resize(stride * h)
	depth.fill(255)
	for y in rows:
		var start := (y + PAD) * stride + PAD
		for x in cols:
			if cells[y * cols + x]:
				depth[start + x] = 0
	var straight := step * 4
	var diagonal := roundi(straight * sqrt(2.))
	for sweep in 2:
		var side := 1 if sweep == 0 else -1
		var row := stride * side
		var x0 := 1 if sweep == 0 else stride - 2
		var x1 := stride - 1 if sweep == 0 else 0
		for y in range(1, h - 1):
			var start := (y if sweep == 0 else h - 1 - y) * stride
			for k in range(start + x0, start + x1, side):
				if depth[k] == 0:
					continue
				var cross := mini(depth[k - side], depth[k - row]) + straight
				var corners := mini(depth[k - row - 1], depth[k - row + 1]) + diagonal
				depth[k] = mini(depth[k], mini(cross, corners))
	return Image.create_from_data(stride, h, false, Image.FORMAT_R8, depth)


func sync(sea, origin_px: Vector2):
	var fade := smoothstep(.51, .99, sea.detail) * smoothstep(.48, .93, sea.factor)
	visible = sea.app.options.life and not sea.overview and fade > .001
	if not visible:
		if _window.has_area():
			_window = Rect2i()
			sea.wave.clear()
		return
	position = origin_px
	scale = Vector2.ONE * sea.factor
	var t: float = sea.clock
	var seed_value: int = sea.map_data.seed
	var side := Weather.direction(seed_value)
	var wind := absf(Weather.wind(t, seed_value)) if sea.app.options.get("weather", true) else .42
	var drift := Vector2(side * t * 1.12, t * .29) + Vector2.ONE * posmod(seed_value, 192)
	_paint.set_shader_parameter("drift", drift)
	# Roll each clock at its own complete turn, never the spatial field.
	var angle := .31 + .47 * sin(posmod(seed_value, 251) * .7)
	_paint.set_shader_parameter("heading", Vector2(side * cos(angle), sin(angle)))
	_paint.set_shader_parameter("swell_time", Vector3(fposmod(t * 1.21, TAU),
		fposmod(t * 1.77, TAU), fposmod(t * .34, TAU)))
	_paint.set_shader_parameter("breeze", wind)
	_paint.set_shader_parameter("strength", fade * (1. - .0036 * sea.app.options.soft))
	_paint.set_shader_parameter("close_up", smoothstep(.85, 2.15, sea.detail))
	_reflections(sea)


# Day uses [position, speed, phase, width] for the reflected stars. Keep those
# anchors stable across pans and generate only the blocks actually visited.
func _reflections(sea):
	if not sea.app.options.day:
		_window = Rect2i()
		sea.wave.clear()
		return
	# The camera also sees a strip of open sea outside the map. Division
	# must floor there, otherwise the western and northern blocks go missing.
	var bounds := Rect2(Vector2.ZERO, sea.world_size).grow(84.)
	var area: Rect2 = sea.visible_world.intersection(bounds)
	var lo := Vector2i((area.position / sea.BLOCK).floor())
	var hi := Vector2i((area.end / sea.BLOCK).floor())
	var window := Rect2i(lo, hi - lo + Vector2i.ONE)
	if window == _window:
		return
	_window = window
	sea.wave.clear()
	for y in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			var block := Vector2i(x, y)
			if not _stars.has(block):
				_stars[block] = _anchors(sea, block)
			sea.wave.append_array(_stars[block])


func _anchors(sea, block: Vector2i) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = sea.map_data.seed ^ 81 ^ (block.x * 73856093) ^ (block.y * 19349663)
	var result := []
	var bounds := Rect2i(Vector2i.ZERO, Vector2i(sea.world_size)).grow(84)
	var margin := Vector2i(6, 2) + Vector2i.ONE * int(sea.cell_size / 2)
	# Match Day's density filter before doing clearance tests or storing points.
	var step := maxi(1, 9 / sea.world_scale)
	for i in 17 * step:
		var p: Vector2i = block * sea.BLOCK + Vector2i(rng.randi() % sea.BLOCK, rng.randi() % sea.BLOCK)
		if (p.x * 37 + p.y * 13) % step != 0 or not bounds.has_point(p):
			continue
		if sea.classic:
			if not _clear_star(sea, p):
				continue
		elif not sea._clear_patch(p, margin, false):
			continue
		result.append([Vector2(p), rng.randf_range(.42, 1.27), rng.randf_range(0, TAU), rng.randi_range(1, 5)])
	return result


func _clear_star(sea, p: Vector2i) -> bool:
	# One pixel of drift and a five-pixel glint, plus the vertical star.
	for x in range(-1, 6):
		if not sea._water(p + Vector2i(x, 0)):
			return false
	for x in 3:
		if not sea._water(p + Vector2i(x, -1)) or not sea._water(p + Vector2i(x, 1)):
			return false
	return true
