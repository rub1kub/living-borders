extends RefCounted
## The directory owns the connection. Only the first visible row lives here.
const L = preload("res://i18n/catalog.gd")
var _ui = preload("res://ui/dialog_layout.gd").new()
const Rules = preload("res://match_rules.gd")
const ROWS := 5
const ROW_HEIGHT := 76
const RULE := Color("394e4c")
const Heraldry = preload("res://heraldry.gd")
const VISIBLE := 6
var offset: int = 0
var _first := 0
var _my_seat := -1
var _manage := false
var _session := 0
var _remove := -1
var _flags := {}


func page_by(step: int):
	offset = maxi(0, offset + step * ROWS)


func _map_title(kind: String) -> String:
	if kind == "custom":
		return L.t("servers.custom")
	return L.t("atlas.continents" if kind == "random" else "atlas." + kind)


func _code(value: String) -> String:
	return value.left(4) + "-" + value.right(4)


func draw(app):
	var directory = app.directory
	var count: int = directory.rooms.size()
	var pages := ceili(count / float(ROWS))
	# An automatic refresh may remove every room on the last page.
	offset = clampi(offset, 0, maxi(0, pages - 1) * ROWS)
	var width := 1036.
	var frame: Rect2 = _ui.fit(app, Vector2(width, 622))
	var p := Vector2(frame.get_center().x, frame.position.y)
	app.draw_rect(Rect2(Vector2.ZERO, app.size), Color("06141cb0"))
	_ui.panel(frame, app.INK, app.LINE, 10)
	_ui.center(p.x, p.y + 59, L.t("servers.title"), 35, app.BONE, app.head, 432)
	var x := p.x - width * .5 + 32
	var end := p.x + width * .5 - 32
	var y := p.y
	if pages > 1:
		_ui.btn(Rect2(x, y + 24, 52, 48), "server_prev", "‹", false, 28, offset == 0)
		var counter := "%d / %d" % [1 + floori(offset / float(ROWS)), pages]
		_ui.center(x + 105, y + 55, counter, 19, app.BONE, app.bold, 94)
		_ui.btn(Rect2(x + 158, y + 24, 52, 48), "server_next", "›", false, 28, offset + ROWS >= count)
	_ui.btn(Rect2(end - 178, y + 24, 178, 48), "server_refresh", L.t("servers.refresh"),
		false, 18, directory.busy or not directory.configured)
	if count:
		_list(app, Rect2(x, y + 138, end - x, ROW_HEIGHT * ROWS))
	else:
		_empty(app, p.x, y + 280, width - 108)
	_ui.draw_line(Vector2(x, y + 522), Vector2(end, y + 522), app.LINE)
	_ui.btn(Rect2(x, y + 541, 170, 52), "esc", L.t("menu.back"))
	var direct := L.t("servers.direct" if directory.configured else "menu.join_by_ip")
	_ui.btn(Rect2(end - 545, y + 541, 285, 52), "join_page", direct)
	_ui.btn(Rect2(end - 245, y + 541, 245, 52), "server_create", L.t("servers.create"), true, 20)


func _empty(app, x: float, y: float, width: float):
	var directory = app.directory
	var label: String = directory.status
	var hint := ""
	if directory.busy:
		if not label:
			label = L.t("network.connecting")
	elif not directory.configured or not directory.connected:
		if not directory.configured or not label:
			label = L.t("servers.offline")
		hint = L.t("servers.lan_hint")
	elif not label:
		label = L.t("servers.empty")
	_ui.icon("crest", x, y - 21, 88)
	_ui.center(x, y + 68, label, 26, app.BONE, app.head, width)
	if hint:
		_ui.center(x, y + 108, hint, 19, app.LOW, app.body, width)


