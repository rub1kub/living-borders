extends RefCounted
## Civic additions share the stone, copper and timber palette of the base
## workshop. The body, moving parts and banners remain independent layers.
const W = preload("res://works.gd")
const POSTS := {
	W.STORE: Vector2(7, -27), W.FORT: Vector2(-11, -28),
	W.SHIPYARD: Vector2(9, -23), W.MINE: Vector2(-7, -30),
	W.MARKET: Vector2(3, -29), W.BARRACKS: Vector2(9, -27),
	W.BATTERY: Vector2(-10, -24), W.ACADEMY: Vector2(12, -24),
	W.HARBOR: Vector2(6, -28), W.GRANARY: Vector2(10, -29)
}
const BIN := [
	"....##....", "...#ph#...", "..#hhtt#..", ".#hhtotb#.", "#htttotob#",
	"##########", ".#phtttb#.", ".#ph##tb#.", ".#hhY#ob#.", ".#htttob#.",
	".#bbbbbb#.", ".#phttob#.", ".#hhttob#.", ".#htotob#.", ".#bbbbbb#.",
	".#hhttob#.", ".#ttbbob#.", "##b#dd#b##", "#21#11#10#", "##########"
]
const BASTION := [
	"##..##..##", "#4..55..3#", "#4##44##3#", "#54344332#", "#22121211#",
	".#0#0#0##.", ".#433332#.", ".#34#432#.", ".#43Y332#.", ".#43#321#.",
	".#433221#.", "#44343321#", "#21122110#", "##########"
]
const CUPOLA := [
	".....Y.....", "....#h#....", "...#jac#...", "..#jaaag#..", ".#jaaccgg#.",
	"#jaaccgggg#", "#hhhttttob#", ".#5444332#.", ".#4#44#32#.", ".#4Y43Y22#.",
	".#4#33#21#.", "#hhhhhtttb#", "#322333211#", "###########"
]
const GABLE := [
	"......##......", ".....#pj#.....", "....#hjca#....", "...#hjjccg#...",
	"..#hajaccgg#..", ".#hajacccggg#.", "#hhhhhhttttob#", "##############",
	".#5444433322#.", ".#4##44##332#.", ".#4#Y43#Y321#.", ".#4##43##321#.",
	".#4333332221#.", "#pphhtttooooob#", "#bttbbbbbbbbbb#", "###############"
]
const GANTRY := [
	".......###....", ".....##phh#...", "...##hhtbb####", ".##phbbb#ttob#",
	"#ptbbb#b#tbt##", "#b##.#th#t#bo#", ".b..#btb#t#.#b", ".b.#b###ht#..b",
	".b#####otb#..b", ".b....#tht#..b", "###...#hbt#..b", "#h#...#tbt#..b",
	"###...#htb#.###", "......#hbo#.#h#", ".....#tthtb####", ".....#######"
]
const TIMBER := [
	".#########.", "#hpppphhtb#", "###########", "#p#tpt#tpt#", "#h#Yht#Yht#",
	"#t#thb#thb#", "###########", "#h#tpt#tpt#", "#t#Yht#Yht#", "###########"
]
const SAILS := [
	"......#......", "......#hhO...", "......#ht....", "......#......",
	".############", "..h55p#ppph#.", "..h55p#pphh#.", ".h555p#phhh#.",
	".h55pp#phhh#.", "h5pppp#phh#..", "##hhhh#hh##..", "..#######....",
	".....#h#.....", ".....#o#.....", ".....#h#....."
]


static func _piece(view, dst: Image, rows: Array, x: int, y: int):
	var img: Image = view._pixels(rows)
	var at := Vector2i((dst.get_width() - img.get_width()) / 2 + x, dst.get_height() + y - img.get_height())
	dst.blit_rect_mask(img, img, Rect2i(Vector2i.ZERO, img.get_size()), at)


static func remodel(view, kind: int, original: Texture2D) -> Texture2D:
	var dst := Image.create(41, 36, false, Image.FORMAT_RGBA8)
	match kind:
		W.MILL:
			_piece(view, dst, BIN, 11, -1)
		W.STORE:
			_piece(view, dst, GANTRY, 7, -12)
		W.FORT:
			for side in [-1, 1]:
				_piece(view, dst, BASTION, 11 * side, -15)
		W.BARRACKS:
			_piece(view, dst, BASTION, 9, -14)
		W.HARBOR:
			_piece(view, dst, GANTRY, 6, -13)
		W.SHIPYARD:
			_piece(view, dst, SAILS, -1, -18)
		W.ACADEMY:
			for side in [-1, 1]:
				_piece(view, dst, CUPOLA, 12 * side, -10)
		W.MARKET:
			_piece(view, dst, GABLE, 3, -14)
		W.BATTERY:
			_piece(view, dst, BASTION, -10, -11)
		W.MINE:
			_piece(view, dst, GANTRY, -7, -15)
		W.GRANARY:
			_piece(view, dst, BIN, 10, -10)
	var body := original.get_image()
	body.convert(Image.FORMAT_RGBA8)
	var anchor := Vector2i(dst.get_width() / 2 - body.get_width() / 2, dst.get_height() - body.get_height())
	dst.blit_rect_mask(body, body, Rect2i(Vector2i.ZERO, body.get_size()), anchor)
	match kind:
		W.STORE:
			_piece(view, dst, TIMBER, 10, 0)
		W.FORT, W.BATTERY:
			for side in [-1, 1]:
				_piece(view, dst, BASTION, 14 * side, 0)
		W.GRANARY:
			_piece(view, dst, BIN, -12, 0)
		W.BARRACKS, W.HARBOR:
			_piece(view, dst, TIMBER, 10, 0)
	return ImageTexture.create_from_image(dst)
