extends RefCounted
## Physical key positions are stable across keyboard layouts. A binding only
## conflicts with another if an actual game screen can use both.
const L = preload("res://i18n/catalog.gd")
const PATH := "user://_keys.cfg"
const MODS := KEY_MASK_CTRL | KEY_MASK_SHIFT | KEY_MASK_ALT | KEY_MASK_META
const FIELD := 1
const PLAN := 2
const CLAIM := 4
const DRAFT := 8
const ARMY := 16
const DIP := 32
const COUNTRY := 64
const PROGRESS := 128
const LAYERS := 256
const INFO := 512
const ATLAS := 1024
const EDIT := 2048
const WATCH := 4096
const OTHER := 8192
const PLAY := FIELD | PLAN | CLAIM
const LIVE := PLAY | DRAFT | ARMY | DIP | COUNTRY | PROGRESS | LAYERS | INFO
const EVERY := LIVE | ATLAS | EDIT | WATCH | OTHER
const POPUPS := {
	"draft": DRAFT, "army": ARMY, "diplomacy": DIP, "country": COUNTRY,
	"progress": PROGRESS, "layers": LAYERS, "plans": PLAN
}
const SPECIAL := {KEY_SPACE: "space", KEY_LEFT: "left", KEY_RIGHT: "right", KEY_UP: "up", KEY_DOWN: "down"}
const MODIFIERS := {KEY_SHIFT: KEY_MASK_SHIFT, KEY_CTRL: KEY_MASK_CTRL, KEY_META: KEY_MASK_META, KEY_ALT: KEY_MASK_ALT}
const GROUPS := {
	"match": [
		["pause", KEY_SPACE, LIVE | WATCH],
		["speed", KEY_T, LIVE | WATCH],
		["hud", KEY_F2, LIVE],
		["fullscreen", KEY_F11, EVERY],
		["army", KEY_A, LIVE],
		["news", KEY_TAB, LIVE],
		["stock", KEY_O, LIVE],
		["progress", KEY_P, LIVE],
		["cards", KEY_C, LIVE],
		["book", KEY_MASK_SHIFT | KEY_C, FIELD | DRAFT]
	],
	"map": [
		["pan_up", KEY_UP, (LIVE & ~LAYERS) | WATCH],
		["pan_down", KEY_DOWN, (LIVE & ~LAYERS) | WATCH],
		["pan_left", KEY_LEFT, (LIVE & ~LAYERS) | WATCH],
		["pan_right", KEY_RIGHT, (LIVE & ~LAYERS) | WATCH],
		["plus", KEY_EQUAL, PLAY | WATCH],
		["minus", KEY_MINUS, PLAY | WATCH],
		["normal", KEY_0, PLAY | WATCH],
		["home", KEY_HOME, PLAY | WATCH | ARMY | INFO],
		["focus", KEY_F, FIELD],
		["context", KEY_Q, FIELD]
	],
	"layers": [
		["layers", KEY_L, FIELD | LAYERS],
		["layer_0", KEY_1, LAYERS],
		["layer_1", KEY_2, LAYERS],
		["layer_2", KEY_3, LAYERS],
		["layer_3", KEY_4, LAYERS],
		["layer_4", KEY_5, LAYERS],
		["layer_5", KEY_6, LAYERS],
		["weather", KEY_W, LAYERS],
		["resource_0", KEY_MASK_SHIFT | KEY_1, LAYERS],
		["resource_1", KEY_MASK_SHIFT | KEY_2, LAYERS],
		["resource_2", KEY_MASK_SHIFT | KEY_3, LAYERS],
		["resource_3", KEY_MASK_SHIFT | KEY_4, LAYERS]
	],
	"build": [
		["construct", KEY_B, FIELD | PLAN],
		["plan_page", KEY_N, FIELD | PLAN | DRAFT | INFO],
		["slot_0", KEY_1, FIELD | PLAN],
		["slot_1", KEY_2, FIELD | PLAN],
		["slot_2", KEY_3, FIELD | PLAN],
		["slot_3", KEY_4, FIELD | PLAN],
		["slot_4", KEY_5, FIELD | PLAN],
		["plan_ok", KEY_ENTER, PLAN],
		["plan_locate", KEY_F, PLAN],
		["plan_upgrade", KEY_U, FIELD],
		["build1", KEY_MASK_CTRL | KEY_MASK_SHIFT | KEY_1, FIELD],
		["build2", KEY_MASK_CTRL | KEY_MASK_SHIFT | KEY_2, FIELD],
		["build3", KEY_MASK_CTRL | KEY_MASK_SHIFT | KEY_3, FIELD]
	],
	"works": [
		["plan_tool_1", KEY_MASK_SHIFT | KEY_1, FIELD | PLAN],
		["plan_tool_2", KEY_MASK_SHIFT | KEY_2, FIELD | PLAN],
		["plan_tool_3", KEY_MASK_SHIFT | KEY_3, FIELD | PLAN],
		["plan_tool_4", KEY_MASK_SHIFT | KEY_4, FIELD | PLAN],
		["plan_tool_5", KEY_MASK_SHIFT | KEY_5, FIELD | PLAN],
		["plan_tool_6", KEY_MASK_SHIFT | KEY_6, FIELD | PLAN],
		["plan_tool_7", KEY_MASK_SHIFT | KEY_7, FIELD | PLAN],
		["plan_tool_8", KEY_MASK_SHIFT | KEY_8, FIELD | PLAN],
		["plan_tool_9", KEY_MASK_SHIFT | KEY_9, FIELD | PLAN],
		["plan_tool_10", KEY_MASK_SHIFT | KEY_0, FIELD | PLAN],
		["plan_tool_11", KEY_MASK_SHIFT | KEY_MINUS, FIELD | PLAN]
	],
	"orders": [
		["claim_ok", KEY_ENTER, CLAIM],
		["confirm", KEY_MASK_CTRL | KEY_ENTER, FIELD],
		["bridgehead", KEY_Z, FIELD],
		["march_choose", KEY_X, FIELD | ARMY],
		["march_less", KEY_BRACKETLEFT, FIELD],
		["march_more", KEY_BRACKETRIGHT, FIELD],
		["march_siege", KEY_S, FIELD],
		["defend", KEY_R, FIELD],
		["rally", KEY_MASK_SHIFT | KEY_R, FIELD],
		["reinforce", KEY_MASK_SHIFT | KEY_F, FIELD],
		["move", KEY_M, FIELD],
		["relocate_home", KEY_MASK_SHIFT | KEY_M, FIELD]
	],
	"army": [
		["alert", KEY_J, LIVE],
		["army_fronts", KEY_F, ARMY],
		["army_produce", KEY_W, ARMY],
		["army_history", KEY_H, ARMY],
		["army_details", KEY_I, ARMY],
		["army_prev", KEY_BRACKETLEFT, ARMY],
		["army_next", KEY_BRACKETRIGHT, ARMY],
		["guard", KEY_G, ARMY],
		["record", KEY_ENTER, ARMY],
		["battle_report", KEY_Y, FIELD]
	],
	"queue": [
		["muster_line_0", KEY_1, ARMY],
		["muster_line_1", KEY_2, ARMY],
		["muster_line_2", KEY_3, ARMY],
		["muster_add", KEY_MASK_SHIFT | KEY_ENTER, ARMY],
		["muster_auto", KEY_MASK_SHIFT | KEY_A, ARMY],
		["muster_cancel", KEY_DELETE, ARMY],
		["muster_build", KEY_B, ARMY],
		["army_plant", KEY_MASK_SHIFT | KEY_P, FIELD],
		["navy_0", KEY_MASK_CTRL | KEY_1, FIELD],
		["navy_1", KEY_MASK_CTRL | KEY_2, FIELD],
		["navy_2", KEY_MASK_CTRL | KEY_3, FIELD]
	],
	"players": [
		["chat_open", KEY_ENTER, FIELD],
		["chat_all_open", KEY_MASK_SHIFT | KEY_ENTER, FIELD],
		["chat_team_open", KEY_MASK_CTRL | KEY_T, FIELD],
		["chat_pin", KEY_H, FIELD],
		["chat_guard", KEY_MASK_SHIFT | KEY_H, FIELD],
		["chat_attack", KEY_MASK_CTRL | KEY_H, FIELD],
		["voice_all", KEY_V, FIELD],
		["voice_team", KEY_G, FIELD]
	],
	"envoys": [
		["diplomacy", KEY_D, FIELD | COUNTRY],
		["envoy_inspect", KEY_I, DIP],
		["envoy_previous", KEY_BRACKETLEFT, DIP],
		["envoy_next", KEY_BRACKETRIGHT, DIP],
		["envoy_tab0", KEY_1, DIP],
		["envoy_tab1", KEY_2, DIP],
		["envoy_tab2", KEY_3, DIP]
	],
	"cards": [
		["take_0", KEY_1, DRAFT],
		["take_1", KEY_2, DRAFT],
		["take_2", KEY_3, DRAFT],
		["train_0", KEY_1, PROGRESS],
		["train_1", KEY_2, PROGRESS],
		["train_2", KEY_3, PROGRESS]
	],
	"editor": [
		["edit", KEY_E, ATLAS],
		["new_seed", KEY_R, ATLAS],
		["use_map", KEY_ENTER, ATLAS],
		["undo", KEY_MASK_CTRL | KEY_Z, EDIT],
		["redo", KEY_MASK_CTRL | KEY_Y, EDIT],
		["save", KEY_MASK_CTRL | KEY_S, EDIT],
		["bucket", KEY_B, EDIT],
		["size_down", KEY_BRACKETLEFT, EDIT],
		["size_up", KEY_BRACKETRIGHT, EDIT]
	],
	"terrain": [
		["brush_0", KEY_1, EDIT],
		["brush_1", KEY_2, EDIT],
		["brush_2", KEY_3, EDIT],
		["brush_3", KEY_4, EDIT],
		["brush_4", KEY_5, EDIT],
		["brush_5", KEY_6, EDIT]
	],
	"menu": [
		["solo", KEY_S, OTHER],
		["online", KEY_N, OTHER],
		["settings", KEY_O, OTHER],
		["profile", KEY_P, OTHER],
		["atlas", KEY_M, OTHER],
		["settings_keys", KEY_K, OTHER],
		["rules", KEY_F1, OTHER],
		["server_create", KEY_C, OTHER],
		["join_page", KEY_J, OTHER],
		["server_refresh", KEY_R, OTHER],
		["invite", KEY_I, OTHER],
		["roster_manage", KEY_U, OTHER]
	],
	"navigation": [
		["menu_next", KEY_TAB, OTHER],
		["menu_prev", KEY_MASK_SHIFT | KEY_TAB, OTHER],
		["menu_use", KEY_ENTER, OTHER],
		["nav_next", KEY_F6, EVERY],
		["nav_prev", KEY_MASK_SHIFT | KEY_F6, EVERY],
		["nav_use", KEY_F7, EVERY]
	]
}

