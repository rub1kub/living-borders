class_name DiscordActivity
extends Node
## Optional Rich Presence. Use static L.t(...) labels for details and state.
## The helper owns the local IPC connection. Closing stdin asks it to clear and exit.
const L = preload("res://i18n/catalog.gd")
const UPDATE_MS := 4000

var status := "off"
var _id := ""
var _child := {}
var _labels := {}
var _language := ""
var _pending := ""
var _sent := ""
var _send_after := 0
var _poll_after := 0


func _ready():
	set_process(not _child.is_empty())


func _exit_tree():
	_stop()


func _program() -> String:
	var file := "tide-rpc.exe" if OS.get_name() == "Windows" else "tide-rpc"
	return OS.get_executable_path().get_base_dir().path_join(file)


func configure(application_id: String, enabled: bool):
	var id := application_id.strip_edges()
	if enabled and id == _id and not _child.is_empty():
		return
	_stop()
	if not enabled:
		return
	# Never start a process for an unconfigured, signed or non-decimal ID.
	if (
		id.length() < 17 or id.length() > 20 or id[0] in ["0", "+", "-"]
		or not id.is_valid_int() or (id.length() == 20 and id > "18446744073709551615")
	):
		status = "missing"
		return
	status = "unavailable"
	if OS.get_name() not in ["Windows", "Linux", "macOS"]:
		return
	var path := _program()
	if not FileAccess.file_exists(path):
		return
	_child = OS.execute_with_pipe(path, [id, str(OS.get_process_id())], false)
	if _child.is_empty():
		return
	_id = id
	status = "connecting"
	set_process(true)


func _stop():
	set_process(false)
	if not _child.is_empty():
		_child.stdio.close()
		_child.stderr.close()
		_child.clear()
	_id = ""
	_pending = ""
	_sent = ""
	_send_after = 0
	_poll_after = 0
	status = "off"


# Keep party_id in the API for callers with a room ID. It never crosses stdin.
@warning_ignore("unused_parameter")
func set_activity(details: String, state: String, party_id: String = "", seats: int = 0, limit: int = 0):
	if _child.is_empty():
		return
	_pending = _payload(details, state, seats, limit)


func _payload(details: String, state: String, seats: int, limit: int) -> String:
	# No free text, generated world names, formatted templates or identifiers.
	if L.current.is_empty():
		L.select(L.BASE)
	if _language != L.current:
		_language = L.current
		_labels.clear()
		for label in L.active.values():
			if label is String and "%" not in label and label.length() >= 2 and label.to_utf8_buffer().size() <= 128:
				_labels[label] = true
	var activity := {}
	if details in _labels:
		activity.details = details
	if state in _labels:
		activity.state = state
	if not activity.is_empty() and seats > 0 and seats <= limit and limit <= 16:
		activity.party = {"size": [seats, limit]}
	return "null" if activity.is_empty() else JSON.stringify(activity)


func _process(_delta):
	var now := Time.get_ticks_msec()
	if now < _poll_after:
		return
	_poll_after = now + 150
	if not OS.is_process_running(_child.pid):
		_stop()
		status = "unavailable"
		return
	var pipe: FileAccess = _child.stdio
	var count := mini(pipe.get_length(), 64)
	if count > 0:
		for symbol in pipe.get_buffer(count):
			match String.chr(symbol):
				"+":
					status = "connected"
				"*":
					status = "active"
				_:
					status = "unavailable"
	if _pending.is_empty() or _sent == _pending or (now < _send_after and _pending != "null"):
		return
	if not pipe.store_line(_pending):
		_stop()
		status = "unavailable"
		return
	if status == "active":
		status = "connected"
	_sent = _pending
	_send_after = now + UPDATE_MS
