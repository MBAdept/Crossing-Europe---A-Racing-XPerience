extends SceneTree
## AU-E: paving of every section of a stage (as the AudioFeed decides it) – to place the top-speed measurement on asphalt.
func _initialize() -> void:
	_go.call_deferred()
func _go() -> void:
	await process_frame
	var stage := CliArgs.get_string("stage", "kiel_hamburg")
	var from := CliArgs.get_string("from", "kiel")
	var plan: StagePlan = root.get_node("GameData").call("get_stage_plan", stage, from)
	var feed := AudioFeed.new()
	feed.setup(ConfigLoader.lookup(ConfigLoader.load_merged(), "audio.modern", {}))
	feed.plan = plan
	var last := ""
	var km := 0.0
	while km < float(plan.get("length_km")) if plan.get("length_km") != null else 400.0:
		var sec: Variant = plan.call("section_at", km)
		var road := str((sec as Dictionary).get("road", "")) if sec is Dictionary else "?"
		var c := feed._concrete_section(km)
		var tag := "%s %s" % [road, "Beton" if c else "Asphalt"]
		if tag != last:
			print("PAV %.1f %s" % [km, tag])
			last = tag
		km += 0.5
	quit(0)
