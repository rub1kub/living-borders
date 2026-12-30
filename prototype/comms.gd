extends Node
## Room and match chat use disjoint lifetimes. Never put chat in the public simulation or its snapshots.
const L = preload("res://i18n/catalog.gd")
const ROOM := "room"
const LIMIT := 80
const INTERVAL := 1000
const WIDTH := 452
const TEXT_INSET := 34
const LINE_WIDTH := WIDTH - TEXT_INSET - 20
const ROWS := 4
const PREVIEW_MS := 8000
const ORIGIN := Vector2(22, 130)

var link
var opened := false
var unread := 0
var _field: LineEdit
# Keep each draft, selection and native undo history in its own channel.
var _editors := {}
var _team := true
var _players := false
var _page := 0
var _present := -1
var _muted := {}
var _messages := []
var _next := {}
var _send_after := 0
var _spaces := RegEx.create_from_string(r"[\s\p{Z}\p{Cc}\p{Cf}\x{2800}\x{3164}]+")


func _ready():
	# MatchLink removes seats first. Guests cannot see each other's ENet peers.
	multiplayer.peer_disconnected.connect(_departure, CONNECT_DEFERRED)
	set_process(false)


func _process(_delta):
	# The result screen and hidden HUD can skip draw() altogether.
	if not _available(link.app):
		close()
	elif _editors.has(true) and not has_team():
		if _team:
			close()
		else:
			_discard_editor(true)


func _departure(peer_id: int):
	_next.erase(peer_id)
	if link.mode != link.HOST or not link._active:
		return
	var mask := 0
	for seat in link._seats.values():
		mask |= 1 << seat
	for id in link._seats:
		if id != 1:
			_roster.rpc_id(id, mask)


@rpc("authority", "call_remote", "reliable")
func _roster(mask: int):
	if link.mode == link.CLIENT and link._active:
		_present = mask


func _others() -> Array:
	var people := []
	var seats: Array = link._seats.values() if link.mode == link.HOST else range(link.player_limit)
	for seat in seats:
		if seat != link.app.me and (_present & (1 << seat)) != 0:
			people.append(seat)
	return people


func in_room() -> bool:
	return (link.mode != link.SOLO and not link._active and not link.preparing
		and link.player_limit >= 2 and link.app.get("page") == "lobby")


func has_team() -> bool:
	if not link._active:
		return false
	var app = link.app
	return app.game.s.teams and _others().any(func(o): return app.game.allied(app.me, o))


func _clean(raw: String) -> String:
	if raw.length() > LIMIT:
		return ""
	return _spaces.sub(raw, " ", true).strip_edges()


@rpc("any_peer", "call_remote", "reliable")
func _request(team: Variant, raw: Variant):
	_route(multiplayer.get_remote_sender_id(), team, raw)


func _route(id: int, channel: Variant, raw: Variant) -> bool:
	if link.mode != link.HOST or id not in link._seats:
		return false
	# A delayed room message must never be accepted as match chat.
	var room: bool = channel is String and channel == ROOM
	if room:
		if not in_room() or link.humans < 2:
			return false
	elif not channel is bool or not link._active:
		return false
	var team: bool = false if room else channel
	var now := Time.get_ticks_msec()
	if now < _next.get(id, 0):
		return false
	_next[id] = now + INTERVAL
	if not raw is String or (team and not link.app.game.s.teams):
		return false
	var text := _clean(raw)
	if text.is_empty():
		return false
	# Select the recipients *before* sending anything, including the host's own echo.
	var sender: int = link._seats[id]
	var peers: Array = link._seats.keys()
	if team:
		peers = peers.filter(func(p): return link.app.game.allied(sender, link._seats[p]))
		if peers.size() < 2:
			return false
	for peer in peers:
		if peer == 1:
			_receive(sender, team, text)
		else:
			_deliver.rpc_id(peer, sender, team, text)
	return true


@rpc("authority", "call_remote", "reliable")
func _deliver(sender: int, team: bool, text: String):
	# Deliveries share the reliable ordered stream with the lobby roster
	# and world start. Only the host can send them.
	if link.mode == link.CLIENT and (link._active or (not team and in_room())):
		_receive(sender, team, text)


func _receive(sender: int, team: bool, text: String):
	var app = link.app
	if sender < 0 or sender >= link.player_limit or sender in _muted:
		return
	if team and (not app.game.s.teams or not app.game.allied(app.me, sender)):
		return
	if text.is_empty() or text != _clean(text):
		return
	var now := Time.get_ticks_msec()
	if sender == app.me:
		_send_after = now + INTERVAL
	var msg := {"seat": sender, "team": team, "text": text, "time": now}
	if in_room():
		if sender >= link.member_names.size():
			return
		# Players can leave and vacated seats can be reassigned before start.
		# Preserve the author displayed when this message was delivered.
		msg.author = link.member_names[sender]
		if not opened:
			unread = mini(99, unread + 1)
	_messages.push_front(msg)
	if _messages.size() > ROWS:
		_messages.pop_back()