func _list(app, area: Rect2):
	var directory = app.directory
	var x := area.position.x
	var w := area.size.x
	var y := area.position.y
	var map_x := x + roundf(w * .263)
	var mode_x := x + roundf(w * .501)
	var seats_x := x + roundf(w * .76)
	var name_w := map_x - x - 32
	var map_w := mode_x - map_x - 14
	var mode_w := seats_x - mode_x - 70
	_ui.text_at(x + 15, y - 14, L.t("servers.host"), 17, app.GOLD, app.bold, 0, name_w)
	_ui.text_at(map_x, y - 14, L.t("atlas.map"), 17, app.GOLD, app.bold, 0, map_w)
	_ui.text_at(mode_x, y - 14, L.t("teams.format"), 17, app.GOLD, app.bold, 0, mode_w)
	_ui.center(seats_x, y - 14, L.t("chat.players"), 17, app.GOLD, app.bold, 115)
	for i in range(offset, mini(offset + ROWS, directory.rooms.size())):
		var room: Dictionary = directory.rooms[i]
		var full: bool = room.players >= room.limit
		var row := Rect2(x, y, w, ROW_HEIGHT)
		if (i - offset) % 2 == 0:
			app.draw_rect(_ui.box(row), Color("182f36"))
		_ui.draw_line(row.position, Vector2(row.end.x, y), RULE)
		var host: String = room.name if room.name else L.t("room.player")
		host = _ui.fit_name(host, app.bold, 20, name_w)
		_ui.text_at(x + 15, y + 31, host, 20, app.BONE, app.bold, 0, name_w)
		_ui.text_at(x + 15, y + 58, _code(room.code), 17, app.LOW, app.body, 0, name_w)
		_ui.text_at(map_x, y + 31, _map_title(room.map), 19, app.BONE, app.bold, 0, map_w)
		_ui.text_at(map_x, y + 58, L.t(Rules.NAMES[room.scale]), 17, app.LOW, app.body, 0, map_w)
		var mode := L.t(app.room.MODES[room.team])
		var goal := L.t("hud.beacon" if room.beacon else "room.capitals")
		_ui.text_at(mode_x, y + 31, mode, 19, app.BONE, app.bold, 0, mode_w)
		_ui.text_at(mode_x, y + 58, goal, 17, app.LOW, app.body, 0, mode_w)
		var seats := "%d / %d" % [room.players, room.limit]
		var bots := L.t("room.bots") + "  " + str(room.bots)
		_ui.center(seats_x, y + 31, seats, 20, app.LOW if full else app.MINT, app.bold, 112)
		_ui.center(seats_x, y + 58, bots, 17, app.LOW, app.body, 112)
		var button := Rect2(row.end.x - 146, y + 14, 132, 48)
		if full:
			_ui.center(button.get_center().x, y + 45, L.t("servers.full"), 18, app.LOW, app.bold, 130)
		else:
			_ui.btn(button, "server_join_" + room.code, L.t("servers.join"), false, 19)
		y += ROW_HEIGHT


func handle_lobby(app, key: String) -> bool:
	var net = app.net
	if key == "esc" and (_remove > 0 or _manage):
		_remove = -1
		_manage = false
		return true
	if net.preparing:
		return key != "esc"
	match key:
		"roster_manage":
			if net.mode == net.HOST:
				_manage = not _manage
				_remove = -1
		"roster_prev", "roster_next":
			_first = maxi(0, _first + (VISIBLE if key == "roster_next" else -VISIBLE))
			_remove = -1
		"room_lock":
			net.lock_room(not net.entry_locked)
		"steam_invite":
			if not net.entry_locked and app.directory.code and not app.steam.invite(app.directory.code):
				app.toast(L.t("deployment.steam_unavailable"))
		"remove_cancel":
			_remove = -1
			_manage = false
		"remove_yes":
			if _remove > 1:
				net.remove_guest(_remove)
			_remove = -1
			_manage = false
		_:
			if key.begins_with("remove_") and net.mode == net.HOST:
				var id := int(key.trim_prefix("remove_"))
				if id > 1 and id in net._seats:
					_remove = id
					_manage = false
			else:
				return false
	return true


