extends RefCounted
## Pixel heights follow the same overlapping stamps as the terrain. Keep the
## RGB base intact: only close views unpack a small window of forest depth.
const Weather = preload("res://weather.gd")
const BLOCK := 256
const MARGIN := Vector2i(150, 150)
const HEIGHT := 31
const TAG := &"_forest_depth"
const SHADER := """
uniform sampler2D forest_depth : filter_nearest, repeat_disable;
uniform sampler2D forest_rgb : filter_nearest, repeat_disable;
uniform ivec2 forest_corner;
uniform vec4 forest_air = vec4(0.0);

int branch(ivec2 px) {
	ivec2 u = px - forest_corner;
	if (any(lessThan(u, ivec2(0))) || any(greaterThanEqual(u, textureSize(forest_depth, 0)))) {
		return 0;
	}
	return int(round(texelFetch(forest_depth, u, 0).r * 255.0));
}

// The low byte remains the original species + height for actor occlusion.
// Bit 8 identifies the selected sample. Bits 9..14 are the other sample's
// coverage (0 to 1/2), keeping even the highest tag below 32768.
const int UPWIND = 256;
const float COVERAGE = 126.;
const vec3 LUMA = vec3(.23, .66, .11);

ivec2 foliage(vec2 world, out int depth) {
	ivec2 p = ivec2(floor(world));
	float radius = clamp(.6 * fwidth(world.x), .08, .5);
	depth = 0;
	if (forest_air.w <= 0.0) { return p; }
	depth = branch(p);
	float side = sign(forest_air.x);
	if (side == 0.0 || depth >= 224) { return p; }
	ivec2 upwind = p - ivec2(int(side), 0);
	int next_leaf = branch(upwind);
	if (next_leaf >= 224) { return p; }
	float h = float(max(depth & 31, next_leaf & 31));
	if (h > 3.0) {
		float phase = forest_air.y - side * float(p.x) * .024 - float(p.y) * .014;
		float gust = .5 + .32 * sin(phase) + .18 * sin(phase * 1.63 + forest_air.z);
		float sway = abs(forest_air.x) * (.18 + .82 * gust) * smoothstep(3., 12., h);
		float u = side > 0. ? fract(world.x) : 1. - fract(world.x);
		float coverage = smoothstep(max(0., u - radius), min(1., u + radius), sway);
		if (coverage > .5) {
			depth = next_leaf | UPWIND | (int(round((1. - coverage) * COVERAGE)) << 9);
			return upwind;
		}
		depth |= int(round(coverage * COVERAGE)) << 9;
	}
	return p;
}

// Group the pixels belonging to one bough. A neighbour with the same
// species and root row is part of the same horizontal run. Do not extend
// colour across its silhouette, onto a trunk or onto a higher ridge.
vec3 bough(ivec2 p, vec3 dye, vec3 natural, vec4 season, int depth) {
	if (depth >= 224 || (depth & 31) <= 1) { return dye; }
	int tree = depth >> 5;
	float light = dot(natural, LUMA);
	float height = float(depth & 31);
	bool bark = natural.r > natural.g + .035 && tree != 3;
	if (!bark) {
		ivec2 dx = ivec2(1, 0);
		bool left = branch(p - dx) == depth;
		bool right = branch(p + dx) == depth;
		float high = smoothstep(3., 13., height);
		// Break up the checkerboard inside an oak. Keep a warm, stepped
		// leading edge and a single cool outer edge on the shaded side.
		ivec2 q = p + ivec2(150);
		float a = left ? dot(texelFetch(forest_rgb, q - dx, 0).rgb, LUMA) : light;
		float b = right ? dot(texelFetch(forest_rgb, q + dx, 0).rgb, LUMA) : light;
		float target = light;
		if (left && right) {
			target = clamp(light, min(a, b) - .09, max(a, b) + .09);
			target = mix(target, .5 * (a + b), .23);
			// A sunlit needle usually has a second pixel of reflected light.
			if (a > light && branch(p - 2 * dx) != depth) {
				target = max(target, a - .10);
			}
		} else if (left) {
			target = max(light * .89, min(a - .11, light + .04));
		} else if (right) {
			target = min(light + .024, b + .08);
		}
		float shade = clamp((target - light) * .84, -.17, .15) + (high - .6) * .064;
		vec3 ink = shade > 0. ? vec3(1.17, .98, .52) : vec3(.91, 1., .55);
		vec3 stroke = ink * shade * (tree == 4 ? .53 : 1.);
		dye += stroke;
		natural += stroke;
		light = dot(natural, LUMA);
	}
	float cap = smoothstep(.28, .52, light);
	float sunrise = forest_air.w - 1.;
	vec3 sun = vec3(.22, .10, -.018) * sunrise * (.15 + .85 * cap);
	// Cool undersides, small deposits on sunlit boughs. Native alpine
	// pines already carry snow, even in early summer.
	if (tree == 4) { return natural + sun; }
	vec3 cold = mix(vec3(.115, .235, .245), vec3(.50, .64, .655), light);
	cold = mix(cold, vec3(.84, .90, .87), cap * .90);
	float autumn = (tree == 2 || tree == 3 || tree == 5) ? 1. : .32;
	vec3 normal = mix(natural, dye, 1. - (1. - autumn) * season.z);
	return mix(normal, cold, season.w * .94) + sun;
}

// The second side of a moving edge needs its own terrain pigment. Match
// frontier_view's seasonal tint before blending, especially across red
// autumn leaves and the pale ground between them.
vec3 edge_season(vec3 c, vec4 season) {
	float leaf = smoothstep(.045, .21, c.g - c.b) * smoothstep(-.115, .055, c.g - c.r);
	float crown = smoothstep(.025, .12, c.g - c.r);
	vec3 gold = mix(vec3(.17, -.058, -.06), vec3(.36, -.084, -.08), crown);
	vec3 frost = vec3(.58, .62, .68) * c.g + vec3(.20, .25, .26);
	vec3 tint = vec3(.087, .015, -.046) * season.y + .79 * gold * season.z;
	return c + leaf * (tint + .60 * season.w * (frost - c));
}

vec3 canopy_pixel(vec2 texel, vec3 dye, vec3 base, vec4 season, int hit) {
	if (hit == 0 || (hit >= 224 && hit < UPWIND)) { return dye; }
	ivec2 p = ivec2(floor(texel)) - ivec2(150);
	ivec2 dx = ivec2(int(sign(forest_air.x)), 0);
	bool shifted = (hit & UPWIND) != 0;
	ivec2 q = shifted ? p - dx : p;
	vec3 first = bough(q, dye, base, season, hit & 255);
	if (hit >> 9 == 0) { return first; }
	ivec2 other = shifted ? p : p - dx;
	vec3 next = texelFetch(forest_rgb, other + ivec2(150), 0).rgb;
	vec3 second = bough(other, edge_season(next, season), next, season, branch(other));
	return mix(first, second, float(hit >> 9) / COVERAGE);
}

// Canvas built-ins are available to the calling fragment only.
#define leaf_light(dye, base, season, hit) canopy_pixel(UV / TEXTURE_PIXEL_SIZE, dye, base, season, hit)
"""