func clear():
	close()
	_messages.clear()
	unread = 0
	_muted.clear()
	_next.clear()
	_present = -1
	_send_after = 0
	_team = true


func close():
	set_process(false)
	opened = false
	_players = false
	_page = 0
	_field = null
	for team in _editors.keys():
		_discard_editor(team)


func _discard_editor(team: bool):
	var editor: LineEdit = _editors[team]
	_editors.erase(team)
	editor.hide()
	editor.queue_free()


func _available(app) -> bool:
	return in_room() or (
		link.mode != link.SOLO and link._active and app.running and app.page == ""
		and not app.hidden_hud and not app.popup and not app.builder.active
		and not app.sketching and not app.quote and app.game.s.winner < 0
	)


func _open(app):
	unread = 0
	if _team and not has_team():
		if opened:
			close()  # Never reuse an ally draft when the last ally leaves.
			return
		_team = false
	if _field and _field != _editors.get(_team):
		_field.hide()
	_field = _editors.get(_team)
	if not _field:
		_field = LineEdit.new()
		_editors[_team] = _field
		_field.name = "TeamMessage" if _team else "Message"
		_field.max_length = LIMIT
		_field.keep_editing_on_text_submit = true
		_field.context_menu_enabled = false
		_field.add_theme_font_override("font", app.body)
		app.profile._style(app, _field)
		_field.position = ORIGIN + Vector2(10, 166)
		_field.size = Vector2(WIDTH - 143, 40)
		_field.text_submitted.connect(_submit.bind(_field))
		add_child(_field)
	opened = true
	set_process(true)
	_players = false
	_field.placeholder_text = L.t("chat.message")
	_field.add_theme_font_size_override("font_size", app.font_pixels(17))
	_field.show()
	_field.grab_focus()


func _submit(raw: String, editor: LineEdit = null):
	if editor and editor != _field:
		return
	var text := _clean(raw)
	if not opened or _players or not _available(link.app) or text.is_empty():
		return
	if _team and not has_team():
		close()
		return
	var now := Time.get_ticks_msec()
	if now < _send_after:
		return
	var room := in_room()
	if room and link.humans < 2:
		return
	var channel: Variant = ROOM if room else _team
	if link.mode == link.HOST:
		if not _route(1, channel, text):
			return
	elif rpc_id(1, &"_request", channel, text) != OK:
		return
	_send_after = now + INTERVAL
	_field.clear()
	_field.grab_focus()


func input(app, e: InputEventKey, action := "") -> bool:
	if opened:
		if app.hotkeys.physical(e) == KEY_ESCAPE:
			close()
			return true
		if app.hotkeys.physical(e) == KEY_TAB:
			if _field and _field.visible:
				_field.grab_focus()
			return true
		# Native LineEdit owns text entry, IME and Enter while chatting.
		return e.echo and app.hotkeys.physical(e) == KEY_ENTER
	if not _available(app) or app.pressed or e.echo:
		return false
	if action == "chat_team_open" and not has_team():
		app.toast(L.t("voice.no_team"))
		return true
	if action in ["chat_all_open", "chat_team_open"]:
		_team = action == "chat_team_open"
	app.mic.stop()
	_open(app)
	return true


func handle(app, key: String) -> bool:
	if not key.begins_with("chat_"):
		if opened and key != "block":
			close()
			return key in ["", "esc"]
		return false
	if not _available(app):
		return true
	if key == "chat_open":
		_open(app)
	elif opened:
		match key:
			"chat_close":
				close()
			"chat_all", "chat_team":
				if key == "chat_all" or has_team():
					_team = key == "chat_team"
					_open(app)
			"chat_send":
				_submit(_field.text)
			"chat_players":
				if _players:
					_open(app)
				else:
					_players = true
					_field.hide()
			"chat_prev", "chat_next":
				_page += 1 if key == "chat_next" else -1
			_:
				if _players and key.begins_with("chat_mute_"):
					var seat := int(key.trim_prefix("chat_mute_"))
					if seat in _others() and not _muted.erase(seat):
						_muted[seat] = true
						_messages = _messages.filter(func(m): return m.seat != seat)
					if link.voice:
						link.voice.set_muted(seat, seat in _muted)
	return true


func _draw_players(app, x: float, y: float):
	var people := _others()
	var last := maxi(0, ceili(people.size() / 3.) - 1)
	_page = clampi(_page, 0, last)
	for i in mini(3, people.size() - _page * 3):
		var seat: int = people[i + _page * 3]
		var top := y + i * 49
		app.sea.draw_banner(app, seat, Rect2(x, top + 12, 30, 18))
		app.text_at(x + 40, top + 27, _name(app, seat), 17, app.BONE, app.bold, 0, 187)
		var label := L.t("chat.unmute") if seat in _muted else L.t("chat.mute")
		app.btn(Rect2(x + 236, top, 128, 42), "chat_mute_" + str(seat), label, false, 16)
	if last:
		app.btn(Rect2(x + 378, y, 54, 42), "chat_prev", "‹", false, 24, _page == 0)
		app.btn(Rect2(x + 378, y + 98, 54, 42), "chat_next", "›", false, 24, _page == last)
		app.center(x + 405, y + 76, "%d/%d" % [_page + 1, last + 1], 16)


