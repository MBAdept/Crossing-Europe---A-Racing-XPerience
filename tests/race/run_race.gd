extends SceneTree
## End-to-end run of a complete race through the real GameFlow: race selection -> vehicle ->
## start time -> (route choices) -> stage screen -> stage driven by the autopilot -> result ->
## ... -> ferry -> race result. Prints one line per leg and checks the race rules on the way
## (next stage starts time.stage_pause_hours after the previous one ended; race time = sum of legs; v0.7.0: every
## stage after the first starts with the fuel the previous one ended with – also across the ferry –, the first one
## with the stage's own filling; the autopilot is never towed, neither on the road nor before a start; every stage has
## its first fuel station within fuel.first_station_max_km and a police sprite for every country it passes).
##   godot --headless --path . -s res://tests/race/run_race.gd -- --race=kiel_nuernberg --autopilot \
##       --no-countdown [--pick=0|1] [--vehicle=limousine] [--hour=8] [--timescale=40] [--max-legs=60]
##       [--race-seed=<n>] (GameFlow: fixed race seed – reproducible race weather, e.g. snow on a leg)
##       [--dwell=<s>] (stay that many game seconds on every screen before acting, as a player would – for
##       recordings of the whole race with its menu music, tools/audio/record_race.sh) [--timeline] (one line
##       "ZEIT <game s> <screen>" whenever the screen changes: the time axis of such a recording)
##       [--allow-tows] (a tow is no error, e.g. with --autopilot-refuel=never)
## Exit code 0 = race result reached and all checks passed.
## Note: autoload classes are accessed untyped (this script compiles before the autoloads exist).

var _gf: Node
var _ui_data: GDScript
var _state := "start"
var _wall0 := 0
var _max_wall := 3000.0
var _pick := 0
var _legs_done := 0
var _max_legs := 60
var _last_result: Variant = null
var _sum_time := 0.0
var _prev_end_min := -1.0
var _errors: Array[String] = []
var _pause_h := 12.0
var _prev_fuel_end := -1.0         ## fuel at the finish of the last stage (-1 before the first)
var _setup_fuel := -1.0            ## start_fuel_l of the stage being driven (from GameFlow.stage_setup)
var _tows := 0
var _refuels := 0
var _liters := 0.0
var _dwell := 0.0                  ## --dwell: game seconds on every screen before acting
var _game_t := 0.0                 ## game seconds since the start (sum of the frame deltas)
var _seen_screen := ""
var _screen_since := 0.0


func _initialize() -> void:
	var args := CliArgs.all()
	var ts := clampf(float(args.get("timescale", 40.0)), 1.0, 120.0)
	Engine.time_scale = ts
	Engine.physics_ticks_per_second = maxi(60, int(round(60.0 * ts)))
	_pick = int(args.get("pick", 0))
	_dwell = maxf(float(args.get("dwell", 0.0)), 0.0)
	_max_legs = int(args.get("max-legs", 60))
	_max_wall = float(args.get("max-seconds", 3000.0))
	_pause_h = float(ConfigLoader.lookup(ConfigLoader.load_merged(), "time.stage_pause_hours", 12.0))
	_ui_data = load("res://scripts/ui/ui_data.gd")
	_wall0 = Time.get_ticks_msec()


func _process(delta: float) -> bool:
	if (Time.get_ticks_msec() - _wall0) / 1000.0 > _max_wall:
		print("FEHLER: Zeitlimit überschritten im Zustand ", _state)
		quit(1)
		return true
	if _gf == null:
		_gf = root.get_node_or_null("/root/GameFlow")
		return false
	_game_t += delta
	var scr_now := str(_gf.call("current_screen_name"))
	if scr_now != _seen_screen:
		_seen_screen = scr_now
		_screen_since = _game_t
		if CliArgs.has("timeline"):
			print("ZEIT %.3f %s" % [_game_t, scr_now])
	var args := CliArgs.all()
	if _state == "start" and _game_t - _screen_since < _dwell:
		return false   # --dwell: the first screen (title, its music) stays as long as every other one
	match _state:
		"start":
			_gf.call("new_race")
			_gf.call("select_race", str(args.get("race", "kiel_nuernberg")))
			_gf.call("select_vehicle", str(args.get("vehicle", "limousine")))
			_gf.call("select_start_time", float(args.get("hour", 8.0)))
			print("RENNEN ", _gf.get("race").get("race_id"), " Fahrzeug ", _gf.get("race").get("vehicle"))
			_state = "flow"
		"flow":
			if _game_t - _screen_since >= _dwell:
				_flow_step()
		"racing":
			var r: Variant = _gf.get("last_result")
			if r != null and not is_same(r, _last_result) and _gf.call("current_screen_name") == "result":
				_last_result = r
				_on_leg_result(r)
				_state = "flow"
	return false