var panel = preload("res://ui/hotkeys.gd").new()
var bindings := {}
var _defaults := {}
var _scopes := {}
var _lookup := {}
var _spent_scan := 0
var _spent_at := 0
var _hover := ""
var _since := 0
var _focus := ""
var _focus_rect := Rect2()
var _drawn := []


func _init():
	for rows in GROUPS.values():
		for row in rows:
			_defaults[row[0]] = row[1]
			_scopes[row[0]] = row[2]
	_index(_defaults.duplicate())


func _index(values: Dictionary):
	bindings = values
	_lookup.clear()
	for id in bindings:
		var code: int = bindings[id]
		if code:
			if not _lookup.has(code):
				_lookup[code] = []
			_lookup[code].append(id)
	# Retain the editor's alternate redo gesture until explicitly rebound.
	var alternate := KEY_MASK_CTRL | KEY_MASK_SHIFT | KEY_Z
	if bindings.redo == _defaults.redo and conflicts("redo", alternate).is_empty():
		if not _lookup.has(alternate):
			_lookup[alternate] = []
		_lookup[alternate].append("redo")


static func valid(code: Variant) -> bool:
	if not code is int or code < 0 or code & ~(MODS | KEY_CODE_MASK):
		return false
	var key: int = code & KEY_CODE_MASK
	return code == 0 or (
		key not in MODIFIERS and key not in [0, KEY_UNKNOWN, KEY_ESCAPE, KEY_KP_ENTER]
		and not OS.get_keycode_string(key).is_empty()
	)


