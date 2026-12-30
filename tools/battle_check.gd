extends SceneTree
## godot --path prototype --script ../tools/battle_check.gd
## With a renderer, set BATTLE_PREVIEW to an existing directory to save frames.
## Append -- --maps to also test the largest procedural world.
const Game = preload("res://game.gd")
var game = Game.new(51)
var sea := Preview.new()
var painter = sea.battle
var layers = preload("res://ui/layers.gd").new()
var hidden_hud := false
var options := {"life": false, "day": false, "soft": 40}
var page := "watch"
var size := Vector2(760, 500)
var me := 0
var moving := -1
var selected := -1
var running := true
var claim_preview := PackedInt32Array()
var tick := 0.
var backdrop := false
var checks := 0
var failures := 0
var view: SubViewport


class Preview extends "res://sea.gd":
	var paint_us := 0
	var measure_routes := false

	func _draw():
		if app.backdrop:
			super._draw()
		else:
			draw_set_transform((app.size * .5 - focus * factor).round(), 0., Vector2.ONE * factor)
			var before := Time.get_ticks_usec()
			if measure_routes:
				battle.routes(self)
			for j in model.s.jobs:
				if j.kind == Game.ATTACK:
					battle.paint(self, j)
			paint_us = Time.get_ticks_usec() - before


func now():
	return tick


func _initialize():
	run.call_deferred()


func check(ok: bool, what: String):
	checks += 1
	if not ok:
		printerr("FAIL ", what)
		failures += 1


func encounter(a: int, b: int, owner: int, approach := 10) -> Dictionary:
	sea.sync_identity(game)
	var f := 1 if owner == 0 else 0
	var j := {
		"kind": Game.ATTACK, "a": a, "b": b, "f": f, "start": game.s.t - approach,
		"clash": game.s.t, "end": game.s.t + 6, "power": 0
	}
	game.s.who[a] = f
	game.s.who[b] = owner
	if owner >= 0 and not game.at_war(f, owner):
		game.s.t = j.start
		check(game.act(f, Game.TREATY, owner, game.treaties.WAR), "declare war before the march")
		game.s.t = j.clash
	check(game.can_march(f, b), "eligible battle target " + str(b))
	game.s.jobs = [j]
	j.power = game.defence(b) + 1
	return j