func draw_lobby(app):
	var net = app.net
	var directory = app.directory
	var host: bool = net.mode == net.HOST
	var online: bool = directory.online or not directory.code.is_empty()
	if _session != net.deployment.get_instance_id():
		_session = net.deployment.get_instance_id()
		_flags.clear()
		_first = 0
		_my_seat = -1
		_manage = false
		_remove = -1
	if not host or net.humans < 2 or net.preparing:
		_manage = false
	if app.me != _my_seat and app.me >= 0 and app.me < net.humans:
		_my_seat = app.me
		_first = (_my_seat / VISIBLE) * VISIBLE
	if _remove not in net._seats or net.preparing:
		_remove = -1
	if net.player_limit <= 0:
		var wait: Rect2 = _ui.fit(app, Vector2(590, 246))
		var p := Vector2(wait.get_center().x, wait.position.y)
		app.draw_rect(Rect2(Vector2.ZERO, app.size), Color("06141cb0"))
		_ui.panel(wait, app.INK, app.LINE, 10)
		_ui.center(p.x, p.y + 64, L.t("menu.lobby"), 34, app.BONE, app.head, 512)
		var status: String = net.status if net.status else L.t("network.connecting")
		_ui.center(p.x, p.y + 116, status, 19, app.LOW, app.body, 512)
		_ui.btn(Rect2(p.x - 158, p.y + 161, 316, 54), "esc", L.t("menu.leave_lobby"))
		return
	var frame: Rect2 = _ui.fit(app, Vector2(1060, 644))
	var x := frame.position.x + 32
	var end := frame.end.x - 32
	var y := frame.position.y
	app.draw_rect(Rect2(Vector2.ZERO, app.size), Color("06141cb0"))
	_ui.panel(frame, app.INK, app.LINE, 10)
	var role := L.t("servers.host" if host else "room.player")
	if not online:
		role += "   ·   " + L.t("servers.lan")
	elif host:
		role += "   ·   " + L.t("servers.public" if directory.public_room else "servers.private")
	if net.entry_locked:
		role = L.t("servers.host" if host else "room.player") + "   ·   " + L.t("deployment.closed")
	role += "   ·   " + L.t(app.room.MODES[net.team_mode])
	_ui.text_at(x, y + 49, L.t("menu.lobby"), 34, app.BONE, app.head, 0, 244)
	var steam: bool = not directory.code.is_empty() and app.steam.can_invite()
	_ui.text_at(x, y + 79, role, 17, app.LOW, app.body, 0, 431 if steam else 455)
	var address: String = net.local_ip if not online else ""
	if not directory.code.is_empty():
		address = _code(directory.code)
	var left := end - (542 if steam else 460)
	_ui.text_at(left, y + 60, "ID" if online else "IP", 19, app.LOW, app.bold, 0, 35)
	_ui.text_at(left + 45, y + 63, address if address else "—", 27, app.GOLD, app.bold, 0, 216)
	var invite := L.t("servers.copied" if directory.copied else "deployment.copy" if steam else "servers.invite")
	var disabled: bool = address.is_empty() or net.preparing or net.entry_locked
	_ui.btn(Rect2(left + 274, y + 26, 150 if steam else 186, 49), "invite", invite, false, 19, disabled)
	if steam:
		_ui.btn(Rect2(end - 108, y + 26, 108, 49), "steam_invite", "Steam", false, 19, disabled)
	_ui.draw_line(Vector2(x, y + 100), Vector2(end, y + 100), app.LINE)
	# Built-in titles fit the width-adjusted text control. Reserve ellipsis
	# for unbounded player-authored labels only.
	var title: String = _ui.fit_name(net.map_name, app.head, 24, 292) if net.map_name else _map_title(net.map_kind)
	_ui.text_at(x, y + 140, title, 24, app.BONE, app.head, 0, 292)
	var goal := L.t("hud.beacon" if net.beacon else "room.capitals")
	var subtitle := L.t(Rules.NAMES[net.map_scale]) + "  ·  " + goal
	_ui.text_at(x + 560, y + 139, subtitle, 17, app.LOW, app.body, 2, 264)
	var preview := Rect2(x, y + 160, 560, 320)
	var chat = net.comms
	if chat and chat.opened and not net.preparing:
		chat.draw_room(app, _ui, preview)
	else:
		net.deployment.draw_map(_ui, preview, net.beacon)
	_roster(app, end - 400, y, host)
	var label_width := 555
	if chat and not net.preparing:
		label_width = 400
		var unread: int = chat.unread
		var caption := L.t("chat.map" if chat.opened else "chat.open")
		if unread:
			caption += "  " + str(unread)
		_ui.btn(Rect2(x + 416, y + 494, 144, 44), "chat_close" if chat.opened else "chat_open", caption, unread > 0, 18)
	if chat and chat.opened:
		_ui.text_at(x, y + 523, L.t("chat.room_scope"), 17, app.LOW, app.body, 0, label_width)
	elif net.deployment.schedule:
		var cfg: Dictionary = net.deployment.schedule
		var timing := L.t("difficulty.schedule") % [app.fmt(cfg.peace), app.fmt(cfg.draw)]
		var bots := L.t("difficulty.label") + "   " + L.t("difficulty.easy" if cfg.easy else "difficulty.normal")
		_ui.text_at(x, y + 508, timing, 17, app.GOLD, app.bold, 0, label_width)
		_ui.text_at(x, y + 533, bots if net.bot_count or net.humans < net.player_limit else L.t("deployment.online_hint"),
			17, app.LOW, app.body, 0, label_width)
	elif net.map_kind in app.room.World.LANDFORMS:
		_ui.text_at(x, y + 508, L.t("terrain." + net.map_kind).replace("\n", " "), 18, app.BONE, app.body, 0, label_width)
		_ui.text_at(x, y + 533, L.t("deployment.online_hint"), 17, app.LOW, app.body, 0, label_width)
	else:
		_ui.text_at(x, y + 526, L.t("deployment.online_hint"), 18, app.LOW, app.body, 0, label_width)
	_footer(app, x, y, end, host)


