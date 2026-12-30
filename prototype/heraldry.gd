extends RefCounted
## Identity belongs to a seat, independent of its team and its chosen starting site.
## Flags on the wire contain only palette indices, never an encoded image file.
const WIDTH := 20
const HEIGHT := 12
const SIZE := WIDTH * HEIGHT
const COUNT := 16 # seat count and original swatches
const TOTAL := COUNT + 16 * 8
const FRAMES := 16
const FRAME := Vector2i(WIDTH + 2, HEIGHT + 6)
const HEM := Color("17212c")
const PAINTS := [
	Color("111216"), Color("ffffff"), Color("c6cad2"), Color("12264c"),
	Color("f7c638"), Color("ee8524"), Color("e92937"), Color("921d36"),
	Color("096144"), Color("12ad51"), Color("087f88"), Color("6ad6ac"),
	Color("2145a2"), Color("0788de"), Color("7acbee"), Color("8934a4")
]
const PALETTE := [
	Color("ffca56"), Color("80c7eb"), Color("f88879"), Color("86deb1"),
	Color("bb98ff"), Color("ff993d"), Color("50dfda"), Color("f482bd"),
	Color("cbe85e"), Color("738fff"), Color("e04e5f"), Color("3bc179"),
	Color("f7edcf"), Color("dd89ff"), Color("c6946b"), Color("a1b6ce")
]


# The original sixteen indices stay stable in saved profiles. Eight rows
# follow, with greys in the first column and fifteen evenly spaced hues.
static func tone(index: int, nation := true) -> Color:
	if index < COUNT:
		return PALETTE[index] if nation else PAINTS[index]
	var col := index % 16
	var row := (index - COUNT) / 16
	if col == 0:
		var grey := lerpf(.95, .38 if nation else .09, row / 7.)
		return Color(grey, grey, grey)
	var sat: float = [.21, .39, .59, .77, .90, .84, .80, .74][row]
	var value: float = [.99, .98, .98, .96, .88, .73, .56, .34][row]
	var tint := Color.from_hsv(float(col - 1) / 15., sat, value)
	# Country outlines and names must stay legible over dark terrain.
	return tint.lerp(Color.WHITE, clampf((.48 - tint.get_luminance()) * .78, 0., .35)) if nation else tint


static func valid_flag(bytes: Variant) -> bool:
	if not bytes is PackedByteArray:
		return false
	if bytes.is_empty():
		return true
	if bytes.size() != SIZE:
		return false
	for index in bytes:
		if index >= TOTAL:
			return false
	return true


static func decode(hex: String) -> PackedByteArray:
	if hex.length() != SIZE * 2:
		return PackedByteArray()
	if not hex.is_valid_hex_number(false) or hex[0] in ["+", "-"]:
		return PackedByteArray()
	var pixels := hex.hex_decode()
	return pixels if valid_flag(pixels) else PackedByteArray()


static func texture(bytes: PackedByteArray) -> ImageTexture:
	if bytes.is_empty() or not valid_flag(bytes):
		return null
	var image := Image.create(WIDTH, HEIGHT, false, Image.FORMAT_RGBA8)
	for index in SIZE:
		image.set_pixel(index % WIDTH, index / WIDTH, tone(bytes[index], false))
	return ImageTexture.create_from_image(image)


# The free end follows the wind. Even when the pole is on the right, the
# drawing stays readable from left to right, just as it was painted.
static func cloth(bytes: PackedByteArray, ink: Color, crest: Array, side: int) -> ImageTexture:
	var face := PackedColorArray()
	var custom := not bytes.is_empty() and valid_flag(bytes)
	for y in HEIGHT:
		for x in WIDTH:
			if custom:
				face.append(tone(bytes[y * WIDTH + x], false))
			elif x >= 5 and x < 15 and y >= 1 and y < 11 and crest[(y - 1) / 2] & (16 >> ((x - 5) / 2)):
				face.append(ink.darkened(.73))
			elif mini(x, WIDTH - x - 1) * 3 + absi(2 * y - HEIGHT + 1) <= 10:
				face.append(ink.darkened(.42))
			else:
				face.append(ink.lightened(.3) if y == 0 else ink)
	# One draw call per cloth, including the narrow outline needed against
	# grass and snow. No pixel or image work while the camera moves.
	var sheet := Image.create(FRAME.x * FRAMES, FRAME.y, false, Image.FORMAT_RGBA8)
	for step in FRAMES:
		for x in WIDTH:
			var span := float(x if side > 0 else WIDTH - 1 - x) / (WIDTH - 1)
			var phase := span * 6. - TAU * step / FRAMES
			var top := 3 + roundi(span * (1.7 * sin(phase) + .18))
			var col := step * FRAME.x + x + 1
			var light := .93 + .07 * cos(phase)
			sheet.set_pixel(col, top - 1, HEM)
			sheet.set_pixel(col, top + HEIGHT, HEM)
			for y in HEIGHT:
				var px: Color = face[y * WIDTH + x]
				sheet.set_pixel(col, top + y, Color(px.r * light, px.g * light, px.b * light))
			if x == 0 or x == WIDTH - 1:
				sheet.fill_rect(Rect2i(col + (-1 if x == 0 else 1), top, 1, HEIGHT), HEM)
	return ImageTexture.create_from_image(sheet)


static func preferences(options: Variant) -> Dictionary:
	var saved: Dictionary = options if options is Dictionary else {}
	var color = saved.get("color")
	var flag = saved.get("flag")
	return {
		"color": color if color is int and color >= 0 and color < TOTAL else -1,
		"flag": decode(flag) if flag is String else PackedByteArray()
	}


static func valid(colors: Variant, flags: Variant, seats: int) -> bool:
	if (
		not colors is PackedInt32Array or not flags is Array or seats < 0 or seats > COUNT
		or colors.size() != seats or flags.size() != seats
	):
		return false
	var seen := {}
	for i in seats:
		var index: int = colors[i]
		if index < 0 or index >= TOTAL or seen.has(index) or not valid_flag(flags[i]):
			return false
		seen[index] = true
	return true


static func available(colors: PackedInt32Array, seat: int, color: int) -> bool:
	if color == -1:
		return true
	if color < 0 or color >= TOTAL:
		return false
	var owner := colors.find(color)
	return owner == -1 or owner == seat


static func choose(colors: PackedInt32Array, seat: int, wanted := -1) -> int:
	if wanted >= 0 and available(colors, seat, wanted):
		return wanted
	if available(colors, seat, seat):
		return seat
	for color in COUNT:
		if available(colors, seat, color):
			return color
	return -1


# Swap out a bot's default colour when requested by a person. Keeping the
# full palette lets other game screens draw all 16 seats even in small games.
static func order(colors: PackedInt32Array) -> PackedInt32Array:
	var assigned := PackedInt32Array(range(TOTAL))
	for i in colors.size():
		var other := assigned.find(colors[i])
		assigned[other] = assigned[i]
		assigned[i] = colors[i]
	return assigned.slice(0, COUNT)


static func inks(colors: PackedInt32Array) -> Array:
	var values := []
	for index in order(colors):
		values.append(tone(index))
	return values


static func apply(g, colors: PackedInt32Array, flags: Array):
	g.s.colors = order(colors).slice(0, g.seats)
	g.s.flags = []
	for f in g.seats:
		g.s.flags.append(flags[f].duplicate() if f < flags.size() else PackedByteArray())


static func solo(g, options: Dictionary):
	var identity := preferences(options)
	apply(g, PackedInt32Array([maxi(0, identity.color)]), [identity.flag])
