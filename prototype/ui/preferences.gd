extends "dialog_layout.gd"
## The same transformed track handles pointer, touch and keyboard changes.
const L = preload("res://i18n/catalog.gd")
const DisplayMode = preload("res://window_mode.gd")
const PANEL_WIDTH := 492
const TRACK_INSET := 96
const TRACK_WIDTH := PANEL_WIDTH - 2 * TRACK_INSET
const ADJUST = {
	"ui": ["menu.ui_scale", 65, 110, 5],
	"text": ["menu.text_size", 90, 115, 5],
	"soft": ["menu.image_softness", 0, 100, 5]
}
const LEVELS = {
	"volume": ["menu.volume", 0, 100, 10],
	"effects": ["menu.effects", 0, 100, 5],
	"music": ["menu.music", 0, 100, 5],
	"ambience": ["menu.ambience", 0, 100, 5],
	"voice": ["voice.volume", 0, 100, 5]
}
const SWITCH = {
	"names": "menu.map_labels",
	"floaters": "menu.floaters",
	"hints": "menu.tips",
	"notices": "menu.news_and_events",
	"day": "menu.day_and_night_cycle",
	"life": "menu.wildlife",
	"compact": "profile.compact"
}
var settings_back = "title"
var audio_tab := false
var discord_tab := false
var display_tab := false
var _track_x := 0.


func open(back: String, audio := false):
	settings_back = back
	audio_tab = audio
	discord_tab = false
	display_tab = false


func draw(owner):
	app = owner
	if app.hotkeys.panel.active:
		app.hotkeys.panel.draw(app, app.hotkeys)
		return
	var bounds := fit(owner, Vector2(PANEL_WIDTH, 680), .695)
	var margin := minf(30., (app.size.x - PANEL_WIDTH * scale) * .5)
	var left: float = app.size.x - margin - PANEL_WIDTH * scale if app.running else margin
	bounds.position.x += (left - box(bounds).position.x) / scale
	if app.running and app.danger():
		var clearance: float = minf(88., app.size.y - 680 * scale - 8.)
		bounds.position.y += maxf(0., (clearance - box(bounds).position.y) / scale)
	var x := bounds.position.x
	var y := bounds.position.y
	_track_x = point(Vector2(x + TRACK_INSET, y)).x
	if not app.running:
		var right := box(bounds).end.x
		app.menu._fog(0, right, Color("081c24e0"), Color("081c2480"))
		app.menu._fog(right, right + 276, Color("081c2480"), Color("081c2400"))
	owner.target(Rect2(Vector2.ZERO, app.size), "block")
	var b := Rect2(x, y, PANEL_WIDTH, 680)
	panel(b, Color("10252efc"), app.LINE, 10)
	app.stroke(box(b.grow(-5)), Color("354747"), 7 * scale)
	text_at(x + 30, y + 52, L.t("menu.settings"), 37, app.BONE, app.head, 0, 203)
	btn(Rect2(x + 248, y + 18, 158, 42), "language", L.t("common.language"), false, 17)
	btn(Rect2(x + 420, y + 18, 46, 42), "esc", "×", false, 23)
	var desktop := DisplayMode.desktop()
	var names := [L.t("menu.game_tab"), L.t("menu.audio_tab"), L.t("keys.tab")]
	var ids := ["settings_game", "settings_audio", "settings_keys"]
	if desktop:
		names.insert(1, L.t("display.tab"))
		ids.insert(1, "settings_display")
		names.append("Discord")
		ids.append("settings_discord")
	var selected := "settings_audio" if audio_tab else "settings_game"
	if desktop and (display_tab or discord_tab):
		selected = "settings_display" if display_tab else "settings_discord"
	var span := (PANEL_WIDTH - 52.) / ids.size()
	for i in ids.size():
		var area := Rect2(x + 26 + span * i, y + 73, span, 50)
		var hot := target(area, ids[i])
		var current: bool = ids[i] == selected
		var tone: Color = app.GOLD if current else app.BONE if hot else app.LOW
		center(area.get_center().x, y + 105, names[i], 18, tone, app.bold, span - 5)
		if hot or current:
			draw_line(Vector2(area.position.x + 10, y + 120),
				Vector2(area.end.x - 10, y + 120), app.GOLD if current else app.LOW, 2.)
	if display_tab and desktop:
		_display(x, y)
	elif discord_tab and desktop:
		_discord(x, y)
	elif audio_tab:
		_switch(x, y + 158, "sound", L.t("menu.all_sounds"))
		_switch(x, y + 199, "mic", L.t("voice.switch"))
		_switch(x, y + 240, "spaced_music", L.t("music.spaced"))
		_divider(x, y + 265)
		var cy := y + 291
		for k in LEVELS:
			_level(x, cy, k)
			cy += 59
	else:
		var cy := y + 162
		for k in ADJUST:
			_adjust(x, cy, k, ADJUST[k], app.options[k])
			cy += 50
		_divider(x, y + 297)
		cy = y + 322
		for k in SWITCH:
			_switch(x, cy, k, L.t(SWITCH[k]))
			cy += 39
	_divider(x, y + 581)
	btn(Rect2(x + 29, y + 602, 202, 49), "reset_options", L.t("menu.reset"), false, 18)
	btn(Rect2(x + 243, y + 602, 220, 49), "esc", L.t("menu.done"), true, 18)


