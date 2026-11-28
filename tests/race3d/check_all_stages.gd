extends SceneTree
## QA2 (contract §6 W7): every stage direction of the network in the mode "Modern", headless, with the leak check –
##   godot --headless --path . -s res://tests/race3d/check_all_stages.gd [-- --full] [--stage=<id>[,<id>…]]
##   [--seconds=<s>] [--verbose]
## Per stage direction three short drives with the autopilot (time-lapse): from the start, from the middle and from
## 0.5 km before the City Limits – SECONDS of driving in all (default 60). Without --full every DEFAULT_EVERY-th
## direction (the generic hook of tools/run_tests.sh has 600 s); --full drives all of them (QA2 gate, own time limit).
## Checks:
##   etappen    every drive: the Modern renderer drew it (no fallback, no stub), the car got ahead, and the chunk
##              under the camera and the next one ahead were committed in every sampled frame (no hole in the road –
##              how many chunks were built on the way depends on the road: on a twisty one everything within the
##              visibility by air may be loaded at the start); a failure names stage, direction and km
##   lecks      after the drives above (every cache of the styles and sceneries met is filled then – the shared Modern
##              materials and models stay between Modern stages by design) the first LEAK_DIRS directions are driven
##              once more; objects, nodes, orphan nodes and resources counted after each freed scene may grow by no
##              more than LEAK_OBJECTS objects, LEAK_NODES nodes and orphans, LEAK_RESOURCES resources in all.
##              The verdict is meant for the default selection and --full: with a single --stage the shared caches
##              may still fill during the leak pass (measured, Kiel – Hamburg driven 16 times: +65 objects over the
##              first six rounds, then flat for ten – a cache, no leak)
## Prints "CHECK <name> OK|FEHLER …" and per direction a line "  <stage> ab <city>: …" with --verbose.

const RACE := "res://scenes/race/race.tscn"
const DEFAULT_EVERY := 8
const TIME_LAPSE := 12.0
const LEAK_DIRS := 2
const LEAK_OBJECTS := 24
const LEAK_NODES := 0
const LEAK_RESOURCES := 4

var _failed: Array[String] = []
var _t0 := 0
var _finished := false


func _initialize() -> void:
	_t0 = Time.get_ticks_msec()
	_run.call_deferred()


func _arg(name: String, fallback: String = "") -> String:
	for a in OS.get_cmdline_user_args():
		if a == "--" + name:
			return "1"
		if a.begins_with("--%s=" % name):
			return a.substr(name.length() + 3)
	return fallback


func _check(name: String, ok: bool, msg: String) -> void:
	print("CHECK %-10s %s  %s" % [name, "OK    " if ok else "FEHLER", msg])
	if not ok:
		_failed.append(name)


func _speed(ts: float) -> void:
	Engine.time_scale = ts
	Engine.physics_ticks_per_second = maxi(1, int(round(60.0 * ts)))
	Engine.max_physics_steps_per_frame = clampi(int(ceil(ts)) * 2, 8, 128)


