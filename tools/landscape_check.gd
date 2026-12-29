extends SceneTree
## godot --headless --path prototype --script ../tools/landscape_check.gd [-- 9]
## Use separate processes for exact peak deltas. Without --headless this also
## checks that an already baked image can be uploaded and reused by paint().
const World = preload("res://maps/world.gd")
const Rules = preload("res://match_rules.gd")
const Landscape = preload("res://maps/landscape.gd")
const SEED := 1229
const MIB := 1048576.


func _initialize():
	var args := OS.get_cmdline_user_args()
	var sizes := [int(args[0])] if args else Rules.SCALES
	for size in sizes:
		if size not in Rules.SCALES or not check(size):
			printerr("FAIL terrain scale ", size)
			quit(1)
			return
	quit()


func check(size: int) -> bool:
	var world := World.new()
	var tiles := World.make_tiles("random", SEED, 56)
	if not world.configure("random", SEED, "", tiles, [], size, Rules.capacity(size)):
		return false
	if world.sites.size() != Rules.towns(size) + 1:
		return false
	var thread := Thread.new()
	var job := Landscape.bake.bind(tiles, world.sites, SEED, size, world.edges)
	var before := OS.get_static_memory_usage()
	var start := Time.get_ticks_usec()
	if thread.start(job) != OK:
		return false
	var img: Image = thread.wait_to_finish()
	var elapsed := (Time.get_ticks_usec() - start) / 1000.
	var peak := (OS.get_static_memory_peak_usage() - before) / MIB
	var target := Vector2i(840, 480) * size + Vector2i(300, 300)
	if not img or img.get_size() != target or img.get_format() != Image.FORMAT_RGB8:
		return false
	if img.get_data_size() != target.x * target.y * 3:
		return false
	for n in world.edges.size():
		var edge = world.edges[n]
		var a: Vector2 = world.sites[edge[0]]
		var b: Vector2 = world.sites[edge[1]]
		if (
			Landscape.path_point(a, b, n, 0., size).distance_to(a) > 1.5
			or Landscape.path_point(a, b, n, 1., size).distance_to(b) > 1.5
		):
			return false
	var out := (
		"scale %d, %d towns, %d routes, %s: bake %.1f ms, RGB %.2f MiB, peak delta %.2f MiB"
		% [size, world.sites.size() - 1, world.edges.size(), target, elapsed, img.get_data_size() / MIB, peak]
	)
	if DisplayServer.get_name() != "headless":
		start = Time.get_ticks_usec()
		var tex := Landscape.paint(tiles, world.sites, SEED, size, world.edges, img)
		if (
			tex.get_size() != Vector2(target)
			or Landscape.paint(tiles, world.sites, SEED, size, world.edges) != tex
		):
			return false
		out += ", upload call %.1f ms" % ((Time.get_ticks_usec() - start) / 1000.)
	print("PASS ", out)
	return true