func _dimensions(size: Vector2i) -> String:
	return "%d × %d" % [size.x, size.y]


func _display(x: float, y: float):
	var modes: DisplayMode = app.window_mode
	var screen := modes.window.current_screen
	var current := modes.current()
	var framed := current in ["", DisplayMode.FRAMED]
	text_at(x + 30, y + 163, L.t("display.monitor") % (screen + 1), 19, app.LOW, app.body, 0, 200)
	text_at(x + 461, y + 163, _dimensions(modes.monitor(screen).size),
		19, app.BONE, app.bold, 2, 218)
	_divider(x, y + 186)
	var frame_hint := L.t("display.frame_hint" if current else "display.max_hint")
	_mode_row(x, y + 201, DisplayMode.FRAMED, frame_hint, framed, 148)
	var value: Vector2i = modes.window.size if framed else app.options.window_rect.size
	var label := _dimensions(value) if value.x > 0 else L.t("display.auto")
	if not current:
		label = L.t("display.maximized")
	var smaller := framed and modes.step_size(-1) != Vector2i.ZERO
	var larger := framed and modes.step_size(1) != Vector2i.ZERO
	text_at(x + 75, y + 321, L.t("display.size"), 18, app.BONE if framed else app.DIM,
		app.body, 0, 123)
	btn(Rect2(x + 206, y + 293, 46, 42), "display_smaller", "−", false, 22, not smaller)
	center(x + 330, y + 321, label, 18, app.GOLD if framed else app.DIM, app.bold, 144)
	btn(Rect2(x + 408, y + 293, 46, 42), "display_larger", "+", false, 22, not larger)
	_mode_row(x, y + 359, DisplayMode.BORDERLESS, L.t("display.borderless_hint"),
		current == DisplayMode.BORDERLESS)
	var shortcut: String = app.hotkeys.label(app.hotkeys.bindings["fullscreen"])
	var hint := L.t("display.toggle") % shortcut if shortcut else L.t("display.full_hint")
	_mode_row(x, y + 465, DisplayMode.FULL, hint, current == DisplayMode.FULL)


func _mode_row(x: float, y: float, mode: String, hint: String, selected: bool, height := 96):
	var r := Rect2(x + 23, y, PANEL_WIDTH - 46, height)
	var hot := target(r, "display_" + mode)
	if hot or selected:
		app.draw_rect(box(r), Color("263f44") if hot else Color("1a343d"))
	var dot := Vector2(x + 48, y + 31)
	draw_circle(dot, 10, app.GOLD if selected else app.LOW, false, 2., true)
	if selected:
		draw_circle(dot, 5, app.GOLD, true, -1., true)
	text_at(x + 75, y + 39, L.t("display." + mode), 22, app.GOLD if selected else app.BONE,
		app.bold, 0, 380)
	text_at(x + 75, y + 72, hint, 18, app.LOW, app.body, 0, 380)


func _discord(x: float, y: float):
	_switch(x, y + 163, "discord", L.t("presence.switch"))
	_divider(x, y + 194)
	var state: String = app.discord.status if app.options.discord else "off"
	draw_circle(Vector2(x + 38, y + 230), 5, app.MINT if state in ["active", "connected"] else app.LOW)
	text_at(x + 57, y + 237, L.t("presence." + state), 19, app.BONE, app.bold, 0, 392)
	wrap_text(x + 30, y + 274, L.t("presence.privacy"), 432, 17, app.LOW, 23)
	_divider(x, y + 351)
	text_at(x + 30, y + 394, L.t("presence.overlay"), 23, app.GOLD, app.head, 0, 422)
	var info := "presence.windows" if OS.get_name() == "Windows" else "presence.unsupported"
	wrap_text(x + 30, y + 428, L.t(info), 428, 17, app.BONE, 23)
	btn(Rect2(x + 29, y + 509, 434, 45), "overlay_help", L.t("presence.help"), false, 17)


func _divider(x, y):
	draw_line(Vector2(x + 30, y), Vector2(x + PANEL_WIDTH - 30, y), app.LINE)


