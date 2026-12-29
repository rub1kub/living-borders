extends RefCounted

const DIR := "user://worlds/"
const W := 280
const H := 160
const MAX_BYTES := 64 * 1024


static func list_maps() -> Array:
	var maps := []
	var folder := _folder()
	if folder == null:
		return maps
	# IDs sort by save time, including saves within the same clock tick.
	var files := folder.get_files()
	files.reverse()
	for filename in files:
		if not filename.ends_with(".json"):
			continue
		var id := filename.get_basename()
		var world := load_map(id)
		if not world.is_empty():
			maps.append({"id": id, "name": world.name})
	return maps


static func save_map(title: String, tiles: PackedByteArray, seed_value: int) -> String:
	if tiles.size() != W * H:
		return ""
	# One ASCII digit per cell, in row-major order. Leave the editor buffer intact.
	var digits := tiles.duplicate()
	for i in digits.size():
		if digits[i] > 5:
			return ""
		digits[i] += 48
	var folder := _folder(true)
	if folder == null:
		return ""
	var id := "%016x%016x" % [int(Time.get_unix_time_from_system() * 1e6), Time.get_ticks_usec()]
	var filename := id + ".json"
	if folder.file_exists(filename) or folder.is_link(filename):
		return ""
	# JSON numbers cannot represent every 64-bit seed exactly.
	var payload := JSON.stringify(
		{
			"version": 1,
			"width": W,
			"height": H,
			"name": _clean_name(title),
			"seed": str(seed_value),
			"tiles": digits.get_string_from_ascii()
		}
	)
	var file := FileAccess.open(DIR + filename, FileAccess.WRITE)
	if file == null:
		return ""
	var written := file.store_string(payload)
	file.flush()
	var ok := written and file.get_error() == OK
	file.close()
	if not ok:
		folder.remove(filename)
		return ""
	return id


static func load_map(id: String) -> Dictionary:
	if id.length() != 32 or not id.is_valid_hex_number(false):
		return {}
	var folder := _folder()
	var filename := id + ".json"
	if folder == null or folder.is_link(filename) or not folder.file_exists(filename):
		return {}
	var file := FileAccess.open(DIR + filename, FileAccess.READ)
	if file == null or file.get_length() > MAX_BYTES:
		return {}
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK or not json.data is Dictionary:
		return {}
	var data: Dictionary = json.data
	for field in ["version", "width", "height"]:
		if typeof(data.get(field)) not in [TYPE_INT, TYPE_FLOAT]:
			return {}
	if data.version != 1 or data.width != W or data.height != H:
		return {}
	if not data.get("name") is String or not data.get("seed") is String or not data.get("tiles") is String:
		return {}
	var seed_text: String = data.seed
	if not seed_text.is_valid_int():
		return {}
	var magnitude := seed_text.trim_prefix("-")
	var limit := "9223372036854775808" if seed_text.begins_with("-") else "9223372036854775807"
	if magnitude.length() > 19 or (magnitude.length() == 19 and magnitude > limit):
		return {}
	if str(seed_text.to_int()) != seed_text:
		return {}
	var tiles: PackedByteArray = data.tiles.to_utf8_buffer()
	if tiles.size() != W * H:
		return {}
	for i in tiles.size():
		if tiles[i] < 48 or tiles[i] > 53:
			return {}
		tiles[i] -= 48
	return {"tiles": tiles, "seed": seed_text.to_int(), "name": _clean_name(data.name)}


static func _folder(create: bool = false) -> DirAccess:
	var root := DirAccess.open("user://")
	if root == null or root.is_link("worlds"):
		return null
	if not root.dir_exists("worlds"):
		if not create or root.make_dir("worlds") != OK:
			return null
	return DirAccess.open(DIR)


static func _clean_name(title: String) -> String:
	var result := ""
	for c in title.strip_edges():
		var code := c.unicode_at(0)
		if code < 32 or (code >= 127 and code <= 159) or c in '[]<>:"/\\|?*':
			continue
		if (code >= 0x2028 and code <= 0x202f) or (code >= 0x2066 and code <= 0x2069):
			continue
		result += c
		if result.length() == 32:
			break
	result = result.strip_edges()
	return result if not result.is_empty() else "Без названия"
