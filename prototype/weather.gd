extends RefCounted
## Forecasts are pure functions of map seed and match time. The camera only
## culls weather, it never changes the local forecast or any game rule.
const L = preload("res://i18n/catalog.gd")
const Seasons = preload("res://seasons.gd")
enum { CLEAR, CLOUD, RAIN, SHOWER, MIST, SNOW }
const NAMES := ["clear", "cloud", "rain", "shower", "mist", "snow"]
const PERIOD := 42.
const TRANSITION := 12.
# A 13-step sequence is offset from both the calendar and the solar cycle.
const FRONTS := [CLEAR, CLOUD, RAIN, CLEAR, MIST, CLOUD, SHOWER, CLOUD, RAIN, MIST, CLEAR, CLOUD, MIST]
# Cloud shade, precipitation and sea fog.
const STRENGTH := [
	Vector3.ZERO, Vector3(.83, 0., .12), Vector3(.71, .55, .25),
	Vector3(1., 1., .46), Vector3(.33, 0., 1.),
]
var _zones := {}


static func _front(period: int, map_seed: int) -> int:
	var shift := posmod(map_seed ^ (map_seed >> 8), FRONTS.size())
	var along := -period if map_seed & 1 else period
	return FRONTS[posmod(shift + along, FRONTS.size())]


static func kind(t: float, map_seed: int, biome: int = -1) -> int:
	var front := _front(floori(maxf(0., t) / PERIOD), map_seed)
	if front in [RAIN, SHOWER] and (biome == 5 or (biome == 2 and Seasons.season(t) == 3)):
		return SNOW
	return front


static func label(t: float, map_seed: int, biome: int = -1) -> String:
	return L.t("weather." + NAMES[kind(t, map_seed, biome)])


static func blend(t: float, map_seed: int) -> Vector3:
	var clock := maxf(0., t) + TRANSITION * .5
	var period := floori(clock / PERIOD)
	var next: Vector3 = STRENGTH[_front(period, map_seed)]
	if period == 0:
		return next
	var prev: Vector3 = STRENGTH[_front(period - 1, map_seed)]
	return prev.lerp(next, smoothstep(0., TRANSITION, fposmod(clock, PERIOD)))


# A common breeze for flags, foliage and weather. The sign stays with the
# moving cloud banks. Gusts travel along the coast and bend neighbouring
# branches together, rather than giving each crown a separate oscillator.
static func direction(map_seed: int) -> float:
	return -1. if posmod(map_seed, 997) & 1 else 1.


static func wind(t: float, map_seed: int, p: Vector2 = Vector2.ZERO) -> float:
	var side := direction(map_seed)
	var phase := t * 1.14 - side * p.x * .024 - p.y * .014 + posmod(map_seed, 251) * .19
	var gust := .5 + .32 * sin(phase) + .18 * sin(phase * 1.63 + t * .42)
	return side * (.18 + .82 * gust)


func setup():
	_zones.clear()


# Anchor each drifting bank to the world. Expanding a camera reveals more
# cells of the same system, with no new random samples in a paused frame.
func paint(sea, t: float, seasonal: Vector4, sky: Vector3, forecast: Vector3):
	if sea.overview:
		return
	var cloud := forecast.x
	var rain := forecast.y
	var fog := forecast.z
	if cloud <= .002 and rain <= .002 and fog <= .002:
		return
	var size: Vector2 = sea.app.size / sea.factor + Vector2(2, 2)
	var view := Rect2(sea.focus - size * .5, size)
	var seed_offset := posmod(int(sea.map_data.seed), 997)
	var side := direction(sea.map_data.seed)
	var daytime := 1. - .47 * sky.z
	if cloud > .01:
		_banks(sea, view, Vector2(side * t * 3.4, t * .91), seed_offset, cloud * daytime)
	if fog > .01:
		_shore(sea, view, t, side, fog * daytime)
	if rain > .01:
		sea.draw_rect(view, Color("39607a", .063 * rain * daytime))
		var opacity := rain * smoothstep(.56, 1.23, sea.detail)
		if opacity > .01:
			_fall(sea, view, t, seed_offset, side, opacity, seasonal.w)