func _adjust(x, y, k, row, value: int):
	text_at(x + 30, y + 7, L.t(row[0]), 18, app.BONE, app.body, 0, 242)
	btn(Rect2(x + 279, y - 21, 46, 42), "less_" + k, "−", false, 22, value <= row[1])
	center(x + 371, y + 7, str(value) + "%", 19, app.GOLD, app.bold, 81)
	btn(Rect2(x + 417, y - 21, 46, 42), "more_" + k, "+", false, 22, value >= row[2])


func _switch(x, y, k, caption):
	var on: bool = app.options[k]
	var hover = target(Rect2(x + 23, y - 19, PANEL_WIDTH - 46, 38), "toggle_" + k)
	text_at(x + 30, y + 7, caption, 18, app.GOLD if hover else app.BONE, app.body, 0, 365)
	var rim = app.GOLD if hover else app.LINE if on else Color("465f64")
	panel(Rect2(x + 408, y - 12, 54, 24), Color("574a33") if on else app.DARK, rim, 4, false)
	app.draw_rect(box(Rect2(x + (436 if on else 412), y - 8, 22, 16)), app.GOLD if on else app.DIM)


func _level_at(k: String, px: float) -> int:
	var step: int = LEVELS[k][3]
	var amount := clampf((px - _track_x) / (scale * TRACK_WIDTH), 0., 1.)
	return roundi(amount * 100. / step) * step


func _level(x, y, k: String):
	var key := "level_" + k
	var hover = target(Rect2(x + TRACK_INSET - 14, y + 13, TRACK_WIDTH + 28, 32), key)
	var dragging: bool = app.pressed and app.pressed_id == key
	var value: int = _level_at(k, app.pointer.x) if dragging else app.options[k]
	text_at(x + TRACK_INSET, y + 8, L.t(LEVELS[k][0]), 18, app.BONE, app.body, 0, TRACK_WIDTH - 72)
	text_at(x + PANEL_WIDTH - TRACK_INSET, y + 8, str(value) + "%", 18, app.GOLD, app.bold, 2, 68)
	btn(Rect2(x + 29, y - 2, 46, 44), "less_" + k, "−", false, 22, value == 0)
	btn(Rect2(x + 417, y - 2, 46, 44), "more_" + k, "+", false, 22, value == 100)
	var fill := roundi(TRACK_WIDTH * value * .01)
	var start := Vector2(x + TRACK_INSET, y + 29)
	var tone = app.GOLD if app.options.sound else app.DIM
	app.draw_rect(box(Rect2(start - Vector2(0, 2), Vector2(TRACK_WIDTH, 4))), Color("385255"))
	if fill:
		app.draw_rect(box(Rect2(start - Vector2(0, 2), Vector2(fill, 4))), tone)
	draw_circle(start + Vector2(fill, 0), 10 if dragging or hover else 8, app.BONE if hover else tone)


# Preview on drag, save once on release even when the pointer is outside.
func set_level(key: String, px: float):
	var k := key.trim_prefix("level_")
	if audio_tab and LEVELS.has(k):
		app.set_option(k, _level_at(k, px))


func handle(owner, key: String):
	app = owner
	if app.hotkeys.panel.active and key != "language":
		app.hotkeys.panel.handle(app.hotkeys, key)
	elif key == "settings_keys":
		app.hotkeys.panel.active = true
	elif key == "esc":
		app.open_menu(settings_back)
	elif key in ["settings_game", "settings_audio", "settings_discord", "settings_display"]:
		app.hotkeys.clear_focus()
		audio_tab = key == "settings_audio"
		discord_tab = key == "settings_discord"
		display_tab = key == "settings_display" and DisplayMode.desktop()
	elif display_tab and key.begins_with("display_"):
		var option := key.trim_prefix("display_")
		if option in DisplayMode.MODES:
			app.window_mode.choose(app, option)
		elif option in ["smaller", "larger"]:
			var size: Vector2i = app.window_mode.step_size(-1 if option == "smaller" else 1)
			if size != Vector2i.ZERO:
				app.window_mode.choose(app, DisplayMode.FRAMED, size)
	elif key == "overlay_help" and discord_tab:
		OS.shell_open("https://support.discord.com/hc/articles/217659737")
	elif key == "reset_options":
		app.restore_options()
	elif key == "language":
		app.set_option("language", L.next_code())
	elif key.begins_with("toggle_"):
		var k = key.trim_prefix("toggle_")
		if (audio_tab and k in ["sound", "mic", "spaced_music"]) or (discord_tab and k == "discord") or (
			not audio_tab and not discord_tab and not display_tab and SWITCH.has(k)
		):
			app.set_option(k, not app.options[k])
	elif not display_tab and (key.begins_with("less_") or key.begins_with("more_")):
		var k = key.substr(5)
		var rows = LEVELS if audio_tab else ADJUST
		if rows.has(k):
			var row = rows[k]
			var step = row[3] if key.begins_with("more_") else -row[3]
			app.set_option(k, clampi(int(app.options[k]) + step, row[1], row[2]))
