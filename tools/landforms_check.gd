extends SceneTree
## godot --headless --path prototype --script ../tools/landforms_check.gd -- --silent
## Optional --shots writes a temporary sheet of the actual atlas thumbnails.
const Atlas = preload("res://ui/atlas.gd")
const World = preload("res://maps/world.gd")
const Rules = preload("res://match_rules.gd")
const Placement = preload("res://placement.gd")
const Game = preload("res://game.gd")
var checks := 0
var failed := 0


func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failed += 1
		printerr("FAIL landforms ", label)
	return ok


func _init():
	var masks := {}
	var sheet := Image.create(840, 160 * World.LANDFORMS.size(), false, Image.FORMAT_RGB8)
	for n in World.LANDFORMS.size():
		var key: String = World.LANDFORMS[n]
		var column := 0
		for value in [12071, 0, 999999999]:
			var tiles := World.make_tiles(key, value, 55)
			var land := tiles.size() - tiles.count(0)
			var outline := tiles.duplicate()
			for i in outline.size():
				outline[i] = int(outline[i] != 0)
			check(not masks.has(hash(outline)), key + " distinct coastline")
			masks[hash(outline)] = true
			check(tiles == World.make_tiles(key, value, 55), key + " repeatable terrain")
			check(land > 7000 and land < 39000, key + " usable land")
			sheet.blit_rect(Atlas.terrain_image(tiles), Rect2i(0, 0, 280, 160), Vector2i(280 * column, n * 160))
			column += 1
			if value != 12071:
				continue
			for scale in Rules.SCALES:
				var gmap = World.new()
				var total := Rules.capacity(scale)
				var id := "%s x%d" % [key, scale]
				if not check(gmap.configure(key, value, "", tiles, [], scale, total), id + " full roster"):
					continue
				var remote := World.new()
				check(remote.load_wire(gmap.to_wire()) and remote.kind == key
					and remote.tiles == tiles and remote.sites == gmap.sites and remote.capitals == gmap.capitals,
					id + " host and guest share the same terrain")
				var g = Game.new(9, gmap)
				var choice = Placement.new()
				choice.begin({"game": g, "net": {"mode": 0, "SOLO": 0}})
				check(choice.finish(g) and g.s.plots.size() == total, id + " automatic capitals")
				for f in total:
					check(g.s.land[g.frontier.grid.index_of(g.positions[g.capital(f)])] == f + 1, id + " own land")
		print("Checked ", key)
	if "--shots" in OS.get_cmdline_user_args():
		var out := OS.get_environment("TEMP").path_join("Godot_Isles")
		DirAccess.make_dir_recursive_absolute(out)
		check(sheet.save_png(out.path_join("landforms.png")) == OK, "saved preview")
	print("Landforms: %d checks, %d failed" % [checks, failed])
	quit(int(failed > 0))
