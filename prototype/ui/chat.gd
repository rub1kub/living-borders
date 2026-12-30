extends RefCounted
## Lobby and match layouts share measured text, never the conversation.
const L = preload("res://i18n/catalog.gd")
const WIDTH := 452
const TEXT_INSET := 34
const LINE_WIDTH := WIDTH - TEXT_INSET - 20
const ROWS := 4
const PREVIEW_MS := 8000
const ORIGIN := Vector2(22, 130)

static func _draw_players(app, chat, x: float, y: float):
	var people: Array = chat._others()
	var last := maxi(0, ceili(people.size() / 3.) - 1)
	chat._page = clampi(chat._page, 0, last)
	for i in mini(3, people.size() - chat._page * 3):
		var seat: int = people[i + chat._page * 3]
		var top := y + i * 49
		app.sea.draw_banner(app, seat, Rect2(x, top + 12, 30, 18))
		app.text_at(x + 40, top + 27, _name(app, seat), 17, app.BONE, app.bold, 0, 187)
		var label := L.t("chat.unmute") if seat in chat._muted else L.t("chat.mute")
		app.btn(Rect2(x + 236, top, 128, 42), "chat_mute_" + str(seat), label, false, 16)
	if last:
		app.btn(Rect2(x + 378, y, 54, 42), "chat_prev", "‹", false, 24, chat._page == 0)
		app.btn(Rect2(x + 378, y + 98, 54, 42), "chat_next", "›", false, 24, chat._page == last)
		app.center(x + 405, y + 76, "%d/%d" % [chat._page + 1, last + 1], 16)


static func _name(app, seat: int) -> String:
	# Two players may have exactly the same nickname.
	return "%d · %s" % [seat + 1, app.game.country(seat)]


static func _wrap(app, msg: Dictionary, width: float = LINE_WIDTH, size := 16.):
	var px: int = app.font_pixels(size)
	if msg.get("px") == px and msg.locale == L.current and msg.width == width:
		return
	var value: String
	if msg.has("pin"):
		var intent := L.t("chat." + msg.kind) if msg.kind else L.t("chat.show")
		var place: String = app.game.title(msg.site) if msg.site >= 0 else ""
		value = "%s  ·  %s" % [_name(app, msg.seat), intent]
		if place:
			value += " · " + place
	elif msg.has("author"):
		var nick: String = msg.author if msg.author else L.t("room.player")
		value = "%d · %s — %s" % [msg.seat + 1, nick, msg.text]
	else:
		var channel := L.t("chat.team") if msg.team else L.t("chat.all")
		value = "%s · %s — %s" % [channel, _name(app, msg.seat), msg.text]
	msg.width = width
	var paragraph := TextParagraph.new()
	paragraph.width = width
	paragraph.break_flags = TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	paragraph.add_string(value, app.body, px)
	msg.px = px
	msg.locale = L.current
	msg.lines = []
	var count := mini(7 if msg.has("author") else ROWS, paragraph.get_line_count())
	for i in count:
		var bounds := paragraph.get_line_range(i)
		msg.lines.append(value.substr(bounds.x, -1 if i == count - 1 else bounds.y - bounds.x))


static func _draw_lines(app, chat, x: float, y: float):
	var rows := 0
	var visible := 0
	for msg in chat._messages:
		if not chat.opened and Time.get_ticks_msec() - msg.time > PREVIEW_MS:
			break
		_wrap(app, msg)
		if rows + msg.lines.size() > ROWS:
			break
		rows += msg.lines.size()
		visible += 1
	if chat.opened:
		y += 25 * (ROWS - rows)
	elif visible:
		var preview := Rect2(x - 10, y - 5, WIDTH, 10 + 25 * rows)
		app.panel(preview, Color("10232af0"), app.LINE)
	for i in range(visible - 1, -1, -1):
		var msg: Dictionary = chat._messages[i]
		var row := Rect2(x - 10, y, WIDTH, 25 * msg.lines.size())
		if msg.has("pin"):
			if app.target(row, msg.action):
				app.draw_rect(row, Color("285559"))
		elif not chat.opened:
			app.target(row, "chat_open")
		app.sea.draw_banner(app, msg.seat, Rect2(x + 1, y + 6, 25, 15))
		for line in msg.lines:
			app.text_at(x + TEXT_INSET, y + 19, line, 16, app.MINT if msg.team else app.BONE, app.body, 0, LINE_WIDTH)
			y += 25
	if not chat.opened:
		# Keep the speaker below clickable pins, away from combat notices.
		_draw_speakers(app, x - 10, y + 10 if visible else y - 5)