func _banks(sea, view: Rect2, drift: Vector2, offset: int, strength: float):
	var grid := Vector2(316, 159)
	var start := Vector2i(((view.position - drift) / grid).floor()) - Vector2i.ONE
	var end := Vector2i(((view.end - drift) / grid).floor()) + Vector2i.ONE
	for y in range(start.y, end.y + 1):
		for x in range(start.x, end.x + 1):
			var p := Vector2(x, y) * grid + drift
			p += Vector2(posmod(y * 139 + offset, 207), posmod(x * 91 - offset, 109))
			var corner := p.round() - Vector2(112, 60)
			if not view.intersects(Rect2(corner - Vector2(0, 13), Vector2(242, 133))):
				continue
			sea.draw_texture(sea.day.cloud, corner, Color("102542", .17 * strength))
			sea.draw_texture(sea.day.cloud, corner + Vector2(18, -13), Color("bfd4c9", .067 * strength))


func _shore(sea, view: Rect2, t: float, side: float, strength: float):
	var area := view.grow(88.)
	# Near-shore fish habitats also locate water safely when wildlife is hidden.
	for points in [sea.day.channels, sea.wild.ripples, sea.wild.ponds]:
		for spot in points:
			var anchor: Vector2 = spot if spot is Vector2 else Vector2(spot[0], spot[1])
			if not area.has_point(anchor):
				continue
			var phase: float = t * .092 + anchor.x * .023 + anchor.y * .077
			var p: Vector2 = anchor + Vector2(19. * side * sin(phase), 4. * cos(phase))
			var alpha := strength * (.35 + .13 * cos(.43 * phase))
			sea.draw_texture_rect(
				sea.day.mist, Rect2(p.round() - Vector2(55, 7), Vector2(110, 16)),
				false, Color("d3e1d5", alpha)
			)
			sea.draw_texture(sea.day.mist, (anchor - Vector2(39, 1)).round(), Color("c3dadd", .56 * alpha))


# Sample the dry part of a coastal cell before treating it as open water.
# Cache the region ID, not the climate. A relocated town can change biome.
func _zone(sea, x: int, y: int, center: Vector2) -> int:
	var key := Vector2i(x, y)
	if not _zones.has(key):
		var site: int = sea.region_at(center)
		if site < 0:
			for d in [Vector2(-15, -13), Vector2(15, -13), Vector2(-15, 13), Vector2(15, 13)]:
				site = sea.region_at(center + d)
				if site >= 0:
					break
		_zones[key] = site
	return _zones[key]


# A drop at the waterline can glint there, but its full ring needs open water.
func _open_water(sea, point: Vector2i) -> bool:
	if not sea.classic:
		var gap: int = sea.cell_size / 4
		return sea._clear_patch(point, Vector2i(5 + gap, 1 + gap), false)
	for y in range(-1, 2):
		for x in range(-5, 6):
			if not sea._water(point + Vector2i(x, y)):
				return false
	return true


# Draw behind all buildings and units, on the same layer as wet ground.
func _impact(sea, point: Vector2, age: float, power: float, side: float):
	var alpha := power * (1. - smoothstep(.05, 1., age))
	if alpha < .06:
		return
	if not sea._water(Vector2i(point)):
		if age < .55:
			alpha *= 1. - smoothstep(.25, .55, age)
			sea.draw_rect(Rect2(point - Vector2(1, 0), Vector2(3, 1)), Color("31535b", .29 * alpha))
			var spray := point + Vector2(side * roundf(3. * age), -roundf(sin(age * 5.7) * 1.5))
			sea.draw_rect(Rect2(spray, Vector2.ONE), Color("d7f1e8", .53 * alpha))
		return
	if age < .18:
		sea.draw_rect(Rect2(point, Vector2.ONE), Color("cdeee9", .66 * alpha))
		return
	if not _open_water(sea, Vector2i(point)):
		return
	var radius := 2 + floori(age * 4.)
	var light := Color("b4e4e7", alpha * .45)
	var shade := Color("78bacc", alpha * .37)
	sea.draw_rect(Rect2(point - Vector2(radius, 0), Vector2.ONE), shade)
	sea.draw_rect(Rect2(point + Vector2(radius, 0), Vector2.ONE), light)
	sea.draw_rect(Rect2(point - Vector2(radius - 1, 1), Vector2(radius, 1)), shade)
	sea.draw_rect(Rect2(point + Vector2(-1, 1), Vector2(radius + 1, 1)), light)


