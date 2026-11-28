extends SceneTree
## The Leistungstest driven with a gamepad from the options (UI2, contract §6 W7: end-to-end checks with pad events),
## headless through the generic hook of tools/run_tests.sh:
##   godot --headless --path . -s res://tests/race3d/check_benchmark_pad.gd
## Events go through Input.parse_input_event like a real pad's. --bench-seconds is set here (30 s while B aborts, so
## the test is certainly still running; then short); the screen starts the test exactly as for the player. Checks:
##   oeffnen     options, RB to GRAFIK, ▼ to „Leistungstest“, A: the start page, „Leistungstest starten“ focused
##   abbruch     A starts the test (runner and overlay; the HUD's messages below the pill), B ends it: no runner,
##               nothing written, the start page with „abgebrochen“, the focus on „Leistungstest starten“
##   ergebnis    A again, Modern cannot start this time (--gfx-debug=fail – a fixed outcome; the offer of a measured
##               run depends on the machine's frame times, the full run is check_benchmark "lauf"): the result page
##               with „Zurück“ focused, ◀ reaches „Zu Arcade wechseln“, A stores "Arcade", the button is off and
##               the focus back on „Zurück“
##   zurueck     B: the options page GRAFIK again, the focus on „Leistungstest“
## Settings go to a test file; the result file is removed. Prints "CHECK <name> OK|FEHLER"; exit code 0 when all pass.
## (Autoloads are accessed untyped: -s scripts compile before they exist.)

const SETTINGS_TEST := "user://test_check_benchmark_pad_settings.json"
const RESULT_FILE := "user://leistungstest.json"

var _gf: Node
var _settings: Node
var _failed: Array[String] = []
var _wall0 := 0


func _initialize() -> void:
	_wall0 = Time.get_ticks_msec()
	_run.call_deferred()


func _process(_delta: float) -> bool:
	if (Time.get_ticks_msec() - _wall0) / 1000.0 > 300.0:
		print("FEHLER: Zeitlimit")
		quit(2)
	return false


func _check(name: String, ok: bool, msg: String) -> void:
	print("CHECK %-10s %s  %s" % [name, "OK    " if ok else "FEHLER", msg])
	if not ok:
		_failed.append(name)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _tap(b: JoyButton) -> void:
	for pressed in [true, false]:
		var e := InputEventJoypadButton.new()
		e.device = 0
		e.button_index = b
		e.pressed = pressed
		e.pressure = 1.0 if pressed else 0.0
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await _frames(4)
	await _frames(4)


func _screen() -> Node:
	var shell: Variant = _gf.get("shell")
	if shell == null or not is_instance_valid(shell):
		return null
	return (shell as Node).get("current_screen")


func _focus() -> Control:
	return root.gui_get_focus_owner()


func _runner() -> Node:
	var b: Variant = _gf.get("benchmark")
	return b as Node if b is Node and is_instance_valid(b) else null


## Moves the focus with `button` until `target` has it (at most `n` steps).
func _move_to(button: JoyButton, target: Control, n: int) -> bool:
	for i in n:
		if _focus() == target:
			return true
		await _tap(button)
	return _focus() == target


