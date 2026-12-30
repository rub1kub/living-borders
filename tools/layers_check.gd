extends "first_input.gd"
## godot --path prototype --script ../tools/layers_check.gd -- --silent
## LAYERS_PREVIEW optionally points to a temporary directory for GPU captures.
const Game = preload("res://game.gd")
const Layers = preload("res://ui/layers.gd")


func targets():
	var layers := Layers.new()
	var g := Game.new(51)
	var me := 0
	var p = g.s.f[me]
	p.g = 45
	p.w = 45
	p.u = 15
	g.s.who[1] = 1
	g.s.who[2] = 2
	g.s.who[17] = 2
	g.s.t = 49
	check(not g.act(me, Game.TREATY, 1, g.treaties.WAR) and layers._targets(g, me).is_empty(),
		"Initial truce blocks war and attack targets")
	g.s.t = 50
	check(layers._targets(g, me).is_empty(), "Neutral towns stay hidden after the opening truce")
	for owner in [1, 2]:
		check(g.act(me, Game.TREATY, owner, g.treaties.WAR), "Declare against country " + str(owner))
	var original: Dictionary = g.s.duplicate(true)
	var legal := layers._targets(g, me)
	check(legal.has(1) and legal[1] == g.route(me, 1), "Legal route and actual source")
	check(not legal.has(17), "No attack on a distant city")
	check(original == g.s, "Front preview cannot change any match orders")
	var pair: int = g.edge(me, 1)
	check(g.act(me, Game.TREATY, 1, g.treaties.ALLIANCE)
		and g.act(1, Game.TREATY, me, g.treaties.ACCEPT), "Sign an alliance")
	check(not layers._targets(g, me).has(1), "Active alliance hides target")
	if not check(g.act(me, Game.TREATY, 1, g.treaties.DISSOLVE), "End alliance with notice"):
		return
	check(not layers._targets(g, me).has(1), "Active truce hides target")
	g.s.t = g.s.truce[pair]
	check(not layers._targets(g, me).has(1), "Expired truce does not resume a war")
	check(g.act(me, Game.TREATY, 1, g.treaties.WAR) and layers._targets(g, me).has(1),
		"Declaring a new war restores the target")
	p.g = 0
	check(layers._targets(g, me).is_empty(), "Cannot pay food")
	p.g = 45
	p.u = 0
	check(layers._targets(g, me).is_empty(), "No squads")
	p.u = 15
	check(g.act(me, g.ATTACK, 1) and not layers._targets(g, me).has(1), "Started march removes target")
	g.s.winner = 2
	check(layers._targets(g, me).is_empty(), "Match over")


func snap(label: String):
	await frame()
	if DisplayServer.get_name() == "headless" or not OS.has_environment("LAYERS_PREVIEW"):
		return
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var path := OS.get_environment("LAYERS_PREVIEW").path_join("layers_" + label + ".png")
	check(img.save_png(path) == OK, "Saved " + label)


func run():
	var clean := OS.get_environment("TIDE_QA_USER").replace("\\", "/")
	var location := ProjectSettings.globalize_path("user://").replace("\\", "/")
	if not (clean and location.begins_with(clean + "/")) and not isolate_profile():
		quit(1)
		return
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(960, 540)
	await frame()
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	await frame()
	app.directory.configure("")
	targets()
	var world := Game.World.new()
	var tiles := Game.World.make_tiles("random", 12071, 55)
	if not check(world.configure("random", 12071, "", tiles, [], 9, 16), "540-site map"):
		return finish()
	app.chosen_world = world
	app.reset()
	app.game = Game.new(12071, world)
	app.game.s.beacon = false
	app.running = true
	app.paused = true
	app.page = ""
	app.layout()
	await frame()
	var layers = app.layers
	var saved: Dictionary = app.game.s.duplicate(true)
	await button("layers")
	await button("layer_4")
	await snap("neutral")
	check(layers.mode == Layers.PACTS and layers._palette[app.me] == Layers.OWN
		and layers._palette.count(Layers.NEUTRAL) == app.game.seats - 1, "Neutral neighbours at peace")
	for ui in [65, 80, 110]:
		app.options.ui = ui
		app.options.text = 115 if ui == 110 else 100
		app.options.language = "en" if ui == 110 else "ru"
		app.apply_options()
		await frame()
		await button("layers")
		check(app.popup == "layers", "Menu opens")
		var count := 0
		for entry in app.buttons:
			var id: String = entry[1]
			if id.begins_with("resource_") or id.begins_with("layer_") or id == "weather":
				count += 1
				check(Rect2(Vector2.ZERO, app.size).encloses(entry[0]) and app.hit(entry[0].get_center()) == id,
					"Visible and reachable " + id)
		check(count == 11, "Six layers, four filters, weather")
		await snap("menu_" + str(ui))
		await button("layer_3")
		check(layers.mode == layers.RESOURCES and not app.popup, "Resources layer")
		var icons: Array = layers._clusters(app)
		print("Width ", root.size.x, " UI ", ui, " zoom ", app.sea.detail, " marks ", icons.size())
		check(icons.size() >= 15 and icons.size() <= 35, "Readable density at 960 pixels")
		var seen := {}
		for mark in icons:
			seen[mark.kind] = true
		check(seen.size() == 3, "Mixed layer shows all three goods on this map")
		await snap("resources_" + str(ui))
	await button("layers")
	for i in [1, 2, 3, 0]:
		await button("resource_" + str(i))
		var group: Array = layers._clusters(app)
		check(layers.resource == i and app.popup == "layers", "Stay open after filtering")
		check(group.size() > 0 and (i == 0 or group.all(func(mark): return mark.kind == i)), "Filter " + str(i))
		if i == 1:
			await snap("gold")
	await key(KEY_ESCAPE)
	check(not app.popup and app.page == "", "Escape closes only the layer menu")
	await button("layers")
	await button("layer_5")
	check(layers.mode == layers.FRONTS and app.game.s == saved, "No orders, time or map changes")
	var bots := range(app.game.seats)
	while app.game.s.t < 164 and app.game.s.winner < 0:
		app.game.tick(bots)
	app.me = 5
	app.notice = ""
	app.sea.sync_plots(app.game)
	app.layout()
	await snap("fronts")
	check(app.game.capital(app.me) in app.overview.targets, "Home label survives simultaneous marches")
	for rect in app.overview.boxes:
		check(not app.overview._overlaps(layers.reserved, rect), "No country label obscures a front")
	app.sea.zoom = 5.4
	app.sea.focus = app.game.positions[407]
	app.layout()
	await snap("close")
	app.game.s.f[app.me].u = app.game.cap(app.me)
	await snap("available")
	check(layers._available > 0, "Replenished reserve enables legal targets")
	await button("layers")
	await button("layer_4")
	await snap("pacts")
	for f in app.game.seats:
		check((layers._palette[f] == Layers.RIVAL) == app.game.at_war(app.me, f),
			"Only active enemies use the war colour for seat " + str(f))
	finish()
