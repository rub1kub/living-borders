extends "first_input.gd"
## Godot --headless --path prototype --script ../tools/banner_check.gd -- --silent
## Run without --headless to check the pixels on the rooftops too.
const Flag = preload("res://heraldry.gd")


func pattern(left: int, right: int) -> PackedByteArray:
	var paint := PackedByteArray()
	for index in Flag.SIZE:
		paint.append(left if index % Flag.WIDTH < 8 else right)
	return paint


func setup_match(world):
	app.chosen_world = world
	app.reset()
	app.page = ""
	app.running = true
	app.paused = true
	app.options.day = false
	app.options.weather = false
	app.options.hints = false
	var g = app.game
	Flag.apply(g, PackedInt32Array([11, 5, 12]), [pattern(6, 13), pattern(9, 15)])
	var v: Dictionary = g.s.villages[g.capital(0)]
	v.saved = 26
	v.n = 21
	app.sea.sync_identity(g)
	app.sea.reset_camera()
	await frame()


func drag_from(flag: Vector2):
	await drag_path(PackedVector2Array([flag, flag + Vector2(65, 5), flag + Vector2(116, 6)]))
	check(not app.quote.is_empty() and app.line_points.size() >= 2 and app.selected == -1, "Drawing from a flag")
	await key(KEY_ESCAPE)


func check_cache():
	var sea = app.sea
	var g = app.game
	var sheet: Texture2D = sea._cloth[0]
	var auto_sheet: Texture2D = sea._cloth[2]
	check(sea.INKS[0] == Flag.PALETTE[11] and sea.INKS[1] == Flag.PALETTE[5], "Independent seats")
	check(not sea.banners[2] and auto_sheet != null, "Automatic cloth, ordinary profile icon")
	sea.sync_identity(g)
	check(sheet == sea._cloth[0] and auto_sheet == sea._cloth[2], "No new textures on camera frames")
	g.s.colors[2] = Flag.TOTAL - 1
	sea.sync_identity(g)
	check(sea.INKS[2] == Flag.tone(143) and sea.markers.has(143) and sea.sprites.has("town143")
		and sea.sprites.has("house143") and sea.sprites.has("keep143"), "Custom roof, house, keep and map colours")
	check(sheet == sea._cloth[0] and auto_sheet != sea._cloth[2], "Only recoloured auto cloth rebuilt")
	g.s.flags[2] = pattern(0, 0)
	sea.sync_identity(g)
	check(sea.banners[2] != null and sea._cloth[0] == sheet, "Black paint differs from an empty flag")
	g.s.flags[2] = PackedByteArray()
	sea.sync_identity(g)
	if DisplayServer.get_name() == "headless":
		return
	var pixels := sheet.get_image()
	var tip := 1 if sea._side < 0 else Flag.WIDTH
	var post := Flag.WIDTH + 1 - tip
	var offsets := {}
	var stable := true
	for step in Flag.FRAMES:
		var x := step * Flag.FRAME.x
		var cut := pixels.get_region(Rect2i(x + tip, 0, 1, Flag.FRAME.y)).get_used_rect()
		offsets[cut.position.y] = true
		stable = stable and pixels.get_pixel(x + post, 2).a > .9 and pixels.get_pixel(x + post, 1).a < .1
		# The blue side stays on the right, including when flying to the left.
		stable = stable and pixels.get_pixel(x + 1, 7).r > .7 and pixels.get_pixel(x + Flag.WIDTH, 7).b > .7
	check(stable and offsets.size() >= 3, "Moving end, fixed mast and readable design")


func roof_pixels(home: int, guest: bool):
	var plan = app.sea.parish.spots[home]
	if not check(plan != null and plan.pennants.size() in [1, 2], "Sparse roof placement"):
		return
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var transform = root.get_final_transform() * app.get_global_transform_with_canvas()
	var tested := 0
	for lot in plan.pennants:
		var mast: Vector2 = plan.homes[lot] - Vector2(0, 18)
		var p: Vector2i = Vector2i(transform * app.sea.screen(mast + Vector2(-4.5, 2.5)))
		var rect := Rect2i(p - Vector2i(6, 4), Vector2i(12, 8))
		if not Rect2i(Vector2i.ZERO, img.get_size()).encloses(rect):
			continue
		var blue := 0
		var purple := 0
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				var c := img.get_pixel(x, y)
				blue += int(c.b > .6 and c.r < .1 and c.g > .35)
				purple += int(c.b > .45 and c.r > .37 and c.g < .27)
		check((purple > 8 and not blue) if guest else (blue > 8 and not purple), "Roof belongs to current owner")
		tested += 1
	check(tested > 0, "Visible cottage in framebuffer")


