extends RefCounted
## Local materials come from the site, not its ruler. A conquest preserves
## the street plan. The ruler's colours and card effects can change at once.
const Style = preload("res://card_style.gd")
const Trades = preload("res://trades.gd")
const TIMBER := {
	"#": Color("262a29"), "x": Color("453329"), "t": Color("724630"),
	"r": Color("a2643e"), "a": Color("d39d60"), "p": Color("e8ca8a"),
	"s": Color("b09b78"), "d": Color("716858"), "w": Color("f7e2ab"),
	"*": Color("fac161"), "o": Color("ffdd89"), "v": Color("587d4e"),
	"i": Color("8eb6ab"), "c": Color("326367"), "m": Color("a5b45a"), "f": Color("e5774b")
}
# Tile, bark, slate, fired clay, verdigris and pale mountain shale.
const MATERIALS := [
	["5a302b", "9b4030", "c6633c", "e99151", "ffca79"],
	["47352c", "785032", "a87645", "dbaa5c", "f0d183"],
	["2e363e", "404956", "536775", "799492", "aabab1"],
	["74392e", "a65131", "d37440", "ee9f56", "ffd885"],
	["23373a", "265659", "39807a", "63ae91", "b2d294"],
	["374255", "536075", "7e95a3", "b5cfd1", "f1f6d5"]
]
const ROOFS := [
	[
		"......###......",
		".....#543#.....",
		"....#54332#....",
		"...#4433221#...",
		"..#534444321#..",
		".#43334322321#.",
		"#5443433232211#",
		".#############."
	], [
		"....#.###.#....",
		"....x#453#x....",
		"....#54432#....",
		"...#4544322#...",
		"..#443343211#..",
		".#54334323221#.",
		"#5434343232221#",
		"##xaxaxaxaxax##"
	], [
		"......###......",
		".....#453#.....",
		"....#34p42#....",
		"...#34sxs52#...",
		"..#34spxws42#..",
		".#34stxtxss42#.",
		"#241pptxtps142#",
		".#############."
	], [
		"..........###..",
		"..........#s#..",
		"...#######xd#..",
		"..#554444443#..",
		".#44434433212#.",
		".#33333232211#.",
		"#5444444343321#",
		"##x111111111x##"
	], [
		".......*.......",
		"......#a#......",
		".....#445#.....",
		"...#5454432#...",
		"..#454443221#..",
		".#45434322211#.",
		".#53323221111#.",
		".##aapppaaat##."
	], [
		".......#.......",
		"......#5#......",
		".....#543#.....",
		"....#54432#....",
		"...#4443321#...",
		"...#5432321#...",
		"..#433343121#..",
		".#############."
	]
]
# Winter ridges, living boughs, parapets, sailcloth, striped silk, violet
# glass, a kiln flue and a felt tent. All share the same 15-pixel sill.
const TRADITIONS := [
	[
		".......w.......", "......545......", ".....55443.....", "....5543342....",
		"...554432332...", "..54533323221..", ".5545445444332.", ".4x3xx4x1xx3x2."
	], [
		".....4.44......", "...44543443....", "..45344432434..", ".3443243224332.",
		"..33424232321..", ".4343243212122.", "343323212212111", "21x21x11xt1x1v."
	], [
		"###...###...###", "#5#.###5###.#4#", "#4###434432##2#", "#4433343333221#",
		"#1222122221121#", "#tx#ttt#ttt#xt#", ".#rxrrtxrttrx#.", ".#############."
	], [
		"......x........", ".....px5.......", "....wwx54......", "...wwpx554.....",
		"..wwppx5432....", ".wwpppx43322...", "wppppax432211..", "xxttxxtttxxttx."
	], [
		"..###########..", "..#54w544w42#..", ".#44wp344wp31#.", ".#43wp344wp21#.",
		"#43wwp344wwp31#", "#54wwp454wwp41#", ".33ppp343ppp22.", "..x1xxtxxtx1x.."
	], [
		".......o.......", "......#5#......", ".....#545#.....", "...##53533##...",
		"..#545353433#..", ".#45343532321#.", ".#34322532211#.", ".#aaappoppaaa#."
	], [
		".........#####.", ".........#ars#.", "....####.#rtx#.", "...#5433##arx#.",
		"..#5353221#rt#.", ".#435344321#tx.", "#54343322321rx#", "##t#t#t#t#t#t##"
	], [
		"......ttt......", ".....#5p4#.....", "....5pppa43....", "..#5ppppap43#..",
		".#5pppppap443#.", "#5433343334332#", "#w454pp454pp45#", ".xxxxtxxxtxxx#."
	]
]
const FRONTS := [
	[
		"..#ttttttttx#..",
		"..#apsxxxpsd#..",
		"..#p#axrt#sd#..",
		"..#posxrt*sd#..",
		"..#spsxatssd#..",
		"..#aassrtssd#..",
		".##xxxsaaxxx##."
	], [
		"..#xxxxxxxxx#..",
		".#aprrtxxttrd#.",
		"..#t#xxttaxt#..",
		".#aroxxtt*xtd#.",
		"..#t##xrt#xt#..",
		".#arrtxrttttd#.",
		"..#xxxxaaxxx#.."
	], [
		"..#axxxaxxxx#..",
		"..#apspxssps#..",
		"..#x#xx#xxx##..",
		"..#pops#taxd#..",
		"..#sass#raxv#..",
		"..#xaxx#rtxv#..",
		".#ddsssxaa#v##."
	], [
		"..#sssssdddd#..",
		"..#pwppxxxps#..",
		"..#p##xtrtsp#..",
		"..#po*xartps#..",
		"..#parxartss#..",
		"..#tssxartrs#..",
		".##sssdppddd##."
	], [
		"..#xxxxtxxxx#..",
		".#vprapxrtsp#..",
		"..#m#ox#rtopv..",
		"..vm#*x#rtomv#.",
		".#mfvmx#raxfv#.",
		"..#trtxxrttr#..",
		".##xxxdaasxx##."
	], [
		"..#xtttttttx#..",
		"..#ipppxccpi#..",
		".#ci##p#ci#ic#.",
		".#cio*pxcc#ic#.",
		"..#cccipcisix..",
		"..#sttsxcisx#..",
		"..#t##saa##t#.."
	], [
		"..#dddsdsddd#..",
		".#pwpwpwpwpsd#.",
		"..#p##wxxxps#..",
		"..#po*xrrtxd#..",
		"..#pssxa*txd#..",
		".#vvdtxrrtxsd#.",
		".##ddsdaaddd##."
	]
]
const UPPER := [
	[
		"..#ttttttttx#..",
		"..#pspxxxpsd#..",
		"..#pa#rsr#pd#..",
		"..#paoasa*sd#..",
		"..#patrsrtsd#..",
		"..#xsssssssd#..",
		".#aaapppaaatt#.",
		".#############."
	], [
		"..#appppsssd#..",
		"..#ts##s##sd#..",
		"..#tp#*p*#sd#..",
		"..#rp#opo#sd#..",
		"..#tpaapaasd#..",
		"..#tsssssstd#..",
		".#aarrarrratt#.",
		".#############."
	], [
		".#apapaapapad#.",
		".#sdddddddddd#.",
		"..#psppssssd#..",
		"..#pp#psp#sd#..",
		"..#sp#pps#sd#..",
		"..#ppsstsssd#..",
		".#dssssdssdtd#.",
		".#############."
	]
]
var _textures := {}
var _squares := {}
var _plots := {}


