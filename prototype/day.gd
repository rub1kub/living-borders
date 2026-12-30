extends RefCounted
## Local weather and lighting only. The match clock also works on a remote peer.
const Seasons = preload("res://seasons.gd")
const CYCLE = 135.0
const HEARTH = Color("ffb153")
const NIGHT = Color("091e47")
const SEA_MIST = Color("b9ddd9")
const KEEP_WINDOWS = [
	Vector2(-26, -10),
	Vector2(19, -10),
	Vector2(-19, -15),
	Vector2(-16, -15),
	Vector2(16, -14),
	Vector2(-10, -11),
	Vector2(9, -11),
	Vector2(-8, -24),
	Vector2(-2, -24),
	Vector2(-9, -17),
	Vector2(6, -17)
]
const TOWN_WINDOWS = [Vector2(-16, -2), Vector2(-8, -10), Vector2(0, -10), Vector2(7, -6)]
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
var weather := preload("res://weather.gd").new()
var season_view := Seasons.new()
var _last_tint := Vector4.ZERO
var _gradients: Array[Texture2D] = []


func setup(sea):
	season_view.setup()
	weather.setup()
	_last_tint = Vector4.ZERO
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
	_gradients = [
		_gradient(Color("9c83982e"), Color("ffcc7923"), Color("f7c6a12d")),
		_gradient(Color("f69a7b37"), Color("ffa44d28"), Color("7a4c823c")),
		_gradient(Color("121a435e"), Color("10265463"), Color("161c4c6b"))
	]
	cloud = ImageTexture.create_from_image(patches)
	mist = ImageTexture.create_from_image(wisps)
	wick = ImageTexture.create_from_image(halo)


func _glow(sea, p, radius, strength):
	var corner = (p - Vector2.ONE * radius).round()
	sea.draw_texture_rect(wick, Rect2(corner, Vector2.ONE * (radius * 2 + 1)), false, Color(HEARTH, strength))


func _windows(sea, i, p, home, t, darkness):
	var points = KEEP_WINDOWS if home else TOWN_WINDOWS
	var plan = sea.parish.spots[i]
	if not plan:
		return
	p = p.round()
	var flag: Rect2 = sea.parish.standard(sea, i, home).box
	var strength = smoothstep(.12, .61, darkness)
	_glow(sea, p + Vector2(-1, -3), 27 if home else 18, .40 * strength)
	for j in points.size():
		if (j == 0 and not plan.hall_site) or (home and j == 1 and not (plan.wings & 1)):
			continue
		# Each household lights up at a different time. No flashing windows.
		var light = smoothstep(.12, .78, darkness - fposmod(i * .174 + j * .426, .32))
		if light <= 0.:
			continue
		var pt = p + points[j]
		if flag.has_point(pt):
			continue
		var a = light * (.92 + .04 * sin(t * 1.72 + j) + .04 * sin(t * 2.71 + i))
		_glow(sea, pt, 8, .51 * a)
		sea.draw_rect(Rect2(pt, Vector2(1, 2)), Color(1., .63, .15, a))
		sea.draw_rect(Rect2(pt, Vector2.ONE), Color(1., .94, .57, a))
	# The same lots that made it through construction provide their own
	# windows. Paint over the night wash, beneath soldiers and alarms.
	for lamp: Vector3 in plan.windows:
		var pt := Vector2(lamp.x, lamp.y)
		_glow(sea, pt, 10, .64 * lamp.z)
		sea.draw_rect(Rect2(pt, Vector2(1, 2)), Color(1., .63, .2, lamp.z))
		sea.draw_rect(Rect2(pt, Vector2.ONE), Color(1., .93, .63, lamp.z))


# Sunrise spans the cycle seam. All local clocks, including wildlife, use this curve.
static func sky(t: float) -> Vector3:
	var hour := fposmod(t, CYCLE)
	var morning := hour - CYCLE if hour > 111. else hour
	var dawn := (1. - smoothstep(-4., 16., morning)) * smoothstep(-19., -4., morning)
	var sunset := smoothstep(54., 77., hour) * (1. - smoothstep(77., 98., hour))
	var night := smoothstep(74., 99., hour) * (1. - smoothstep(113., CYCLE, hour))
	return Vector3(dawn, sunset, night)