func _flow_step() -> void:
	var scr := str(_gf.call("current_screen_name"))
	var race: Object = _gf.get("race")
	match scr:
		"route_choice":
			var opts: Array = _ui_data.call("next_options", race.get("race_id"), race.get("current_city"), race.get("waypoint_index"), race.call("visited"))
			var names := []
			for o in opts:
				names.append("%s→%s (%.0f km)" % [o["from"], o["to"], float(o.get("length_km", 0.0))])
			var choice: Dictionary = opts[mini(_pick, opts.size() - 1)]
			print("  ROUTENWAHL in ", race.get("current_city"), ": ", ", ".join(names), "  -> ", choice["to"])
			_gf.call("choose_leg", choice)
		"stage_screen":
			var setup: Dictionary = _gf.call("stage_setup")
			var start_min := float(setup["start_world_minutes"])
			if _prev_end_min >= 0.0 and absf(start_min - (_prev_end_min + _pause_h * 60.0)) > 0.01:
				_errors.append("Etappe %s startet %.1f min statt Ende + %.0f h" % [setup["stage_id"], start_min, _pause_h])
			# v0.7.0: the tank of the next stage is what was left at the end of the previous one
			_setup_fuel = float(setup.get("start_fuel_l", -1.0))
			if absf(_setup_fuel - _prev_fuel_end) > 0.001:
				_errors.append("Etappe %s startet mit %.2f L statt %.2f L (Tank im Ziel der letzten Etappe)" % [setup["stage_id"], _setup_fuel, _prev_fuel_end])
			_check_plan(str(setup["stage_id"]), str(setup["from_city"]))
			_gf.call("start_pending_stage")
			_state = "racing"
		"ferry":
			var leg: Dictionary = _gf.get("pending_leg")
			var before := float(race.get("total_time_s"))
			_gf.call("ferry_done")
			var after := float(race.get("total_time_s"))
			print("  FÄHRE %s→%s  +%.0f s  (Rennzeit %s)" % [leg["from"], leg["to"], after - before, Units.format_race_time(after)])
			_sum_time += after - before
			_prev_end_min = float(race.get("world_minutes")) - _pause_h * 60.0
		"race_result":
			var total := float(race.get("total_time_s"))
			if absf(total - _sum_time) > 0.05:
				_errors.append("Rennzeit %.2f ≠ Summe der Etappen %.2f" % [total, _sum_time])
			print("RENNERGEBNIS  Etappen %d  Zeit %s  Tankstopps %d (%.0f L)  Abschleppen %d  Route %s" % [_legs_done, Units.format_race_time(total), _refuels, _liters, _tows, " – ".join(race.get("route"))])
			for e in _errors:
				print("FEHLER: ", e)
			print("RACE-RUN ", "OK" if _errors.is_empty() else "FEHLER", "  wall %.0f s" % ((Time.get_ticks_msec() - _wall0) / 1000.0))
			_gf.call("finish_race")
			quit(0 if _errors.is_empty() else 1)
		"result":
			_gf.call("result_continue")
		_:
			pass


