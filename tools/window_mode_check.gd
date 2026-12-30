extends "first_input.gd"
## Use an isolated user:// under TIDE_QA_USER and -- --silent [--shots].
## Only a detached Window ever enters fullscreen. The renderer stays offscreen.
const Modes = preload("res://window_mode.gd")
const OFFSCREEN := Vector2i(-24000, -24000)
const SMALL := Vector2i(960, 540)
var test_window: Window


class LeftMonitor extends "res://window_mode.gd":
	func _launch_override() -> bool:
		return false

	func monitor(_screen: int) -> Rect2i:
		return Rect2i(-1920, 100, 1920, 1080)

	func _client_area(_screen: int) -> Rect2i:
		return Rect2i(-1912, 131, 1904, 993)


func snap(label: String, expected := SMALL):
	controls_fit(label)
	if DisplayServer.get_name() == "headless" or "--shots" not in OS.get_cmdline_user_args():
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image.get_size() == expected and root.position == OFFSCREEN, "Physical frame " + label)
	var file := OS.get_environment("TEMP").path_join(label + ".png")
	check(image.save_png(file) == OK, "Saved " + label)


func shortcut(code := KEY_F11):
	# Go through the configured binding without passing an OS shortcut to the host.
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	check(app.hotkeys.input(app, event), "Fullscreen binding handled")
	await frame()


func reloaded() -> Dictionary:
	var data := ConfigFile.new()
	check(data.load(app.PREFS) == OK, "Profile written")
	var options: Dictionary = app.DEFAULTS.duplicate()
	for k in options:
		options[k] = data.get_value("interface", k, options[k])
	return options


func run():
	var clean := OS.get_environment("TIDE_QA_USER").replace("\\", "/")
	var path := ProjectSettings.globalize_path("user://").replace("\\", "/")
	var isolated := clean != "" and path.begins_with(clean + "/")
	if not isolated or "--silent" not in OS.get_cmdline_user_args():
		printerr("Use a private TIDE_QA_USER and --silent")
		quit(1)
		return
	root.mode = Window.MODE_WINDOWED
	root.size = SMALL
	root.position = OFFSCREEN
	await frame()
	var original := Rect2i(root.position, root.size)
	var old := ConfigFile.new()
	old.set_value("interface", "nickname", "Ada")
	old.save("user://interface.cfg")
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	if not app.get_script() or not app.get_script().can_instantiate() or app.menu == null:
		printerr("Could not load the settings scene")
		quit(1)
		return
	await frame()
	check(not app.options.window_mode and Rect2i(root.position, root.size) == original,
		"An older profile leaves the launch geometry alone")
	if DisplayServer.get_name() != "headless":
		var native_area: Rect2i = app.window_mode._client_area(root.current_screen)
		var frame := root.get_size_with_decorations() - root.size
		var usable := DisplayServer.screen_get_usable_rect(root.current_screen)
		check(native_area.size + frame == usable.size and usable.encloses(native_area),
			"Native decorations are inside the work area")
	await button("settings")
	await button("settings_display")
	check(app.menu.preferences.display_tab, "Display tab on desktop")
	for lang in ["ru", "en"]:
		for zoom in [65, 110]:
			app.options.ui = zoom
			app.options.text = 115
			app.options.language = lang
			app.apply_options()
			await frame()
			await snap("display_%s_%d" % [lang, zoom])
	await button("reset_options")
	check(Rect2i(root.position, root.size) == original and not app.options.window_mode,
		"Reset in a QA launch keeps its position and resolution")
	if DisplayServer.get_name() != "headless":
		for wide in [Vector2i(1440, 840), Vector2i(1920, 1080)]:
			root.size = wide
			root.position = OFFSCREEN
			await frame()
			await snap("display_%d" % wide.x, wide)
		root.size = SMALL
		root.position = OFFSCREEN
		await frame()
	var native = app.window_mode
	test_window = Window.new()
	test_window.visible = false
	test_window.mode = Window.MODE_MAXIMIZED
	app.window_mode = LeftMonitor.new()
	app.window_mode.setup(test_window, app.options)
	await exercise()
	app.window_mode = native
	test_window.free()
	await button("settings_audio")
	check(app.menu.preferences.audio_tab and not app.menu.preferences.display_tab, "Audio tab")
	await button("settings_game")
	check(not app.menu.preferences.display_tab and not app.menu.preferences.audio_tab, "Game tab")
	await button("esc")
	check(app.page == "title" and Rect2i(root.position, root.size) == original, "Root unchanged")
	finish()