func texture(roof: int, wall: int, material: int, upper := -1) -> Texture2D:
	var key := Vector4i(roof, wall, material, upper)
	if _textures.has(key):
		return _textures[key]
	var rows: Array = (ROOFS[roof] if roof < ROOFS.size() else TRADITIONS[roof - ROOFS.size()]).duplicate()
	if upper >= 0:
		rows.append_array(UPPER[upper])
	rows.append_array(FRONTS[wall])
	var image := Image.create(15, rows.size(), false, Image.FORMAT_RGBA8)
	var paint := TIMBER.duplicate()
	for n in 5:
		paint[str(n + 1)] = (Color(MATERIALS[material][n]) if material < MATERIALS.size()
			else Style.PIGMENTS[material - MATERIALS.size()][n + 1])
	for y in rows.size():
		for x in 15:
			var code: String = rows[y][x]
			if code != ".":
				image.set_pixel(x, y, paint[code])
	var tex := ImageTexture.create_from_image(image)
	_textures[key] = tex
	return tex


func _material(plan, k: int) -> int:
	if k % 4 == 2:
		return [1, 2, 5, 0, 2, 1][plan.style]
	return plan.style


func cottage(plan, lot: int, loft := false) -> Texture2D:
	var roof: int = [2, 1, 5, 3, 0, 2][plan.style]
	var wall: int = [2, 1, 0, 3, 2, 0][plan.style]
	var motif: int = (lot * 2 + lot / 3 + plan.pattern) % 5
	if motif == 1:
		roof = [3, 2, 2, 4, 1, 5][plan.style]
	elif motif == 2:
		roof = [0, 3, 3, 0, 3, 1][plan.style]
	if motif >= 2:
		wall = [4, 1, 6, 3, 5, 0][plan.style] if motif == 2 else (wall + 1 + lot % 3) % FRONTS.size()
	if plan.get("crop", -1) == Trades.FISH and lot % 3 != 1:
		wall = 5
		roof = 3 if motif < 3 else 2
	# Retain some neighbourhood roofs. A second path gets a household
	# near the market even if the leading path has more complete sets.
	var path: int = plan.theme
	var upper: int = (plan.pattern + lot + plan.style) % UPPER.size() if loft else -1
	if lot % 4 == 1 and plan.get("support", -1) >= 0:
		path = plan.support
	if path >= 0 and (lot % 4 == 1 or plan.sets):
		return texture(ROOFS.size() + path, wall, MATERIALS.size() + path, upper)
	return texture(roof, wall, _material(plan, lot), upper)


