extends SceneTree
## The crash guard of the graphics mode "Modern" with a real killed process (UI2, contract D34 b; FIX1 QS-04):
##   godot --headless --path . -s res://tests/race3d/check_crash_guard_kill.gd
## Every start is a Godot process of its own in a user folder of this check (its own XDG_DATA_HOME, removed at the
## end), all through tests/race3d/fixtures/crash_guard_child.gd: the game's own start of a stage (GameFlow.boot with
## -- --stage=kiel_hamburg, "Modern" as the stored choice), killed with SIGKILL (OS.kill) like a crash or a hang
## that had to be ended – nothing of the game runs after it; the stage writes its state (mode, fallback, live) every
## 0.1 s, so the check knows what it killed. The next start is the title, driven with gamepad events. Every child ends
## itself after CHILD_S (it runs in a session of its own, which the hook's timeout would not reach); ten of them stay
## under the hook's 600 s. Checks:
##   sauber    killed only after Modern drew its CRASH_GUARD_S (the marker is gone, the stage is live in Modern – not
##             a fallback to Arcade, which takes the marker as well): the next start is Modern, the title asks nothing
##   erster    killed while a Modern stage loads (the marker is there): the next start runs in Arcade (reason
##             "crash_guard"), the title asks once, „Bei Arcade bleiben“ is focused; B keeps "Modern" as the choice
##             (stored), notes one strike and removes the marker; a new title of the same run asks nothing (UI2)
##   zweiter   killed again at the next start: the question says it happened the second time, B stores "Arcade";
##             marker and strikes are gone
##   modern    "Modern" chosen again, killed: ◀ + A („Modern noch einmal versuchen“) – Modern again in this run,
##             marker and strikes gone, the stored choice stays "Modern", a new title asks nothing
## The killed start runs without --fixed-fps: the crash guard counts drawn real seconds. Prints "CHECK <name> OK|FEHLER";
## exit code 0 when all pass.

const CHILD := "res://tests/race3d/fixtures/crash_guard_child.gd"
const STAGE := "--stage=kiel_hamburg"
const CHILD_S := 55.0           ## one start of the game at most (the child's own --limit is 50 s); 10 × 55 < 600
const MARKER_FILE := "modern_start.lock"
const STRIKES_FILE := "modern_start.strikes"

var _failed: Array[String] = []
var _xdg := ""
var _user := ""                 ## the children's user folder (from the first helper's report)
var _n := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(name: String, ok: bool, msg: String) -> void:
	print("CHECK %-10s %s  %s" % [name, "OK    " if ok else "FEHLER", msg])
	if not ok:
		_failed.append(name)


func _godot_args(extra: Array) -> PackedStringArray:
	var a := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://")])
	a.append_array(PackedStringArray(extra))
	return a


func _wait_exit(pid: int, limit_s: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while OS.is_process_running(pid):
		if (Time.get_ticks_msec() - t0) / 1000.0 > limit_s:
			OS.kill(pid)
			return false
		OS.delay_msec(20)
	return true


## One helper start (fixtures/crash_guard_child.gd) with the given arguments; returns its report ({} on failure).
func _helper(args: Array) -> Dictionary:
	_n += 1
	var report := _xdg.path_join("report_%d.json" % _n)
	var all := ["-s", CHILD, "--"] + args + ["--report=" + report, "--limit=50"]
	var pid := OS.create_process(OS.get_executable_path(), _godot_args(all))
	if pid <= 0 or not _wait_exit(pid, CHILD_S):
		return {"error": "Helfer nicht gestartet oder Zeitlimit (%s)" % str(args)}
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(report)) if FileAccess.file_exists(report) else null
	return d if d is Dictionary else {"error": "kein Bericht (%s)" % str(args)}