func _fall(sea, view: Rect2, t: float, offset: int, side: float, strength: float, winter: float):
	var grid := Vector2(51, 41)
	# A landing can be 16 pixels below the cell; the top of the streak
	# enters from above it. Include both ends even while panning.
	var start := Vector2i(((view.position - Vector2(13, 20)) / grid).floor())
	var end := Vector2i(((view.end + Vector2(13, 26)) / grid).floor())
	var detail := smoothstep(1., 2.8, sea.detail)
	var contact := smoothstep(1.4, 2.5, sea.detail)
	var bounds := view.grow(6.).intersection(Rect2(Vector2.ZERO, sea.world_size).grow(96.))
	for y in range(start.y, end.y + 1):
		for x in range(start.x, end.x + 1):
			var base := Vector2(x, y) * grid
			var site: int = _zone(sea, x, y, base + grid * .5)
			var snow := 0.
			if site >= 0:
				var biome: int = sea.day.season_view.mark(sea, site)[1]
				snow = 1. if biome == 5 else winter if biome == 2 else 0.
			var salt := posmod(x * 47 + y * 271 + offset, 97)
			# The first drops stay visible across all zoom levels. Extra
			# droplets ease in on close inspection, away from the map HUD.
			for k in 5 if detail > .01 else 2:
				var alpha := strength * (detail if k >= 2 else 1.)
				var local := posmod(829 * salt + 463 * k + 17 * k * k + 23 * k * salt, 10973)
				var phase := fposmod(.637 * local, 1.)
				# Vary the landing on each pass. A given time and world cell
				# always produce the same trajectory, even after a pause.
				var x0 := 23 * local + 7 * k
				var y0 := 31 * local + 13 * k
				if snow < .99:
					var cycle := t * (1.14 + phase * .47) + .414 * local
					var turn := floori(cycle)
					var fall := (cycle - turn) / .66
					var drop := alpha * (1. - snow)
					var hit := base + Vector2(posmod(x0 + turn * 19, 51), 16 + posmod(y0 + turn * 23, 41))
					if fall < 1.:
						var opacity := drop * (.24 + phase * .17) * smoothstep(0., .31, fall)
						if opacity > .025:
							var tip := hit - Vector2(side * 7., 28. + 9. * phase) * (1. - fall)
							var tail := tip - Vector2(side, 2. + phase * 2.)
							sea.line(tail.round(), tip.round(), Color("c3e9ec", opacity))
					elif contact * drop > .06 and bounds.has_point(hit):
						_impact(sea, hit, (fall - 1.) * (.66 / .34), contact * drop, side)
				if snow > .01:
					var cycle := t * (.25 + phase * .18) + .414 * local
					var turn := floori(cycle)
					var v := cycle - turn
					var hit := base + Vector2(posmod(x0 + turn * 17, 51), 16 + posmod(y0 + turn * 29, 41))
					var fall := minf(1., v / .86)
					var sway := 5. * sin(t * 1.3 + local) * sin(PI * fall)
					var p := hit - Vector2(side * 6., 36.) * (1. - fall) + Vector2(sway, 0.)
					var opacity := alpha * snow * (.49 + .3 * phase) * smoothstep(0., .32, v)
					opacity *= 1. - smoothstep(.73, 1., v)
					var settle: bool = (
						fall == 1. and contact > .5 and bounds.has_point(hit)
						and not sea._water(Vector2i(hit)) and not sea._water(Vector2i(hit) + Vector2i.RIGHT)
					)
					sea.draw_rect(Rect2(p.round(), Vector2(2 if settle else 1, 1)), Color("eff8ff", opacity))
