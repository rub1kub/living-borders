extends SceneTree
## godot --headless --path prototype --script ../tools/places_check.gd

const L = preload("res://i18n/catalog.gd")
const Places = preload("res://i18n/places.gd")
var errors := 0


func check(ok: bool, message: String):
	if not ok:
		errors += 1
		printerr("FAIL places: ", message)


func font(file: Font, weight: int) -> FontVariation:
	var result := FontVariation.new()
	result.base_font = file
	result.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("weight"): weight}
	return result


func normalized(value: String) -> String:
	return value.to_lower().replace("ё", "е").replace(" ", "").replace("-", "").replace("’", "")


func verify(locale: String):
	check(L.select(locale) == locale, "unavailable locale " + locale)
	var seen := {}
	for key in L.base:
		if key.begins_with("places.") or key == "hud.beacon":
			seen[normalized(L.t(key))] = key
	check(seen.size() == 61, locale + " original names")
	var pattern := RegEx.new()
	pattern.compile("^[А-ЯЁ][А-Яа-яЁё -]+$" if locale == "ru" else "^[A-Z][a-zA-Z’ -]+$")
	var label := font(preload("res://fonts/GolosText.ttf"), 600)
	var heading := font(preload("res://fonts/Vollkorn.ttf"), 650)
	var raw = JSON.parse_string(FileAccess.get_file_as_string(Places.DIR + locale + ".json"))
	check(raw is Dictionary and raw.size() == 480, locale + " catalog size")
	if not raw is Dictionary:
		return
	for i in range(61, 541):
		var title := Places.title(i)
		var id := normalized(title)
		var context := "%s/%d %s" % [locale, i, title]
		check(title == raw.get(str(i)) and title == Places.title(i), context + " wrong translation")
		check(pattern.search(title) != null and title == title.strip_edges(), context + " invalid text")
		check(not seen.has(id), context + " duplicates " + str(seen.get(id)))
		seen[id] = i
		# Narrow villager label and settlement heading at 115% text size.
		check(label.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x <= 157, context + " label")
		check(
			heading.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 33).x <= 248, context + " heading"
		)
	check(seen.size() == 541, locale + " unique names")


func _init():
	var initial := Places.title(61)
	verify("ru")
	check(initial == Places.title(61), "initial locale")
	verify("en")
	var english := Places.title(61)
	L.current = "zz"
	check(Places.title(61) == english, "missing locale should use English")
	# Simulate partial translations in this test process only.
	Places._names["zz"] = {"62": "Test"}
	check(Places.title(62) == "Test" and Places.title(61) == english, "partial locale")
	Places._names["en"].erase("61")
	check(Places.title(61) == initial, "missing English name should use Russian")
	L.select("ru")
	check(Places.title(61) == initial and initial != english, "locale switch")
	check(Places.title(60).is_empty() and Places.title(541).is_empty(), "ID boundaries")
	if not errors:
		print("PASS places: 480 new pairs, 541 unique names per locale, widths and fallback")
	quit(1 if errors else 0)