# Bake one horizontal strip at a time. The guard rows keep the next row
# of mountains and trees free to cover the last few crowns of this strip.
class Rows:
	const GUARD := 80 # The tallest ridge, including its shadow, is 71 pixels high.
	var blocks := {}
	var strip: Image
	var _slopes := {}
	var top := 0
	var blank := PackedByteArray()

	func _init(width: int):
		var stride := ceili(float(width) / BLOCK) * BLOCK
		strip = Image.create(stride, BLOCK + GUARD * 2, false, Image.FORMAT_R8)
		blank.resize(BLOCK * BLOCK)

	func advance(y: int):
		while y >= top + BLOCK + GUARD:
			for x in range(0, strip.get_width(), BLOCK):
				var data := strip.get_region(Rect2i(x, 0, BLOCK, BLOCK)).get_data()
				if data != blank:
					blocks[Vector2i(x / BLOCK, top / BLOCK)] = data.compress(FileAccess.COMPRESSION_FASTLZ)
			var bottom := strip.get_region(Rect2i(0, BLOCK, strip.get_width(), GUARD * 2))
			strip.fill(Color.BLACK)
			strip.blit_rect(bottom, Rect2i(Vector2i.ZERO, bottom.get_size()), Vector2i.ZERO)
			top += BLOCK

	static func depth_stamp(src: Image, kind: int, root := 1) -> Image:
		var stamp := Image.create(src.get_width(), src.get_height(), false, Image.FORMAT_R8)
		if kind >= 0:
			for y in src.get_height() - root:
				var tag := (kind << 5) + mini(HEIGHT, src.get_height() - y - root)
				stamp.fill_rect(Rect2i(0, y, src.get_width(), 1), Color8(tag, 0, 0))
		return stamp

	func clear_peak(sprite: Image, box: Rect2i, corner: Vector2i):
		if not _slopes.has(box.size):
			_slopes[box.size] = depth_stamp(sprite, 7, 3)
		strip.blit_rect_mask(_slopes[box.size], sprite, box, corner - Vector2i(0, top))

	func finish(img: Image):
		advance(img.get_height() + BLOCK + GUARD)
		img.set_meta(TAG, blocks)


