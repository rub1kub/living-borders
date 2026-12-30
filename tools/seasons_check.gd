extends SceneTree
## godot --headless --path prototype --script ../tools/seasons_check.gd
## No profile, renderer or wall clock. Track positions at the shared match time.
const Wildlife = preload("wild_check.gd")
const Game = preload("res://game.gd")
const Sea = preload("res://sea.gd")
const Day = preload("res://day.gd")
const Seasons = preload("res://seasons.gd")
const Weather = preload("res://weather.gd")
const Forest = preload("res://forest.gd")
const SPECIES := {
	"fox0": "fox", "fox1": "fox", "sniff": "fox",
	"boar0": "boar", "boar1": "boar", "root": "boar",
	"owl0": "owl", "owl1": "owl", "porpoise": "fin", "dive_in": "fin",
}
var game := Game.new(0)
var size := Vector2(1440, 840)
var moving := -1
var selected := -1
var running := true
var options := {"day": true, "weather": true}
var failures := 0
var checks := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 12:
			printerr("FAIL ", label)


func calendar():
	for lang in ["ru", "en"]:
		Seasons.L.select(lang)
		for i in 4:
			var name := Seasons.label(90. * i)
			check(not name.is_empty() and not name.begins_with("seasons."), lang + " calendar")
		for i in 6:
			var name := Seasons.biome_name(i)
			check(not name.is_empty() and not name.begins_with("biomes."), lang + " climate")
		for key in Weather.NAMES:
			check(not Weather.L.t("weather." + key).begins_with("weather."), lang + " weather")
	var all := {}
	for i in 130:
		var t := 90. * i
		check(Seasons.season(t) == i % 4, "season on tick")
		check(Seasons.season(t + 89.99) == i % 4, "season before tick")
		check(Seasons.blend(t - .01).distance_to(Seasons.blend(t + .01)) < .003, "plant continuity")
		var midday := Seasons.blend(t + 42.)
		check(midday[i % 4] == 1., "season plateau")
		var seam := Day.CYCLE * i
		check(Day.sky(seam - .01).distance_to(Day.sky(seam + .01)) < .003, "dawn continuity")
		for seed_id in [0, 623, 12071, -457, 2147483647]:
			var edge := Weather.PERIOD * i
			var prev := Weather.blend(edge - .01, seed_id)
			var next := Weather.blend(edge + .01, seed_id)
			check(prev.distance_to(next) < .005, "weather crossfade")
			var front := Weather.kind(edge, seed_id)
			all[front] = true
			var cold := Weather.kind(edge, seed_id, 5)
			all[cold] = true
			check(front == Weather.kind(edge + Weather.PERIOD - .01, seed_id), "forecast boundary")
			if front in [Weather.RAIN, Weather.SHOWER]:
				check(cold == Weather.SNOW, "snow in tundra")
				check(Weather.kind(edge, seed_id, 0) == front, "temperate rain")
				check((Weather.kind(edge, seed_id, 2) == Weather.SNOW) == (Seasons.season(edge) == 3), "alpine snow")
	check(all.size() == Weather.NAMES.size(), "weather variety")
	check(Day.sky(43.) == Vector3.ZERO and Day.sky(104.).z == 1., "sunlight and night")
	check(Weather.blend(0, 12) != Weather.blend(0, 21), "forecast follows map seed")


func clear(sea, p: Vector2i, extent: Vector2i, dry: bool) -> bool:
	if not sea.classic:
		return sea._clear_patch(p, extent, dry)
	for y in range(-extent.y, extent.y + 1):
		for x in range(-extent.x, extent.x + 1):
			if sea._water(p + Vector2i(x, y)) == dry:
				return false
	return true


func world(sea):
	sea.model = game
	var wildlife = sea.wild
	var seasons = sea.day.season_view
	var digest := var_to_bytes(game.s)
	check(seasons.drawings.size() == 6, "biome stamps")
	var shapes := {}
	for img in seasons.drawings:
		shapes[hash(img.get_image().get_data())] = true
	check(shapes.size() == 6, "six distinct landmarks")
	var placed := 0
	var biomes := {}
	for i in sea.sites.size():
		if i == Game.BEACON:
			continue
		var mark: Array = seasons.mark(sea, i)
		check(mark[1] == game.biome(i), "economy and map share biomes")
		biomes[mark[1]] = true
		if not mark[2].is_finite():
			continue
		placed += 1
		check(clear(sea, Vector2i(mark[2]), Vector2i(8, 4), true), "landmark dry %s" % mark[2])
	check(placed > 0, "visible landmarks")
	for p in wildlife.groves:
		check(clear(sea, Vector2i(p), wildlife.DEN_ROOM, true), "grove %s" % p)
		if not sea.classic:
			var tile := Vector2i(p) / int(sea.cell_size)
			check(sea.map_data.tiles[tile.y * sea.GRID.x + tile.x] == sea.Landscape.FOREST, "forest habitat")
			check(sea.forest.trail(Vector2i(p)), "a clearing on each forest trail")
	for p in wildlife.soundings:
		check(clear(sea, Vector2i(p), wildlife.POD_ROOM, false), "porpoise %s" % p)
	if not sea.classic:
		check(wildlife.groves.size() > 36 and wildlife.soundings.size() > 8, "large-map density")
		check(biomes.size() >= 5, "varied large map")
	check(var_to_bytes(game.s) == digest, "cosmetics leave simulation unchanged")
	print("Scale %d, biomes %s, landmarks %d, groves %d, porpoises %d" % [
		sea.world_scale, str(biomes.keys()), placed, wildlife.groves.size(), wildlife.soundings.size()
	])