func check_works():
	var works = app.sea.structures
	var nearby := [
		{"kind": works.Works.MILL, "pos": Vector2(40, 0), "end": 1, "f": 0},
		{"kind": works.Works.FORT, "pos": Vector2.ZERO, "end": 1, "f": 0},
		{"kind": works.Works.FORT, "pos": Vector2(0, 40), "end": 1, "f": 1},
		{"kind": works.Works.STORE, "pos": Vector2(120, 0), "end": 8, "f": 0}
	]
	var posts: Dictionary = works._standards(nearby, 1.5, 5.)
	check(posts.size() == 2 and posts.has(Vector2.ZERO) and posts.has(Vector2(0, 40)), "Fort priority, rival visible")
	check(works._standards(nearby, 1.5, 10.).size() == 3, "Distant work shows a flag only after completion")


func close_view():
	await setup_match(app.Game.World.new(4))
	check_works()
	check_cache()
	var g = app.game
	var i: int = g.capital(0)
	var center: Vector2 = g.positions[i]
	# Full streets and a tall flag require actual claimed land. The smaller
	# starting domain can only carry a short flag on the parapet.
	for idx in g.frontier.grid.disc(center, 105.):
		if g.s.land[idx] == 0:
			g.frontier.place(g.s, idx, 0)
	g.s.land_rev += 1
	app.sea.focus = center - Vector2(0, 10)
	app.sea.zoom = 2.2
	app.sea.change()
	await frame()
	var mast: Dictionary = app.sea.parish.standard(app.sea, i, true)
	var fly: Vector2 = app.sea.screen(mast.box.position + Vector2(4, 6))
	await click(fly)
	check(app.selected == i and app.popup == "", "Click on outer edge of home standard")
	await key(KEY_ESCAPE)
	await drag_from(fly)
	await roof_pixels(i, false)
	# On the classic bay, 5–8–3 supplies the attack across the channel.
	var source := 3
	g.s.who[8] = 1
	g.s.who[source] = 1
	app.me = 1
	g.s.t = maxi(50, g.s.t)
	check(g.act(1, g.TREATY, 0, g.treaties.WAR), "Declare before the capital changes hands")
	g.finish({"f": 1, "a": source, "b": i, "kind": g.ATTACK, "power": 100, "units": 8, "end": g.s.t})
	await frame()
	check(g.s.who[i] == 1 and not g.alive(0) and app.sea.flag_at(fly) == -1, "Fallen castle removed")
	await roof_pixels(i, true)
	await click(app.sea.screen(center))
	check(app.selected == i, "Captured town still clickable")
	await key(KEY_ESCAPE)


func far_view():
	var world = app.Game.World.new()
	var tiles = app.Game.World.make_tiles("wall", 700, 55)
	if not check(world.configure("wall", 700, "", tiles, [], 3, 12), "Twelve seats on the other wind"):
		return
	await setup_match(world)
	check_cache()
	var sea = app.sea
	var home: int = app.game.capital(0)
	var point: Vector2 = sea.screen(app.game.positions[home])
	var fly: Vector2 = point + Vector2(22, -6)
	check(sea.overview and app.site_at(fly) == home, "Flag on country map")
	for box in app.overview.boxes:
		check(not box.intersects(sea.marker_flag(point)), "Labels stay clear of cloth")
	# A neighbouring city can coincide with a flag on the largest maps.
	var other: int = app.game.capital(1)
	var original: Vector2 = app.game.positions[other]
	app.game.positions[other] = sea.world(fly)
	check(app.site_at(fly) == other, "A city under the flag always wins")
	app.game.positions[other] = original
	await drag_from(fly)
	await click(fly)
	check(not sea.overview and app.selected == home, "Flag takes the player to its town")


func run():
	if not isolate_profile():
		quit(1)
		return
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(960, 540) if "--small" in OS.get_cmdline_user_args() else Vector2i(1440, 840)
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	await frame()
	await close_view()
	await far_view()
	finish()
