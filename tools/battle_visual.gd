extends "battle_check.gd"
## godot --path prototype --script ../tools/battle_visual.gd -- --silent
## BATTLE_PREVIEW optionally points to an existing directory for filmstrips.


func run():
	sea.setup(self)
	sea.model = game
	routes()
	var j := battle(1, 0, 0)
	pending_fort(j)
	if DisplayServer.get_name() != "headless":
		view = SubViewport.new()
		view.size = Vector2i(size)
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(view)
		view.add_child(sea)
		await frame(4.9)
		check(painter._fields[j.b].lead < 0., "guard holds with fort ready at the deadline")
		check(painter._fields[j.b].raised < 0., "no invented militia")
		await continuity()
		if OS.has_environment("BATTLE_PREVIEW"):
			backdrop = true
			await strip(0, 3, 1, "advance")
			await strip(1, 0, 0, "defence", true)
			await strip(3, 20, -1, "harbour")
			await strip(8, 13, 1, "bend", true)
			await strip(4, 19, 1, "guard", true, 1.8)
	sea.free()
	print("Battle animation: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


func battle(a: int, b: int, owner: int) -> Dictionary:
	game = Game.new(51)
	game.s.t = 300
	sea.model = game
	var j := encounter(a, b, owner)
	j.units = j.power
	j.opt = 0
	j.start = j.clash - (3 if b == Game.BEACON else 19 if b == game.capital(owner) else 9)
	return j


func routes():
	for r in sea.paths.values():
		for a in [r.from, r.to]:
			var b: int = r.to if a == r.from else r.from
			var j := {"a": a, "b": b, "start": 0}
			var field: Dictionary = painter._layout(sea, j, sea.sites[b], game.s.who[b])
			check(painter._column(sea, j, field, r, 0.) == sea.sites[a], "own gate")
			var at: Vector2 = painter._column(sea, j, field, r, 1.)
			check(at == field.assembly, "march joins deployed column")
			var origin: Vector2 = sea.sites[a]
			var travel := (at - origin).dot(origin.direction_to(sea.sites[b]))
			check(travel > 0., "march advances on road %d towards %d" % [r.index, b])
			check((field.center - at).dot(field.axis) > 0., "march ends ahead of contact")
			check((field.gate - field.center).dot(field.axis) > 0., "guard starts on city side")


func pending_fort(j: Dictionary):
	var p: Vector2 = sea.sites[j.b]
	game.s.works.append({
		"kind": Game.Works.FORT, "pos": p, "f": 0, "home": j.b,
		"start": game.s.t - 4, "end": j.end, "launch": Vector2.ZERO
	})
	var outlook: Dictionary = game.forecast(j.b, j.power, j.end)
	check(j.power > game.defence(j.b) and outlook.fort_due and not outlook.wins, "fort changes forecast")
	camera(4.)


func continuity():
	var j := battle(0, 3, 1)
	camera(5.)
	var saved: Dictionary = game.s.duplicate(true)
	backdrop = true
	await frame(-.25)
	check(painter._incoming.has(j.b), "march drawn before clash")
	await frame(.0)
	check(painter._fields[j.b].deployed, "same formation at clash")
	backdrop = false
	var first := await frame(2.21)
	sea.clock += 60.
	var paused := await frame(2.21)
	check(first.get_data() == paused.get_data(), "paused poses, particles and cloth")
	check(saved == game.s, "no match mutations")
	check(painter._fields[j.b].raised < 0., "potential militia stays invisible")
	j.militia = true
	var called := await frame(2.21)
	check(first.get_data() == called.get_data(), "no teleport on call")
	await frame(3.9)
	check(painter._fields[j.b].raised > 2. and painter._fields[j.b].lead < 0., "call reverses lead")
	j.power = game.defence(j.b) + 1
	await frame(5.8)
	check(painter._fields[j.b].lead > 0., "stronger attack beats actual militia")


func strip(a: int, b: int, owner: int, label: String, rally := false, scale := 4.):
	var j := battle(a, b, owner)
	camera(scale)
	var steps := [-1.4, -.02, .0, .51, 1.06, 2.29, 2.89, 3.5, 4.55, 5.14, 5.86, 6.]
	var cell := Vector2i(490, 300)
	var strip_img := Image.create(cell.x * 3, cell.y * 4, false, Image.FORMAT_RGBA8)
	for n in steps.size():
		var t: float = steps[n]
		if rally and n == 5:
			j.militia = true
		if n == steps.size() - 1:
			game.finish(j)
		var picture := await frame(t)
		var crop := Rect2i((view.size - cell) / 2, cell)
		strip_img.blit_rect(picture, crop, Vector2i(n % 3, n / 3) * cell)
	var path := OS.get_environment("BATTLE_PREVIEW").path_join("sequence_" + label + ".png")
	check(strip_img.save_png(path) == OK, label)
