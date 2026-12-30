extends SceneTree
## godot --path prototype --script ../tools/scale_check.gd
## Set SCALE_PREVIEW for 960x540 map frames. Append -- --bench to time Sea._draw().
const Game = preload("res://game.gd")
const Units = preload("res://sprite_scale.gd")
const Flag = preload("res://heraldry.gd")
var game
var sea := Sample.new()
var light = preload("res://soft_light.gd").new()
var vp := SubViewport.new()
var layers = preload("res://ui/layers.gd").new()
var moving := -1
var me := 0
var selected := -1
var claim_preview := PackedInt32Array()
var page := "watch"
var running := true
var hidden_hud := true
var icons := {"guard": preload("res://art/icons/guard.png")}
var options := {"soft": 65, "life": true, "day": true, "weather": false}
var size := Vector2(960, 540)
var tick := 37.5
var failures := 0
var checks := 0
var folder := OS.get_environment("SCALE_PREVIEW")


class Sample extends "res://sea.gd":
	var costs: Array[int] = []
	var measuring := false
	var probe := false

	func _draw():
		if probe:
			# The road layer has its own transform. Use the same unit scale
			# and origin as Sea for this isolated, double-sided pixel check.
			frontier.position = Vector2.ZERO
			frontier.scale = Vector2.ONE
			forest.begin(self)
			for side in 2:
				var p := Vector2(32 + 96 * side, 28)
				var route := {"a": p - Vector2(8, 0), "b": p + Vector2(8, 0), "from": 0,
					"to": 1, "steps": 16, "index": 14, "bounds": visible_world}
				paths[path_id(0, 1)] = route
				app.tick = 15. * (side + .93 * .5)
				_shuttle(0, 1)
				route.a.y += 28
				route.b.y += 28
				var order := {"a": side, "b": 1 - side, "f": 0, "kind": Game.SETTLE, "start": 0, "end": 12}
				app.tick = _arrival(order) * .5
				convoy(order)
				parish.img(self, "villager0_0", p + Vector2(24, 0), side == 1)
				sprite("person0", p + Vector2(48, 0), Color.WHITE, side == 1)
				parish.img(self, "villager2_0", p + Vector2(72, 0), side == 1)
			_mills()
			return
		var start := Time.get_ticks_usec() if measuring else 0
		super._draw()
		if measuring:
			costs.append(Time.get_ticks_usec() - start)

	func _mills():
		var home: int = model.capital(0)
		var town: int = model.adj[home][0]
		structures._prepare(self)
		for step in 2:
			detail = .72 if step == 0 else 3.5
			clock = float(step)
			for column in 3:
				# Same world origin keeps all three mills at the same phase.
				draw_set_transform(Vector2(96 + 100 * column, 140 + 80 * step), 0, Vector2.ONE)
				if column == 2:
					structures._draw_work(self, Game.Works.MILL, Vector2.ZERO, 0, Vector2.INF, clock, 1., 0., false)
				else:
					building(home if column == 0 else town, 0, Vector2(-31 if column == 0 else -17, -2))


func now() -> float:
	return tick


func _initialize():
	_run.call_deferred()


func check(ok: bool, label: String):
	checks += 1
	if not ok:
		failures += 1
		if failures < 12:
			push_error(label)


func _world(map) -> int:
	game = Game.new(51, map)
	var emblem := PackedByteArray()
	for i in Flag.SIZE:
		emblem.append(6 if i % Flag.WIDTH < 8 else 13)
	Flag.apply(game, PackedInt32Array([11, 5, 12]), [emblem])
	var s = game.s
	var home: int = game.capital(0)
	for i in [home, game.adj[home][0]]:
		s.who[i] = 0
		var v: Dictionary = s.villages[i]
		v.n = 21 if i == home else 12
		v.saved = 28 if i == home else 7
		v.gifts = [1, 1]
	s.build[home] = 1
	sea.model = game
	sea.setup(self)
	sea.sync_identity(game)
	return home


