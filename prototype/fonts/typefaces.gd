extends RefCounted
## PT Sans and PT Serif share Cyrillic proportions. Inter supplies the few
## navigation symbols absent from the text fonts on every target platform.
const SYMBOLS = preload("res://fonts/Inter.ttf")
const SANS = preload("res://fonts/PTSans-Regular.ttf")
const SANS_BOLD = preload("res://fonts/PTSans-Bold.ttf")
const SERIF = preload("res://fonts/PTSerif-Regular.ttf")

static var body := _face(SANS, SYMBOLS)
static var bold := _face(SANS_BOLD, SYMBOLS)
static var serif := _face(SERIF, body)
static var head := _face(SERIF, bold, .32)


static func _face(file: FontFile, fallback: Font, embolden := 0.) -> FontVariation:
	var ts := TextServerManager.get_primary_interface()
	var face := FontVariation.new()
	face.base_font = file
	face.variation_embolden = embolden
	# Changing the clock or a resource count must not shift adjacent digits.
	face.opentype_features = {ts.name_to_tag("tnum"): 1}
	face.fallbacks = [fallback]
	return face