static func _draw_speakers(app, x: float, y: float):
	var voice = app.net.voice
	var speakers: Array = voice.active_speakers()
	speakers.erase(app.me)
	if speakers.is_empty():
		return
	var groups := [[], []]
	for seat in speakers:
		groups[int(voice.team_channel(seat))].append(seat)
	var scale: float = maxf(.1, app.get_viewport_transform().get_scale().x)
	var split: bool = not groups[0].is_empty() and not groups[1].is_empty()
	var width := maxf((WIDTH - 6.) * .5, 133. / scale) if split else float(WIDTH)
	for channel in 2:
		var seats: Array = groups[channel]
		if not seats:
			continue
		var tint: Color = app.MINT if channel else app.GOLD
		var name: String = app.game.country(seats[0])
		if split and name.length() > 10:
			name = name.left(9).strip_edges() + "…"
		var caption := "%s · %s" % [L.t("chat.team" if channel else "chat.all"), name]
		if seats.size() > 1:
			caption += " +%d" % (seats.size() - 1)
		var px := maxi(10, app.font_pixels(16, scale))
		var measured: float = app.bold.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var box := Rect2(x, y, minf(width, measured / scale + 54.), 36)
		app.panel(box, app.INK, tint, 5)
		app.target(box, "block")
		app.sea.draw_banner(app, seats[0], Rect2(x + 10, y + 11, 24, 14))
		app.text_at(x + 42, y + 24, caption, 16, tint, app.bold, 0, box.size.x - 52)
		x += box.size.x + 6.


# Reuse the map rectangle instead of covering the guest list or Start.
static func draw_room(app, chat, ui, rect: Rect2):
	var x := rect.position.x
	var bottom := rect.end.y
	ui.panel(rect, app.DARK, app.LINE, 5, false)
	ui.target(Rect2(rect.position, Vector2(rect.size.x - 146, rect.size.y)), "block")
	var input_box: Rect2 = ui.box(Rect2(x + 12, bottom - 58, rect.size.x - 166, 46))
	chat._field.position = input_box.position
	chat._field.add_theme_font_size_override("font_size", app.font_pixels(18. * ui.scale))
	chat._field.size = input_box.size
	var alone: bool = chat.link.humans < 2
	var disabled: bool = alone or Time.get_ticks_msec() < chat._send_after or chat._clean(chat._field.text).is_empty()
	ui.btn(Rect2(rect.end.x - 142, bottom - 58, 130, 46), "chat_send", L.t("chat.send"), false, 18, disabled)
	var width := rect.size.x - 36
	var y := bottom - 81
	if not chat._messages or alone:
		var key := "chat.wait" if alone else "chat.room_hint"
		ui.center(rect.get_center().x, y, L.t(key), 18, app.LOW, app.body, width)
		y -= 32
	for msg in chat._messages:
		_wrap(app, msg, width * ui.scale, 18. * ui.scale)
		var height: int = msg.lines.size() * 27
		if y - height < rect.position.y:
			break
		var row_y := y - height + 27
		for line in msg.lines:
			ui.text_at(x + 18, row_y, line, 18, app.MINT if msg.seat == app.me else app.BONE, app.body, 0, width)
			row_y += 27
		y -= height + 8


# Local, transient signals. Never force the camera or cover a town hitbox.
static func draw_marks(app, messages: Array):
	var now := Time.get_ticks_msec()
	var unit: float = 1. / maxf(.3, app.get_viewport_transform().y.y)
	var signal_by_seat := {}
	for msg in messages:
		if not msg.has("pin") or now - msg.flash >= PREVIEW_MS:
			continue
		if not signal_by_seat.has(msg.seat) or signal_by_seat[msg.seat].flash < msg.flash:
			signal_by_seat[msg.seat] = msg
	# Several allies can answer at the same town. Group overlapping flags
	# on one post without losing any of the original jump coordinates.
	var posts: Array[Dictionary] = []
	for msg in signal_by_seat.values():
		var center: Vector2 = app.sea.screen(Vector2(msg.pin))
		if not Rect2(Vector2.ZERO, app.size).grow(45 * unit).has_point(center):
			continue
		var group := -1
		for i in posts.size():
			if center.distance_squared_to(posts[i].point) < 400. * unit * unit:
				group = i
				break
		if group < 0:
			posts.append({"point": center, "flash": msg.flash, "seats": [msg.seat]})
		else:
			posts[group].seats.append(msg.seat)
			posts[group].flash = maxi(posts[group].flash, msg.flash)
	for post in posts:
		_post(app, post.point, post.seats, signal_by_seat, (now - post.flash) * .001, unit)


