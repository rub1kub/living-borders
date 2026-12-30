extends SceneTree
## godot --headless --path prototype --script ../tools/language_check.gd

var errors := 0
var formats := RegEx.new()
var cyrillic := RegEx.new()


func fail(message: String):
	errors += 1
	printerr("FAIL i18n: ", message)


func catalog(locale: String) -> Dictionary:
	var merged = read_json(locale)
	for filename in DirAccess.get_files_at("res://i18n/"):
		if filename.ends_with("." + locale + ".json"):
			var module := read_json(filename.get_basename())
			for k in module:
				if merged.has(k):
					fail("%s: duplicate key %s" % [filename, k])
			merged.merge(module)
	return merged


func read_json(locale: String) -> Dictionary:
	var path := "res://i18n/%s.json" % locale
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		fail("%s: %s" % [path, error_string(FileAccess.get_open_error())])
		return {}
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		fail("%s:%d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return {}
	if not json.data is Dictionary or json.data.is_empty():
		fail(path + ": expected a nonempty JSON object")
		return {}
	return json.data


func placeholders(value: String) -> Array:
	var ordered := []
	var named := []
	for token in formats.search_all(value):
		var text := token.get_string()
		if text.begins_with("{"):
			named.append(text)
		else:
			ordered.append(text)
	named.sort()
	return ordered + named


func _init():
	var ru := catalog("ru")
	if errors:
		quit(2)
		return
	# Consume escaped percent pairs before matching positional format specifiers.
	formats.compile(r"%%|%[-+0#]*(?:[0-9]+|\*)?(?:\.(?:[0-9]+|\*))?[diuoxXfFeEgGcsv]|\{[A-Za-z0-9_]+\}")
	cyrillic.compile(r"\p{Cyrillic}")
	var locales: Array[String] = ["en"]
	for filename in DirAccess.get_files_at("res://i18n/"):
		var locale := filename.get_basename()
		if filename.get_extension() != "json":
			continue
		if locale.contains("."):
			if not FileAccess.file_exists("res://i18n/" + locale.get_extension() + ".json"):
				fail("No base catalog for " + filename)
			continue
		if locale not in ["ru", "en"]:
			locales.append(locale)
	for locale in locales:
		compare(ru, locale, catalog(locale))
	if not errors:
		print("PASS i18n: %d matching keys in %d languages" % [ru.size(), 1 + locales.size()])
	quit(1 if errors else 0)


func compare(ru: Dictionary, locale: String, translated: Dictionary):
	for key in translated:
		if not ru.has(key):
			fail("%s: unknown key %s" % [locale, key])
	for key in ru:
		var label = "%s/%s" % [locale, key]
		if not translated.has(key):
			fail(label + ": missing key")
			continue
		if not ru[key] is String or not translated[key] is String:
			fail(label + ": expected strings in both catalogs")
			continue
		if ru[key].strip_edges().is_empty() or translated[key].strip_edges().is_empty():
			fail(label + ": empty translation")
		if locale == "en" and cyrillic.search(translated[key]):
			fail(label + ": Cyrillic in English translation")
		var expected := placeholders(ru[key])
		var actual := placeholders(translated[key])
		if expected != actual:
			fail("%s: placeholders ru=%s translation=%s" % [label, expected, actual])