func behavior():
	var w := Wildlife.Survey.new()
	w._make_sprites()
	var surface := Wildlife.Surface.new()
	var prev := {}
	var seen := {}
	for frame in 901:
		var t := frame * .04
		w.poses.clear()
		w._woodland(surface, Vector2.ZERO, 0, t, 1., 1.)
		w._woodland(surface, Vector2.ZERO, 1, t, 1., 1.)
		w._pod(surface, Vector2.ZERO, 0, t, 1.)
		var current := {}
		for pose in w.poses:
			var name: String = SPECIES.get(pose[0], pose[0])
			current[name] = pose[1]
			if not prev.has(name):
				continue
			var delta: Vector2 = pose[1] - prev[name]
			check(delta.length_squared() < 2.3, name + " continuous motion")
			if absf(delta.x) > .01:
				check(pose[2] == (delta.x < 0.), name + " facing")
				seen[name + str(pose[2])] = true
		prev = current
	check(seen.size() == 12, "all six animals move both ways")


# Capture world-space draw commands without a display. Panning may only cull
# off-screen weather. A bank or particle crossing an edge stays in phase.
class Climate:
	var biome := 0

	func mark(_sea, _site):
		return [Vector2.ZERO, biome, Vector2.ZERO]


class Pane:
	var marks := []
	var detail := 2.8
	var overview := false
	var classic := true
	var world_size := Vector2(1440, 840)
	var day := {"season_view": Climate.new(), "cloud": "cloud", "mist": "mist", "channels": [Vector2(95, 80)]}
	var wild := {"ripples": [Vector2(178, 110)], "ponds": [[417, 97]]}

	func _water(p: Vector2i) -> bool:
		return p.x >= 100

	func region_at(_point):
		return 0

	func line(a: Vector2, b: Vector2, ink: Color):
		marks.append([Rect2(a.min(b), (a - b).abs() + Vector2.ONE), ink])

	func draw_rect(rect: Rect2, ink: Color):
		marks.append([rect, ink])

	func draw_texture(texture, p: Vector2, ink: Color):
		marks.append([Rect2(p, Vector2(224, 120) if texture == day.cloud else Vector2(88, 11)), ink])

	func draw_texture_rect(_texture, rect: Rect2, _tiled, ink: Color):
		marks.append([rect, ink])

	func sample(weather, area: Rect2, clip: Rect2, t: float) -> Dictionary:
		marks.clear()
		weather._fall(self, area, t, 671, -1., 1., 0.)
		weather._banks(self, area, Vector2(-3., 1.) * t, 671, 1.)
		weather._shore(self, area, t, -1., 1.)
		var visible := {}
		for mark in marks:
			if mark[0].intersects(clip):
				visible[mark] = true
		return visible


func pan():
	var pane := Pane.new()
	var weather := Weather.new()
	var a := Rect2(-20, 20, 380, 220)
	for b in [Rect2(95, 5, 380, 220), Rect2(-45, 120, 380, 220), Rect2(-215, -14, 380, 220)]:
		var common := a.intersection(b)
		for biome in [0, 5]:
			pane.day.season_view.biome = biome
			for t in [0., 13.5, 60.1, 91.6, 376.8]:
				var first := pane.sample(weather, a, common, t)
				var second := pane.sample(weather, b, common, t)
				check(first.size() > 25 and first == second, "pan continuity at %s" % t)