func load_bindings():
	var prefs := ConfigFile.new()
	var config := _defaults.duplicate()
	if prefs.load(PATH) == OK:
		for id in config:
			var stored = prefs.get_value("bindings", id, config[id])
			if valid(stored):
				config[id] = stored
	# A newer build may introduce a default which collides with a saved key.
	# Keep the player's binding and leave that new action unassigned.
	var used := {}
	for custom in [true, false]:
		for id in config:
			var code: int = config[id]
			if not code or (code != _defaults[id]) != custom:
				continue
			var mask: int = used.get(code, 0)
			if mask & _scopes[id]:
				config[id] = 0
			else:
				used[code] = mask | _scopes[id]
	_index(config)


func conflicts(id: String, code: int) -> Array:
	var found := []
	if code:
		for other in bindings:
			if other != id and bindings[other] == code and _scopes[other] & _scopes[id]:
				found.append(other)
	return found


func _save(values: Dictionary) -> bool:
	var prefs := ConfigFile.new()
	for id in values:
		if _defaults[id] != values[id]:
			prefs.set_value("bindings", id, values[id])
	if prefs.save(PATH) != OK:
		return false
	_index(values)
	return true


func assign(id: String, code: int, replace := false) -> bool:
	if not bindings.has(id) or not valid(code):
		return false
	var next := bindings.duplicate()
	for other in conflicts(id, code):
		if not replace:
			return false
		next[other] = 0
	next[id] = code
	return _save(next)