# The authored islands predate generated terrain. Recover only their tree
# pigments under the original light variation, then trace down to the roots.
const ISLAND_TONES := [
	["193933", "235040", "37704c", "699451", "203d32", "335736", "50743d", "91a94e", "163536", "214437", "345f40", "567d41"],
	["324529", "597838", "85a349", "afbc58", "47452a", "86692f", "b99236", "deb64c", "2b432b", "426437", "698a37", "8fa74a"],
	["493e2a", "423529"]
]
static var _islands: Image

static func islands(img: Image) -> Image:
	if _islands:
		return _islands
	var table := {}
	for species in ISLAND_TONES.size():
		for hex in ISLAND_TONES[species]:
			var c := Color(hex)
			for j in range(-180, 181):
				var light := j * .001
				var k := .985 + light
				var b := int(c.b8 * k + maxf(0., -80. * light))
				var key := (int(c.r8 * k) << 16) + (int(c.g8 * k) << 8) + b
				table[key] = [32, 64, 96][species]
	if img.is_compressed():
		img.decompress()
	if img.get_format() not in [Image.FORMAT_RGB8, Image.FORMAT_RGBA8]:
		img.convert(Image.FORMAT_RGB8)
	var width := img.get_width()
	var data := PackedByteArray()
	data.resize(width * img.get_height())
	var pixels := img.get_data()
	var stride := 4 if img.get_format() == Image.FORMAT_RGBA8 else 3
	for i in range(data.size() - width - 2, width, -1):
		var j := i * stride
		if pixels[j + 2] > 100 or pixels[j + 1] > 220:
			continue
		var key := (pixels[j] << 16) + (pixels[j + 1] << 8) + pixels[j + 2]
		var trunk: int = table.get(key, 0)
		if trunk:
			var below := data[i + width] & HEIGHT
			if below == 0:
				below = maxi(data[i + width - 1] & HEIGHT, data[i + width + 1] & HEIGHT)
			data[i] = 1 if trunk == 96 else trunk + mini(15, 1 + below)
	_islands = Image.create_from_data(width, img.get_height(), false, Image.FORMAT_R8, data)
	return _islands

const ACTOR_SHADER := """
shader_type canvas_item;
""" + SHADER + """
varying vec2 world;
varying float feet;
varying float shade;

void vertex() {
	world = VERTEX;
	feet = round(COLOR.r * 255.) * 256. + round(COLOR.g * 255.);
	shade = COLOR.b;
}

void fragment() {
	int height;
	ivec2 p = foliage(world, height);
	if ((height & 31) > 0 && float(p.y + (height & 31)) > feet) {
		discard;
	}
	COLOR = shade < .5 ? vec4(.086, .145, .122, .49) : texture(TEXTURE, UV);
}
"""


var _actors: Node2D
var _blocks := {}
var _cache := {}
var _trails := {}
var _island: Image
var _window := Rect2i()
var _map_size := Vector2i()
var _depth: ImageTexture
var _paints: Array[ShaderMaterial] = []
var _air := Vector4.ZERO
var _seed := 0


func setup(sea):
	_blocks = sea.terrain.get_meta(TAG, {})
	_island = islands(sea.terrain.get_image()) if sea.classic and not _islands else _islands if sea.classic else null
	_map_size = Vector2i(sea.terrain.get_size())
	_seed = sea.map_data.seed
	_cache.clear()
	_trails.clear()
	_window = Rect2i()
	_air = Vector4.ZERO
	if not _actors:
		_actors = Node2D.new()
		_actors.show_behind_parent = true
		_actors.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var paint := ShaderMaterial.new()
		paint.shader = Shader.new()
		paint.shader.code = ACTOR_SHADER
		_actors.material = paint
		sea.add_child(_actors)
	_paints = [sea.frontier.material, sea.districts.material, _actors.material]
	# Reuse the terrain RID. No second RGB buffer or readback for the canopy.
	sea.frontier.material.set_shader_parameter("forest_rgb", sea.terrain)
	for pass_ in _paints:
		pass_.set_shader_parameter("forest_air", _air)


