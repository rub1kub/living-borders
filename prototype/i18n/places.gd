extends RefCounted
## Site IDs are shared by all players. Only the displayed name is local.
## Add translations to i18n/places/<locale>.json, keyed by the same site IDs.
const L = preload("res://i18n/catalog.gd")
const FIRST = 61
const LAST = 540
const DIR = "res://i18n/places/"
static var _names: Dictionary = {}


static func _lookup(code: String, key: String) -> String:
	if not _names.has(code):
		var path := DIR + code + ".json"
		var data = (
			JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else {}
		)
		_names[code] = data if data is Dictionary else {}
	var value = _names[code].get(key, "")
	return value if value is String else ""


static func title(i: int) -> String:
	if i < FIRST or i > LAST:
		return ""
	var code: String = L.current if not L.current.is_empty() else L.BASE
	var key := str(i)
	var name := _lookup(code, key)
	if name.is_empty() and code != "en":
		name = _lookup("en", key)
	if name.is_empty() and code != L.BASE:
		name = _lookup(L.BASE, key)
	return name