func impacts():
	var pane := Pane.new()
	var weather := Weather.new()
	var point := Vector2(142, 68)
	var radius := 0.
	for age in [.25, .7]:
		pane.marks.clear()
		weather._impact(pane, point, age, 1., 1.)
		var footprint := Rect2(point, Vector2.ZERO)
		for mark in pane.marks:
			footprint = footprint.merge(mark[0])
		check(footprint.size.x > radius and footprint.size.y == 3., "rain ring spreads on water")
		radius = footprint.size.x
	pane.marks.clear()
	weather._impact(pane, point, 1., 1., 1.)
	weather._impact(pane, Vector2(103, 68), .25, 1., 1.)
	check(pane.marks.is_empty(), "spent ring and ring over beach culled")
	weather._impact(pane, Vector2(54, 68), .25, 1., 1.)
	check(pane.marks.size() == 2 and pane.marks[1][0].position.y < 68, "drop bounces on land")
	pane.day.season_view.biome = 2
	for t in [259., 270., 281.]:
		pane.marks.clear()
		weather._fall(pane, Rect2(0, 0, 540, 360), t, 700, 1., 1., Seasons.blend(t).w)
		var settled := 0
		var rings := 0
		for mark in pane.marks:
			var rect: Rect2 = mark[0]
			# The smallest ring has a two-pixel arc, tinted blue.
			if rect.size == Vector2(2, 1) and mark[1].r > .9:
				check(rect.end.x <= 100., "snow only settles on land")
				settled += 1
			if rect.position.x >= 100 and rect.size.y == 1 and rect.size.x >= 3:
				rings += 1
		check((rings > 0) == (t < 281.) and (settled > 0) == (t > 259.), "seasonal landings at %s" % t)
	pane.marks.clear()
	pane.overview = true
	weather.paint(pane, 270., Seasons.blend(270.), Vector3.ZERO, Vector3.ONE)
	check(pane.marks.is_empty(), "no weather on overview")


func woods():
	var silhouettes := {}
	for i in Sea.Landscape.SPECIES.size():
		var rows: Array = Sea.Landscape.SPECIES[i]
		for row in rows:
			check(row.length() == rows[0].length(), "consistent crown width")
		var palette := PackedColorArray()
		for value in Sea.Landscape.CROWNS[i]:
			palette.append(Color(value))
		var img := Sea.Landscape._tree(rows, palette, 13)
		var stamp := Forest.Rows.depth_stamp(img, i)
		var height := img.get_height()
		var base := 256
		var obstacle := 0
		var visible := 0
		var mask := Forest.Rows.new(512)
		var rect := Rect2i(Vector2i.ZERO, img.get_size())
		var corner := Vector2i(250, base - height + 1)
		mask.strip.blit_rect_mask(stamp, img, rect, corner)
		var ground := Image.create(512, 512, false, Image.FORMAT_RGB8)
		mask.finish(ground)
		var decoded := {}
		for cell in mask.blocks:
			decoded[cell] = mask.blocks[cell].decompress(Forest.BLOCK ** 2, FileAccess.COMPRESSION_FASTLZ)
		for y in height:
			for x in img.get_width():
				var p := corner + Vector2i(x, y)
				var cell := p / Forest.BLOCK
				var code := 0
				if decoded.has(cell):
					code = decoded[cell][p.y % Forest.BLOCK * Forest.BLOCK + p.x % Forest.BLOCK]
				if img.get_pixel(x, y).a == 0. or p.y == base:
					check(code == 0, "empty space between branches")
					continue
				var root_y := p.y + (code & Forest.HEIGHT)
				check(root_y == base and (code >> 5) == i, "depth restored across block seam")
				obstacle += int(root_y > base - 4)
				visible += int(root_y <= base + 2)
		check(obstacle > 35 and visible == obstacle, "animal behind and in front")
		silhouettes[hash(rows)] = true
	check(silhouettes.size() >= 5, "different conifer, deciduous and alpine crowns")
	for seed_id in [0, 1, 71231, -19]:
		var lo := 1.
		var hi := 0.
		for t in 200:
			var p := Vector2(67, 92)
			var a := Weather.wind(t * .1, seed_id, p)
			var b := Weather.wind(t * .1 + .01, seed_id, p)
			check(signf(a) == Weather.direction(seed_id) and absf(a - b) < .02, "continuous prevailing wind")
			check(a == Weather.wind(t * .1, seed_id, p), "frozen on pause")
			lo = minf(lo, absf(a))
			hi = maxf(hi, absf(a))
		check(hi - lo > .5, "gusts reach the canopy")


func _initialize():
	woods()
	pan()
	impacts()
	behavior()
	calendar()
	var sea := Sea.new()
	sea.setup(self)
	world(sea)
	var land := Game.World.new()
	var tiles := Game.World.make_tiles("random", 12071, 55)
	if land.configure("random", 12071, "", tiles, [], 9, 16):
		game = Game.new(0, land)
		sea.set_world(land)
		world(sea)
	else:
		check(false, "540-town world")
	sea.free()
	print("Seasons and wildlife: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)
