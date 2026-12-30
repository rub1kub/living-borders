extends SceneTree
## godot --headless --path prototype --script ../tools/server_menu_check.gd -- --silent
## Exercise the real menu renderer and hit targets without peers or a clipboard.
const L = preload("res://i18n/catalog.gd")


class Overlay extends "res://steam_bridge.gd":
	var invited := ""

	func can_invite() -> bool:
		return true

	func invite(code: String) -> bool:
		invited = code
		return true


class Screen extends "res://main.gd":
	var captions := []

	func load_options():
		apply_options()

	func _draw():
		captions.clear()
		super._draw()

	func text_at(x, y, s, sz = 20, c = BONE, f = null, align = 0, ww = -1, outline = 0):
		captions.append(str(s))
		super.text_at(x, y, s, sz, c, f, align, ww, outline)


var app: Screen
var checks := 0
var failed := 0


func _initialize():
	# Retain the engine's shader cache in an already isolated test directory.
	var temp := OS.get_environment("TEMP").replace("\\", "/").trim_suffix("/")
	var prefs := ProjectSettings.globalize_path("user://interface.cfg")
	if temp.is_empty() or not prefs.begins_with(temp + "/") or FileAccess.file_exists(prefs):
		var profile := "server_menu_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
		ProjectSettings.set_setting("application/config/name", profile)
	run.call_deferred()


func check(ok: bool, message: String):
	checks += 1
	if not ok:
		failed += 1
		printerr("FAIL ", L.current, " ", app.options.ui, "% ", app.page, " ", message)


func has(key: String) -> bool:
	return app.buttons.any(func(row): return row[1] == key)


func frame():
	app.queue_redraw()
	await process_frame
	await process_frame
	var screen := Rect2(Vector2.ZERO, app.size)
	for i in app.buttons.size():
		var button = app.buttons[i]
		check(screen.encloses(button[0]), "outside screen " + button[1])
		check(app.hit(button[0].get_center()) == button[1], "unreachable " + button[1])
		for j in i:
			check(not button[0].intersects(app.buttons[j][0]), "overlap " + button[1])
	check(has("esc") or has("remove_cancel"), "back")
	check(not app.captions.any(func(s): return s.begins_with("servers.") or s.begins_with("deployment.")), "untranslated label")


func browser():
	var d = app.directory
	app.page = "servers"
	d.configure("")
	d.rooms.clear()
	d.connected = false
	d.status = L.t("directory.local_only")
	await frame()
	check(has("join_page") and has("server_create") and not has("server_refresh"), "LAN actions")
	check(L.t("menu.join_by_ip") in app.captions and "ID" not in app.captions, "LAN label")
	d.configured = true
	d.busy = true
	d.status = L.t("directory.fetch")
	await frame()
	check(d.status in app.captions and not has("server_refresh"), "fetch")
	d.busy = false
	d.status = L.t("directory.offline")
	await frame()
	check(has("server_refresh") and d.status in app.captions, "retry")
	d.connected = true
	d.status = ""
	await frame()
	check(L.t("servers.empty") in app.captions and not has("server_next"), "no rooms")
	check(L.t("servers.direct") in app.captions and has("join_page"), "invite code or IP")
	for i in 12:
		d.rooms.append({
			"name": ["Ласточка", "Kite", "Ш".repeat(16), "Море", "Player"][i % 5],
			"map": ["america", "custom", "mediterranean", "wall", "random"][i % 5],
			"scale": 9, "team": i % 3, "limit": 12, "bots": i % 5, "code": "ABCD%04d" % i,
			"players": 12 if i == 1 else i + 1, "beacon": i % 2 == 1
		})
	await frame()
	check(has("server_join_ABCD0000") and not has("server_join_ABCD0001"), "open and full")
	check(L.t("servers.full") in app.captions and L.t("servers.custom") in app.captions, "row labels")
	check("ABCD-0000" in app.captions and L.t("teams.coop") in app.captions, "code and format")
	check(has("server_next") and not has("server_prev"), "first page")
	app.menu.handle("server_next")
	await frame()
	check(has("server_join_ABCD0005") and has("server_next") and has("server_prev"), "second page")
	app.menu.handle("server_next")
	await frame()
	check(has("server_join_ABCD0010") and not has("server_next") and has("server_prev"), "last page")
	app.menu.handle("server_prev")
	d.rooms.resize(2)
	await frame()
	check(app.menu.servers.offset == 0 and has("server_join_ABCD0000"), "refresh with fewer rooms")