func exercise():
	var w := test_window
	var modes: Modes = app.window_mode
	var area := modes._client_area(0)
	check(w.mode == Window.MODE_MAXIMIZED, "No saved choice keeps maximized startup")
	await frame()
	await snap("maximized")
	await shortcut()
	check(w.mode == Window.MODE_FULLSCREEN, "F11 from maximized")
	await shortcut()
	check(w.mode == Window.MODE_MAXIMIZED and not w.borderless, "Restore maximized")
	await button("display_smaller")
	check(w.size == Vector2i(1600, 900) and Rect2i(w.position, w.size).get_center()
		== area.get_center(), "First smaller preset is centered and leaves room for the frame")
	await button("reset_options")
	w.mode = Window.MODE_WINDOWED
	w.position = Vector2i(-1700, 220)
	w.size = Vector2i(1280, 720)
	await frame()
	await button("display_windowed")
	check(reloaded().window_rect == Rect2i(w.position, w.size),
		"Choosing a frame already restored by the OS persists its geometry")
	await button("reset_options")
	await button("display_windowed")
	check(w.mode == Window.MODE_WINDOWED and not w.borderless and not w.unresizable,
		"Framed and resizable")
	check(area.encloses(Rect2i(w.position, w.size)), "Window fits on the left monitor")
	await button("display_smaller")
	var small := w.size
	await button("display_larger")
	check(w.size.x > small.x and reloaded().window_rect == Rect2i(w.position, w.size),
		"Both size steps and profile persistence")
	var r := Rect2i(-1550, 210, 1177, 671)
	w.position = r.position
	w.size = r.size
	app.set_option("text", 115)
	var manual := reloaded()
	w.mode = Window.MODE_MAXIMIZED
	modes.setup(w, manual)
	check(modes.current() == Modes.FRAMED and Rect2i(w.position, w.size) == r,
		"Reopen with the manually resized frame")
	await shortcut()
	check(w.mode == Window.MODE_FULLSCREEN and reloaded().window_rect == r,
		"Fullscreen remembers manual position and size")
	await shortcut()
	check(Rect2i(w.position, w.size) == r and modes.current() == Modes.FRAMED, "Restore frame")
	await button("display_borderless")
	check(w.mode == Window.MODE_WINDOWED and w.borderless and w.unresizable
		and Rect2i(w.position, w.size) == modes.monitor(0), "Borderless uses the whole monitor")
	var border := reloaded()
	w.mode = Window.MODE_MAXIMIZED
	w.borderless = false
	modes.setup(w, border)
	check(w.borderless and modes.step_size(1) == Vector2i.ZERO,
		"Borderless survives a fresh launch and locks the size controls")
	await snap("borderless")
	await shortcut()
	var saved := reloaded()
	check(w.mode == Window.MODE_FULLSCREEN and saved.window_back == Modes.BORDERLESS,
		"F11 remembers borderless")
	var guard := Modes.new()
	w.mode = Window.MODE_WINDOWED
	guard.setup(w, saved)
	check(w.mode == Window.MODE_WINDOWED, "QA flags override saved fullscreen")
	modes.setup(w, saved)
	check(w.mode == Window.MODE_FULLSCREEN, "Fullscreen survives a fresh launch")
	await shortcut()
	check(w.borderless and Rect2i(w.position, w.size) == modes.monitor(0), "Return to borderless")
	await button("display_fullscreen")
	await snap("fullscreen")
	await button("display_windowed")
	check(not w.unresizable and not w.borderless and Rect2i(w.position, w.size) == r,
		"Direct return from fullscreen to the framed window")
	check(app.hotkeys.assign("fullscreen", KEY_F9), "Remap fullscreen")
	await shortcut(KEY_F9)
	check(w.mode == Window.MODE_FULLSCREEN, "Remapped shortcut activates fullscreen")
	await shortcut(KEY_F9)
	check(Rect2i(w.position, w.size) == r, "Remapped shortcut restores the frame")
	manual.window_rect = Rect2i(2000, 20, 4000, 2200)
	manual.window_screen = 9999
	modes.setup(w, manual)
	check(Rect2i(w.position, w.size) == area, "Missing monitor and oversized window fallback")
	await button("display_fullscreen")
	await button("reset_options")
	saved = reloaded()
	check(w.mode == Window.MODE_MAXIMIZED and not w.borderless and not saved.window_mode
		and saved.window_screen == -1 and saved.window_rect == Rect2i() and not saved.window_back
		and saved.nickname == "Ada", "Reset restores desktop defaults and keeps the profile")
