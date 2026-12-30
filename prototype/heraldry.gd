extends RefCounted
## Identity belongs to a seat, independent of its team and its chosen starting site.
## Flags on the wire contain only palette indices, never an encoded image file.
const WIDTH := 20
const HEIGHT := 12
const SIZE := WIDTH * HEIGHT
const COUNT := 16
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


static func valid_flag(bytes: Variant) -> bool:
	if not bytes is PackedByteArray:
		return false
	if bytes.is_empty():
		return true
	if bytes.size() != SIZE:
		return false
	for index in bytes:
		if index >= COUNT:
			return false
	return true


static func decode(hex: String) -> PackedByteArray:
	if hex.length() != SIZE * 2:
		return PackedByteArray()
	for i in range(0, hex.length(), 2):
		if hex[i] != "0" or hex[i + 1] not in "0123456789abcdefABCDEF":
			return PackedByteArray()
	return hex.hex_decode()


static func texture(bytes: PackedByteArray) -> ImageTexture:
	if bytes.is_empty() or not valid_flag(bytes):
		return null
	var image := Image.create(WIDTH, HEIGHT, false, Image.FORMAT_RGBA8)
	for index in SIZE:
		image.set_pixel(index % WIDTH, index / WIDTH, PAINTS[bytes[index]])
	return ImageTexture.create_from_image(image)


# The free end follows the wind. Even when the pole is on the right, the
# drawing stays readable from left to right, just as it was painted.
static func cloth(bytes: PackedByteArray, ink: Color, crest: Array, side: int) -> ImageTexture:
	var face := PackedColorArray()
	var custom := not bytes.is_empty() and valid_flag(bytes)
	for y in HEIGHT:
		for x in WIDTH:
			if custom:
				face.append(PAINTS[bytes[y * WIDTH + x]])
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
		"color": color if color is int and color >= 0 and color < COUNT else -1,
		"flag": decode(flag) if flag is String else PackedByteArray()
	}


static func valid(colors: Variant, flags: Variant, seats: int) -> bool:
	if (
		not colors is PackedInt32Array or not flags is Array or seats < 0 or seats > COUNT
		or colors.size() != seats or flags.size() != seats
	):
		return false
	var seen := 0
	for i in seats:
		var index: int = colors[i]
		if index < 0 or index >= COUNT or (seen & (1 << index)) != 0 or not valid_flag(flags[i]):
			return false
		seen |= 1 << index
	return true


static func available(colors: PackedInt32Array, seat: int, color: int) -> bool:
	if color == -1:
		return true
	if color < 0 or color >= COUNT:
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
	var assigned := PackedInt32Array(range(COUNT))
	for i in colors.size():
		var other := assigned.find(colors[i])
		assigned[other] = assigned[i]
		assigned[i] = colors[i]
	return assigned


static func inks(colors: PackedInt32Array) -> Array:
	var values := []
	for index in order(colors):
		values.append(PALETTE[index])
	return values


static func apply(g, colors: PackedInt32Array, flags: Array):
	g.s.colors = order(colors).slice(0, g.seats)
	g.s.flags = []
	for f in g.seats:
		g.s.flags.append(flags[f].duplicate() if f < flags.size() else PackedByteArray())


static func solo(g, options: Dictionary):
	var identity := preferences(options)
	apply(g, PackedInt32Array([maxi(0, identity.color)]), [identity.flag])
