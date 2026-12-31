extends Node
## Room and match chat use disjoint lifetimes. Never put chat in the public simulation or its snapshots.
const L = preload("res://i18n/catalog.gd")
const ROOM := "room"
const SIGNALS := {"chat_pin": "", "chat_guard": "guard", "chat_attack": "attack"}
const LIMIT := 80
const INTERVAL := 1000
const View = preload("res://ui/chat.gd")


var link
var opened := false
var unread := 0
var marking := false
var mark_kind := ""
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
	if team and text.begins_with("/pin "):
		var signal_data := _parse_signal(app.game, text)
		if signal_data:
			msg.merge(signal_data)
			msg.action = "chat_show_%d_%d" % [sender, now]
			msg.flash = now
	if in_room():
		if sender >= link.member_names.size():
			return
		# Players can leave and vacated seats can be reassigned before start.
		# Preserve the author displayed when this message was delivered.
		msg.author = link.member_names[sender]
		if not opened:
			unread = mini(99, unread + 1)
	_messages.push_front(msg)
	if _messages.size() > View.ROWS:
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
	marking = false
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
	marking = false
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
		_field.text_submitted.connect(_submit.bind(_field))
		add_child(_field)
	opened = true
	set_process(true)
	_players = false
	_field.position = View.ORIGIN + Vector2(10, 166)
	_field.size = Vector2(View.WIDTH - (241 if _team else 143), 40)
	_field.placeholder_text = L.t("chat.message")
	_field.add_theme_font_size_override("font_size", app.font_pixels(17))
	_field.show()
	_field.grab_focus()


func _send(team: bool, text: String) -> bool:
	var now := Time.get_ticks_msec()
	if now < _send_after or (team and not has_team()):
		return false
	var room := in_room()
	if room and (link.humans < 2 or team):
		return false
	var channel: Variant = ROOM if room else team
	if link.mode == link.HOST:
		if not _route(1, channel, text):
			return false
	elif rpc_id(1, &"_request", channel, text) != OK:
		return false
	_send_after = now + INTERVAL
	return true


func _submit(raw: String, editor: LineEdit = null):
	if editor and editor != _field:
		return
	var text := _clean(raw)
	if not opened or _players or marking or not _available(link.app) or text.is_empty():
		return
	if _team and not has_team():
		close()
		return
	if _send(_team, text):
		_field.clear()
		_field.grab_focus()


# Keep existing team routing, rate limits and mutes. Older clients get
# plain coordinates. Only map points in the team channel are actionable.
static func _parse_signal(g, text: String) -> Dictionary:
	var parts := text.split(" ")
	if parts.size() not in [3, 4] or parts[0] != "/pin":
		return {}
	var kind := parts[3] if parts.size() == 4 else ""
	if kind not in SIGNALS.values():
		return {}
	for i in [1, 2]:
		if parts[i].length() > 5 or not parts[i].is_valid_int():
			return {}
	var point := Vector2i(int(parts[1]), int(parts[2]))
	var size: Vector2i = Vector2i(g.World.W, g.World.H) * (3 * g.map_data.scale)
	if not Rect2i(Vector2i.ZERO, size).has_point(point):
		return {}
	# Only trust local map data for town names, not a sender-supplied id.
	var cell: int = g.frontier.grid.index_of(Vector2(point))
	var site: int = g.frontier.centres.get(cell, -1)
	if site >= 0 and g.s.who[site] < 0:
		site = -1
	if g.s.beacon and Vector2i(g.positions[g.BEACON]) == point:
		site = g.BEACON
	return {"pin": point, "kind": kind, "site": site}


# Use the battle's destination even when the alert is above the map or the
# combat marker is offset from the town. Other HUD elements are not targets.
static func _signal_point(app, kind: String) -> Vector2:
	var key: String = app.hit(app.pointer)
	if key:
		var suffix := key.trim_prefix("alert")
		if suffix != key and suffix.is_valid_int():
			var site := int(suffix)
			if site >= 0 and site < app.game.positions.size():
				var job: Dictionary = app.game.job_at(site)
				if job.get("kind", -1) == app.Game.ATTACK and job.b == site:
					return app.game.positions[site]
		return Vector2.INF
	var pos: Vector2 = app.sea.world(app.pointer)
	if not Rect2(Vector2.ZERO, app.size).has_point(app.pointer) or not Rect2(Vector2.ZERO, app.sea.world_size).has_point(pos):
		return Vector2.INF
	if kind:
		var site: int = app.site_at(app.pointer)
		if site >= 0 and (app.game.s.who[site] >= 0 or (site == app.Game.BEACON and app.game.s.beacon)):
			return app.game.positions[site]
	return pos


func _pin(app, kind: String):
	if not has_team():
		app.toast(L.t("voice.no_team"))
		return
	var pos := _signal_point(app, kind)
	if not pos.is_finite():
		app.toast(L.t("chat.off_map"))
		return
	var text := "/pin %d %d" % [floori(pos.x), floori(pos.y)]
	if _send(true, text + (" " + kind if kind else "")) and marking:
		if _editors.values().any(func(field): return not field.text.is_empty()):
			_open(app)
		else:
			close()


func _jump(app, key: String):
	for msg in _messages:
		if msg.get("action") == key:
			msg.flash = Time.get_ticks_msec()
			app.zoom_to(Vector2(msg.pin))
			return


func input(app, e: InputEventKey, action := "") -> bool:
	if opened:
		if app.hotkeys.physical(e) == KEY_ESCAPE:
			if e.echo:
				return true
			if marking:
				_open(app)
			else:
				close()
			return true
		if marking:
			return true
		if app.hotkeys.physical(e) == KEY_TAB:
			if _field and _field.visible:
				_field.grab_focus()
			return true
		# Native LineEdit owns text entry, IME and Enter while chatting.
		return e.echo and app.hotkeys.physical(e) == KEY_ENTER
	if not _available(app) or app.pressed or e.echo:
		return false
	if action in SIGNALS:
		_pin(app, SIGNALS[action])
		return true
	if action == "chat_team_open" and not has_team():
		app.toast(L.t("voice.no_team"))
		return true
	if action in ["chat_all_open", "chat_team_open"]:
		_team = action == "chat_team_open"
	app.mic.stop()
	_open(app)
	return true


func handle(app, key: String) -> bool:
	if marking:
		if not _available(app) or not has_team():
			close()
		elif key in SIGNALS:
			mark_kind = SIGNALS[key]
		elif key == "" or key.begins_with("alert"):
			_pin(app, mark_kind)
		elif key != "block":
			# A moving battle button under the finger must not issue an order.
			_open(app)
		return true
	if not key.begins_with("chat_"):
		if opened and key != "block":
			close()
			return key in ["", "esc"]
		return false
	if not _available(app):
		return true
	if key == "chat_open":
		_open(app)
	elif key.begins_with("chat_show_"):
		_jump(app, key)
	elif opened:
		match key:
			"chat_close":
				close()
			"chat_all", "chat_team":
				if key == "chat_all" or has_team():
					_team = key == "chat_team"
					_open(app)
			"chat_pin":
				if _team and has_team() and not _players:
					mark_kind = ""
					marking = true
					_field.hide()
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


func draw_room(app, ui, rect: Rect2):
	if opened and _field and in_room():
		View.draw_room(app, self, ui, rect)


func draw_marks(app):
	if link._active and app.game.s.teams and not _messages.is_empty():
		View.draw_marks(app, _messages)


func draw(app):
	if _available(app):
		View.draw(app, self)