func _run():
	vp.size = Vector2i(size)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	vp.add_child(sea)
	if "--continent" in OS.get_cmdline_user_args():
		vp.add_child(light)
		await _continent()
		print("scale_check 540 sites checks=", checks, " failures=", failures)
		quit(1 if failures else 0)
		return
	var home: int = _world(Game.World.new())
	vp.add_child(light)
	_dimensions()
	_architecture()
	await _boundaries(home, "bay")
	_layout(home)
	if DisplayServer.get_name() == "headless":
		folder = ""
	if not folder.is_empty():
		check(DirAccess.make_dir_recursive_absolute(folder) == OK, "Output directory")
	var center: Vector2 = sea.sites[home]
	await _shot("bay", center, 1.)
	check(sea.structures._rotors.size() == sea.structures.ROTOR_STEPS, "Town mill uses the moving sails")
	await _shot("capital", center, 3.6)
	await _shot("deliveries", center - Vector2(40, -12), 3.3)
	await _shot("meadow", Vector2(584, 156), 4.8)
	await _shot("coast", Vector2(165, 246), 4.6)
	await _shot("grove", Vector2(231, 162), 4.8)
	await _inlet(home)
	if "--trades" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		await _market()
		await _islets()
	var map = Game.World.new()
	var tiles = Game.World.make_tiles("wall", 700, 55)
	check(map.configure("wall", 700, "", tiles, [], 3, 12), "Generated map")
	home = _world(map)
	center = sea.sites[home]
	await _boundaries(home, "wall")
	for kind in [Game.Works.MILL, Game.Works.STORE, Game.Works.FORT]:
		var pos := center + Vector2((kind - 2) * 50, 66)
		if sea.parish._dry(sea, pos, Vector2i(16, 10)):
			game.s.works.append({"kind": kind, "pos": pos, "home": home, "f": 0,
				"launch": Vector2.INF, "start": 1, "end": 12})
	_layout(home)
	await _shot("overview", center, 1.)
	await _shot("district", center, 2.16)
	await _shot("normal", center, 3.)
	await _shot("town", center - Vector2(0, 7), 4.6 * 3.)
	await _shot("workshop", center + Vector2(0, 43), 4.8 * 3.)
	var saved_homes: PackedVector2Array = sea.parish.spots[home].homes.duplicate()
	var v = game.s.villages[home]
	v.saved = 5
	v.n = 13
	await _shot("village", center, 8.)
	check(sea.parish.spots[home].target <= 6, "Early village")
	for house in sea.parish.spots[home].facades:
		check(not house.loft, "Early village keeps its single-storey silhouette")
	v.saved = 28
	v.n = 21
	tick = 47.
	await _shot("growing", center, 8.)
	check(sea.parish.spots[home].homes == saved_homes, "Growth keeps the same door positions")
	tick = 78.
	await _shot("evening", center, 8.)
	if "--trades" in OS.get_cmdline_user_args():
		await _districts(home)
	tick = 98.
	await _shot("night", center, 3.5 * 3.)
	var plan: Dictionary = sea.parish.spots[home]
	check(not plan.lofts.is_empty(), "Clearance for a taller skyline")
	check(not plan.windows.is_empty(), "Lights in occupied homes")
	for light_site in plan.windows:
		var point := Vector2(light_site.x, light_site.y)
		var lit := false
		for lot in plan.target:
			if plan.facades[lot].rect.has_point(point):
				lit = true
				break
		check(lit, "Each light belongs to a visible building")
	options.day = false
	await _shot("no_cycle", center, 3.5 * 3.)
	check(plan.windows.is_empty(), "Daylight clears the household lights")
	options.day = true
	if DisplayServer.get_name() != "headless":
		await _pixels()
	print("scale_check checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


# Check the cost of a mature, fully settled realm at the densest local zoom.
func _continent():
	var map := Game.World.new()
	var tiles = Game.World.make_tiles("random", 12071, 55)
	check(map.configure("random", 12071, "", tiles, [], 9, 16), "Generated continent")
	var home := _world(map)
	var s = game.s
	var center: Vector2 = game.positions[home]
	for i in game.positions.size():
		if i == Game.BEACON:
			continue
		var f: int = s.who[i] if s.who[i] >= 0 else i % game.seats
		s.who[i] = f
		s.villages[i].n = 19
		s.villages[i].saved = 22
		for idx in game.frontier.grid.disc(game.positions[i], 86.):
			if s.land[idx] == 0:
				game.frontier.place(s, idx, f)
	s.land_rev += 1
	check(s.who.count(-1) == 1, "540 occupied towns")
	await _shot("overview", center, 1.)
	_check_overview(home)
	await _shot("normal", center, 6.)
	await _shot("town", center, 34.)
	tick = 98.
	await _shot("night", center, 34.)


func _check_overview(home: int):
	var s = game.s
	var dots := sea._town_dots(s)
	var skipped := -1
	var owned := true
	for i in sea.visible_sites:
		if i == Game.BEACON or i == game.capital(s.who[i]) or i in dots:
			continue
		if s.who[i] == me:
			owned = false
		else:
			skipped = i
	print("Overview ordinary towns ", dots.size(), " / ", game.positions.size() - 1 - game.seats)
	check(owned and home not in dots, "Home and own settlements have priority")
	check(dots.size() < 400 and skipped >= 0, "Suppress crowded foreign dots at continent scale")
	if skipped < 0:
		return
	check(sea.at(sea.screen(game.positions[skipped])) == skipped, "Quiet settlement remains clickable")
	sea.hover = skipped
	check(skipped in sea._town_dots(s), "Hover restores a quiet settlement")
	sea.hover = -1
	s.jobs.append({"a": home, "b": skipped, "kind": Game.ATTACK})
	check(skipped in sea._town_dots(s), "A battle restores a quiet settlement")
	s.jobs.pop_back()


func _counter(label: String, zoom := 3.8) -> Image:
	await _shot("market_" + label, sea.sites[8], zoom)
	var q: Vector2 = sea.parish.spots[8].marks[3]
	var bounds := Rect2i(sea.screen(q - Vector2(8, 12)), (Vector2(16, 12) * sea.factor).round())
	return vp.get_texture().get_image().get_region(bounds)


func _market():
	_world(Game.World.new())
	var s = game.s
	var v = s.villages[8]
	for i in [3, 8]:
		s.who[i] = 0
		for cell in game.frontier.grid.disc(game.positions[i], 50.):
			game.frontier.place(s, cell, 0)
	s.land_rev += 1
	# Mature a real village, then lose its only link to the capital.
	for t in range(1, 380):
		s.t = t
		if t == 301:
			s.who[3] = 1
			for cell in game.frontier.grid.disc(game.positions[3], 50.):
				game.frontier.place(s, cell, 1)
			s.land_rev += 1
		Game.Hearth.tick(game)
	tick = s.t + .5
	var stock: Array = v.gifts.duplicate()
	var cut := await _counter("blocked")
	var plan: Dictionary = sea.parish.spots[8]
	check(plan.stranded and stock.min() > 0 and plan.lit == 1., "The isolated town works with homes lit")
	var far := await _counter("far_blocked", 1.35)
	v.gifts = [0, 0]
	check((await _counter("empty")).get_data() != cut.get_data(), "Waiting loads come from actual gifts")
	v.gifts = stock.duplicate()
	v.alert = s.t - 3
	check((await _counter("alarm")).get_data() != cut.get_data(), "A raid clears the counter")
	v.alert = -1
	s.who[3] = 0
	for cell in game.frontier.grid.disc(game.positions[3], 50.):
		game.frontier.place(s, cell, 0)
	s.land_rev += 1
	check((await _counter("far_connected", 1.35)).get_data() != far.get_data(), "Canopy visible at ordinary zoom")
	var open := await _counter("connected")
	check(is_same(plan, sea.parish.spots[8]) and not plan.stranded and v.idle > 0,
		"The distant bridge reopens a cached market, despite past isolation")
	var wick := Vector2i(Vector2(2.5, 6.5) * sea.factor)
	check(open.get_pixelv(wick).r > cut.get_pixelv(wick).r + .25, "Night light returns to the market")
	check(v.gifts == stock and open.get_data() != cut.get_data(), "Opening the canopy does not deliver the goods")
	v.gifts = [0, 0]
	check((await _counter("clear")).get_data() != open.get_data(), "The reopened stall still holds excess loads")
	v.gifts = stock.duplicate()
	for t in range(380, 391):
		s.t = t
		Game.Hearth.tick(game)
	tick = s.t + .5
	await _counter("delivery")
	check(v.gifts[0] < stock[0] and v.gifts[1] < stock[1], "First real convoy takes a partial load")
	tick = 37.5


func _islets():
	# Two shores found in a 12-bot game. A west-facing tower fits the
	# first town, but the island can only support a gate in its own hall.
	var map := Game.World.new()
	check(map.configure("random", 700, "", Game.World.make_tiles("random", 700, 55), [], 3, 12),
		"Island regression map")
	_world(map)
	var s = game.s
	for i in [11, 41]:
		var p: Vector2 = game.positions[i]
		s.who[i] = 0
		for cell in game.frontier.grid.disc(p, 50.):
			game.frontier.place(s, cell, 0)
		s.land_rev += 1
		var kind := Game.Works.FORT if i == 11 else Game.Works.MILL
		tick = 34.
		s.jobs = [{"a": i, "b": i, "f": 0, "kind": Game.BUILD, "opt": kind, "start": 30, "end": 40}]
		await _shot("side_%d_frame" % i, p, 12.6)
		var plan: Dictionary = sea.parish.spots[i]
		check(plan.sides == (2 if i == 11 else 0), "Build on the inland side or above the gate")
		var anchor: Vector2 = p.round() + Vector2(sea.structures.annex_offset(false, plan.sides))
		check(sea.parish._walkable(sea, i, anchor), "A real foundation, even on a tiny island")
		if plan.sides:
			check(sea.parish._owned(sea, i, anchor - Vector2(0, 15), Vector2i(13, 15)),
				"The entire annex, including a rotor, fits on owned land")
		tick = 38.
		await _shot("side_%d_far" % i, p, 3.5)
		s.jobs.clear()
		s.build[i] = kind
		tick = 40.
		await _shot("side_%d_done" % i, p, 12.6)
		check(is_same(sea.parish.spots[i], plan), "Finishing and zooming keep the same plot")
		if i == 41:
			for trade in [Game.Works.STORE, Game.Works.FORT]:
				s.build[i] = trade
				await _shot("side_%d_trade_%d" % [i, trade], p, 12.6)
				check(not sea.parish.spots[i].sides, "Other trades fit within the same walls")
	tick = 37.5


func _districts(home: int):
	var p: Dictionary = game.s.f[0]
	var plan: Dictionary = sea.parish.spots[home]
	var old_crop: int = plan.crop
	var old_biome: int = plan.biome
	var old_cards: Array = p.cards.duplicate()
	var before: PackedVector2Array = plan.homes.duplicate()
	for primary in 8:
		var second := (primary + 3) % 8
		p.cards.fill(0)
		for i in 3:
			p.cards[primary * 3 + i] = 1
			p.cards[second * 3 + i] = 1
		p.cards[primary * 3] += 1
		p.choices += 7
		plan.crop = primary % 7
		plan.biome = primary % 6
		tick = 36. + .48 * primary
		await _shot("craft_%d_%d" % [primary, second], sea.sites[home] + Vector2(0, 1), 12.8)
		check(plan.theme == primary and plan.support == second, "Distinct leading and supporting traditions")
		check(plan.homes == before, "Traditions keep all resident paths stable")
	plan.crop = old_crop
	plan.biome = old_biome
	p.cards = old_cards
	p.choices += 1


func _shot(label: String, position: Vector2, zoom: float):
	game.s.t = floori(tick)
	sea.clock = tick
	sea.zoom = zoom
	sea.focus = position
	sea.change()
	sea.queue_redraw()
	await process_frame
	await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		if not folder.is_empty() or label in ["capital", "town"]:
			var img := vp.get_texture().get_image()
			if label in ["capital", "town"]:
				_roof_pixels(img)
			if not folder.is_empty():
				check(img.save_png(folder.path_join(label + ".png")) == OK, label)
	if label in ["normal", "town", "overview"] and "--bench" in OS.get_cmdline_user_args():
		sea.measuring = true
		sea.costs.clear()
		for n in 48:
			sea.clock = tick + n * .04
			sea.queue_redraw()
			await process_frame
		sea.measuring = false
		sea.costs.sort()
		var n := sea.costs.size()
		if n > 0:
			print(label, " draw µs median ", sea.costs[n / 2], " p90 ", sea.costs[n * 9 / 10])
	check(sea.overview == (label == "overview"), "Camera scale " + label)
	if label in ["capital", "town", "normal", "district"]:
		var p: Vector2 = sea.sites[game.capital(0)]
		var screen := Rect2(Vector2.ZERO, size)
		check(screen.has_point(sea.screen(p - Vector2(36, 57))), "Flag fits above the keep")
		check(screen.has_point(sea.screen(p + Vector2(46, 5))), "Annex fits with the keep")
	if sea.overview:
		check(sea.parish.actors.is_empty(), "No street details on the overview")
	for unit in sea.parish.actors:
		check(sea.parish.solid(sea, unit[4], unit[0]), "Worker on land")
	print(label, " factor=", snappedf(sea.factor, .001), " actors=", sea.parish.actors.size())


func _roof_pixels(img: Image):
	var plan = sea.parish.spots[game.capital(0)]
	var tested := 0
	for lot in plan.pennants:
		var pole: Vector2 = plan.homes[lot] - Vector2(0, 21 if lot % 4 < 2 else 19)
		var origin: Vector2 = pole - Vector2(9 if sea._side < 0 else 0, 0)
		var clip := Rect2i(sea.screen(origin), (Vector2(9, 6) * sea.factor).round())
		if not Rect2i(Vector2i.ZERO, img.get_size()).encloses(clip):
			continue
		var red := 0
		var blue := 0
		for y in range(clip.position.y, clip.end.y):
			for x in range(clip.position.x, clip.end.x):
				var c := img.get_pixel(x, y)
				red += int(c.r > .62 and c.g < .35 and c.b < .35)
				blue += int(c.b > .6 and c.r < .18 and c.g > .32)
		check(red > 8 and blue > 8, "Player's two-colour cloth clears the roof")
		tested += 1
	check(tested > 0, "A roof flag is in frame")


func _dimensions():
	var sprites: Dictionary = sea.sprites
	var people := Units.PERSON
	var cart: Texture2D = sprites.cart
	check(cart.get_size() == Vector2(Units.CART), "Prepared road cart")
	check(sprites.person0.get_size() == Vector2(Units.GUARD), "Workshop sentry")
	for kind in 5:
		var source: Texture2D = sprites.house0 if kind == 4 else sea.parish.art["hut" + str(kind)]
		var house := Units.house(source, kind == 4)
		var dims := house.get_size()
		check(dims.y >= 2 * people.y and dims.y < sprites.town0.get_height(), "Home hierarchy")
		check(dims.x > cart.get_width() and dims.y > cart.get_height(), "Cart below the eaves")
		check(dims.x <= 2 * Units.LOT.x and dims.y <= 2 * Units.LOT.y, "House fits plot")
		check(house.get_image().get_used_rect().end.y == dims.y, "Wall meets ground")
	check(sprites.tower.get_height() >= 3 * people.y, "Tower hierarchy")
	check(sprites.keep0.get_height() > sprites.tower.get_height(), "Keep hierarchy")
	var wild: Dictionary = sea.wild.sprites
	for name in ["fox0", "boar0", "stag0", "doe0", "kid0", "hare", "duck"]:
		for tex in wild[name]:
			var ink: Rect2i = tex.get_image().get_used_rect()
			check(ink.size.y <= people.y + 3 and ink.end.y == tex.get_height(), name + " grounded")
	check(wild.hare[0].get_height() < people.y and wild.stag0[0].get_height() > people.y, "Herd scale")
	print("World px: adult ", people, " guard ", sprites.person0.get_size(), " cart ", cart.get_size(),
		" tower ", sprites.tower.get_size(), " keep ", sprites.keep0.get_size())


func _architecture():
	var streets: Dictionary = {}
	var homes: Dictionary = {}
	var halls: Dictionary = {}
	var borough = sea.parish.borough
	for pattern in sea.parish.YARDS.size():
		streets[hash(sea.parish._blocks[pattern])] = true
		for style in borough.MATERIALS.size():
			var plan := {"pattern": pattern, "style": style, "sets": 0, "theme": -1}
			for lot in 10:
				var home: Texture2D = borough.cottage(plan, lot)
				check(home.get_width() <= Units.LOT.x * 2 and home.get_height() <= Units.LOT.y * 2,
					"A local house fits its lot")
				homes[home] = true
			for era in 8:
				var hall: Texture2D = borough.hall(plan, era, 3, true)
				halls[hall] = true
				check(hall.get_height() < sea.sprites.keep0.get_height(), "Local hall leaves the keep above it")
			plan.theme = 0
			plan.sets = 1
			check(not homes.has(borough.cottage(plan, 3)), "Winter changes local tiles as well as the keep")
	check(streets.size() == 4 and homes.size() >= 18 and halls.size() >= 30, "Distinct neighbourhoods")
	print("Plans ", streets.size(), " cottages ", homes.size(), " civic halls ", halls.size())
	var view = sea.structures
	view._prepare(sea)
	var variants := {}
	for kind in range(1, Game.Works.NAMES.size()):
		var tex: Texture2D = view.mill_body() if kind == Game.Works.MILL else view._buildings[kind]
		var id: int = view.Chronicle.SITES.find(kind)
		var country := {"charters": PackedByteArray([id])}
		var changed: Texture2D = view._charter_body(kind, tex, country)
		check(changed != tex and changed == view._charter_body(kind, tex, country), "Active charter reuses the wing")
		country.charters[0] = id ^ 1
		check(view._charter_body(kind, tex, country) == tex, "Rival's choice leaves the building intact")
		variants[hash(changed.get_image().get_data())] = true
	check(variants.size() == Game.Works.NAMES.size() - 1, "Every civic specialization has a distinct building")


func _inlet(home: int):
	var p := Vector2(188, 222)
	game.s.plots[home] = [p, home]
	game.apply_plots()
	sea.sync_plots(game)
	game.s.build[home] = 0
	for idx in game.frontier.grid.disc(p, 74.):
		game.frontier.place(game.s, idx, 0)
	game.s.land_rev += 1
	await _shot("inlet", p, 4.)
	var parish = sea.parish
	var plan: Dictionary = parish.spots[home]
	check(not plan.homes.is_empty() and plan.crop == parish.trades.FISH, "Shore town keeps a fishing quarter")
	for door in plan.homes:
		for y in range(-17, 2):
			for x in range(-8, 9):
				var pixel: Vector2 = door + Vector2(x, y)
				check(not sea._water(Vector2i(pixel)) and game.s.land[game.frontier.grid.index_of(pixel)] == 1,
					"Owned and dry from eaves to doorstep")
	for lot in plan.pennants:
		var center: Vector2 = plan.homes[lot] + Vector2(5 * sea._side, -17)
		check(parish._owned(sea, home, center, Vector2i(6, 6)), "Pennant stays inland")
	await _shot("inlet_far", p, 1.35)


func _boundaries(home: int, scene: String):
	var parish = sea.parish
	var s = game.s
	var frontier = game.frontier
	var p: Vector2 = sea.sites[home]
	var zoom: float = 3.8 * game.map_data.scale
	await _shot(scene + "_start", p, zoom)
	var plan: Dictionary = parish.spots[home]
	var mast: Dictionary = parish.standard(sea, home, true)
	check(mast.foot.is_finite(), "Capital flag fits in original territory")
	# Mature cities need actual land. Expand, recede and restore without
	# resetting the camera or moving a single pre-existing map point.
	for idx in frontier.grid.disc(p, 113.):
		if s.land[idx] == 0:
			frontier.place(s, idx, 0)
	s.land_rev += 1
	await _shot(scene + "_broad", p, zoom)
	check(not is_same(plan, parish.spots[home]), "New land refreshes visible streets")
	plan = parish.spots[home]
	s.land_rev += 1
	await _shot(scene + "_elsewhere", p, zoom)
	check(is_same(plan, parish.spots[home]), "Remote borders preserve the same street plan")
	if plan.homes.is_empty():
		check(false, "Expected a home on annexed land")
		return
	var door: Vector2 = plan.homes[0]
	var idx: int = frontier.grid.index_of(door - Vector2(7, 15))
	for f in [-1, 1, 0]:
		frontier.place(s, idx, f)
		s.land_rev += 1
		await _shot(scene + "_claim_" + str(f), p, zoom)
		check((door in parish.spots[home].homes) == (f == 0), "A single lost cell clears the entire house")


func _layout(home: int):
	var parish = sea.parish
	parish.begin(sea)
	parish._place(sea, home)
	var plan = parish.spots[home]
	var origin: Vector2 = sea.sites[home].round()
	var lots: Array[Rect2] = []
	for door in plan.homes:
		var center: Vector2 = door - Vector2(0, Units.LOT.y + 1)
		var box := Rect2(center - Vector2(Units.LOT), Vector2(Units.LOT * 2))
		check(parish._dry(sea, center, Units.LOT) and parish.solid(sea, home, door), "Dry foundation")
		check(parish._owned(sea, home, center + Vector2.DOWN, Units.LOT + Vector2i.DOWN), "Entire house belongs to its town")
		check(Rect2(origin - Vector2(85, 85), Vector2(170, 170)).encloses(box), "Camera margin")
		for other in lots:
			check(not box.intersects(other), "Distinct homes")
		for work in game.s.works:
			var rect := Rect2(work.pos - Vector2(16, 30), Vector2(32, 35))
			check(not box.intersects(rect), "Workshop clearance")
		for way in plan.roads:
			for i in range(1, way.size()):
				var d := Geometry2D.get_closest_point_to_segment(center, way[i - 1], way[i])
				check(not box.has_point(d), "Clear walking lane")
		lots.append(box)
	var district := Rect2(origin - Vector2(85, 85), Vector2(170, 170))
	for r in sea.paths.values():
		if not district.intersects(r.bounds):
			continue
		for n in r.steps + 1:
			var p: Vector2 = sea._path_point(r, float(n) / r.steps)
			if district.has_point(p):
				for lot in lots:
					if lot.has_point(p):
						check(false, "Home on an intercity road")
	check(lots.size() >= (9 if sea.classic else 15), "Room for a large town")
	check(plan.pennants.size() in [1, 2], "Sparse flags")
	for lot in plan.pennants:
		var mast: Vector2 = plan.homes[lot] - Vector2(0, 21 if lot % 4 < 2 else 19)
		var air := Rect2(mast + Vector2(-10 if sea._side < 0 else 0, -1), Vector2(10, 7))
		for j in lots.size():
			if j != lot:
				check(not air.intersects(lots[j]), "Roof flag clearance")
	for lot in plan.lofts:
		var p: Vector2 = plan.homes[lot] - Vector2(0, 20)
		var extra := Rect2(p - Vector2(8, 4), Vector2(16, 8))
		check(lot not in plan.pennants and parish._owned(sea, home, p, Vector2i(8, 4)), "Owned upper storey")
		for way in plan.roads:
			for n in range(1, way.size()):
				check(not extra.has_point(Geometry2D.get_closest_point_to_segment(p, way[n - 1], way[n])), "Street clears upper floor")
		for j in lots.size():
			if j != lot:
				check(not extra.intersects(lots[j]), "Neighbouring roofs do not overlap")
	print("Lots ", mini(lots.size(), parish.LIMIT), " flags ", plan.pennants)


func _pixels():
	light.visible = false
	sea.frontier.visible = false
	sea.surf.visible = false
	sea.districts.visible = false
	vp.transparent_bg = true
	sea.visible_world = Rect2(0, 0, 240, 80)
	sea._tiles = sea._tiles.duplicate()
	sea._tiles.fill(1)
	# Both full-size sails require an owned, flat plot beside the gate.
	sea.parish._ridges = null
	var home: int = game.capital(0)
	for i in [home, game.adj[home][0]]:
		game.s.build[i] = Game.Works.MILL
		for idx in game.frontier.grid.disc(sea.sites[i], 62.):
			game.frontier.place(game.s, idx, 0)
		sea.parish._place(sea, i)
		check(sea.parish.spots[i].sides & 1 != 0, "Full mill beside the gate")
	sea.probe = true
	sea.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	# Outside the tower and above its shadow, the right-hand sweep must match one rotor.
	# A fixed diagonal under the turning sails leaves pixels in the empty corners.
	for step in 2:
		var rotor: Image = sea.structures._rotors[step * sea.structures.ROTOR_STEPS / 2].get_image()
		var right := Rect2i(22, 0, 5, 26)
		var expected := rotor.get_region(right).get_data()
		for column in 3:
			var foot := Vector2i(96 + 100 * column, 140 + 80 * step)
			var corner := foot - Vector2i(13, 30) + right.position
			check(img.get_region(Rect2i(corner, right.size)).get_data() == expected,
				"Single rotor on mill %d, step %d" % [column, step])
	var src: Image = sea.sprites.cart.get_image()
	for side in 2:
		var foot := Vector2i(32 + 96 * side, 28)
		for i in 4:
			var p := foot + Vector2i(24 * i, 0)
			var clip := Rect2i(p - Vector2i(10, 14), Vector2i(20, 18))
			var visible := img.get_region(clip).get_used_rect()
			check(clip.position.y + visible.end.y == p.y, "Boots and wheels on the same row")
			check(visible.size.y == [Units.CART.y, int(Units.PERSON.y), Units.GUARD.y, 5][i], "Rendered height")
		var start := foot - Vector2i(Units.CART.x / 2, Units.CART.y)
		for y in src.get_height():
			for x in src.get_width():
				var col := src.get_width() - 1 - x if side else x
				if src.get_pixel(x, y).a > .99:
					var expected := src.get_pixel(x, y).to_rgba32()
					check(img.get_pixel(start.x + col, start.y + y).to_rgba32() == expected, "Shuttle orientation")
					if y >= 3:
						check(img.get_pixel(start.x + col, start.y + y + 28).to_rgba32() == expected,
							"Settler wheels under the flag")
