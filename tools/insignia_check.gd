extends SceneTree
## godot --headless --path prototype --script ../tools/insignia_check.gd -- --silent
const Deck = preload("res://deck.gd")
const Game = preload("res://game.gd")
const Style = preload("res://card_style.gd")
const Signs = preload("res://insignia.gd")
const Sea = preload("res://sea.gd")
var failures := 0


func expect(ok: bool, name: String) -> void:
	if not ok:
		printerr("FAIL art ", name)
		failures += 1


func atlas() -> void:
	var hashes := {}
	for id in Deck.CARDS.size():
		var path := Deck.path(id / 3)
		var tex := Signs.card(id, path)
		var img := tex.get_image()
		var identity := hash(img.get_data())
		expect(not hashes.has(identity), "duplicate painting %d" % id)
		hashes[identity] = id
		expect(img.get_width() == 120 and img.get_height() >= 54, "painting size")
		expect(tex == Signs.card(id, path), "cache")
	for id in range(Deck.CARDS.size(), Deck.CARDS.size() + 3 * Deck.PATHS.size()):
		var art: Texture2D = Signs.card(id, Deck.path(id / 3))
		expect(art.get_width() == 120 and art.get_height() == 54, "mod set without art")
	for key in Signs.SIGNS:
		var icon := Signs.icon(key).get_image()
		expect(icon.get_used_rect().get_area() > 150 and icon.get_pixel(0, 0).a == 0., key)
	for path in Deck.PATHS.size():
		expect(Signs.badge(path) != null, "missing path badge")


func districts() -> void:
	var g = Game.new(7)
	var sea := {"model": g, "INKS": Sea.Heraldry.PALETTE, "ROOF": Sea.ROOF, "sprites": {}, "detail": 1.}
	sea.structures = preload("res://structures_view.gd").new()
	for name in ["house0", "keep0", "town0", "mill", "store", "tower"]:
		sea.sprites[name] = load("res://art/village/%s.png" % name)
	var style := Style.new()
	var p: Dictionary = g.s.f[0]
	expect(not style.look_for(sea, 0).active, "a neutral start")
	var seen := {}
	var hints := {}
	for k in Deck.FAMILIES.size():
		var path := Deck.path(k)
		p.era = 0
		for j in 3:
			var id := 3 * k + j
			p.cards.fill(0)
			p.cards[id] = 1
			p.choices += 1
			var hint := style.look_for(sea, 0)
			expect(hint.active and hint.theme == path, "first card %d" % id)
			expect(not hint.winter and hint.climate.r == 0., "one card should never freeze a town")
			var sample := style._frame(sea, hint, true)
			var front: Image = sample.face
			expect(not front.is_invisible() or sample.back != null, "first detail %d" % id)
			var back_id := hash(sample.back.get_image().get_data()) if sample.back else 0
			var identity := hash([front.get_data(), back_id])
			expect(hints.get(identity, path) == path, "identical hints across paths %d" % id)
			hints[identity] = path
		for j in 3:
			p.cards[3 * k + j] = 1
		p.choices += 2
		p.era = k / 8
		var look := style.look_for(sea, 0)
		expect(look.active and look.theme == path, "theme %d" % k)
		expect((look.winter > 0) == (path == 0), "ice path %d" % k)
		expect((look.climate.r > 0.) == (path == 0), "snow cover %d" % k)
		expect((look.sets & 1) == int(path == 0), "winter cottages")
		for home in [false, true]:
			for detail in [.45, 1.]:
				sea.detail = detail
				var frame := style._frame(sea, look, home)
				var face: Image = frame.face
				expect(not face.is_invisible() or frame.back != null, "empty district %d" % k)
				for kind in 4:
					style._front(sea, face, home, kind)
				if home and detail == 1. and k < 8:
					var identity := hash(face.get_data())
					expect(not seen.has(identity), "identical roof")
					seen[identity] = path
		expect(is_same(style.look_for(sea, 0), look), "shared district frame")
		var roof := style.cottage(sea, look.sets, 0, sea.sprites.house0)
		expect(not roof.get_image().is_invisible(), "cottage %d" % k)
	p.cards.fill(1)
	p.choices += Deck.CARDS.size()
	expect(not style.look_for(sea, 0).winter, "a tied set is temperate")
	p.cards[0] += 1
	p.choices += 1
	expect(style.look_for(sea, 0).winter > 0, "ice takes the lead")
	p.cards[4] += 2
	p.choices += 2
	expect(not style.look_for(sea, 0).winter, "a new lead thaws the land")
	var mixed := {}
	for lead in Deck.PATHS.size():
		for companion in Deck.PATHS.size():
			if lead == companion:
				continue
			p.cards.fill(0)
			for j in 3:
				p.cards[lead * 3 + j] = 1
				p.cards[companion * 3 + j] = 1
			p.cards[lead * 3] += 1
			p.choices += 7
			var blend := style.look_for(sea, 0)
			expect(blend.theme == lead and blend.support == companion, "Primary and secondary paths")
			expect((blend.winter > 0) == (lead == 0), "A supporting path cannot change the climate")
			var face: Image = style._frame(sea, blend, true).face
			mixed[hash(face.get_data())] = true
	print("Mixed capital facades ", mixed.size())
	expect(mixed.size() == Deck.PATHS.size() * (Deck.PATHS.size() - 1), "Every pair has distinct roof edging")


func _init():
	atlas()
	districts()
	if not failures:
		print("PASS art ", Deck.CARDS.size(), " paintings, ", Signs.SIGNS.size(), " emblems, all paths")
	quit(1 if failures else 0)