func _banner(app, i: int, x: float, y: float, tint: Color):
	var bounds: Rect2 = _ui.box(Rect2(x, y, 40, 24))
	var pixels: PackedByteArray = app.net.member_flags[i]
	app.draw_rect(bounds.grow(1), app.DARK)
	if pixels.is_empty():
		app.draw_rect(bounds, tint)
		app.draw_texture_rect(app.sea.crests[i], _ui.box(Rect2(x + 12, y + 4, 16, 16)), false)
		return
	if not _flags.has(i) or _flags[i].pixels != pixels:
		_flags[i] = {"pixels": pixels.duplicate(), "texture": Heraldry.texture(pixels)}
	app.draw_texture_rect(_flags[i].texture, bounds, false)


func _roster(app, x: float, y: float, host: bool):
	var net = app.net
	_first = clampi(_first, 0, floori((net.humans - 1) / float(VISIBLE)) * VISIBLE)
	var count := "%s   %d / %d" % [L.t("chat.players"), net.humans, net.player_limit]
	_ui.text_at(x, y + 140, count, 19, app.BONE, app.bold, 0, 206)
	if host and net.humans > 1 and not net.preparing:
		_ui.btn(Rect2(x + 221, y + 108, 179, 43), "roster_manage",
			L.t("deployment.done" if _manage else "deployment.manage"), _manage, 17)
	else:
		var bots: int = net.player_limit + net.bot_count - net.humans
		_ui.text_at(x + 400, y + 139, L.t("deployment.start_bots") % bots, 17, app.LOW, app.body, 2, 184)
	var bottom := mini(net.member_names.size(), _first + VISIBLE)
	var draw_flags: bool = net.member_flags.size() >= bottom and net.member_flags.any(
		func(pixels: PackedByteArray): return not pixels.is_empty())
	for i in range(_first, bottom):
		var top := y + 160 + (i - _first) * 54
		var name: String = net.member_names[i]
		if name.is_empty():
			name = L.t("room.player") + " " + str(i + 1)
		var mine: bool = i == app.me
		var row := Rect2(x - 4, top, 408, 51)
		var id = net._seats.find_key(i) if host and i > 0 and not net.preparing else null
		var hover: bool = id != null and _ui.target(row, "remove_" + str(id))
		var chosen: bool = id != null and id == _remove
		var action: bool = id != null and (_manage or hover or chosen)
		if mine or action:
			var fill := Color("483332") if chosen else Color("2c3e42") if hover else Color("213a3e")
			_ui.panel(row, fill, app.RED if chosen else RULE, 4, false)
		var pt := Vector2(x + 20, top + 25)
		var tint: Color = Heraldry.tone(net.member_colors[i]) if i < net.member_colors.size() else Heraldry.PALETTE[i]
		_ui.draw_circle(pt, 15, tint, true, -1., true)
		_ui.center(pt.x, pt.y + 6, str(i + 1), 17, app.DARK, app.bold, 25)
		var role := L.t("deployment.you" if mine else "servers.host") if mine or i == 0 else ""
		if net.team_mode == app.Game.TWO_TEAMS:
			role = L.t("deployment.side") % (1 + i % 2)
		var left := x + 48
		if draw_flags:
			_banner(app, i, left, top + 13, tint)
			left += 52
		var name_w := x + (272 if role or id != null else 394) - left
		_ui.text_at(left, top + 32, _ui.fit_name(name, app.bold, 18, name_w), 18, app.BONE, app.bold, 0, name_w)
		if action:
			_ui.text_at(x + 391, top + 32, L.t("deployment.remove"), 17, app.RED if chosen else app.GOLD, app.bold, 2, 108)
		elif role:
			_ui.text_at(x + 391, top + 32, role, 16, app.GOLD if mine else app.LOW, app.body, 2, 112)
	var bar := y + 494
	if net.humans > VISIBLE:
		var pages := ceili(net.humans / float(VISIBLE))
		_ui.btn(Rect2(x, bar, 47, 44), "roster_prev", "‹", false, 25, _first == 0)
		var caption := "%d / %d" % [1 + floori(_first / float(VISIBLE)), pages]
		_ui.center(x + 90, bar + 28, caption, 17, app.LOW, app.bold, 72)
		_ui.btn(Rect2(x + 133, bar, 47, 44), "roster_next", "›", false, 25, bottom >= net.humans)
	if host and not net.preparing:
		_ui.btn(Rect2(x + 192, bar, 208, 44), "room_lock",
			L.t("deployment.open" if net.entry_locked else "deployment.lock"), false, 17)


