extends RefCounted
## Local weather and lighting only. The match clock also works on a remote peer.
const CYCLE = 135.0
const HEARTH = Color("ffb153")
const NIGHT = Color("102348")
const SEA_MIST = Color("b9ddd9")
const KEEP_WINDOWS = [
	Vector2(-28, -11),
	Vector2(19, -10),
	Vector2(-19, -15),
	Vector2(-15, -15),
	Vector2(16, -14),
	Vector2(-6, -9),
	Vector2(4, -9),
	Vector2(-8, -24),
	Vector2(-2, -24),
	Vector2(-9, -17),
	Vector2(6, -17)
]
const TOWN_WINDOWS = [Vector2(-17, -3), Vector2(-8, -10), Vector2(0, -10), Vector2(7, -6)]
const CHANNELS = [
	Vector2(129, 237),
	Vector2(296, 244),
	Vector2(397, 117),
	Vector2(443, 295),
	Vector2(536, 232),
	Vector2(774, 243),
	Vector2(411, 394)
]
var cloud: Texture2D
var wick: Texture2D
var mist: Texture2D
var channels = []


func setup(sea):
	if not cloud:
		_make_textures()
	channels = CHANNELS if sea.classic else []
	if sea.classic:
		return
	var rng = RandomNumberGenerator.new()
	rng.seed = sea.map_data.seed ^ 1172
	for i in CHANNELS.size() * sea.world_scale:
		var channel = sea.find_patch(rng, Vector2i(75, 13), false)
		if channel.is_finite():
			channels.append(channel)


func _make_textures():
	# Sparse banks with a rough lower edge. Quantise both the contours and the
	# opacity steps once, so getting closer never reveals a smooth vector disc.
	var noise = FastNoiseLite.new()
	noise.seed = 1172
	noise.frequency = .032
	noise.fractal_octaves = 4
	noise.fractal_gain = .48
	var patches = Image.create(224, 120, false, Image.FORMAT_RGBA8)
	var wisps = Image.create(88, 11, false, Image.FORMAT_RGBA8)
	var halo = Image.create(41, 41, false, Image.FORMAT_RGBA8)
	for y in 120:
		for x in 224:
			var distance = Vector2((x - 111.) / 111., (y - 59.) / 59.).length()
			var value = noise.get_noise_2d(x, y)
			var cover = (1. - smoothstep(.05, 1., distance)) * smoothstep(-.43, .44, value + .2)
			patches.set_pixel(x, y, Color(1, 1, 1, roundf(cover * 14.) / 14.))
	for y in 11:
		for x in 88:
			var fade = Vector2((x - 43.) / 43., (y - 5.) / 5.).length()
			var strands = noise.get_noise_2d(x * 2., y * 15.)
			var cover = (1. - smoothstep(.04, 1., fade)) * smoothstep(-.35, .45, strands)
			wisps.set_pixel(x, y, Color(1, 1, 1, roundf(cover * 9.) / 9.))
	for y in 41:
		for x in 41:
			var d = Vector2(x - 20, y - 20).length() / 20.
			var intensity = pow(maxf(0., 1. - d), 2.7)
			halo.set_pixel(x, y, Color(1, 1, 1, roundf(intensity * 22.) / 22.))
	cloud = ImageTexture.create_from_image(patches)
	mist = ImageTexture.create_from_image(wisps)
	wick = ImageTexture.create_from_image(halo)


func _glow(sea, p, radius, strength):
	var corner = (p - Vector2.ONE * radius).round()
	sea.draw_texture_rect(wick, Rect2(corner, Vector2.ONE * (radius * 2 + 1)), false, Color(HEARTH, strength))


func _windows(sea, i, p, home, t, darkness):
	var points = KEEP_WINDOWS if home else TOWN_WINDOWS
	var strength = smoothstep(.12, .61, darkness)
	_glow(sea, p + Vector2(-1, -3), 19 if home else 13, .21 * strength)
	for j in points.size():
		# Each household lights up at a different time. No flashing windows.
		var light = smoothstep(.12, .78, darkness - fposmod(i * .174 + j * .426, .32))
		if light <= 0.:
			continue
		var pt = p + points[j]
		var a = light * (.92 + .04 * sin(t * 1.72 + j) + .04 * sin(t * 2.71 + i))
		_glow(sea, pt, 6, .27 * a)
		sea.draw_rect(Rect2(pt, Vector2(1, 2)), Color(1., .63, .15, a))
		sea.draw_rect(Rect2(pt, Vector2.ONE), Color(1., .94, .57, a))