## The game with a Modern stage, killed when `until_marker_gone` is false as soon as the marker is there, otherwise
## once Modern has drawn long enough to take it back. Returns {"killed", "marker_seen", "marker_after", "s",
## "stage": the stage's last state {"gfx", "fallback", "live"}}.
func _kill_stage(until_marker_gone: bool) -> Dictionary:
	_n += 1
	var marker := _user.path_join(MARKER_FILE)
	var status := _xdg.path_join("stage_%d.json" % _n)
	var pid := OS.create_process(OS.get_executable_path(), _godot_args(["-s", CHILD, "--", "--do=stage", STAGE,
		"--report=" + status, "--limit=50"]))
	var res := {"killed": false, "marker_seen": false, "marker_after": false, "s": 0.0, "stage": {}}
	if pid <= 0:
		return res
	var t0 := Time.get_ticks_msec()
	while OS.is_process_running(pid) and (Time.get_ticks_msec() - t0) / 1000.0 < CHILD_S:
		var there := FileAccess.file_exists(marker)
		if there:
			res["marker_seen"] = true
		if (there and not until_marker_gone) or (until_marker_gone and bool(res["marker_seen"]) and not there):
			res["killed"] = OS.kill(pid) == OK
			break
		OS.delay_msec(10)
	res["s"] = (Time.get_ticks_msec() - t0) / 1000.0
	if not bool(res["killed"]) and OS.is_process_running(pid):
		OS.kill(pid)                                 # OS.kill also reaps the process: no is_process_running() after it
	res["marker_after"] = FileAccess.file_exists(marker)
	var st: Variant = JSON.parse_string(FileAccess.get_file_as_string(status)) if FileAccess.file_exists(status) else null
	res["stage"] = st if st is Dictionary else {}
	return res


func _rm_tree(path: String) -> void:
	var d := DirAccess.open(path)
	if d == null:
		return
	for f in d.get_files():
		d.remove(f)
	for sub in d.get_directories():
		_rm_tree(path.path_join(sub))
	DirAccess.remove_absolute(path)


func _run() -> void:
	_xdg = OS.get_user_data_dir().path_join("check_crash_guard_kill")
	_rm_tree(_xdg)
	DirAccess.make_dir_recursive_absolute(_xdg)
	var old_xdg := OS.get_environment("XDG_DATA_HOME")
	OS.set_environment("XDG_DATA_HOME", _xdg)        # every child: its own user folder
	var prep := _helper(["--do=prep", "--mode=modern"])
	_user = str(prep.get("user_dir", ""))
	if _user == "" or not bool(prep.get("saved", false)) or not _user.begins_with(_xdg):
		_check("vorbereitung", false, "Helfer: %s" % JSON.stringify(prep))
	else:
		_sauber()
		_erster_und_zweiter()
		_modern()
	OS.set_environment("XDG_DATA_HOME", old_xdg)
	_rm_tree(_xdg)
	print("CHECKS %s  (%d fehlgeschlagen)" % ["OK" if _failed.is_empty() else "FEHLER", _failed.size()])
	quit(0 if _failed.is_empty() else 1)


func _sauber() -> void:
	var k := _kill_stage(true)
	var t := _helper(["--do=title", "--answer=stay"])
	var st: Dictionary = t.get("start", {})
	var stage: Dictionary = k["stage"]
	_check("sauber", bool(k["killed"]) and bool(k["marker_seen"]) and not bool(k["marker_after"])
		and str(stage.get("gfx", "")) == "modern" and str(stage.get("fallback", "x")) == "" and bool(stage.get("live", false))
		and not bool(st.get("crash_guard", true)) and str(st.get("reason", "?")) == "" and not bool(t.get("asked", true))
		and bool((t.get("after", {}) as Dictionary).get("modern_now", false)),
		"getötet nach %.1f s (Marker gesehen %s, danach %s; Etappe %s, Rückfall '%s', live %s); Neustart: Wächter %s, Grund '%s', Frage %s, Modern %s %s" % [
			float(k["s"]), k["marker_seen"], k["marker_after"], stage.get("gfx", "?"), stage.get("fallback", "?"), stage.get("live", "?"),
			st.get("crash_guard"), st.get("reason"), t.get("asked"),
			(t.get("after", {}) as Dictionary).get("modern_now"), str(t.get("error", ""))])