func _remove(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _run() -> void:
	_gf = root.get_node_or_null("GameFlow")
	_settings = root.get_node_or_null("Settings")
	if _gf == null or _settings == null:
		print("FEHLER: Autoloads fehlen")
		quit(1)
		return
	var old_path := str(_settings.get("file_path"))
	_settings.set("file_path", SETTINGS_TEST)
	_settings.set("graphics_mode", "modern")
	_settings.call("choose_preset", "medium")
	(_gf.get("attract") as Node).set("enabled", false)
	var cli: Dictionary = CliArgs.all()
	cli["bench-seconds"] = "30"                      # long scenes: B certainly arrives while the test runs
	_remove(RESULT_FILE)
	_gf.call("boot")
	await _frames(10)
	_gf.call("go", "options", {}, true)
	await _frames(8)
	var opts: Node = _screen()
	await _tap(JOY_BUTTON_RIGHT_SHOULDER)
	var bench_btn: Button = opts.get("bench_button")
	var on_grafik := int(opts.get("tab")) == 1
	var reached := await _move_to(JOY_BUTTON_DPAD_DOWN, bench_btn, 16)
	await _tap(JOY_BUTTON_A)                         # the options screen is gone after this
	var start: Node = _screen()
	var on_start: bool = str(_gf.call("current_screen_name")) == "benchmark" and start != null and _focus() == start.get("start_button")
	_check("oeffnen", on_grafik and reached and on_start,
		"Seite GRAFIK %s, „Leistungstest“ erreicht %s, Startseite mit Fokus auf „Leistungstest starten“ %s" % [
			on_grafik, reached, on_start])

	# abort with B while the test runs
	await _tap(JOY_BUTTON_A)
	var running := _runner() != null
	var t0 := Time.get_ticks_msec()
	while _runner() != null and str(_runner().get("phase")) == "0" and Time.get_ticks_msec() - t0 < 20000:
		await process_frame                          # Phase.IDLE until it starts its first scene
	await _frames(20)
	var scene: Variant = _gf.get("current")
	var hud: Variant = (scene as Node).get("hud") if scene is Node and is_instance_valid(scene) else null
	var msg_top := float((hud as Node).get("messages_top")) if hud is Node else -1.0
	await _tap(JOY_BUTTON_B)
	t0 = Time.get_ticks_msec()
	while _runner() != null and Time.get_ticks_msec() - t0 < 20000:
		await process_frame
	await _frames(10)
	var page: Node = _screen()
	var aborted_page: bool = page != null and str(_gf.call("current_screen_name")) == "benchmark" and (page.get("result") as Dictionary).get("aborted", false) == true
	var start2: Variant = page.get("start_button") if page != null else null
	_check("abbruch", running and _runner() == null and not FileAccess.file_exists(RESULT_FILE) and aborted_page
		and start2 != null and _focus() == start2 and msg_top >= 224.0,
		"lief %s (HUD-Meldungen ab y %.0f, unter der Leiste), beendet %s, nichts geschrieben %s, Startseite „abgebrochen“ %s, Fokus „Leistungstest starten“ %s" % [
			running, msg_top, _runner() == null, not FileAccess.file_exists(RESULT_FILE), aborted_page, start2 != null and _focus() == start2])

	# Modern cannot start: the result page and its offer
	cli["bench-seconds"] = "0.4"
	cli["gfx-debug"] = "fail"
	await _tap(JOY_BUTTON_A)
	t0 = Time.get_ticks_msec()
	await _frames(5)
	while _runner() != null and Time.get_ticks_msec() - t0 < 120000:
		await process_frame
	await _frames(10)
	cli.erase("gfx-debug")
	var res_page: Node = _screen()
	var result: Dictionary = res_page.get("result") if res_page != null else {}
	var back: Button = res_page.get("back_button") if res_page != null else null
	var apply: Button = res_page.get("apply_button") if res_page != null else null
	var back_first := back != null and _focus() == back
	var label := apply.text if apply != null else ""
	var on_apply := apply != null and await _move_to(JOY_BUTTON_DPAD_LEFT, apply, 3)
	await _tap(JOY_BUTTON_A)
	var mode := str(_settings.get("graphics_mode"))
	var saved := str(JsonFile.load_dict(SETTINGS_TEST).get("graphics_mode", ""))
	var off := apply != null and apply.disabled
	_check("ergebnis", str(result.get("fallback", "")) != "" and FileAccess.file_exists(RESULT_FILE) and back_first
		and label == "Zu Arcade wechseln" and on_apply and mode == "arcade" and saved == "arcade" and off and _focus() == back,
		"Rückfall '%s', Datei %s, Fokus „Zurück“ %s, Angebot '%s' per ◀ %s, A: Modus '%s' gespeichert '%s', Knopf aus %s, Fokus zurück %s" % [
			result.get("fallback", ""), FileAccess.file_exists(RESULT_FILE), back_first, label, on_apply, mode, saved, off, _focus() == back])

	# back to the options
	await _tap(JOY_BUTTON_B)
	await _frames(6)
	var again: Node = _screen()
	var bb: Variant = again.get("bench_button") if again != null else null
	_check("zurueck", str(_gf.call("current_screen_name")) == "options" and int(again.get("tab")) == 1 and bb != null and _focus() == bb,
		"Bildschirm %s, Seite %d, Fokus auf „Leistungstest“ %s" % [_gf.call("current_screen_name"), int(again.get("tab")) if again != null else -1,
			bb != null and _focus() == bb])

	cli.erase("bench-seconds")
	_remove(RESULT_FILE)
	_settings.set("file_path", old_path)
	for suffix in ["", ".bak", ".tmp"]:
		_remove(SETTINGS_TEST + suffix)
	print("CHECKS %s  (%d fehlgeschlagen, %.0f s)" % ["OK" if _failed.is_empty() else "FEHLER", _failed.size(), (Time.get_ticks_msec() - _wall0) / 1000.0])
	quit(0 if _failed.is_empty() else 1)
