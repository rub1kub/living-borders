extends SceneTree
## godot --headless --path prototype --script ../tools/surf_check.gd
## Omit --headless to also check actual rendered pixels in an isolated viewport.
const Game = preload("res://game.gd")
const Sea = preload("res://sea.gd")
const Surf = preload("res://surf.gd")
const SIZE := Vector2i(320, 192)
var game := Game.new(0)
var size := Vector2(1152, 672)
var moving := -1
var selected := -1
var options := {"life": true, "day": true, "soft": 65, "weather": true}
var sea := Sea.new()
var failures := 0


func _initialize():
	run.call_deferred()


func check(ok: bool, label: String):
	if not ok:
		printerr("FAIL ", label)
		failures += 1


func distances():
	var island := Image.create(5, 5, false, Image.FORMAT_R8)
	island.set_pixel(2, 2, Color.WHITE)
	for step in [3, 9, 18, 27]:
		var field := Surf._depth(island, step)
		var stride := field.get_width()
		var mid := (stride + 1) * (Surf.PAD + 2)
		var data := field.get_data()
		check(data[mid] == 0, "island")
		for i in [1, -1, stride, -stride]:
			check(data[mid + i] == step * 4, "coast on both axes")
			check(data[mid + 2 * i] == step * 8, "deepening sea")
		check(data[mid - stride - 1] == roundi(step * 4 * sqrt(2.)), "diagonal distance")
		check(data[mid + 3] == mini(255, step * 12), "outside map / saturation")


func camera(center: Vector2):
	sea.zoom = sea.world_scale * 3.
	sea.focus = center
	sea.change()
	var surf := sea.surf
	var start := Time.get_ticks_usec()
	surf.setup(sea)
	var prepared := Time.get_ticks_usec() - start
	surf.sync(sea, Vector2.ZERO)
	var first := sea.wave.duplicate(true)
	check(surf.visible and not first.is_empty(), "waves and sky reflections")
	for point in first:
		check(sea._water(Vector2i(point[0])), "star on water")
	var original := sea.visible_world
	sea.visible_world.position += Vector2(550, 0)
	surf.sync(sea, Vector2.ZERO)
	sea.visible_world = original
	surf.sync(sea, Vector2.ZERO)
	check(first == sea.wave, "deterministic return after pan")
	options.day = false
	surf.sync(sea, Vector2.ZERO)
	check(surf.visible and sea.wave.is_empty(), "surf with day cycle disabled")
	options.day = true
	sea.overview = true
	surf.sync(sea, Vector2.ZERO)
	check(not surf.visible and sea.wave.is_empty(), "overview hides water detail")
	sea.overview = false
	start = Time.get_ticks_usec()
	for n in 300:
		sea.clock = 42. + n / 60.
		surf.sync(sea, Vector2.ZERO)
	print("x%d setup %.2f ms, sync %.2f us/frame, %d reflection anchors" % [
		sea.world_scale, prepared / 1000., (Time.get_ticks_usec() - start) / 300., first.size()
	])
	options.life = false
	surf.sync(sea, Vector2.ZERO)
	check(not surf.visible and sea.wave.is_empty(), "life disabled")
	options.life = true


func frame(view: SubViewport, corner: Vector2i, t: float) -> Image:
	sea.clock = t
	sea.surf.sync(sea, -Vector2(corner))
	await RenderingServer.frame_post_draw
	return view.get_texture().get_image()


func alpha_sum(img: Image) -> int:
	var data := img.get_data()
	var total := 0
	for i in range(3, data.size(), 4):
		total += data[i]
	return total