func reset() -> bool:
	return _save(_defaults.duplicate())


static func physical(e: InputEventKey) -> int:
	var code := int(e.physical_keycode if e.physical_keycode else e.keycode) & KEY_CODE_MASK
	return KEY_ENTER if code == KEY_KP_ENTER else code


static func chord(e: InputEventKey) -> int:
	var mods := int(e.get_modifiers_mask()) & MODS
	if OS.get_name() == "macOS" and mods & KEY_MASK_META:
		mods = (mods & ~KEY_MASK_META) | KEY_MASK_CTRL
	return physical(e) | mods


func label(code: int) -> String:
	if not code:
		return ""
	var result := ""
	if code & KEY_MASK_CTRL:
		result += "Cmd+" if OS.get_name() == "macOS" else "Ctrl+"
	if code & KEY_MASK_META:
		result += "Meta+"
	if code & KEY_MASK_ALT:
		result += "Alt+"
	if code & KEY_MASK_SHIFT:
		result += "Shift+"
	var key := code & KEY_CODE_MASK
	if key in SPECIAL:
		return result + L.t("keys." + SPECIAL[key])
	return result + (String.chr(key) if key >= 33 and key <= 126 else OS.get_keycode_string(key))


func prefix(id: String) -> String:
	return label(bindings[id]) + " · " if bindings[id] else ""


func help(solo: bool) -> String:
	var parts := PackedStringArray([L.t("keys.help")])
	for id in ["pause", "hud", "fullscreen"]:
		if bindings[id] and (id != "pause" or solo):
			parts.append(label(bindings[id]) + " — " + L.t("keys.help_" + id))
	return "   ·   ".join(parts)


func _scope(app) -> int:
	match app.page:
		"watch": return WATCH
		"atlas": return EDIT if app.atlas.editing else ATLAS
		"":
			if app.popup:
				return POPUPS.get(app.popup, INFO)
			return PLAN if app.builder.active else CLAIM if app.quote else FIELD
	return OTHER


func action(app, e: InputEventKey) -> String:
	var code := chord(e)
	if not _lookup.has(code):
		return ""
	var scope := _scope(app)
	for id in _lookup[code]:
		if _scopes[id] & scope:
			return id
	return ""


static func _typing(app) -> bool:
	var focused = app.get_viewport().gui_get_focus_owner()
	return focused is LineEdit or focused is TextEdit


func pan(app) -> Vector2:
	if app.net.comms.opened or _typing(app) or (app.popup and app.popup not in app.SIDE_PANELS):
		return Vector2.ZERO
	var mods := 0
	for key in MODIFIERS:
		if Input.is_key_pressed(key):
			mods |= MODIFIERS[key]
	if OS.get_name() == "macOS" and mods & KEY_MASK_META:
		mods = (mods & ~KEY_MASK_META) | KEY_MASK_CTRL
	var vector := Vector2.ZERO
	for direction in ["pan_left", "pan_right", "pan_up", "pan_down"]:
		var code: int = bindings[direction]
		if code and (code & MODS) == mods and Input.is_physical_key_pressed(code & KEY_CODE_MASK):
			match direction:
				"pan_left": vector.x -= 1
				"pan_right": vector.x += 1
				"pan_up": vector.y -= 1
				"pan_down": vector.y += 1
	for pad in Input.get_connected_joypads():
		var axis := Vector2(Input.get_joy_axis(pad, JOY_AXIS_LEFT_X), Input.get_joy_axis(pad, JOY_AXIS_LEFT_Y))
		if axis.length_squared() > .25:
			vector += axis
		for i in 4:
			if Input.is_joy_button_pressed(pad, JOY_BUTTON_DPAD_UP + i):
				vector += [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT][i]
	return vector.limit_length()

