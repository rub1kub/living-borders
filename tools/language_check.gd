extends SceneTree
## godot --headless --path prototype --script ../tools/language_check.gd

var errors := 0
var formats := RegEx.new()
var cyrillic := RegEx.new()


func fail(message: String):
	errors += 1
	printerr("FAIL i18n: ", message)


func catalog(locale: String) -> Dictionary:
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
	var en := catalog("en")
	if errors:
		quit(2)
		return
	# Consume escaped percent pairs before matching positional format specifiers.
	formats.compile(r"%%|%[-+0#]*(?:[0-9]+|\*)?(?:\.(?:[0-9]+|\*))?[diuoxXfFeEgGcsv]|\{[A-Za-z0-9_]+\}")
	cyrillic.compile(r"\p{Cyrillic}")
	for key in en:
		if not ru.has(key):
			fail("ru missing key: " + key)
	for key in ru:
		if not en.has(key):
			fail("en missing key: " + key)
			continue
		if not ru[key] is String or not en[key] is String:
			fail(key + ": expected strings in both catalogs")
			continue
		if ru[key].strip_edges().is_empty() or en[key].strip_edges().is_empty():
			fail(key + ": empty translation")
		if cyrillic.search(en[key]):
			fail(key + ": Cyrillic in English translation")
		var expected := placeholders(ru[key])
		var actual := placeholders(en[key])
		if expected != actual:
			fail("%s: placeholders ru=%s en=%s" % [key, expected, actual])
	if not errors:
		print("PASS i18n: %d matching keys" % ru.size())
	quit(1 if errors else 0)