# Only inspect candidate trails on a new map. A fox can pass behind a few
# trees, but it needs a window into the clearing at some point in its walk.
func trail(p: Vector2i) -> bool:
	var windows := 0
	for dx in [-10, -5, 0, 5, 10]:
		var open := 0
		for lift in [2, 5]:
			var sample := p + MARGIN + Vector2i(dx, -lift)
			var block := sample / BLOCK
			if not _blocks.has(block):
				open += 1
				continue
			if not _trails.has(block):
				if _trails.size() >= 24:
					_trails.clear()
				_trails[block] = _blocks[block].decompress(BLOCK * BLOCK, FileAccess.COMPRESSION_FASTLZ)
			var depth: int = _trails[block][sample.y % BLOCK * BLOCK + sample.x % BLOCK]
			open += int((depth & HEIGHT) <= lift)
		windows += int(open == 2)
	return windows >= 2


func finish_trails():
	_trails.clear()


func _update(view: Rect2):
	var inside := Rect2i(Vector2i(view.position.floor()) + MARGIN, Vector2i(view.size.ceil()) + Vector2i.ONE)
	inside = inside.intersection(Rect2i(Vector2i.ZERO, _map_size))
	if _window.encloses(inside) and (_island or _window.size.x - inside.size.x < 3 * BLOCK):
		return
	var sheet: Image
	if _island:
		sheet = _island
		_window = Rect2i(Vector2i.ZERO, _map_size)
	else:
		var lo := (inside.position - Vector2i(62, 62)).max(Vector2i.ZERO) / BLOCK
		var hi := (inside.end + Vector2i(62, 62)).min(_map_size) / BLOCK + Vector2i.ONE
		_window = Rect2i(lo * BLOCK, (hi - lo) * BLOCK)
		sheet = Image.create(_window.size.x, _window.size.y, false, Image.FORMAT_R8)
		var visible := {}
		for y in range(lo.y, hi.y):
			for x in range(lo.x, hi.x):
				var at := Vector2i(x, y)
				if not _blocks.has(at):
					continue
				var block: Image = _cache.get(at)
				if not block:
					var raw: PackedByteArray = _blocks[at].decompress(BLOCK * BLOCK, FileAccess.COMPRESSION_FASTLZ)
					block = Image.create_from_data(BLOCK, BLOCK, false, Image.FORMAT_R8, raw)
				visible[at] = block
				sheet.blit_rect(block, Rect2i(0, 0, BLOCK, BLOCK), (at - lo) * BLOCK)
		_cache = visible
	if _depth and Vector2i(_depth.get_size()) == _window.size:
		_depth.update(sheet)
	else:
		_depth = ImageTexture.create_from_image(sheet)
	for pass_ in _paints:
		pass_.set_shader_parameter("forest_depth", _depth)
		pass_.set_shader_parameter("forest_corner", _window.position - MARGIN)


func begin(sea):
	RenderingServer.canvas_item_clear(_actors.get_canvas_item())
	_actors.position = sea.frontier.position
	_actors.scale = sea.frontier.scale
	var state := Vector4.ZERO
	if not sea.overview and (_island or not _blocks.is_empty()):
		_update(sea.visible_world)
		var live: bool = sea.app.running or sea.app.page == "watch"
		var t: float = sea.app.now() if live else sea.clock
		var dawn: float = sea.day.sky(t).x if live and sea.app.options.day else 0.
		var side := Weather.direction(_seed) if sea.app.options.life else 0.
		side *= smoothstep(.85, 1.49, sea.detail) * smoothstep(.85, 2.12, sea.factor)
		var phase := t * 1.14 + posmod(_seed, 251) * .19
		state = Vector4(side, phase, t * .42, 1. + dawn)
	if state != _air:
		_air = state
		for pass_ in _paints:
			pass_.set_shader_parameter("forest_air", state)


# Keep the ground plane separate from the footfall animation. Modulation
# carries a 16-bit root row and one bit for the ground shadow to the shader.
# All ground sprites share a single canvas item and one depth lookup.
func draw(tex: Texture2D, origin: Vector2, feet: int, left := false):
	var size := tex.get_size()
	if left:
		size.x = -size.x
	var tag := Color8(feet >> 8, feet & 255, 255)
	RenderingServer.canvas_item_add_texture_rect(_actors.get_canvas_item(), Rect2(origin, size), tex.get_rid(), false, tag)


func shadow(p: Vector2, width: float):
	var feet := roundi(p.y)
	var tag := Color8(feet >> 8, feet & 255, 0)
	var rect := Rect2(roundf(p.x - width), feet, 2. * width + 1., 1.)
	RenderingServer.canvas_item_add_rect(_actors.get_canvas_item(), rect, tag)
