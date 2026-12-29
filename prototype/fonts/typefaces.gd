extends RefCounted
## Shared font instances for the game and the text layout tests.
const SANS = preload("res://fonts/Inter.ttf")
const SERIF = preload("res://fonts/SourceSerif4.ttf")

static var body := _face(SANS, 450, 16)
static var bold := _face(SANS, 610, 27)
static var serif := _face(SERIF, 470, 16, body)
static var head := _face(SERIF, 620, 26, bold)


static func _face(file: FontFile, weight: int, optical_size: int, fallback: Font = null) -> FontVariation:
	var ts := TextServerManager.get_primary_interface()
	var face := FontVariation.new()
	face.base_font = file
	face.variation_opentype = {ts.name_to_tag("wght"): weight, ts.name_to_tag("opsz"): optical_size}
	# Changing the clock or a resource count must not shift adjacent digits.
	face.opentype_features = {ts.name_to_tag("tnum"): 1}
	if fallback != null:
		face.fallbacks = [fallback]
	return face