func _footer(app, x: float, y: float, end: float, host: bool):
	var net = app.net
	var top := y + 570
	_ui.draw_line(Vector2(x, y + 554), Vector2(end, y + 554), app.LINE)
	if _remove > 1:
		var seat: int = net._seats[_remove]
		var name: String = net.member_names[seat]
		if name.is_empty():
			name = L.t("room.player") + " " + str(seat + 1)
		_ui.text_at(x, top + 31, L.t("deployment.ask") % name, 19, app.BONE, app.bold, 0, 510)
		_ui.btn(Rect2(end - 448, top, 212, 51), "remove_cancel", L.t("deployment.cancel"))
		_ui.btn(Rect2(end - 223, top, 223, 51), "remove_yes", L.t("deployment.remove"))
		return
	_ui.btn(Rect2(x, top, 223, 51), "esc", L.t("deployment.cancel" if _manage else "menu.leave_lobby"), false, 17)
	var caption: String
	var tone: Color = app.LOW
	if net.preparing:
		caption = net.load_progress()
		tone = app.GOLD
	elif net.status in [L.t("room.sync_timeout"), L.t("network.invalid_setup")]:
		caption = net.status
		tone = app.RED
	elif not host:
		caption = L.t("menu.the_host_will_start_the_match")
		if net.humans < net.player_limit:
			caption += "  ·  " + L.t("deployment.fill")
	else:
		var bots: int = net.player_limit + net.bot_count - net.humans
		caption = L.t("deployment.count") % [net.humans, bots]
		if net.humans < net.player_limit:
			var hint := "deployment.ally" if net.team_mode == app.Game.COOP and net.humans == 1 else "deployment.fill"
			_ui.center(x + 470, top + 43, L.t(hint), 16, app.LOW, app.body, 428)
			top -= 10
	if host and not net.preparing:
		_ui.center(x + 470, top + 32, caption, 19, tone, app.bold, 432)
		_ui.btn(Rect2(end - 278, y + 570, 278, 51), "begin", L.t("menu.start_match"), true, 20)
	else:
		_ui.center(x + 615, top + 32, caption, 19, tone, app.body, 722)
