extends RefCounted
## The topology of each world is deliberate. Two independent low-frequency
## fields bend its coast, and a finer field cuts bays without moving the
## strategic features. The finished world is still a plain editable tile grid.
const TYPES := ["caldera", "delta", "fjords", "passes", "necklace",
	"meander", "crossroads", "rift", "lakes", "whirlpool"]
const W := 280
const H := 160


static func shape(kind: String, rng: RandomNumberGenerator, land: PackedByteArray,
		east: PackedByteArray, north: PackedByteArray, surf: PackedByteArray):
	var phase := rng.randf_range(-PI, PI)
	var turn := rng.randf_range(.85, 1.15)
	var sign_x := -1. if rng.randf() < .5 else 1.
	var sign_y := -1. if rng.randf() < .5 else 1.
	var basins := PackedVector2Array()
	if kind == "rift":
		for row in 3:
			for col in 4:
				basins.append(Vector2((col - 1.5) * 62. + rng.randf_range(-17., 17.),
					(row - 1) * 47. + rng.randf_range(-13., 13.)))
	for row in range(3, H - 3):
		for col in range(3, W - 3):
			var i := row * W + col
			var detail := (surf[i] - 127.) / 62.
			var x := (col - 139.5) * sign_x + (east[i] - 127.) * .089 + detail * 1.75
			var y := (row - 79.5) * sign_y + (north[i] - 127.) * .072 - detail * 1.33
			var ax := absf(x)
			var ay := absf(y)
			# An irregular offshore margin keeps all land off the canvas edge.
			var corner_x := maxf(0., ax - 86.) / 40.
			var corner_y := maxf(0., ay - 36.) / 31.
			if corner_x * corner_x + corner_y * corner_y > 1. + detail * .12:
				continue
			var ground := true
			match kind:
				"caldera", "necklace", "whirlpool":
					var v := Vector2(x / 123., y / 65.)
					var r := v.length() - detail * .027
					if kind == "caldera":
						# Closed inland sea with one large, isolated volcanic island.
						var rim := .60 + .066 * sin(3. * v.angle() + phase)
						ground = r < .23 or (r > rim and r < 1.02)
					elif kind == "necklace":
						# Eight unequal island sectors, with no shortcut over the centre.
						var angle := v.angle() + .09 * sin(v.angle() * 3. + phase)
						ground = r > .46 and r < 1.03 and absf(sin(4. * angle + phase + .6 * r)) > .24 + detail * .035
					else:
						var swirl := 2. * v.angle() + phase + r * 7.4 * turn
						ground = r < .98 and (r < .14 or sin(swirl) > -.26 - detail * .11)
				"delta":
					# The river forks twice towards the sea. Upstream both banks
					# are continuous, downstream the two floodplains become islands.
					var t := clampf((x + 60.) / 171., 0., 1.)
					var branch := y - sin(x * .049 + phase) * 7.
					var width := 3. + t * t * 7. + detail
					ground = absf(branch) > width and absf(branch - 57. * t) > width \
						and absf(branch + 47. * maxf(0., t - .16) * turn) > width
				"fjords":
					var channel := y - 7. * sin(x * .036 + phase)
					var inlet := absf(sin(x * .092 + (phase if channel < 0 else 1.5 + phase)))
					var depth := 40. + 13. * sin(x * .059 + phase)
					ground = absf(channel) > 8. + detail and inlet + absf(channel) / depth > 1.12
				"passes":
					# Two dry saddles between three long alpine lakes. Rim rock
					# is a normal biome and stays editable like every other tile.
					var ridge := absf(x - 12. * sin(y * .071 + phase) - y * .23)
					var saddle := absf(ay - 24. * turn)
					var width := minf(15. + 4. * sin(y * .162), (saddle - 4.) * 2.5)
					ground = ridge > width + detail
					if ground and saddle > 5. and ridge < width + 8. + detail * 2.:
						land[i] = 3
						continue
				"meander":
					# Alternating peninsulas force a zig-zag land route.
					var strip := floori(x / 52.)
					var taper := y * (1. if strip % 2 == 0 else -1.)
					var bend := 6. * sin(phase + y * .041)
					var throat := 10. + .062 * taper + detail
					ground = absf(x - (strip + .5) * 52. - bend) > throat or taper < -36. * turn
				"crossroads":
					# Four quarters and a fifth island in the crossing.
					var core := Vector2(x * .82, y).length() + detail
					ground = core < 25. or (core > 34. and ax > 5. and ay > 5.)
				"rift":
					# The gap between the nearest two rocks cuts a winding
					# shipping lane along the displaced Voronoi boundary.
					var p := Vector2(x, y)
					var best := INF
					var next := INF
					for b in basins:
						var distance := p.distance_squared_to(b)
						if distance < best:
							next = best
							best = distance
						elif distance < next:
							next = distance
					ground = sqrt(next) - sqrt(best) > 6.5 + detail * 1.4
				"lakes":
					# The perimeter remains easy to traverse. In the centre
					# several inland seas cut up otherwise continuous plains.
					var shelf := maxf(0., maxf(ay - 41., ax - 93.))
					ground = .67 * north[i] + .33 * east[i] + 4.8 * shelf + 7. * detail > 106.
			land[i] = int(ground)