func room_chat():
	var chat = app.net.comms
	check(has("chat_open") and not chat.opened, "room chat starts folded")
	chat._receive(2, false, "W".repeat(80))
	check(chat.unread == 1 and not chat.opened, "badge does not open the map panel")
	app.tap("chat_open", Vector2.ZERO)
	if not chat.opened:
		check(false, "room chat opens from the lobby")
		return
	chat._field.text = "Привет!"
	await frame()
	check(has("chat_close") and has("chat_send") and has("begin") and not has("chat_team"),
		"start and roster stay available, no team before the match")
	check(chat._messages[0].lines.size() >= 2 and not chat.unread, "long message wraps")
	var area: Rect2 = chat._field.get_rect()
	check(Rect2(Vector2.ZERO, app.size).encloses(area) and app.hit(area.get_center()) == "block" and
		app.buttons.all(func(row): return row[1] == "block" or not row[0].intersects(area)),
		"native editor stays in the preview and never covers any action")
	var original: String = chat._messages[0].author
	app.net.member_names[2] = "New"
	check(chat._messages[0].author == original and original != "New", "vacated seat never rewrites an author")
	chat._receive(0, false, "Сначала на север?" if L.current == "ru" else "Shall we head north?")
	await frame()
	if "--shots" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var folder := OS.get_environment("TEMP").path_join("Godot_Isles")
		DirAccess.make_dir_recursive_absolute(folder)
		var label := "lobby_chat_%s_%d.png" % [L.current, app.options.ui]
		check(root.get_texture().get_image().save_png(folder.path_join(label)) == OK, "save chat layout")
	app.tap("chat_close", Vector2.ZERO)
	chat.clear()
	await frame()


func lobby():
	var net = app.net
	var d = app.directory
	app.page = "lobby"
	net.preparing = false
	net.mode = net.HOST
	net.player_limit = 16
	net.humans = 1
	net.deployment = net.Deployment.new()
	net.deployment.setup(app.room.spots, app.room.plan.pick(16), 9, app.room.tiles)
	net.member_names = PackedStringArray(["Server"])
	net.member_colors = PackedInt32Array([15])
	net.member_flags = ["030e".repeat(120).hex_decode()]
	net._seats = {1: 0}
	net.team_mode = app.Game.TWO_TEAMS
	net.map_scale = 9
	net.map_kind = "random"
	net.map_name = ""
	net.status = ""
	net.local_ip = ""
	app.me = 0
	d.online = true
	d.public_room = false
	d.code = "Q8ABX4N2"
	await frame()
	check(has("invite") and has("begin") and not has("deploy_15"), "start even before guests arrive")
	check("Q8AB-X4N2" in app.captions and "IP" not in app.captions, "code format")
	check(d.invitation(app) in app.captions, "visible code matches invitation")
	check(not has("steam_invite"), "no Steam button without an overlay")
	net.map_kind = "rift"
	await frame()
	check(L.t("atlas.rift") in app.captions and L.t("terrain.rift").replace("\n", " ") in app.captions,
		"the lobby identifies the exact terrain and route after joining")
	net.map_kind = "random"
	var standard = app.steam
	var overlay := Overlay.new()
	app.steam = overlay
	await frame()
	check(has("invite") and has("steam_invite") and L.t("deployment.copy") in app.captions,
		"separate ID and Steam buttons")
	app.menu.handle("steam_invite")
	check(overlay.invited == d.code, "only the raw room ID goes to Steam")
	net.entry_locked = true
	overlay.invited = ""
	await frame()
	app.menu.handle("steam_invite")
	check(not has("invite") and not has("steam_invite") and not overlay.invited, "no invitation when locked")
	net.entry_locked = false
	app.steam = standard
	d._copied_until = Time.get_ticks_msec() + 5000
	net.humans = 16
	for i in range(1, 16):
		net.member_names.append("WW".repeat(8))
		net.member_colors.append(i - 1)
		net.member_flags.append(PackedByteArray() if i % 2 else "030f".repeat(120).hex_decode())
		net._seats[i + 1] = i
	await frame()
	check(has("roster_next") and not has("roster_prev"), "first six players")
	await room_chat()
	app.menu.handle("roster_next")
	app.menu.handle("roster_next")
	await frame()
	check(has("roster_prev") and not has("roster_next") and has("remove_16"), "all players reachable")
	app.menu.handle("remove_16")
	await frame()
	check(has("remove_cancel") and has("remove_yes") and not has("begin"), "moderation confirmation")
	app.menu.handle("esc")
	await frame()
	check(app.page == "lobby" and has("begin"), "back from removal keeps the host connected")
	check(has("begin") and L.t("servers.copied") in app.captions, "ready and copied")
	d._copied_until = 0
	net.preparing = true
	await frame()
	check(not has("begin") and not has("invite") and net.load_progress() in app.captions, "loading")
	net.preparing = false
	net.mode = net.CLIENT
	net.map_name = "W".repeat(240)
	app.me = 1
	await frame()
	check(has("invite") and not has("begin") and net.map_name not in app.captions, "guest")
	d.online = false
	d.code = ""
	net.local_ip = "192.0.2.17"
	await frame()
	check(has("invite") and net.local_ip in app.captions and "ID" not in app.captions, "direct IP")
	net.local_ip = ""
	net.player_limit = 0
	net.status = L.t("network.connecting")
	await frame()
	check(not has("invite") and not has("begin") and net.status in app.captions, "handshake")
	net.mode = net.SOLO


func run():
	if "--small" in OS.get_cmdline_user_args():
		root.mode = Window.MODE_WINDOWED
		root.size = Vector2i(960, 540)
		await process_frame
	app = Screen.new()
	app.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(app)
	app.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for locale in ["ru", "en"]:
		for settings in [[65, 90], [80, 100], [110, 115]]:
			app.options.language = locale
			app.options.ui = settings[0]
			app.options.text = settings[1]
			app.apply_options()
			await browser()
			await lobby()
	app.queue_free()
	await process_frame
	print("Server menu: %d checks, %d failed" % [checks, failed])
	quit(1 if failed else 0)