# Only enabled, unobstructed controls qualify. The same app.tap path takes
# care of quotes, wallet checks and server-side validation as for the mouse.
func _target(app, code: String, numbered := false) -> String:
	var hover: String = app.hit(app.pointer)
	var first := ""
	for entry in app.buttons:
		var key: String = entry[1]
		if numbered:
			if not key.begins_with(code) or not key.trim_prefix(code).is_valid_int():
				continue
		elif key != code:
			continue
		if app.hit(entry[0].get_center()) == key:
			if key == hover or not numbered:
				return key
			if not first:
				first = key
	return first


func _resolve(app, id: String) -> String:
	if id == "claim_ok" and _target(app, "claim_city"):
		return "claim_city"
	if id == "plan_page" and app.popup == "plans":
		return id
	if id == "confirm":
		var choice := _target(app, "specialize_", true)
		if choice:
			return choice
	if id == "bridgehead":
		var route := _target(app, "restore_", true)
		if route:
			return route
	if id == "army_plant":
		return _target(app, "army_plant_", true)
	if id == "alert" and app.combat.current >= 0:
		# A row in the army list is an explicit destination. A map marker
		# passing under the pointer must not redirect the urgent shortcut.
		if app.popup == "army":
			var over: String = app.hit(app.pointer)
			if over and _target(app, "alert", true) == over:
				return over
		var site: int = app.combat.current
		var advance: bool = app.selected == site and app.combat.next >= 0
		var target_id := ("front_next" + str(app.combat.next)) if advance else ("alert" + str(site))
		if _target(app, target_id):
			return target_id
	if id == "defend" and _target(app, id):
		# Calling reserves and borrowing town guards spend different troops.
		# Keep this order independent of a shifting panel under the pointer.
		return id
	if id in ["defend", "rally"]:
		var help := _target(app, "dispatch" if id == "defend" else "relief", true)
		if help:
			return help
	if id in ["alert", "record", "rally"]:
		return _target(app, "record_" if id == "record" else id, true)
	if id in ["muster_add", "muster_auto", "muster_cancel", "muster_build"]:
		return _target(app, id + "_" + str(app.army.line))
	if id.begins_with("take_"):
		var hand: Array = app.almanac.shown_hand
		var slot := int(id.right(1))
		return _target(app, "take" + str(hand[slot])) if hand.size() == 3 else ""
	if id == "construct" or id.begins_with("slot_") or id.begins_with("plan_tool_"):
		if app.spectating or app.builder.source >= 0:
			return ""
		if id.begins_with("slot_"):
			var tool: int = app.builder.shortcut(int(id.right(1)))
			return "construct" if tool == 0 else "plan_tool_" + str(tool)
		# A blueprint is a preview, including when selected from the catalogue.
		return id
	if id == "diplomacy":
		var g = app.game
		var f: int = app.partner if app.popup == "country" else -1
		if f < 0 and app.selected >= 0:
			f = g.s.who[app.selected]
		if f < 0 or f == app.me or not g.alive(f):
			var pending := _target(app, "talk", true)
			if pending:
				return pending
			for other in g.seats:
				if other != app.me and g.alive(other):
					f = other
					break
		return "talk" + str(f) if f >= 0 and f != app.me and g.alive(f) else ""
	if id in ["army", "progress", "news", "stock", "cards", "layers"]:
		if app.popup == id or (id == "cards" and app.popup in ["book", "draft"]):
			return "esc"
	if id == "home" and app.popup == "army":
		return "home"
	if id == "book" and not app.popup:
		return "book"
	if id in ["pause", "speed"] and app.net.mode == app.net.SOLO:
		return id
	return _target(app, id)


func _commits(id: String) -> bool:
	return id in [
		"plan_ok", "claim_ok", "confirm", "plan_upgrade", "defend", "rally", "guard",
		"muster_add", "muster_auto", "muster_cancel", "save"
	] or id.begins_with("take_") or id.begins_with("train_") or id.begins_with("navy_")


# A ring exists only after explicit keyboard navigation. The displayed
# controls are authoritative, including modal occlusion and disabled states.
func clear_focus():
	_focus = ""
	_focus_rect = Rect2()


