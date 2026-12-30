extends Node2D
## City climates are painted over the existing relief. One quad per visible
## town, sharing the ownership and pending-claim masks with the frontier.
const Forest = preload("res://forest.gd")
const SURFACE := """
shader_type canvas_item;
""" + Forest.SHADER + """
uniform sampler2D holdings : filter_nearest, repeat_disable;
uniform sampler2D pending : filter_nearest, repeat_disable;
uniform sampler2D coast : filter_nearest, repeat_disable;
uniform bool classic;
uniform bool preview;
uniform int stroke;
varying vec2 world;
varying vec4 style;

void vertex() {
	world = VERTEX;
	style = COLOR;
}

// Fixed in world pixels, including where two towns' districts meet.
float grain(vec2 p) {
	vec3 a = fract(p.xyx * vec3(.1213, .1137, .1439));
	a += dot(a, a.yzx + 19.19);
	return fract((a.x + a.y) * a.z);
}
float drift(vec2 p) {
	vec2 q = floor(p);
	vec2 u = smoothstep(vec2(0.), vec2(1.), fract(p));
	return mix(mix(grain(q), grain(q + vec2(1.,0.)), u.x),
		mix(grain(q + vec2(0.,1.)), grain(q + vec2(1.)), u.x), u.y);
}
int owner(ivec2 cell) {
	if (any(lessThan(cell, ivec2(0))) || any(greaterThanEqual(cell, textureSize(holdings, 0)))) {
		return 0;
	}
	return int(round(texelFetch(holdings, cell, 0).r * 255.));
}

void fragment() {
	ivec2 px = ivec2(floor(world));
	ivec2 cell = px / 3;
	int id = int(round(style.a * 16.));
	ivec2 size = textureSize(holdings, 0);
	int land = owner(cell);
	if (any(lessThan(px, ivec2(0))) || any(greaterThanEqual(cell,size)) ||
			(land != 0 && land != id) ||
			(preview && texelFetch(pending, cell, 0).r > 0.)) {
		discard;
	}
	// Some frost can settle just beyond the frontier on neutral soil.
	// Never paint the tidal edge, a rival's land or a selected plot.
	float dry = classic ? texelFetch(coast, px + ivec2(150), 0).a :
		texture(coast, (vec2(px) + .5) / (3. * vec2(size))).r;
	if (dry <= 0.) { discard; }
	ivec2 d = px - cell * 3;
	if (land != 0 && ((d.x <= stroke && owner(cell - ivec2(1,0)) != id) ||
			(d.y <= stroke && owner(cell - ivec2(0,1)) != id) ||
			(2-d.x <= stroke && owner(cell + ivec2(1,0)) != id) ||
			(2-d.y <= stroke && owner(cell + ivec2(0,1)) != id) ||
			(d.x != 1 && d.y != 1 && owner(cell + d - ivec2(1)) != id))) {
		discard;
	}
	int depth;
	ivec2 paint_px = foliage(world, depth);
	vec3 base = texelFetch(TEXTURE, paint_px + ivec2(150), 0).rgb;
	if (base.b > base.r + .072) {
		discard;
	}
	vec2 p = vec2(px);
	float bank = drift(p / 18.);
	float fleck = drift(p / 4.) - .5;
	float r = length(UV * 2. - 1.) + .5 * (bank - .5) + .21 * fleck;
	float falloff = 1. - smoothstep(.42, .98, r);
	float snow = style.r;
	float grove = style.g;
	float brass = land == 0 ? 0. : style.b;
	float shade = dot(base, vec3(.30, .58, .12));
	float green = smoothstep(.035, .15, base.g - base.r);
	float crown = green * (1. - smoothstep(.41, .56, shade));
	float noise = grain(p) - .5;
	// Keep shadows between pine boughs. Their upper faces catch more snow
	// than the trunks. Warm stone shows through along the civic avenues.
	vec3 grass = mix(vec3(.15,.28,.21), vec3(.64,.79,.41), shade + fleck * .16);
	vec3 soil = mix(base, grass, grove * .88);
	float row = floor(p.y / 3.);
	vec2 seam = mod(p + vec2(row * 3., 0.), vec2(6.,3.));
	float edge = step(min(seam.x, seam.y), .2);
	float square = brass * (1. - crown) * (1. - smoothstep(.29, .69, r));
	vec3 stone = vec3(.83,.69,.49) * (.63 + shade * .5 - edge * .12 + noise * .07);
	soil = mix(soil, stone, square);
	float light = smoothstep(.16,.75,shade + fleck * .12);
	vec3 frost = mix(vec3(.31,.49,.64), vec3(.84,.925,.97), light);
	vec3 fir = mix(vec3(.12,.24,.30), vec3(.89,.96,.95), smoothstep(.22,.40,shade));
	frost = mix(frost, fir, crown);
	frost += .076 * fleck + .025 * noise + .078 * (bank - .5);
	float cover = snow * (1. + .08 * fleck - .29 * square - .17 * grove * crown);
	// Leave seasonal grass visible where this style paints no material.
	float pigment = min(1.0, 1.35 * max(cover, max(grove, square)));
	COLOR = vec4(mix(soil, frost, cover), pigment * falloff * (land == 0 ? .75 : .98));
}
"""

var _sea
var _paint := ShaderMaterial.new()


func setup(sea):
	_sea = sea
	show_behind_parent = true
	_paint.shader = Shader.new()
	_paint.shader.code = SURFACE
	material = _paint
	sea.add_child(self)


func set_world(sea):
	var shore: Image = sea._coast if sea.classic else Image.create_from_data(
		sea.GRID.x, sea.GRID.y, false, Image.FORMAT_R8, sea._tiles
	)
	_paint.set_shader_parameter("coast", ImageTexture.create_from_image(shore))
	_paint.set_shader_parameter("classic", sea.classic)
	_paint.set_shader_parameter("holdings", sea.frontier._holdings)
	_paint.set_shader_parameter("pending", sea.frontier._pending)


func sync(origin: Vector2):
	var sea = _sea
	visible = not sea.overview
	if not visible:
		return
	position = origin
	scale = Vector2.ONE * sea.factor
	_paint.set_shader_parameter("preview", not sea.app.claim_preview.is_empty())
	_paint.set_shader_parameter("stroke", clampi(ceili(.8 / sea.detail), 1, sea.world_scale))
	queue_redraw()


func _draw():
	var sea = _sea
	var g = sea.model
	for i in sea.visible_sites:
		var f: int = g.s.who[i]
		if f < 0 or i == g.BEACON or i in sea.moving:
			continue
		var look: Dictionary = sea.card_style.look_for(sea, f)
		if not look.active:
			continue
		var radius: float = look.radius * (1. if i == g.capital(f) else .84)
		var extent := Vector2(radius, radius * .92)
		draw_texture_rect(sea.terrain, Rect2(sea.sites[i] - extent, extent * 2.), false, look.climate)