func _gradient(top: Color, belt: Color, bottom: Color) -> Texture2D:
	var ramp := Image.create(1, 192, false, Image.FORMAT_RGBA8)
	for i in 192:
		var y := i / 191.
		var tone := top.lerp(belt, smoothstep(0., .51, y))
		ramp.set_pixel(0, i, tone.lerp(bottom, smoothstep(.51, 1., y)))
	return ImageTexture.create_from_image(ramp)


func ground(sea):
	var live: bool = sea.app.running or sea.app.page == "watch"
	var t: float = sea.app.now() if live else sea.clock
	var w := Seasons.blend(t if live else 0.)
	if _last_tint != w:
		sea.frontier.set_seasons(w)
		_last_tint = w
	# No time-of-day cues under a menu or with day/night disabled.
	season_view.paint(sea, w, t)
	var weather_enabled: bool = live and sea.app.options.get("weather", true)
	var forecast := weather.blend(t, sea.map_data.seed) if weather_enabled else Vector3.ZERO
	if not sea.app.options.day:
		if weather_enabled:
			weather.paint(sea, t, w, Vector3.ZERO, forecast)
		return
	var sky_light := sky(t if live else 13.)
	var dawn := sky_light.x
	var sunset := sky_light.y
	var night := sky_light.z
	var size: Vector2 = sea.app.size / sea.factor + Vector2(2, 2)
	var view := Rect2(sea.focus - size * .5, size)
	for i in 3:
		if sky_light[i] > .002:
			var alpha := sky_light[i] * (.67 if sea.overview else 1.)
			sea.draw_texture_rect(_gradients[i], view, false, Color(Color.WHITE, alpha))
	if sea.overview:
		return
	var vapour := .165 * dawn + .11 * night + .078 * sunset
	if weather_enabled and vapour > .005:
		for n in channels.size():
			if not sea.visible_world.has_point(channels[n]):
				continue
			var drift := Vector2(16. * sin(.078 * t + 3. * n), 2. * cos(.117 * t + n))
			var p: Vector2 = channels[n] + drift
			sea.draw_texture(mist, p.round() - Vector2(44, 5), Color(SEA_MIST, vapour))
			sea.draw_texture(mist, p.round() - Vector2(58, 1), Color(SEA_MIST, vapour * .55))
	if sky_light.length_squared() > .0001 and sea.detail >= .55:
		var opacity := 1. - forecast.dot(Vector3(.18, .46, .28))
		_water_lights(sea, view, t, sky_light, opacity)
	if weather_enabled:
		weather.paint(sea, t, w, sky_light, forecast)


# The moon and its wake slide across the water as the view pans. They are
# reflections, so the islands must break up their silhouette at the coast.
func _water(sea, p: Vector2, half_width: int) -> bool:
	var mid := Vector2i(p)
	if not sea.classic:
		var gap: int = sea.cell_size / 4
		return sea._clear_patch(mid, Vector2i(half_width + gap, gap), false)
	if not Rect2(Vector2.ZERO, sea.world_size).grow(96.).has_point(p):
		return false
	for offset in range(-half_width, half_width + 1, 2):
		if not sea._water(mid + Vector2i(offset, 0)):
			return false
	return true