func _counts() -> Dictionary:
	return {"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))}


## Stage directions of the network: [stage id, from city], forward first.
func _directions(only: PackedStringArray) -> Array:
	var net: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/network.json"))
	var out: Array = []
	for s: Dictionary in (net as Dictionary)["stages"]:
		if not only.is_empty() and not only.has(str(s["id"])):
			continue
		out.append([str(s["id"]), str(s["from"])])
		out.append([str(s["id"]), str(s["to"])])
	return out


## One drive: returns {"ok", "why", "km0", "km1", "renderer", "fallback", "commits"}.
func _drive(stage_id: String, from_city: String, start_km: float, seconds: float, seed: int) -> Dictionary:
	var setup := {"mode": "single", "race_id": "", "stage_id": stage_id, "from_city": from_city, "vehicle": "limousine",
		"start_world_minutes": 12.0 * 60.0, "weather": "normal", "start_km": start_km, "autopilot": true,
		"autopilot_refuel": "auto", "seed": seed, "gfx": "modern", "no_countdown": true, "start_speed_kmh": 110.0,
		"traffic_warmup": true}
	var sc: Node = (load(RACE) as PackedScene).instantiate()
	sc.set("setup", setup)
	root.add_child(sc)
	var res := {"ok": false, "why": "", "km0": start_km, "km1": start_km, "renderer": "", "fallback": "", "commits": 0}
	# until the stage is live (Modern prepares behind the loading cover first)
	var t := Time.get_ticks_msec()
	while is_instance_valid(sc) and not bool(sc.call("is_live")) and Time.get_ticks_msec() - t < 120000:
		await process_frame
	if not is_instance_valid(sc) or not bool(sc.call("is_live")):
		res["why"] = "nicht live nach 120 s"
	else:
		var wall := Time.get_ticks_msec()
		var view_t0 := _view_time(sc)
		var holes := 0
		var samples := 0
		var frame := 0
		while is_instance_valid(sc) and _view_time(sc) - view_t0 < seconds and Time.get_ticks_msec() - wall < 120000 \
				and not bool(sc.get("finished")):
			await process_frame
			frame += 1
			if frame % 6 == 0 and is_instance_valid(sc):
				samples += 1
				if not _road_ready(sc):
					holes += 1
		res["holes"] = holes
		res["samples"] = samples
		var r: Variant = sc.get("renderer")
		res["renderer"] = ((r as Object).get_script() as Script).resource_path.get_file() if r != null else ""
		res["fallback"] = str(sc.get("gfx_fallback"))
		res["km1"] = float(sc.get("pos_km"))
		var st: Variant = r.get("streamer") if r != null else null
		res["commits"] = int(((st as Object).call("stats") as Dictionary).get("commits", 0)) if st != null else 0
		var why: Array[String] = []
		if res["renderer"] != "modern_renderer.gd":
			why.append("Renderer %s" % res["renderer"])
		if str(res["fallback"]) != "":
			why.append("Rückfall %s" % res["fallback"])
		if float(res["km1"]) - start_km < 0.1 and not bool(sc.get("finished")):
			why.append("kaum vorangekommen (%.2f → %.2f km)" % [start_km, float(res["km1"])])
		if samples == 0 or holes > 0:
			why.append("Fahrbahn fehlt unter oder vor der Kamera in %d von %d Stichproben" % [holes, samples])
		res["why"] = "; ".join(why)
		res["ok"] = why.is_empty()
	if is_instance_valid(sc):
		sc.queue_free()
	await process_frame
	await process_frame
	await process_frame
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	return res


## The three drives of one stage direction; returns [drives, summary]. Problems are appended to `problems`.
func _direction(gd: Node, d: Array, seconds: float, problems: Array[String]) -> Array:
	var plan: Variant = gd.call("get_stage_plan", str(d[0]), str(d[1]))
	if plan == null:
		problems.append("%s ab %s: kein Plan" % [d[0], d[1]])
		return [0, "kein Plan"]
	var length := float(plan.get("length_km"))
	var limits := float(plan.get("city_limits_km"))
	var kms := [0.0, snappedf(length * 0.5, 0.1), snappedf(maxf(0.0, limits - 0.5), 0.1)]
	var line: Array[String] = []
	for j in kms.size():
		var r: Dictionary = await _drive(str(d[0]), str(d[1]), float(kms[j]), seconds / 3.0, 7 + j)
		if not bool(r["ok"]):
			problems.append("%s ab %s km %.1f: %s" % [d[0], d[1], float(kms[j]), r["why"]])
		line.append("km %.1f→%.1f %s" % [float(kms[j]), float(r["km1"]), "ok" if bool(r["ok"]) else "FEHLER"])
	return [kms.size(), ", ".join(line)]


## The chunk under the camera and the next one ahead are committed (the last chunk of the stage has no next one).
func _road_ready(sc: Node) -> bool:
	var r: Variant = sc.get("renderer")
	var st: Variant = (r as Object).get("streamer") if r != null else null
	if st == null:
		return false
	var trk: Object = (st as Object).get("track")
	var n := int((st as Object).get("chunk_segments"))
	var chunk_m := float(n) * float(trk.get("seg_len"))
	var last := (int(trk.get("segment_count")) - 2) / n
	var ci := int(floor(float(((r as Object).get("view") as Dictionary).get("camera_z", 0.0)) / chunk_m))
	for k in [ci, ci + 1]:
		if k >= 0 and k <= last and (st as Object).call("chunk_node", k) == null:
			return false
	return true


func _view_time(sc: Node) -> float:
	var r: Variant = sc.get("renderer")
	if r == null:
		return 0.0
	var v: Variant = (r as Object).get("view")
	return float((v as Dictionary).get("time", 0.0)) if v is Dictionary else 0.0


func _run() -> void:
	var gd: Node = root.get_node_or_null("GameData")
	var am: Variant = root.get_node_or_null("GameFlow").get("attract") if root.get_node_or_null("GameFlow") != null else null
	if am is Node:
		(am as Node).set("enabled", false)
	var full := _arg("full") != ""
	var only := _arg("stage").split(",", false) if _arg("stage") != "" else PackedStringArray()
	var seconds := maxf(3.0, _arg("seconds", "60").to_float())
	var verbose := _arg("verbose") != ""
	var dirs := _directions(only)
	var chosen: Array = []
	for i in dirs.size():
		if full or not only.is_empty() or i % DEFAULT_EVERY == 0:
			chosen.append(dirs[i])
	_speed(TIME_LAPSE)
	var problems: Array[String] = []
	var drives := 0
	for d: Array in chosen:
		var res: Array = await _direction(gd, d, seconds, problems)
		drives += int(res[0])
		if verbose:
			print("  %s ab %s: %s" % [d[0], d[1], res[1]])
	_check("etappen", problems.is_empty() and drives > 0,
		"%d Richtungen, %d Fahrten je %.0f s in Modern (Zeitraffer %.0f×)%s" % [chosen.size(), drives, seconds / 3.0, TIME_LAPSE,
			"" if problems.is_empty() else " – " + " | ".join(problems.slice(0, 8)) + (" … (+%d)" % (problems.size() - 8) if problems.size() > 8 else "")])
	# leak check: the same directions once more, with every cache filled
	var base := _counts()
	var again: Array[String] = []
	var steps: Array[String] = []
	for d: Array in chosen.slice(0, LEAK_DIRS):
		await _direction(gd, d, seconds, again)
		steps.append(str(_counts()["objects"] - int(base["objects"])))
	var after := _counts()
	var grow := {}
	for k: String in ["objects", "nodes", "orphans", "resources"]:
		grow[k] = int(after[k]) - int(base[k])
	_speed(1.0)
	_check("lecks", again.is_empty() and int(grow["objects"]) <= LEAK_OBJECTS and int(grow["nodes"]) <= LEAK_NODES
		and int(grow["orphans"]) <= LEAK_NODES and int(grow["resources"]) <= LEAK_RESOURCES,
		"%d Richtungen noch einmal gefahren: Objekte %+d (nach jeder Richtung %s), Knoten %+d, verwaiste Knoten %+d, Ressourcen %+d (vorher %s)%s" % [
			mini(LEAK_DIRS, chosen.size()), int(grow["objects"]), ", ".join(steps), int(grow["nodes"]), int(grow["orphans"]),
			int(grow["resources"]), str(base), "" if again.is_empty() else " – " + " | ".join(again)])
	for i in 30:
		await process_frame                          # background chunk builds finish before the engine quits
	print("CHECKS %s  (%d fehlgeschlagen, %.0f s)" % ["OK" if _failed.is_empty() else "FEHLER", _failed.size(), (Time.get_ticks_msec() - _t0) / 1000.0])
	quit(0 if _failed.is_empty() else 1)
