extends SceneTree
## godot --headless --path prototype --script ../tools/wild_check.gd
## Collect poses at fixed game times without loading a player profile.
const Game = preload("res://game.gd")
const Sea = preload("res://sea.gd")
var game = Game.new(0)
var size := Vector2(1440, 840)
var moving := -1
var selected := -1
var running := true
var options := {"day": true}
var tick := 0.
var checks := 0
var failures := 0


class Survey extends "res://wild.gd":
	var poses := []

	func _ground(_sea, _pt: Vector2, _w: float):
		pass

	func _blit(_sea, key: String, pos: Vector2, left: bool, tint = Color.WHITE):
		if tint.a > 0.:
			poses.append([key, pos, left])


class Surface:
	const BLOCK = Sea.BLOCK
	var app
	var day = preload("res://day.gd").new()
	var visible_world := Rect2(0, 0, 840, 480)
	var clock := 0.
	var detail := 3.

	func line(_a, _b, _color, _width = 1.):
		pass

	func draw_rect(_rect, _color):
		pass

	func draw_texture(_tex, _pos, _color):
		pass


func now():
	return tick


func check(ok: bool, name: String):
	checks += 1
	if not ok:
		if failures < 8:
			printerr("FAIL ", name)
		failures += 1


func clear(sea, p: Vector2i, extent: Vector2i, dry: bool) -> bool:
	if not sea.classic:
		return sea._clear_patch(p, extent, dry)
	for x in range(-extent.x, extent.x + 1):
		for y in range(-extent.y, extent.y + 1):
			if sea._water(p + Vector2i(x, y)) == dry:
				return false
	return true


func habitats(sea):
	var w = sea.wild
	for patch in w.meadows + w.hares:
		var p := Vector2i((patch[0] + patch[1]) * .5, patch[2])
		var extent := Vector2i(ceili(patch[1] - p.x), 0)
		extent += Vector2i(9, 5) if patch.size() == 4 else Vector2i(3, 4)
		check(clear(sea, p, extent, true), "dry trail %s" % p)
	for pond in w.ponds:
		var p := Vector2i(pond[0], pond[1])
		check(clear(sea, p, Vector2i(pond[2] + 6, 7), false), "duck family %s" % p)
	for q in w.ripples:
		check(clear(sea, Vector2i(q), Vector2i(13, 7), false), "splash %s" % q)
	print("Scale %d, deer %d, hares %d, ducks %d, shoals %d" % [
		sea.world_scale, w.meadows.size(), w.hares.size(), w.ponds.size(), w.ripples.size()
	])


func facing(prev: Array, pose: Array):
	if absf(pose[1].x - prev[1].x) > .01:
		check(pose[2] == (pose[1].x < prev[1].x), pose[0] + " facing")


func behavior(w):
	var surface := Surface.new()
	surface.app = self
	tick = 4.4
	w.paint(surface)
	var held: Array = w.poses.duplicate()
	check(held.any(func(p): return p[0] == "catch" and p[2]), "tern departs left with fish")
	tick = 30.4
	w.poses.clear()
	w.paint(surface)
	check(w.poses.any(func(p): return p[0] == "catch" and not p[2]), "tern returns from the left")
	tick = 4.4
	surface.clock = 70.
	w.poses.clear()
	w.paint(surface)
	check(w.poses == held, "pause ignores wall time")
	tick = 104.
	w.poses.clear()
	w.paint(surface)
	check(w.poses.any(func(p): return p[0] == "school"), "shoals remain at night")
	check(not w.poses.any(func(p): return p[0] in ["open", "fold", "catch", "glide"]), "night")
	options.day = false
	w.poses.clear()
	w.paint(surface)
	check(w.poses.any(func(p): return p[0] in ["open", "fold"]), "lighting disabled")
	surface.detail = .9
	w.poses.clear()
	w.paint(surface)
	check(not w.poses.any(func(p): return p[0] in ["clover", "open", "fold", "catch"]), "zoom")
	var prev := []
	for i in 1200:
		w.poses.clear()
		var t := i * .03
		w._pool(surface, Vector2.ZERO, 0, t, 1., 0.)
		# Keep the four fish and skip any passing tern, jump or catch.
		var moving_poses: Array = w.poses.slice(0, 4)
		w.poses.clear()
		w._flock(surface, w.ponds[0], t, 0.)
		w._bunnies(surface, w.hares[0], 0, t, 0., 0.)
		w._graze(surface, w.meadows[0], 0, t)
		moving_poses.append_array(w.poses)
		if prev:
			for k in moving_poses.size():
				facing(prev[k], moving_poses[k])
		prev = moving_poses


func _initialize():
	var sea := Sea.new()
	sea.wild = Survey.new()
	sea.setup(self)
	habitats(sea)
	behavior(sea.wild)
	var world = Game.World.new()
	var tiles = Game.World.make_tiles("random", 12071, 55)
	if world.configure("random", 12071, "", tiles, [], 9, 16):
		game = Game.new(0, world)
		sea.set_world(world)
		habitats(sea)
		check(sea.wild.hares.size() > 72 and sea.wild.ripples.size() > 72, "forest edges and shore")
	else:
		check(false, "540-town world")
	sea.free()
	print("Wildlife: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)