func _erster_und_zweiter() -> void:
	var k := _kill_stage(false)
	var t := _helper(["--do=title", "--answer=stay"])
	var st: Dictionary = t.get("start", {})
	var af: Dictionary = t.get("after", {})
	var msg := str(t.get("message", ""))
	_check("erster", bool(k["killed"]) and bool(k["marker_after"])
		and bool(st.get("crash_guard", false)) and str(st.get("reason", "")) == "crash_guard" and int(st.get("strikes", 0)) == 1
		and bool(t.get("asked", false)) and not msg.contains("zweiten") and bool(t.get("focus_stay", false))
		and bool(t.get("answered", false)) and str(af.get("graphics_mode", "")) == "modern" and str(af.get("stored_mode", "")) == "modern"
		and not bool(af.get("modern_now", true)) and not bool(af.get("marker", true)) and str(af.get("strikes", "")) == "1"
		and not bool(t.get("asked_again", true)),
		"getötet nach %.1f s (Marker danach %s); Neustart: Grund '%s', Fehlstarts %d, Frage %s (Fokus „Bei Arcade bleiben“ %s), B: Wahl '%s' gespeichert '%s', jetzt Modern %s, Marker %s, Fehlstarts '%s'; neuer Titel fragt %s %s" % [
			float(k["s"]), k["marker_after"], st.get("reason"), int(st.get("strikes", -1)), t.get("asked"), t.get("focus_stay"),
			af.get("graphics_mode"), af.get("stored_mode"), af.get("modern_now"), af.get("marker"), af.get("strikes"),
			t.get("asked_again"), str(t.get("error", ""))])
	k = _kill_stage(false)
	t = _helper(["--do=title", "--answer=stay"])
	st = t.get("start", {})
	af = t.get("after", {})
	msg = str(t.get("message", ""))
	_check("zweiter", bool(k["killed"]) and bool(k["marker_after"])
		and str(st.get("reason", "")) == "crash_guard" and int(st.get("strikes", 0)) == 2
		and bool(t.get("asked", false)) and msg.contains("zweiten") and bool(t.get("answered", false))
		and str(af.get("graphics_mode", "")) == "arcade" and str(af.get("stored_mode", "")) == "arcade"
		and not bool(af.get("marker", true)) and str(af.get("strikes", "x")) == "" and not bool(t.get("asked_again", true)),
		"getötet nach %.1f s; Neustart: Grund '%s', Fehlstarts %d, „zum zweiten Mal“ %s, B: Wahl '%s' gespeichert '%s', Marker %s, Fehlstarts '%s'; neuer Titel fragt %s %s" % [
			float(k["s"]), st.get("reason"), int(st.get("strikes", -1)), msg.contains("zweiten"), af.get("graphics_mode"),
			af.get("stored_mode"), af.get("marker"), af.get("strikes"), t.get("asked_again"), str(t.get("error", ""))])


func _modern() -> void:
	var prep := _helper(["--do=prep", "--mode=modern"])
	var k := _kill_stage(false)
	var t := _helper(["--do=title", "--answer=modern"])
	var st: Dictionary = t.get("start", {})
	var af: Dictionary = t.get("after", {})
	_check("modern", bool(prep.get("saved", false)) and bool(k["killed"]) and bool(k["marker_after"])
		and str(st.get("reason", "")) == "crash_guard" and int(st.get("strikes", 0)) == 1
		and bool(t.get("asked", false)) and bool(t.get("focus_modern", false)) and bool(t.get("answered", false))
		and not bool(af.get("crash_guard", true)) and bool(af.get("modern_now", false)) and str(af.get("stored_mode", "")) == "modern"
		and not bool(af.get("marker", true)) and str(af.get("strikes", "x")) == "" and not bool(t.get("asked_again", true)),
		"getötet nach %.1f s; Neustart: Grund '%s', Fehlstarts %d, ◀ fokussiert „Modern noch einmal versuchen“ %s, A: Wächter %s, jetzt Modern %s, gespeichert '%s', Marker %s, Fehlstarts '%s'; neuer Titel fragt %s %s" % [
			float(k["s"]), st.get("reason"), int(st.get("strikes", -1)), t.get("focus_modern"), af.get("crash_guard"),
			af.get("modern_now"), af.get("stored_mode"), af.get("marker"), af.get("strikes"), t.get("asked_again"),
			str(t.get("error", ""))])
