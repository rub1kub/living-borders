extends SceneTree
## godot --headless --path prototype --script ../tools/pixel_land_check.gd
## Omit --headless for pixel comparisons. Optional -- --capture=prefix writes
## full frames under TEMP. --budget includes 64 timed frames after warmup.
## Uses a local match, no main scene or player profile.
const Game = preload("res://game.gd")
const Sea = preload("res://sea.gd")
const GROVE := Vector2(4290, 735)
const RIDGE := Vector2(4380, 555)
const LEVELS := {"near": 4.12, "normal": 1.18, "far": .36}
var game := Game.new(7177)
var sea := Sea.new()
var size := Vector2(1152, 672)
var options := {"day": true, "weather": false, "soft": 65, "life": true, "floaters": false}
var layers = preload("res://ui/layers.gd").new()
var moving := -1
var selected := -1
var running := true
var me := 0
var page := "watch"
var claim_preview := PackedInt32Array()
var hidden_hud := true
var builder := {"picked": -1}
var icons := {"guard": preload("res://art/icons/guard.png")}
var tick := 42.
var stage := SubViewport.new()
var capture := ""
var failures := 0


func _initialize():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			capture = arg.trim_prefix("--capture=").get_file().validate_filename()
	run.call_deferred()


func check(ok: bool, label: String):
	if not ok:
		printerr("FAIL ", label)
		failures += 1


func now():
	return tick


func pose(center: Vector2, detail: float, time := 42.):
	sea.zoom = detail * sea.world_scale
	sea.focus = center
	tick = time
	sea.clock = time
	sea.change()
	sea.queue_redraw()


func snap(key: String, center: Vector2, detail: float, time := 42.):
	pose(center, detail, time)
	await process_frame
	await RenderingServer.frame_post_draw
	var img := stage.get_texture().get_image()
	check(img.get_size() == stage.size and img.get_used_rect().size == stage.size, key)
	if capture:
		var folder := OS.get_environment("TEMP")
		check(folder.is_absolute_path() and img.save_png(folder.path_join(capture + "_" + key + ".png")) == OK, key)


func view_checks():
	for level in LEVELS:
		pose(GROVE, LEVELS[level])
		sea.forest.begin(sea)
		check(sea.overview == (level == "far"), level + " camera")
		if sea.overview:
			check(sea.forest._air == Vector4.ZERO, "no wind pass on overview")
			continue
		check(sea.forest._air.w >= 1., "forest depth enabled")
		check(sea.forest._window.size.x < 2048, "bounded depth window")
		var saved: Vector4 = sea.forest._air
		if level == "near":
			check(saved.x != 0., "wind in treetops")
		pose(RIDGE, LEVELS[level])
		sea.forest.begin(sea)
		check(saved == sea.forest._air, "camera does not restart gust")
		options.life = false
		sea.forest.begin(sea)
		check(sea.forest._air.x == 0., "life disabled")
		options.life = true


func pan(probe: Sprite2D, frame: PackedByteArray, level: String):
	probe.position.x += 1.
	await RenderingServer.frame_post_draw
	var shifted := stage.get_texture().get_image().get_data()
	probe.position.x -= 1.
	var jumps := 0
	for y in stage.size.y:
		for x in stage.size.x - 1:
			var i := (y * stage.size.x + x) * 4 + 1
			jumps += int(absi(frame[i] - shifted[i + 4]) >= 32)
	print(level, " pan jumps >= 32: ", jumps)
	check(jumps < stage.size.y, level + " world-space alignment")


# Render the same frontier material without animals, units or a sky overlay.
# Sample adjacent 60 Hz frames at several phases of a gust. Count high-contrast
# one-frame jumps separately from the total extent of intended motion.
func movement(level: String, season := Vector4(1, 0, 0, 0)):
	pose(GROVE, LEVELS[level])
	sea.frontier.set_seasons(season)
	var probe := Sprite2D.new()
	probe.texture = sea.terrain
	probe.material = sea.frontier.material
	probe.texture_filter = sea.frontier.texture_filter
	probe.centered = false
	probe.offset = -Vector2(150, 150)
	probe.position = (Vector2(stage.size) * .5 - sea.focus * sea.factor).round()
	probe.scale = Vector2.ONE * sea.factor
	stage.add_child(probe)
	var peak := 0
	var peak_rgb := 0
	var jumps := 0
	var changed := 0
	var initial := PackedByteArray()
	var motion := 0
	for k in 12:
		tick = 42. + k * .41
		sea.forest.begin(sea)
		await RenderingServer.frame_post_draw
		var a := stage.get_texture().get_image().get_data()
		if k == 0:
			initial = a
			await RenderingServer.frame_post_draw
			check(a == stage.get_texture().get_image().get_data(), level + " pause")
			if season.x == 1.:
				await pan(probe, a, level)
		tick += 1. / 60.
		sea.forest.begin(sea)
		await RenderingServer.frame_post_draw
		var b := stage.get_texture().get_image().get_data()
		for i in range(1, a.size(), 4):
			var change := absi(a[i] - b[i])
			peak = maxi(peak, change)
			var red := absi(a[i - 1] - b[i - 1])
			var blue := absi(a[i + 1] - b[i + 1])
			peak_rgb = maxi(peak_rgb, maxi(change, maxi(red, blue)))
			jumps += int(change >= 32)
			changed += int(change > 0)
			motion += int(absi(a[i] - initial[i]) > 8)
	print("%s %s peak G %d, RGB %d, G jumps >= 32: %d, changed %d, motion %d" % [
		level, season, peak, peak_rgb, jumps, changed, motion
	])
	check(jumps == 0 and peak_rgb < 40, level + " edge continuity")
	if level == "near":
		check(motion > 100, "treetops move")
	if level == "far":
		check(motion == 0 and changed == 0, "stable overview")
	probe.free()


