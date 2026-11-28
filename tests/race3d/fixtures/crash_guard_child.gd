extends SceneTree
## Helper of tests/race3d/check_crash_guard_kill.gd (UI2): one start of the game in the user folder of that check
## (its own XDG_DATA_HOME), driven like a player with a gamepad. Not a check of its own – it lies in fixtures/, the
## generic hook of tools/run_tests.sh does not run it. Writes its findings as JSON to --report=<absolute path>:
##   --do=prep --mode=modern|arcade   stores the graphics mode as the player's choice (the next start needs no chooser)
##   --do=stage -- --stage=<id> …     the game's own start of a stage (GameFlow.boot); every 0.1 s it writes the race
##                                    session's state to the report – {"gfx", "fallback", "live", "t"} – the parent
##                                    kills this process with SIGKILL and reads what the stage was doing
##   --do=title --answer=stay|modern  the title as the start finds it: the crash-guard question (if any), answered
##                                    with B („Bei Arcade bleiben“) or ◀ + A („Modern noch einmal versuchen“), then a
##                                    second title of the same run (as after a demo, the options or a race)
## --limit=<s> (default 50): the process ends itself after that long – it runs in a session of its own
## (OS.create_process), so the hook's timeout would not reach it.
## Never prints a line starting with "CHECK" (the parent's lines decide).
## (Autoloads are accessed untyped: -s scripts compile before they exist.)

var _gf: Node
var _settings: Node
var _clock := 0.0
var _wall0 := 0
var _report := {}
var _limit := 50.0
var _stage_mode := false
var _status_t := 0.0


func _initialize() -> void:
	_wall0 = Time.get_ticks_msec()
	if _arg("limit") != "":
		_limit = maxf(1.0, _arg("limit").to_float())
	_run.call_deferred()


func _process(delta: float) -> bool:
	_clock += delta
	if (Time.get_ticks_msec() - _wall0) / 1000.0 > _limit:
		_report["error"] = "Zeitlimit des Helfers"
		_finish()
	elif _stage_mode and _clock - _status_t >= 0.1:
		_status_t = _clock
		_write_stage_status()
	return false


## --do=stage: what the race session does right now, written atomically (the parent may kill us at any moment).
func _write_stage_status() -> void:
	var scene: Variant = _gf.get("current") if _gf != null else null
	var st := {"t": snappedf(_clock, 0.01), "gfx": "", "fallback": "", "live": false}
	if scene is Node and is_instance_valid(scene) and (scene as Node).has_method(&"is_live"):
		st["gfx"] = str((scene as Node).get("gfx"))
		st["fallback"] = str((scene as Node).get("gfx_fallback"))
		st["live"] = bool((scene as Node).call(&"is_live"))
	var path := _arg("report")
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(st))
		f.close()
		DirAccess.rename_absolute(path + ".tmp", path)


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


func _screen() -> Node:
	var shell: Variant = _gf.get("shell")
	if shell == null or not is_instance_valid(shell):
		return null
	return (shell as Node).get("current_screen")


func _arg(name: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.substr(name.length() + 3)
	return ""


func _file_text(path: String) -> String:
	return FileAccess.get_file_as_string(path).strip_edges() if FileAccess.file_exists(path) else ""


func _files() -> Dictionary:
	var marker := str(_settings.get("marker_path"))
	return {"marker": FileAccess.file_exists(marker), "strikes": _file_text(str(_settings.call("strikes_path")))}


func _run() -> void:
	_gf = root.get_node_or_null("GameFlow")
	_settings = root.get_node_or_null("Settings")
	if _gf == null or _settings == null:
		_report["error"] = "Autoloads fehlen"
		_finish()
		return
	_report["user_dir"] = OS.get_user_data_dir()
	match _arg("do"):
		"prep":
			_settings.set("graphics_mode", _arg("mode"))
			_report["saved"] = bool(_settings.call("save_settings"))
		"title":
			await _title(_arg("answer"))
		"stage":
			_stage_mode = true
			var am: Node = _gf.get("attract")
			if am != null:
				am.set("enabled", false)
			_gf.call("boot")                         # --stage=<id> on the command line: the stage starts at once
			return                                   # runs until the parent kills it (or --limit)
		_:
			_report["error"] = "unbekannte Aufgabe '%s'" % _arg("do")
	_finish()


func _title(answer: String) -> void:
	var am: Node = _gf.get("attract")
	if am != null:
		am.set("enabled", false)
	_report["start"] = {"crash_guard": bool(_settings.get("crash_guard")), "graphics_mode": str(_settings.get("graphics_mode")),
		"reason": str((_settings.call("effective_graphics") as Dictionary).get("reason", "")),
		"strikes": int(_settings.call("crash_strikes"))}
	_report["start"].merge(_files())
	_gf.call("boot")
	await _frames(12)
	var title: Node = _screen()
	_report["screen"] = str(title.name) if title != null else ""
	var box: Variant = title.get("confirm_box") if title != null else null
	var asked := title != null and bool(title.call("has_modal")) and box != null and is_instance_valid(box)
	_report["asked"] = asked
	if asked:
		_report["message"] = str((box as Node).get("message"))
		_report["focus_stay"] = root.gui_get_focus_owner() == (box as Node).get("no_button")
		if answer == "modern":
			await _tap(JOY_BUTTON_DPAD_LEFT)
			_report["focus_modern"] = root.gui_get_focus_owner() == (box as Node).get("yes_button")
			await _tap(JOY_BUTTON_A)
		else:
			await _tap(JOY_BUTTON_B)
		await _frames(4)
		_report["answered"] = not bool(title.call("has_modal"))
	_report["after"] = {"crash_guard": bool(_settings.get("crash_guard")), "graphics_mode": str(_settings.get("graphics_mode")),
		"modern_now": bool(_settings.call("is_modern")), "stored_mode": str(JsonFile.load_dict(str(_settings.get("file_path"))).get("graphics_mode", ""))}
	_report["after"].merge(_files())
	_gf.call("go", "title", {}, true)                # a new title of the same run
	await _frames(12)
	var again: Node = _screen()
	_report["asked_again"] = again != null and bool(again.call("has_modal"))


func _finish() -> void:
	var path := _arg("report")
	var f := FileAccess.open(path, FileAccess.WRITE) if path != "" else null
	if f != null:
		f.store_string(JSON.stringify(_report))
		f.close()
	else:
		print("crash_guard_child: kein Bericht geschrieben (%s): %s" % [path, JSON.stringify(_report)])
	quit(0)