func _name(app, seat: int) -> String:
	# Two players may have exactly the same nickname.
	return "%d · %s" % [seat + 1, app.game.country(seat)]


func _wrap(app, msg: Dictionary, width: float = LINE_WIDTH, size := 16.):
	var px: int = app.font_pixels(size)
	if msg.get("px") == px and msg.locale == L.current and msg.width == width:
		return
	var value: String
	if msg.has("author"):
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


func _draw_lines(app, x: float, y: float):
	var rows := 0
	var visible := 0
	for msg in _messages:
		if not opened and Time.get_ticks_msec() - msg.time > PREVIEW_MS:
			break
		_wrap(app, msg)
		if rows + msg.lines.size() > ROWS:
			break
		rows += msg.lines.size()
		visible += 1
	if opened:
		y += 25 * (ROWS - rows)
	elif visible:
		var preview := Rect2(x - 10, y - 5, WIDTH, 10 + 25 * rows)
		app.panel(preview, Color("10232af0"), app.LINE)
		app.target(preview, "chat_open")
	for i in range(visible - 1, -1, -1):
		var msg: Dictionary = _messages[i]
		app.sea.draw_banner(app, msg.seat, Rect2(x + 1, y + 6, 25, 15))
		for line in msg.lines:
			app.text_at(x + TEXT_INSET, y + 19, line, 16, app.MINT if msg.team else app.BONE, app.body, 0, LINE_WIDTH)
			y += 25


# Reuse the map rectangle instead of covering the guest list or Start.
func draw_room(app, ui, rect: Rect2):
	if not opened or not _field or not in_room():
		return
	var x := rect.position.x
	var bottom := rect.end.y
	ui.panel(rect, app.DARK, app.LINE, 5, false)
	ui.target(Rect2(rect.position, Vector2(rect.size.x - 146, rect.size.y)), "block")
	var input_box: Rect2 = ui.box(Rect2(x + 12, bottom - 58, rect.size.x - 166, 46))
	_field.position = input_box.position
	_field.add_theme_font_size_override("font_size", app.font_pixels(18. * ui.scale))
	_field.size = input_box.size
	var alone: bool = link.humans < 2
	var disabled: bool = alone or Time.get_ticks_msec() < _send_after or _clean(_field.text).is_empty()
	ui.btn(Rect2(rect.end.x - 142, bottom - 58, 130, 46), "chat_send", L.t("chat.send"), false, 18, disabled)
	var width := rect.size.x - 36
	var y := bottom - 81
	if not _messages or alone:
		var key := "chat.wait" if alone else "chat.room_hint"
		ui.center(rect.get_center().x, y, L.t(key), 18, app.LOW, app.body, width)
		y -= 32
	for msg in _messages:
		_wrap(app, msg, width * ui.scale, 18. * ui.scale)
		var height: int = msg.lines.size() * 27
		if y - height < rect.position.y:
			break
		var row_y := y - height + 27
		for line in msg.lines:
			ui.text_at(x + 18, row_y, line, 18, app.MINT if msg.seat == app.me else app.BONE, app.body, 0, width)
			row_y += 27
		y -= height + 8


func draw(app):
	if not _available(app):
		return
	var x := ORIGIN.x
	var y := ORIGIN.y
	if not opened:
		if app.ledger.bounds.has_point(app.pointer):
			return  # The resource tooltip occupies this spot.
		app.btn(Rect2(x, y, 90, 40), "chat_open", L.t("chat.open"), false, 17)
		_draw_lines(app, x + 10, y + 52)
		return
	var box := Rect2(x, y, WIDTH, 216)
	app.panel(box)
	app.target(box, "block")
	var teams := has_team()
	app.btn(Rect2(x + 10, y + 10, 88 if teams else 207, 40), "chat_all", L.t("chat.all"), not _team, 16)
	if teams:
		app.btn(Rect2(x + 105, y + 10, 112, 40), "chat_team", L.t("chat.team"), _team, 16)
	app.btn(Rect2(x + 224, y + 10, 107, 40), "chat_players", L.t("chat.players"), _players, 16)
	app.btn(Rect2(x + 338, y + 10, 104, 40), "chat_close", L.t("chat.close"), false, 16)
	if _players:
		_draw_players(app, x + 10, y + 62)
	else:
		_draw_lines(app, x + 10, y + 58)
		var wait := Time.get_ticks_msec() < _send_after
		app.btn(Rect2(x + 327, y + 166, 115, 40), "chat_send", L.t("chat.send"), false, 16, wait)
