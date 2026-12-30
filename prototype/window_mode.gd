extends RefCounted
## An empty preference inherits the launch mode, normally a maximized frame.
const FRAMED := "windowed"
const BORDERLESS := "borderless"
const FULL := "fullscreen"
const MODES := [FRAMED, BORDERLESS, FULL]
const MINIMUM := Vector2i(960, 540)
const PRESETS := [
	MINIMUM, Vector2i(1120, 630), Vector2i(1280, 720), Vector2i(1440, 840),
	Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3200, 1800)
]
var window: Window
var _tracking := false
var _override := false


static func desktop() -> bool:
	return OS.get_name() in ["Windows", "Linux", "macOS"]


func _launch_override() -> bool:
	# Godot consumes window flags before exposing its command line to scripts.
	return (DisplayServer.get_name() == "headless" or "--silent" in OS.get_cmdline_user_args()
		or OS.get_environment("TIDE_QA_USER") != "" or "--script" in OS.get_cmdline_args()
		or window.mode != Window.MODE_MAXIMIZED or window.borderless)


func setup(root: Window, options: Dictionary):
	window = root
	_tracking = false
	if options.window_mode not in MODES:
		options.window_mode = ""
	if options.window_back not in [FRAMED, BORDERLESS]:
		options.window_back = ""
	if not desktop():
		return
	_override = _launch_override()
	if _override or not options.window_mode:
		return
	var screen: int = options.window_screen
	if screen < 0 or screen >= DisplayServer.get_screen_count():
		screen = window.current_screen
	_apply(options.window_mode, screen, options.window_rect)
	_tracking = true


func current() -> String:
	if window.mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]:
		return FULL
	if window.borderless:
		return BORDERLESS
	return "" if window.mode == Window.MODE_MAXIMIZED else FRAMED


func reset():
	if window and desktop() and (_tracking or not _override) and current() != "":
		_apply("", window.current_screen, Rect2i())
	_tracking = false


# Remember a manual move or resize on save and clean exit. A maximized,
# borderless or fullscreen viewport must never overwrite the normal rectangle.
func capture(options: Dictionary) -> bool:
	if not _tracking or window.mode == Window.MODE_MINIMIZED:
		return false
	var mode := current()
	var changed: bool = options.window_screen != window.current_screen or options.window_mode != mode
	options.window_screen = window.current_screen
	options.window_mode = mode
	if mode == FRAMED:
		var r := Rect2i(window.position, window.size)
		changed = changed or options.window_rect != r
		options.window_rect = r
	return changed


func toggle(app):
	choose(app, app.options.window_back if current() == FULL else FULL)


func choose(app, mode: String, size := Vector2i.ZERO):
	if not desktop() or (mode and mode not in MODES):
		return
	var previous := current()
	var options: Dictionary = app.options
	if previous == mode and size == Vector2i.ZERO:
		# A player may already have restored the frame using the title bar.
		_tracking = true
		if capture(options):
			app.save_options()
		return
	if previous == FRAMED:
		options.window_rect = Rect2i(window.position, window.size)
	if mode == FULL:
		options.window_back = previous
	var screen := window.current_screen
	var r: Rect2i = options.window_rect
	if size != Vector2i.ZERO:
		var center := r.get_center() if r.has_area() else _client_area(screen).get_center()
		r = Rect2i(center - size / 2, size)
	_apply(mode, screen, r)
	_tracking = true
	options.window_mode = mode
	options.window_screen = screen
	if mode == FRAMED:
		options.window_rect = Rect2i(window.position, window.size)
	app.save_options()


func monitor(screen: int) -> Rect2i:
	return Rect2i(DisplayServer.screen_get_position(screen), DisplayServer.screen_get_size(screen))


func _client_area(screen: int) -> Rect2i:
	var work := DisplayServer.screen_get_usable_rect(screen)
	if not work.has_area():
		work = monitor(screen)
	var inset := window.position - window.get_position_with_decorations()
	var frame := window.get_size_with_decorations() - window.size
	return Rect2i(work.position + inset.max(Vector2i.ZERO), work.size - frame.max(Vector2i.ZERO))


static func fit_frame(area: Rect2i, rect: Rect2i) -> Rect2i:
	var size := rect.size if rect.has_area() else Vector2i(1280, 720)
	size = size.max(MINIMUM).min(area.size)
	var keep := rect.has_area() and area.intersects(rect)
	var pos := rect.position if keep else area.get_center() - size / 2
	return Rect2i(pos.clamp(area.position, area.end - size), size)


func _apply(mode: String, screen: int, rect: Rect2i):
	window.mode = Window.MODE_WINDOWED
	window.unresizable = false
	window.borderless = mode == BORDERLESS
	if window.current_screen != screen:
		window.current_screen = screen
	match mode:
		FRAMED:
			var frame := fit_frame(_client_area(screen), rect)
			window.size = frame.size
			window.position = frame.position
		BORDERLESS:
			var bounds := monitor(screen)
			window.size = bounds.size
			window.position = bounds.position
			window.unresizable = true
		FULL:
			window.mode = Window.MODE_FULLSCREEN
		_:
			window.mode = Window.MODE_MAXIMIZED


func step_size(step: int) -> Vector2i:
	var mode := current()
	if mode not in ["", FRAMED]:
		return Vector2i.ZERO
	var limit := _client_area(window.current_screen).size
	var actual := window.size
	var next := Vector2i.ZERO
	for size in PRESETS:
		if size.x > limit.x or size.y > limit.y:
			break
		if step < 0:
			if mode == "" or size < actual:
				next = size
		elif mode != "" and size > actual:
			return size
	return next
