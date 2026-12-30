extends RefCounted
## Local only. Network snapshots carry message keys and site IDs.
const DIR = "res://i18n/"
const BASE = "ru"
static var current = ""
static var enabled: Array[String] = []
static var base: Dictionary = {}
static var active: Dictionary = {}
static var modules: Array[String] = []


static func _read(code: String) -> Dictionary:
	var data := _read_file(code + ".json")
	for filename in modules:
		if filename.ends_with("." + code + ".json"):
			data.merge(_read_file(filename))
	return data


static func _read_file(filename: String) -> Dictionary:
	var data = JSON.parse_string(FileAccess.get_file_as_string(DIR + filename))
	if not data is Dictionary:
		push_error("Invalid translation file " + filename)
		return {}
	return data


static func select(code: String) -> String:
	if enabled.is_empty():
		enabled.append(BASE)
		for filename in DirAccess.get_files_at(DIR):
			if filename.get_extension() != "json":
				continue
			if filename.get_basename().contains("."):
				modules.append(filename)
			elif filename.get_basename() != BASE:
				enabled.append(filename.get_basename())
		base = _read(BASE)
	if code not in enabled:
		code = BASE
	if current != code:
		active = base if code == BASE else _read(code)
		current = code
		TranslationServer.set_locale(code)
	return current


static func next_code() -> String:
	return enabled[(enabled.find(current) + 1) % enabled.size()]


static func t(key: String) -> String:
	if current.is_empty():
		select(BASE)
	return active.get(key, base.get(key, key))