# Count isolated dots brighter or darker than all four of their neighbours
# in the unscaled canopy. Omit roots, peaks, animals and non-forest pixels.
func clusters():
	pose(GROVE, LEVELS.near)
	options.life = false
	sea.forest.begin(sea)
	sea.frontier.set_seasons(Vector4(1, 0, 0, 0))
	var probe := Sprite2D.new()
	var corner: Vector2i = Vector2i(GROVE) - stage.size / 2 + sea.forest.MARGIN
	probe.texture = sea.terrain
	probe.material = sea.frontier.material
	probe.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	probe.centered = false
	probe.position = -Vector2(corner)
	stage.add_child(probe)
	await RenderingServer.frame_post_draw
	var data := stage.get_texture().get_image().get_data()
	var depth: Image = sea.forest._depth.get_image()
	var dots := 0
	var leaves := 0
	var stride := 4 * stage.size.x
	for y in range(1, stage.size.y - 1):
		for x in range(1, stage.size.x - 1):
			var p: Vector2i = corner + Vector2i(x, y) - sea.forest._window.position
			var code := depth.get_pixelv(p).r8
			if code >= 224 or (code & 31) < 4:
				continue
			leaves += 1
			var i := y * stride + x * 4 + 1
			var lo := mini(mini(data[i - 4], data[i + 4]), mini(data[i - stride], data[i + stride]))
			var hi := maxi(maxi(data[i - 4], data[i + 4]), maxi(data[i - stride], data[i + stride]))
			dots += int(data[i] < lo - 32 or data[i] > hi + 32)
	print("Isolated green extrema %d / %d branch pixels" % [dots, leaves])
	check(leaves > 500, "forest sample")
	check(dots * 25 < leaves, "fewer than 4% isolated high-contrast dots")
	options.life = true
	probe.free()


func budget():
	var viewport := stage.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	var gpu := PackedFloat32Array()
	var cpu := PackedFloat32Array()
	for i in 80:
		pose(GROVE, LEVELS.near, 42. + i / 60.)
		await RenderingServer.frame_post_draw
		if i >= 16:
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
			cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(viewport))
	RenderingServer.viewport_set_measure_render_time(viewport, false)
	gpu.sort()
	cpu.sort()
	print("Full viewport median ms, GPU %.3f CPU %.3f" % [gpu[32], cpu[32]])


func run():
	var render := DisplayServer.get_name() != "headless"
	var canvas := Control.new()
	stage.size = Vector2i(size)
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	if render:
		root.add_child(stage)
	canvas.size = size
	stage.add_child(canvas)
	canvas.add_child(sea)
	for n in 42:
		game.tick([])
	sea.setup(self)
	sea.sync_identity(game)
	var soft := preload("res://soft_light.gd").new()
	canvas.add_child(soft)
	soft.set_softness(options.soft)
	if render:
		await snap("bay", game.positions[game.map_data.capitals[0]], 4.2)
	var world = Game.World.new()
	var tiles = Game.World.make_tiles("random", 12071, 55)
	if not world.configure("random", 12071, "", tiles, [], 9, 16):
		printerr("FAIL large world")
		stage.free()
		quit(1)
		return
	game = Game.new(7177, world)
	for n in 42:
		game.tick([])
	sea.set_world(world)
	sea.sync_identity(game)
	view_checks()
	if render:
		var views = {"town": world.sites[world.capitals[9]], "ridge": RIDGE, "grove": GROVE}
		for name in views:
			for level in LEVELS:
				await snap(name + "_" + level, views[name], LEVELS[level])
		if "--budget" in OS.get_cmdline_user_args():
			await budget()
		canvas.hide()
		options.day = false
		stage.size = Vector2i(320, 176)
		await clusters()
		for level in LEVELS:
			await movement(level)
		for season in [Vector4(0, 1, 0, 0), Vector4(0, 0, 1, 0), Vector4(0, 0, 0, 1)]:
			await movement("near", season)
	stage.free()
	await process_frame
	print("Pixel landscape failures %d, renderer %s" % [failures, DisplayServer.get_name()])
	quit(int(failures > 0))