func _water_lights(sea, view: Rect2, t: float, sky_light: Vector3, opacity: float):
	var light := sky_light * opacity
	var night := light.z
	var shine := light.dot(Vector3(.37, .55, .77))
	var tone := Color("ffcd78").lerp(Color("ade9ff"), sky_light.z)
	var step := maxi(1, 9 / sea.world_scale)
	var visible_stars := view.grow(22.)
	for w in sea.wave:
		var p: Vector2 = w[0]
		if int(p.x * 37. + p.y * 13.) % step != 0 or not visible_stars.has_point(p):
			continue
		var cycle: float = t * w[1] * .66 + w[2]
		var wave := .5 + .5 * sin(cycle)
		var alpha := (.21 + .57 * wave) * shine
		if alpha < .04:
			continue
		var width := maxi(1, roundi(w[3] * (.26 + .74 * wave)))
		var point := p + Vector2(roundf(sin(cycle * .67)), 0.)
		sea.draw_rect(Rect2(point, Vector2(width, 1)), Color(tone, alpha))
		if w[3] > 3 and night > .1:
			var center := point + Vector2(1, 0)
			var glow := night * (.36 + .64 * wave)
			sea.draw_texture(wick, center - Vector2(20, 20), Color(tone, glow * .13))
			sea.draw_rect(Rect2(center + Vector2.UP, Vector2(1, 3)), Color(tone, glow * .45))
			sea.draw_rect(Rect2(center, Vector2.ONE), Color("fcfce7", glow))
	# Keep the disc and its trail modest in close-ups. The offset changes
	# slowly over each night and is identical on a paused frame and a peer.
	var hour := fposmod(t, CYCLE)
	var orbit := sin((hour - 104.) * TAU / CYCLE)
	var axis := view.get_center() + view.size * Vector2(orbit * .045, -.211 + .065 * orbit * orbit)
	var extent := minf(1., view.size.y / 285.)
	var sun := .78 * light.y + .46 * light.x
	if night > .04 and _water(sea, axis.round(), 2):
		var radius := 46. * extent
		sea.draw_texture_rect(
			wick, Rect2(axis - Vector2.ONE * radius, Vector2.ONE * radius * 2.),
			false, Color(tone, .38 * night)
		)
		for row in range(-7, 8):
			var r := row / 7.
			var width := maxi(1, roundi(10. * sqrt(1. - r * r) * extent))
			var crest := roundf(sin(t * 1.1 + row * 2.11) * (1.35 + r))
			var pt := (axis + Vector2(crest, row * extent)).round()
			if not _water(sea, pt, width):
				continue
			var alpha := night * (.66 + .11 * cos(row * 2.34 + t * 1.13))
			if row == 3 or row == 6:
				alpha *= .33
			sea.draw_rect(Rect2(pt - Vector2(width, 0), Vector2(2 * width, 1)), Color("d0f3ff", alpha))
	for n in 56:
		var u := n / 56.
		var along := 9. + 153. * u
		var spread := 9. + u * 41.
		var wind := sin(n * .911 + t * .68)
		var side := spread * (.73 * sin(3.87 * n) + .18 * wind)
		var pt := (axis + Vector2(side, along) * extent).round()
		var sheen := .52 + .48 * sin(t * .95 + 1.71 * n)
		var alpha := (.17 + .51 * sheen) * (night + sun) * (1. - u)
		if alpha < .035:
			continue
		var width := maxi(1, roundi(extent * (1.7 + (1. - u) * 3.7 + 1.65 * wind)))
		if _water(sea, pt, width):
			sea.draw_rect(Rect2(pt - Vector2(width, 0), Vector2(width * 2, 1)), Color(tone, alpha))


func paint(sea):
	if sea.overview:
		return
	var s = sea.model.s
	var t: float = sea.app.now() if sea.app.running or sea.app.page == "watch" else 13.
	var sky_light := sky(t)
	var night := sky_light.z
	var sunset := sky_light.y
	if sunset > .005:
		sea.draw_rect(sea.visible_world, Color("f08756", .055 * sunset))
	if night > .005:
		sea.draw_rect(sea.visible_world, Color(NIGHT, night * .18))
	var darkness = maxf(night, .51 * sunset)
	if darkness > .13:
		for i in sea.visible_sites:
			if i == sea.Game.BEACON or sea.moving.has(i):
				continue
			var f = s.who[i]
			if f < 0:
				continue
			if sea.detail < .62:
				_glow(sea, sea.sites[i] + Vector2(0, -6), 26, .4 * darkness)
				continue
			_windows(sea, i, sea.sites[i], i == sea.model.capital(f), t, darkness)
	if s.beacon and s.t >= sea.model.open_at:
		var lamp = sea.sites[sea.Game.BEACON] + Vector2(-1, -36)
		_glow(sea, lamp, 24, .28 + night * .31)
		_glow(sea, lamp, 8, .45 + .05 * sin(t * 4.4))
		sea.draw_rect(Rect2(lamp - Vector2.ONE, Vector2(2, 3)), Color("fff5b7"))