func pixels(center: Vector2i):
	var view := SubViewport.new()
	view.transparent_bg = true
	view.size = SIZE
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	sea.surf.reparent(view, false)
	sea.factor = 1.
	var corner := center - SIZE / 2
	var a := await frame(view, corner, 42.)
	var held := await frame(view, corner, 42.)
	check(a.get_data() == held.get_data(), "no movement during pause")
	var shifted := await frame(view, corner + Vector2i.RIGHT * 12, 42.)
	var crop := Rect2i(Vector2i.ZERO, SIZE - Vector2i(12, 0))
	check(a.get_region(Rect2i(12, 0, crop.size.x, crop.size.y)).get_data() ==
		shifted.get_region(crop).get_data(), "wave pattern follows the coast during pan")
	var b := await frame(view, corner, 42. + 1. / 60.)
	var c := await frame(view, corner, 42.65)
	var dry := 0
	var leaks := 0
	var motion := 0
	var peak := 0
	for y in SIZE.y:
		for x in SIZE.x:
			var p := Vector2i(x, y)
			var av := a.get_pixelv(p).a8
			var bv := b.get_pixelv(p).a8
			var cv := c.get_pixelv(p).a8
			if not sea._water(corner + p):
				dry += 1
				leaks += int(av + bv + cv > 0)
			peak = maxi(peak, absi(av - bv))
			motion += int(absi(av - cv) >= 5)
	print("x%d land %d, leaks %d, moving water %d, peak alpha change %d/255 per frame" % [
		sea.world_scale, dry, leaks, motion, peak
	])
	check(dry > 100 and leaks == 0, "zero surf on land")
	check(motion > 100 and peak < 42, "visible motion without flashes")
	options.soft = 100
	check(alpha_sum(await frame(view, corner, 42.)) < alpha_sum(a), "softness reduces intensity")
	options.soft = 65
	sea.detail = .71
	var faint := alpha_sum(await frame(view, corner, 42.))
	check(faint > 0 and faint < alpha_sum(a) / 2, "gradual fade")
	options.life = false
	check(alpha_sum(await frame(view, corner, 42.)) == 0, "no residual animation")
	options.life = true
	if sea.classic:
		await exposure(view)
	sea.surf.reparent(sea, false)
	view.queue_free()


# Two parallel beaches of the same island. Even with the same water colour,
# depth profile and weather the upwind shore must receive more breakers.
func exposure(view: SubViewport):
	var surf := sea.surf
	var coast := Image.create(108, 64, false, Image.FORMAT_R8)
	coast.fill_rect(Rect2i(43, 0, 22, 64), Color.WHITE)
	var ocean := Image.create(324, 192, false, Image.FORMAT_RGB8)
	ocean.fill(Color("1b485b"))
	surf.texture = ImageTexture.create_from_image(ocean)
	surf._paint.set_shader_parameter("land", ImageTexture.create_from_image(coast))
	surf._paint.set_shader_parameter("land_step", 3.)
	surf._paint.set_shader_parameter("depth_map", ImageTexture.create_from_image(Surf._depth(coast, 3)))
	sea.detail = 3.
	var wind := sea.Wind.direction(sea.map_data.seed)
	var west := 0
	var east := 0
	for n in 14:
		var img := await frame(view, Vector2i(-150, -150), 5. + n * .72)
		for y in range(24, 168):
			for x in range(2, 13):
				west += int(img.get_pixel(129 - x, y).a8 > 96)
				east += int(img.get_pixel(195 + x, y).a8 > 96)
	print("Foam west/east ", west, " / ", east, " wind ", wind)
	check(west > east * 2 if wind > 0. else east > west * 2, "Windward shore breaks more than the lee")


func run():
	distances()
	sea.setup(self)
	var render := DisplayServer.get_name() != "headless"
	camera(Vector2(406, 219))
	if render:
		await pixels(Vector2i(406, 219))
	var world = Game.World.new()
	var tiles = Game.World.make_tiles("random", 12071, 55)
	if world.configure("random", 12071, "", tiles, [], 9, 16):
		sea.set_world(world)
		camera(Vector2(4452, 711))
		if render:
			await pixels(Vector2i(4452, 711))
	else:
		check(false, "large world")
	sea.free()
	await process_frame
	print("Surf failures %d, pixel checks %s" % [failures, render])
	quit(int(failures > 0))