func _screen(app) -> Array:
	var stamp := [app.page, app.popup, app.selected, app.partner, _scope(app)]
	if app.page == "settings":
		stamp.append_array([panel.active, panel.section, panel.capturing(),
			app.menu.preferences.audio_tab, app.menu.preferences.discord_tab])
	elif app.page == "atlas":
		stamp.append(app.atlas.choosing_saved)
	elif app.page == "":
		stamp.append_array([app.builder.picked, app.builder.kind, app.army.tab, app.army.line])
		if app.popup == "draft":
			stamp.append(app.almanac.revision)
	return stamp


func _visible(app, key: String, r: Rect2) -> bool:
	var p := r.get_center()
	return r.has_area() and Rect2(Vector2.ZERO, app.size).has_point(p) and app.hit(p) == key


func _field(app, key := "@field"):
	if key == "@address":
		return app.addr if app.page == "join" else null
	match app.page:
		"atlas": return app.atlas.field
		"profile", "setup", "network", "join": return app.profile.field
	return null


func _valid_focus(app) -> bool:
	if _focus in ["@field", "@address"]:
		var editor = _field(app, _focus)
		return editor != null and editor.visible and editor.get_rect() == _focus_rect
	if not _focus or not _visible(app, _focus, _focus_rect):
		return false
	for row in app.buttons:
		if row[1] == _focus and row[0] == _focus_rect:
			return true
	return false


func _outline(app):
	var current := _screen(app)
	if _focus and (current != _drawn or app.net.comms.opened or _typing(app) or not _valid_focus(app)):
		clear_focus()
	_drawn = current
	if _focus:
		# The dark under-stroke keeps the thin edge visible on gold buttons.
		var edge := _focus_rect.grow(2)
		app.stroke(edge, app.DARK, 4, 4)
		app.stroke(edge, app.BONE, 4, 2)


func _navigate(app, id: String, scan: int, now: int):
	if _drawn != _screen(app) or (app.page == "atlas" and app.atlas.painting):
		clear_focus()
		return
	if id.ends_with("_use"):
		if _valid_focus(app):
			var target := _focus
			var center := _focus_rect.get_center()
			clear_focus()
			_spent_scan = scan
			_spent_at = now
			if target in ["@field", "@address"]:
				_field(app, target).grab_focus()
			else:
				app.tap(target, center)
		else:
			clear_focus()
		return
	var choices := {}
	if app.page == "join" and app.addr.visible:
		choices["@address"] = app.addr.get_rect()
	var editor = _field(app)
	if editor != null and editor.visible:
		choices["@field"] = editor.get_rect()
	for row in app.buttons:
		var r: Rect2 = row[0]
		var key: String = row[1]
		if key in ["", "block", "voice_all", "voice_team", "recap_chart"] or key.begins_with("level_"):
			continue
		# The layers sheet intercepts all other HUD taps while open.
		if app.popup == "layers" and key not in ["layers", "weather"] and not (
			key.begins_with("layer_") or key.begins_with("resource_") or key.begins_with("alert")
		):
			continue
		# Skip click-away backdrops. For two targets with the same
		# action prefer a keycap to its label, and Done to the corner X.
		if r.size == app.size or not _visible(app, key, r):
			continue
		if choices.has(key):
			if key == "esc":
				choices.erase(key)
			elif not key.begins_with("key_bind_"):
				continue
		choices[key] = r
	if choices.is_empty():
		clear_focus()
		return
	var ids := choices.keys()
	var step := -1 if id.ends_with("_prev") else 1
	var index := ids.find(_focus)
	if index < 0:
		# Start in the newly opened sheet. The uncovered HUD remains reachable.
		index = ids.find("close") - 1 if step > 0 and app.popup and "close" in ids else (-1 if step > 0 else 0)
	_focus = ids[posmod(index + step, ids.size())]
	_focus_rect = choices[_focus]