static func _post(app, center: Vector2, seats: Array, signals: Dictionary, age: float, unit: float):
	var k := fmod(age, 1.4) / 1.4
	var fade := minf(1., PREVIEW_MS * .001 - age)
	var r := (8. + k * 18.) * unit
	app.draw_arc(center, r, 0., TAU, 36, Color(app.DARK, fade * (1. - k)), 3. * unit, true)
	app.draw_arc(center, r, 0., TAU, 36, Color(app.MINT, fade * (1. - k)), 1.5 * unit, true)
	var pole := center - Vector2(0, 32 if seats.size() <= 2 else 44) * unit
	app.draw_line(center, pole, app.DARK, 3. * unit)
	app.draw_line(center, pole, app.BONE, unit)
	for i in seats.size():
		var offset := Vector2(2 if i % 2 == 0 else -22, 15 * (i / 2))
		app.sea.draw_banner(app, seats[i], Rect2(pole + offset * unit, Vector2(20, 12) * unit))
		var kind: String = signals[seats[i]].kind
		if kind:
			var badge := pole + Vector2(31 if i % 2 == 0 else -31, offset.y + 6) * unit
			app.draw_rect(Rect2(badge - Vector2.ONE * 8 * unit, Vector2.ONE * 16 * unit), app.INK)
			app.icon(kind, badge.x, badge.y, 14 * unit)


static func draw(app, chat):
	var x := ORIGIN.x
	var y := ORIGIN.y
	if not chat.opened:
		if app.ledger.bounds.has_point(app.pointer):
			return  # The resource tooltip occupies this spot.
		app.btn(Rect2(x, y, 90, 40), "chat_open", L.t("chat.open"), false, 17)
		_draw_lines(app, chat, x + 10, y + 52)
		return
	if chat.marking:
		var strip := Rect2(x, y, WIDTH, 101)
		app.panel(strip)
		app.target(strip, "block")
		app.text_at(x + 12, y + 33, L.t("chat.point"), 18, app.MINT, app.bold, 0, WIDTH - 138)
		app.btn(Rect2(x + WIDTH - 112, y + 6, 104, 40), "chat_back", L.t("chat.back"), false, 16)
		for key in chat.SIGNALS:
			var kind: String = chat.SIGNALS[key]
			var label := L.t("chat." + (kind if kind else "pin"))
			app.btn(Rect2(x + 8, y + 52, 141, 41), key, label, chat.mark_kind == kind, 17)
			x += 147
		return
	var box := Rect2(x, y, WIDTH, 216)
	app.panel(box)
	app.target(box, "block")
	var teams: bool = chat.has_team()
	app.btn(Rect2(x + 10, y + 10, 88 if teams else 207, 40), "chat_all", L.t("chat.all"), not chat._team, 16)
	if teams:
		app.btn(Rect2(x + 105, y + 10, 112, 40), "chat_team", L.t("chat.team"), chat._team, 16)
	app.btn(Rect2(x + 224, y + 10, 107, 40), "chat_players", L.t("chat.players"), chat._players, 16)
	app.btn(Rect2(x + 338, y + 10, 104, 40), "chat_close", L.t("chat.close"), false, 16)
	if chat._players:
		_draw_players(app, chat, x + 10, y + 62)
	else:
		_draw_lines(app, chat, x + 10, y + 58)
		var wait: bool = Time.get_ticks_msec() < chat._send_after
		if chat._team and teams:
			app.btn(Rect2(x + 229, y + 166, 91, 40), "chat_pin", L.t("chat.pin"), false, 16, wait)
		app.btn(Rect2(x + 327, y + 166, 115, 40), "chat_send", L.t("chat.send"), false, 16, wait)
