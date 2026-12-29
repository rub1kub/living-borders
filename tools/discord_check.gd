extends SceneTree
## godot --headless --path prototype --script ../tools/discord_check.gd -- --silent
## By default no executable is selected. For an IPC fixture only, point
## TIDE_RPC_TEST_HELPER to a tide-check-* test build with a unique main.prefix.
const L = preload("res://i18n/catalog.gd")
const DUMMY := "111111111111111111"
var checks := 0
var failures := 0


class Probe extends "res://discord_activity.gd":
	var path := ""
	var lookups := 0

	func _program() -> String:
		lookups += 1
		return path


func _initialize():
	ProjectSettings.set_setting("application/config/name", "tide_rpc_test_%s_%s" % [OS.get_process_id(), Time.get_ticks_usec()])
	run.call_deferred()


func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)
	return ok


func until(test: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 4500
	while not test.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return test.call()


func run():
	var node := Probe.new()
	root.add_child(node)
	node.configure(DUMMY, false)
	node.set_activity("ignored", "ignored")
	check(node.status == "off" and node._pending.is_empty(), "disabled")
	for id in ["", "  ", "+123456789012345678", "unsafe", "0".repeat(18), "9".repeat(20)]:
		node.configure(id, true)
		check(node.status == "missing" and node._child.is_empty(), "missing/invalid ID")
	check(node.lookups == 0, "no launch attempts")
	node.path = OS.get_executable_path().get_base_dir().path_join("tide-missing-%s" % Time.get_ticks_usec())
	node.configure(DUMMY, true)
	check(node.status == "unavailable" and node._child.is_empty(), "missing helper")
	for language in ["ru", "en"]:
		L.select(language)
		var label := L.t("menu.multiplayer")
		var mode := L.t("teams.two")
		var expected := {"details": label, "state": mode, "party": {"size": [2, 4]}}
		check(node._payload(label, mode, 2, 4) == JSON.stringify(expected), "static labels and counts")
		check(node._payload("192.0.2.1", "@example", 2, 4) == "null", "private input")
		check(node._payload(label, "free text", 5, 4) == JSON.stringify({"details": label}), "invalid count")
		check(node._payload("", "", 0, 0) == "null", "clear")
	var test_path := OS.get_environment("TIDE_RPC_TEST_HELPER")
	if test_path != "":
		if check(test_path.is_absolute_path() and test_path.get_file().begins_with("tide-check-"), "test binary only"):
			node.path = test_path
			await integration(node)
	print("Rich Presence: %d checks, %d failed" % [checks, failures])
	quit(int(failures > 0))


func integration(node: Probe):
	L.select("ru")
	node.configure(DUMMY, true)
	if not check(node.status == "connecting" and not node._child.is_empty(), "start"):
		return
	var pid: int = node._child.pid
	node.configure(DUMMY, true)
	check(node._child.pid == pid, "idempotent configuration")
	node.set_activity(L.t("menu.multiplayer"), L.t("teams.two"), "private-room", 2, 4)
	check(not node._pending.contains("private-room") and not node._pending.contains('"id"'), "discard room ID")
	if OS.get_environment("TIDE_RPC_TEST_ABSENT") == "1":
		check(await until(func(): return node.status == "unavailable"), "no server")
	else:
		check(await until(func(): return node.status in ["connected", "active"]), "handshake")
		check(await until(func(): return node._pending == node._sent), "send")
		var first := node._sent
		node.set_activity(L.t("menu.main_menu"), "")
		await create_timer(.25).timeout
		check(first == node._sent, "throttle")
		node.set_activity(L.t("menu.multiplayer"), L.t("teams.ffa"))
		check(await until(func(): return node._sent == node._pending), "last update wins")
	if OS.get_environment("TIDE_RPC_TEST_EXIT") == "1":
		root.remove_child(node)
		node.free()
	else:
		node.configure(DUMMY, false)
		check(node.status == "off" and node._child.is_empty() and node._pending.is_empty(), "clear on disable")
	check(await until(func(): return not OS.is_process_running(pid)), "helper ended on EOF")