func paint(sea):
	var s = sea.model.s
	var live = sea.app.running or sea.app.page == "watch"
	var t = sea.app.now() if live else sea.clock
	var hour = fposmod(t, CYCLE) if live else 13.0
	# Sunrise crosses the cycle boundary, avoiding a colour jump at t=135.
	var morning = hour - CYCLE if hour > 111. else hour
	var dawn = (1. - smoothstep(-4., 16., morning)) * smoothstep(-19., -4., morning)
	var sunset = smoothstep(54., 77., hour) * (1. - smoothstep(77., 98., hour))
	var night = smoothstep(74., 99., hour) * (1. - smoothstep(113., 135., hour))
	var shade = .66 + .34 * sin(t * .028 - .75)
	for n in 7 * sea.world_scale if not sea.overview else 0:
		var p = Vector2(
			fposmod(173 * n + t * (2.3 + .21 * (n % 3)), sea.world_size.x + 300.) - 247.,
			fposmod(n * 127., sea.world_size.y + 2.) - 44. + 23. * sin(n + t * .019)
		)
		if not sea.visible_world.intersects(Rect2(p, cloud.get_size())):
			continue
		var a = (.046 if not live else .092 + .054 * shade) * (1. - .6 * night)
		sea.draw_texture(cloud, p.round(), Color(Color("152a43"), a))
	if dawn + sunset > .001:
		var color = Color("ffd27b") if dawn > sunset else Color("f09052")
		var weight = .062 * dawn + .118 * sunset
		sea.draw_rect(sea.visible_world, Color(color, weight))
	if night > .001:
		sea.draw_rect(sea.visible_world, Color(NIGHT, night * .48))
	if sea.overview:
		return
	var vapour = .14 * dawn + .11 * night + .075 * sunset
	if vapour > .005:
		for n in channels.size():
			if not sea.visible_world.has_point(channels[n]):
				continue
			var drift = Vector2(16. * sin(.078 * t + 3. * n), 2. * cos(.117 * t + n))
			var p = channels[n] + drift
			sea.draw_texture(mist, p.round() - Vector2(44, 5), Color(SEA_MIST, vapour))
			sea.draw_texture(mist, p.round() - Vector2(58, 1), Color(SEA_MIST, vapour * .55))
	var reflection = .5 * sunset + .37 * dawn + .38 * night
	if not sea.classic and reflection > .005 and sea.detail >= .55:
		var col = Color("ffdf8c").lerp(Color("b8eefd"), night)
		for idx in range(0, sea.wave.size(), 5):
			var w = sea.wave[idx]
			if not sea.visible_world.has_point(w[0]):
				continue
			var strength = sin(t * w[1] * 1.9 + w[2])
			if strength < .58:
				continue
			var width = maxf(1., roundf(w[3] * strength))
			sea.draw_rect(Rect2(w[0], Vector2(width, 1)), Color(col, (strength - .58) * reflection))
	var darkness = maxf(night, .51 * sunset)
	if darkness > .13:
		for i in sea.visible_sites:
			if i == sea.Game.BEACON or sea.moving.has(i):
				continue
			var f = s.who[i]
			if f < 0:
				continue
			if sea.detail < .62:
				_glow(sea, sea.sites[i] + Vector2(0, -6), 20, .25 * darkness)
				continue
			_windows(sea, i, sea.sites[i], i == sea.model.capital(f), t, darkness)
	if s.beacon and s.t >= sea.model.open_at:
		var lamp = sea.sites[20] + Vector2(-1, -36)
		_glow(sea, lamp, 24, .28 + night * .31)
		_glow(sea, lamp, 8, .45 + .05 * sin(t * 4.4))
		sea.draw_rect(Rect2(lamp - Vector2.ONE, Vector2(2, 3)), Color("fff5b7"))