func run():
	sea.setup(self)
	sea.model = game
	game.s.t = 300
	check_routes()
	for f in range(-1, sea.INKS.size()):
		for hood in [true, false]:
			for n in 5:
				check(painter._figure(sea, f, n, hood).get_size() == Vector2(10, 12), "figure")
				var small: Texture2D = painter._figure(sea, f, n, hood, true, true)
				check(small.get_size() == Vector2(6, 8) and small == painter._figure(sea, f, n, hood, true, true),
					"cached overview figure")
	if DisplayServer.get_name() != "headless":
		view = SubViewport.new()
		view.size = Vector2i(size)
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(view)
		view.add_child(sea)
		await render()
	if "--maps" in OS.get_cmdline_user_args():
		await generated()
	sea.free()
	print("Battle view: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


func check_routes():
	for r in sea.paths.values():
		for a in [r.from, r.to]:
			var b: int = r.to if a == r.from else r.from
			var owner: int = game.map_data.capitals.find(b)
			if owner == -1 and b != Game.BEACON:
				owner = 1
			var field = painter._layout(sea, {"a": a, "b": b, "start": 0}, sea.sites[b], owner)
			var dist: float = field.center.distance_to(sea.sites[b])
			check(dist > 25. and dist < 80., "fight clears site " + str(b))
			check(field.axis.x * (field.center.x - sea.sites[b].x) < 0., "facing " + str(b))
			var end := maxf(.15, 1. - 26. / r.steps)
			check(field.approach == sea.point_on(r, a, end), "meets convoy on road " + str(r.index))


func generated():
	var world := Game.World.new()
	var tiles := Game.World.make_tiles("random", 12071, 55)
	var ready := world.configure("random", 12071, "", tiles, [], 9, 16)
	check(ready, "generated map")
	if not ready:
		return
	game = Game.new(51, world)
	sea.model = game
	sea.set_world(world)
	check_routes()
	if not view:
		return
	game.s.t = 500
	var town: int = game.capital(15)
	var j := encounter(game.adj[town][0], town, 15)
	j.militia = true
	backdrop = true
	for scale in [.15, 1.6, 5.]:
		camera(scale)
		var before := await frame(1.06, "battle_map_" + str(roundi(scale * 100)))
		var after := await frame(5.75)
		check(before.get_data() != after.get_data(), "generated fight at zoom " + str(scale))
	for r in sea.paths.values():
		var u := maxf(.15, 1. - 26. / r.steps)
		if not sea._water(Vector2i(sea.point_on(r, r.from, u))):
			continue
		j = encounter(r.from, r.to, 1)
		camera(5.)
		await frame(-.01, "battle_sea_march")
		await frame(.0, "battle_sea_entry")
		await frame(1.08, "battle_sea")
		j.militia = true
		await frame(1.23)
		await frame(3.35, "battle_sea_rally")
		await frame(5.75, "battle_sea_end")
		return
	check(false, "expected a ferry approach on this fixed seed")


func frame(t: float, filename := "") -> Image:
	tick = game.s.t + t
	# Both are separate child canvases. Hiding only the parent's terrain
	# still leaves gold and blue map pixels in isolated army comparisons.
	sea.frontier.visible = backdrop
	if sea.surf:
		sea.surf.visible = backdrop
	sea.queue_redraw()
	await RenderingServer.frame_post_draw
	var img := view.get_texture().get_image()
	if not filename.is_empty() and OS.has_environment("BATTLE_PREVIEW"):
		var path := OS.get_environment("BATTLE_PREVIEW").path_join(filename + ".png")
		check(img.save_png(path) == OK, "saved " + filename)
	return img


func camera(factor: float):
	var j = game.s.jobs[0]
	var site: Vector2 = sea.sites[j.b]
	var field = painter._layout(sea, j, site, game.s.who[j.b])
	sea.zoom = 1.
	sea.change()
	sea.zoom = factor / sea.factor
	sea.focus = site.lerp(field.center, .58) + Vector2(0, -9)
	sea.change()
	sea.factor = factor
	sea.overview = factor < .48
	# The small bay cannot normally zoom out past its fit-to-window value.
	# Keep these forced close-ups centred and the culling rect in sync.
	sea.focus = site.lerp(field.center, .58) + Vector2(0, -9)
	sea.visible_world = Rect2(sea.focus - size * .5 / factor, size / factor).grow(85.)
	sea.visible_sites.clear()
	for i in sea.sites.size():
		if sea.visible_world.has_point(sea.sites[i]):
			sea.visible_sites.append(i)


func _ink_pixels(img: Image, f: int) -> int:
	var dye: Color = sea.INKS[f]
	var count := 0
	var center := img.get_size() / 2
	for y in range(center.y - 96, center.y + 96):
		for x in range(center.x - 140, center.x + 140):
			var col := img.get_pixel(x, y)
			if absf(col.r - dye.r) + absf(col.g - dye.g) + absf(col.b - dye.b) < .12:
				count += 1
	return count


# With no terrain, the highest patch of country dye is its standard,
# independent of banner width, camera stretch or the unit's walk cycle.
func _standard_top(img: Image, f: int) -> int:
	var dye: Color = sea.INKS[f]
	var center := img.get_size() / 2
	for y in range(center.y - 185, center.y + 56):
		for x in range(center.x - 170, center.x + 170):
			var col := img.get_pixel(x, y)
			if absf(col.r - dye.r) + absf(col.g - dye.g) + absf(col.b - dye.b) < .12:
				return y
	return -1


func check_scales():
	# Only the armies are drawn here. Water, trees, flags on houses and the
	# camera cannot accidentally make a test for moving figures pass.
	for zoom in [.10, .17, .37, .6, .91, .93, 1.35]:
		game = Game.new(52)
		game.s.t = 300
		sea.model = game
		var j := encounter(0, 3, 1)
		camera(zoom)
		var march := await frame(-6.)
		var gather := await frame(-.14)
		var contact := await frame(1.13)
		var check_name := " at %.2f" % zoom
		check(_ink_pixels(gather, 0) >= 24 and _ink_pixels(gather, 1) >= 24, "both colours" + check_name)
		check(_ink_pixels(gather, 1) > _ink_pixels(march, 1), "watch leaves city" + check_name)
		check(gather.get_data() != contact.get_data(), "contact" + check_name)
		sea.clock += 120.
		var paused := await frame(1.13)
		check(contact.get_data() == paused.get_data(), "no motion on pause" + check_name)
		j.militia = true
		var first := await frame(1.13)
		check(first.get_data() == contact.get_data(), "militia sets off without jump" + check_name)
		var rally := await frame(3.08)
		var attack_y := _standard_top(contact, 0)
		var guard_y := _standard_top(rally, 1)
		check(attack_y > 0 and attack_y < _standard_top(contact, 1), "leading attacker flag" + check_name)
		check(guard_y > 0 and guard_y < _standard_top(rally, 0), "reinforced guard flag" + check_name)
		check(_ink_pixels(rally, 1) > _ink_pixels(contact, 1), "visible militia" + check_name)
		var end := await frame(5.85)
		check(_ink_pixels(end, 1) > _ink_pixels(end, 0) and painter._fields[j.b].lead < 0.,
			"repelled column loses ground" + check_name)


func render():
	game = Game.new(51)
	game.s.t = 300
	sea.model = game
	var j := encounter(0, 3, 1)
	camera(6.)
	var saved: Dictionary = game.s.duplicate(true)
	var approach := await frame(.3)
	var clash := await frame(1.06)
	check(approach.get_data() != clash.get_data(), "approach and contact differ")
	sea.clock += 40.
	var paused := await frame(1.06)
	check(paused.get_data() == clash.get_data(), "paused clash")
	check(saved == game.s, "rendering preserves the match")
	var winning := await frame(4.65)
	j.militia = true
	var pivot := await frame(4.65)
	check(winning.get_data() == pivot.get_data(), "no jump on late call")
	var turned := await frame(5.85)
	check(turned.get_data() != winning.get_data(), "reinforcement and retreat")
	check(painter._fields[j.b].lead == -1., "defence wins")
	j.power = game.defence(j.b)
	await frame(5.88)
	check(painter._fields[j.b].lead == -1., "tie favours defender")
	j = encounter(3, Game.BEACON, -1)
	camera(6.)
	var crossing := await frame(1.08)
	game.freeze(3, Game.BEACON, 30)
	var ice := await frame(1.08)
	check(crossing.get_data() != ice.get_data(), "ice changes the coastal fight")
	sea.clock += 7.
	var still := await frame(1.08)
	check(ice.get_data() == still.get_data(), "paused ice")
	await check_scales()
	game = Game.new(51)
	game.s.t = 300
	sea.model = game
	j = encounter(3, Game.BEACON, -1)
	game.freeze(3, Game.BEACON, 30)
	backdrop = true
	painter._fields.clear()
	camera(5.)
	await frame(-.01)
	check(painter._fields.is_empty(), "convoy until the clash")
	await frame(.0)
	check(painter._fields.has(Game.BEACON), "battle starts at the clash")
	if not OS.has_environment("BATTLE_PREVIEW"):
		return
	await frame(1.08, "battle_ice")
	for spec in [[0, 3, 1], [1, 0, 0], [3, 20, -1], [13, 20, 1], [8, 13, 1], [4, 19, 1], [8, 3, 1]]:
		game = Game.new(51)
		game.s.t = 305
		sea.model = game
		j = encounter(spec[0], spec[1], spec[2])
		camera(6.)
		var name := "battle_%d_%d_" % [spec[0], spec[1]]
		for sec in [-.01, .0, .5, 1.08, 2.64, 3.35, 4.69, 5.85]:
			if sec > 2. and spec[2] >= 0 and spec[0] != 0:
				j.militia = true
			await frame(sec, name + str(roundi(100 * sec)))
		for scale in [.28, 1.6, 3.]:
			camera(scale)
			await frame(3.35, name + "scale" + str(roundi(10 * scale)))