func input(app, e: InputEventKey) -> bool:
	if not e.pressed:
		return app.mic.input(app, e)
	var scan := physical(e)
	var now := Time.get_ticks_msec()
	if app.net.comms.opened:
		# Never let a printable key (including a reassigned F2) leak into play.
		return app.net.comms.input(app, e)
	# Never submit an editor via a double press that opened it. Ordinary
	# text from a new press belongs to the native editor immediately.
	if _spent_scan and scan == _spent_scan:
		if e.echo or (now - _spent_at < 225 and (scan == KEY_ENTER or not _typing(app))):
			return true
		_spent_scan = 0
	if app.page == "settings" and panel.listening():
		return panel.capture(self, e)
	if scan == KEY_ESCAPE:
		clear_focus()
		if not e.echo:
			if app.page == "atlas" and app.atlas.field.has_focus():
				app.atlas.field.release_focus()
			else:
				app.tap("esc", app.pointer)
		return true
	if _typing(app):
		# The nickname editor moves focus to the address on submission.
		# Its second Enter must not also connect to the server.
		if scan == KEY_ENTER and app.page == "join" and app.profile.field.has_focus():
			_spent_scan = scan
			_spent_at = now
		return false
	var id := action(app, e)
	# In a room the chat shortcut is safe without menu focus. Tab + Enter
	# must still activate the selected menu item, including Start.
	if app.page == "lobby" and not _focus and not app.pressed and id in ["", "menu_use"]:
		if chord(e) in [bindings.chat_open, bindings.chat_all_open] and chord(e) and _target(app, "chat_open"):
			if not e.echo:
				app.tap("chat_open", app.pointer)
			return true
	if not id:
		return false
	if e.echo:
		return true
	_spent_scan = 0
	var navigation := id.begins_with("menu_") or id.begins_with("nav_")
	if app.page == "settings" and panel.capturing() and not navigation:
		return true
	if not navigation:
		clear_focus()
	if id == "fullscreen":
		app.window_mode.toggle(app)
		return true
	if id == "hud":
		app.clear_claim()
		app.builder.close()
		app.hidden_hud = not app.hidden_hud
		app.selected = -1
		app.popup = ""
		app.moving = -1
		app.pressed = false
		app.drag = false
		return true
	if app.pressed or app.sketching or (app.page == "profile" and app.profile.painting) or (app.hidden_hud and not app.page):
		return false
	if id in ["voice_all", "voice_team"]:
		return app.mic.input(app, e)
	if navigation:
		_navigate(app, id, scan, now)
		return true
	if _scope(app) == OTHER:
		# A menu shortcut opens a screen. Launching a match, joining or
		# publishing still requires selecting the actual confirmation.
		if _drawn != _screen(app) or (id == "solo" and app.page != "title") or not _target(app, id):
			return false
		_spent_scan = scan
		_spent_at = now
		app.tap(id, app.pointer)
		return true
	if id.begins_with("chat_"):
		return app.net.comms.input(app, e, id)
	if app.page == "watch":
		return app.demo.keypress(app, id)
	if app.page == "atlas":
		if not app.atlas.painting and _target(app, id):
			app.tap(id, app.pointer)
		return true
	if app.page != "":
		return false
	if id == "context":
		app.context_at(app.pointer)
		return true
	var key := _resolve(app, id)
	if not key:
		return false
	if _commits(id):
		_spent_scan = scan
		_spent_at = now
	app.tap(key, app.pointer)
	return true


func _hint_id(app, key: String) -> String:
	if key == "claim_city":
		return "claim_ok"
	if key.begins_with("specialize_") and key != "specialize_back":
		return "confirm"
	if key in ["watch_pause", "watch_speed", "watch_fit"]:
		return {"watch_pause": "pause", "watch_speed": "speed", "watch_fit": "normal"}[key]
	# Only advertise an order on the button this binding actually invokes.
	if key.begins_with("dispatch") or key == "defend":
		return "defend" if _resolve(app, "defend") == key else ""
	if key.begins_with("front_next") or key.begins_with("alert"):
		return "alert" if _resolve(app, "alert") == key else ""
	if key.begins_with("relief") or key.begins_with("rally"):
		return "rally" if _resolve(app, "rally") == key else ""
	for prefix_id in ["talk", "record_"]:
		if key.begins_with(prefix_id) and key.trim_prefix(prefix_id).is_valid_int():
			return "diplomacy" if prefix_id == "talk" else prefix_id.trim_suffix("_")
	if key.begins_with("army_plant_"):
		return "army_plant"
	if key.begins_with("muster_") and not key.begins_with("muster_line_"):
		return key.left(-2)
	if key.begins_with("take"):
		var slot: int = app.almanac.shown_hand.find(int(key.trim_prefix("take")))
		return "take_" + str(slot)
	if key == "construct" or key.begins_with("plan_tool_"):
		var k := 0 if key == "construct" else int(key.trim_prefix("plan_tool_"))
		for i in 5:
			if app.builder.shortcut(i) == k and bindings["slot_" + str(i)]:
				return "slot_" + str(i)
	return key


func focused(key: String) -> bool:
	return _focus == key


func plan_label(app, key: String) -> String:
	var id := _hint_id(app, key)
	var code: int = bindings.get(id, 0)
	return label(code) if code and app.options.hints else ""