## v0.7.0 (new races, fuel carry-over): the stage about to be driven has its first fuel station within
## fuel.first_station_max_km in this driving direction, and a police sprite set for every country it passes (a missing
## set would make the police invisible there, e.g. Romania). Prints the stage's stations and borders.
func _check_plan(stage_id: String, from_city: String) -> void:
	var gd := root.get_node_or_null("/root/GameData")
	var sprites := root.get_node_or_null("/root/SpriteDB")
	var plan: Object = gd.call("get_stage_plan", stage_id, from_city) if gd != null else null
	if plan == null:
		_errors.append("Etappe %s ab %s: kein Plan" % [stage_id, from_city])
		return
	var first_max := float(ConfigLoader.lookup(ConfigLoader.load_merged(), "fuel.first_station_max_km", 20.0))
	var stations: Array = Array(plan.get("fuel_stations_km"))
	if stations.is_empty() or float(stations[0]) > first_max + 0.01:
		_errors.append("Etappe %s ab %s: erste Tankstelle %s (Soll ≤ %.0f km)" % [stage_id, from_city, str(stations.slice(0, 1)), first_max])
	var borders: Array[String] = []
	for b: Dictionary in plan.get("borders"):
		borders.append("%s bei km %.0f" % [str(b["to"]), float(b["km"])])
	var police: Array[String] = []
	for c in plan.get("countries_in_order"):
		var set_id := str(gd.call("police_set_for", str(c)))
		police.append(set_id)
		if sprites != null and not bool(sprites.call("has_set", set_id)):
			_errors.append("Etappe %s: Polizei-Sprite %s für %s fehlt (Polizei unsichtbar)" % [stage_id, set_id, str(c)])
	print("    %s ab %s: Tankstellen bei km %s · Grenze %s · Polizei %s" % [stage_id, from_city,
		", ".join(stations.map(func(x: Variant) -> String: return "%.1f" % float(x))),
		", ".join(borders) if not borders.is_empty() else "–", ", ".join(police)])


func _on_leg_result(r: Dictionary) -> void:
	_legs_done += 1
	_sum_time += float(r["time_s"])
	_prev_end_min = float(r["end_world_minutes"])
	print("  ETAPPE %2d %-28s %s  Ø %3.0f km/h  %-6s Start %s  Koll %d  Tank %d (%.0f L)  Blitz %d  Stopp %d  Abschl %d  Sprit %5.1f → %5.1f L%s" % [_legs_done, str(r["stage_name"]),
		Units.format_race_time(float(r["time_s"])), float(r["avg_speed_kmh"]), str(r["weather"]),
		Units.format_clock(float(r["start_world_minutes"])), int(r["collisions"]), int(r["refuels"]), float(r["liters_refueled"]), int(r["radar_flashes"]),
		int(r["police_stops"]), int(r["tow_events"]), float(r.get("fuel_start_l", -1.0)), float(r.get("fuel_end_l", -1.0)),
		"  (Abschleppen vor dem Start)" if bool(r.get("start_towed", false)) else ""])
	# the session really started with the carried tank (the first stage: the stage's own filling)
	var fs := float(r.get("fuel_start_l", -1.0))
	if _setup_fuel >= 0.0 and absf(fs - _setup_fuel) > 0.001:
		_errors.append("Etappe %s: Ergebnis meldet Start mit %.2f L statt der übernommenen %.2f L" % [str(r["stage_name"]), fs, _setup_fuel])
	if _setup_fuel < 0.0 and _legs_done > 1:
		_errors.append("Etappe %s ohne übernommenen Tank" % str(r["stage_name"]))
	if int(r["tow_events"]) > 0 and not CliArgs.has("allow-tows"):
		_errors.append("Etappe %s: %d× abgeschleppt%s" % [str(r["stage_name"]), int(r["tow_events"]), " (vor dem Start)" if bool(r.get("start_towed", false)) else ""])
	_prev_fuel_end = float(r.get("fuel_end_l", -1.0))
	if _prev_fuel_end < 0.0:
		_errors.append("Etappe %s ohne Tank im Ziel" % str(r["stage_name"]))
	_tows += int(r["tow_events"])
	_refuels += int(r["refuels"])
	_liters += float(r["liters_refueled"])
	if _legs_done >= _max_legs:
		print("FEHLER: zu viele Etappen")
		quit(1)