func hall(plan, era: int, stage: int, capital: bool) -> Texture2D:
	# The local guild, garrison, harbour office and observatory share only
	# the footprint. Keep the main gate and the nation's banner unobstructed.
	var roof: int = [2, 1, 5, 4, 0, 5][plan.style]
	var wall: int = [2, 1, 0, 3, 2, 0][plan.style]
	var upper := -1
	if capital or stage >= 2:
		upper = plan.pattern % 2
		if era:
			roof = [roof, 2, 5, 1, 4, 3, 0, 4][era % 8]
			upper = [upper, 0, 2, 0, 1, 2, 0, 1][era % 8]
	if plan.theme >= 0:
		if upper >= 0:
			upper = (upper + plan.motif) % UPPER.size()
		return texture(ROOFS.size() + plan.theme, wall, MATERIALS.size() + plan.theme, upper)
	return texture(roof, wall, plan.style, upper)


# The gate opens onto packed earth, stone paving, or a raised timber walk.
# Stamp only once per material, and only at sites with a dry courtyard.
func square(pattern: int, paved: bool) -> Texture2D:
	var key := pattern + 4 * int(paved)
	if _squares.has(key):
		return _squares[key]
	var image := Image.create(31, 13, false, Image.FORMAT_RGBA8)
	var timber := pattern == 2
	var ground := [Color("85563a96"), Color("b7804ea1"), Color("c19959af"), Color("dfb579a6")]
	if paved and not timber:
		ground = [Color("6c5c529c"), Color("a58d73c4"), Color("b7a07fc6"), Color("d5c09bc6")]
	for y in 13:
		for x in 31:
			var edge := absf(x - 15.) / 15.
			var cross := absf(y - 6.) / 6.
			if (pattern == 1 and edge + cross > 1.59) or (pattern != 1 and edge * edge + cross * cross > 1.01):
				continue
			var tone := 1 + posmod(x / 4 - y * 5 + x * y / 11, 3)
			if paved:
				if timber:
					tone = 0 if x % 3 == 1 else 3 - x % 3
				else:
					var offset := (x + 2 * (y / 3)) % 5
					tone = 0 if y % 3 == 0 or offset == 0 else 1 + ((x + y * 2) / 5) % 3
			image.set_pixel(x, y, ground[tone])
	_squares[key] = ImageTexture.create_from_image(image)
	return _squares[key]


func doorstep(lot: int, paved := false) -> Texture2D:
	var kind := lot % 4
	var key := kind + int(paved) * 4
	if _plots.has(key):
		return _plots[key]
	var image := Image.create(17, 11, false, Image.FORMAT_RGBA8)
	# A slanted cast shadow and a darker sill sit inside the checked lot.
	for y in 7:
		var left := 7 - y
		image.fill_rect(Rect2i(left, y + 1, 17 - left, 1), Color("202827", .12 + y * .055))
	image.fill_rect(Rect2i(1, 8, 15, 2), Color("9a673f8a"))
	image.fill_rect(Rect2i(2, 8, 15, 1), Color("20273188"))
	image.fill_rect(Rect2i(6, 9, 4, 2), Color("dbba7db5"))
	if paved:
		for x in range(1, 16, 3):
			image.fill_rect(Rect2i(x, 9, 3, 1), Color("645043d1"))
			image.fill_rect(Rect2i(x, 9, 2, 1), Color("cdb48bdc"))
		image.fill_rect(Rect2i(6, 10, 4, 1), Color("e2c597cd"))
	for x: int in [0, 1, 2, 13, 15, 16]:
		var h := (5 * x + kind * x + kind) % 4
		if h == 0:
			continue
		image.fill_rect(Rect2i(x, 9 - h, 1, h), Color("445a35"))
		image.set_pixel(x, 8 - h, Color("f3d08b") if kind == 2 else Color("9aa947"))
	_plots[key] = ImageTexture.create_from_image(image)
	return _plots[key]