func hint(app):
	_outline(app)
	if not app.options.hints or _focus or app.pressed or app.net.comms.opened:
		_hover = ""
		return
	var key: String = app.hit(app.pointer)
	var now := Time.get_ticks_msec()
	if _hover != key:
		_hover = key
		_since = now
		return
	if key in ["", "block", "voice_all", "voice_team"] or now - _since < 490 or _typing(app):
		return
	if key == "construct" or key.begins_with("plan_tool_"):
		return # The building preview already includes its current binding.
	if key == "solo" and app.page != "title":
		return
	var id := _hint_id(app, key)
	if not bindings.get(id, 0) or not (_scopes[id] & _scope(app)):
		return
	var text := label(bindings[id])
	var scale := maxf(.3, app.get_viewport_transform().y.y)
	var font := maxf(16., 11. / scale)
	var px: int = app.font_pixels(font, scale)
	var width := ceilf(app.bold.get_string_size(text, 0, -1, px).x / scale) + 20.
	var size := Vector2(width, maxf(30., ceilf(px * 1.6 / scale) + 6.))
	var box := _hint_box(app, key, size)
	if box.has_area():
		app.panel(box, app.INK, app.LINE, 4, false)
		var p := box.get_center()
		app.center(p.x, p.y + px * .34 / scale, text, font, app.BONE, app.bold, width - 8)


# Prefer a free edge of the hovered control. Existing price tags and resource
# details are not buttons and need explicit space of their own.
func _hint_box(app, key: String, size: Vector2) -> Rect2:
	var source := Rect2()
	for i in range(app.buttons.size() - 1, -1, -1):
		var item: Array = app.buttons[i]
		if item[1] == key and item[0].has_point(app.pointer):
			source = item[0]
			break
	if not source.has_area():
		return Rect2()
	var offset := source.get_center() - size * .5
	var positions := []
	var occupied := Rect2()
	if (key == "construct" or key.begins_with("plan_tool_")) and app.options.compact and not app.builder.active and app.selected < 0:
		occupied = Rect2(source.get_center().x - 57, source.position.y - 50, 114, 39)
	elif key == "layers" and not app.popup:
		occupied = Rect2(source.get_center().x - 71, source.position.y - 36, 142, 32)
	elif key == "stock" and not app.options.compact and not app.builder.active and not app.popup:
		occupied = Rect2(22, 87, 500, 239)
	elif key in ["pause", "speed"] and app.paused:
		occupied = Rect2(app.size.x - 245, 78, 165, 44)
		positions.append(Vector2(offset.x, occupied.end.y + 6))
	if app.popup or key.begins_with("dispatch") or key in ["defend", "reinforce"]:
		for item in app.buttons:
			var rect: Rect2 = item[0]
			if item[1] != "block" or not rect.encloses(source) or rect.size == app.size:
				continue
			if not app.popup:
				# The city above the buttons names the donors and travel time.
				occupied = rect
				positions.append(Vector2(offset.x, rect.position.y - size.y - 8))
			elif source.position.y - rect.position.y < 85:
				positions.append(Vector2(offset.x, rect.position.y - size.y - 8))
			elif rect.end.y - source.end.y < 85:
				positions.append(Vector2(offset.x, rect.end.y + 8))
			else:
				var side := rect.end.x + 8 if offset.x > rect.get_center().x else rect.position.x - size.x - 8
				positions.append(Vector2(side, offset.y))
			break
	if occupied.has_area():
		positions.append(Vector2(occupied.position.x - 6 - size.x, occupied.position.y))
		positions.append(Vector2(occupied.end.x + 6, occupied.position.y))
		positions.append(Vector2(offset.x, occupied.end.y + 6))
	var above := Vector2(offset.x, source.position.y - size.y - 8)
	var below := Vector2(offset.x, source.end.y + 8)
	positions.append_array([above, below] if app.pointer.y > app.size.y * .5 else [below, above])
	positions.append(Vector2(source.end.x + 8, offset.y))
	positions.append(Vector2(source.position.x - size.x - 8, offset.y))
	for p: Vector2 in positions:
		var box := Rect2(p.clamp(Vector2(6, 6), app.size - size - Vector2(6, 6)).round(), size)
		if occupied.has_area() and box.intersects(occupied):
			continue
		var clear := true
		for item in app.buttons:
			if item[1] != "block" and item[0].size != app.size and box.intersects(item[0]):
				clear = false
				break
		if clear:
			return box
	return Rect2()
