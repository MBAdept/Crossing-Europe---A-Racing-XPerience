extends SceneTree
## render-check-timeout: 2400
## Render check of the effect levels of the mode "Modern" (v0.8.0, contract wave 7 R8, §4.10): the three levels of
## "Effekte" (Aus, Einfach, Voll) differ in effects only – the base brightness of the picture stays (±2 %). Needs a
## real renderer:
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 --audio-driver Dummy \
##       --fixed-fps 60 -s res://tests/race3d/render/check_effects_levels.gd -- --graphics=modern --gfx-sync \
##       --audio-sync [--only=tag,nacht,…] [--save=/abs/folder]
## tools/run_render_checks.sh modern runs it. Prints "RENDER-CHECK <name> OK|FEHLER …"; exit code 0 when all pass.
## Each scene is drawn three times at the same simulation step with "Mittel" and "Effekte" 0, 1 and 2 (no traffic,
## HUD hidden). Of each pair (1 against 0, 2 against 0, 2 against 1) the pixels that differ by less than
## BASE_PIXEL in luminance in both pictures are the base of the picture (what an effect touches – a lamp's light, rain
## drops, spray, a reflection, contact shadows – differs by more and is left out, like the shadows of
## check_light_base "schatten"). The mean luminance of that base may differ by at most BASE_LIMIT, and it must be at
## least MIN_BASE_SHARE of the picture: a change of the base light would turn most of the picture into "different"
## pixels. Separately for the ground (below the horizon) and the whole picture. Two limits catch what the base leaves
## out: on the road (points on the asphalt and the lane lines 25–60 m ahead, the views redrawn without rain or snow in
## the air and without spray – their amount is an effect of the level) at most ROAD_DARK_MAX of the points may be
## BASE_PIXEL or more darker at the higher level (no level darkens the road – Rule 9); and at "Voll" the picture
## with SSAO keeps at least LIGHT_KEEP of the luminance of its bright pixels (lamps, markings, lit signs) – in the
## Compatibility renderer SSAO multiplies the whole final picture, lights included. And the screen post must show:
## drops at "Voll" in rain, nothing at "Aus" and "Einfach".
##   tag         S1 Kiel – Hamburg km 2, 12:00, clear
##   nacht       Dortmund – Frankfurt km 121, 22:00, clear (country autobahn: headlights, rear lights, stars)
##   tunnel      Elbtunnel (Hamburg – Hannover km 5.5), 22:00: the tunnel lamps – the pool of real omni lights is 2/4/8
##   regen       Dortmund – Frankfurt km 121, 22:00, rain (wet road, reflections, drops, spray)
##   regen_tag   S1 Kiel – Hamburg km 2, 15:00, rain
## With --probe also: how many pixels each effect of "Voll" changes on its own (SSAO, glow, sky reflections switched
## off one by one on the frozen view) – a measurement, not a limit.
## (The scene and the autoloads are accessed untyped: -s scripts compile before the autoloads exist.)

const RACE := "res://scenes/race/race.tscn"
const STEPS := 30
const BASE_PIXEL := 0.03        ## luminance difference below which a pixel counts as the same in both pictures
const BASE_LIMIT := 0.02        ## mean luminance of the base: at most this much apart (relative)
const MIN_BASE_SHARE := 0.70    ## the base must be at least this share of the picture
const ROAD_DARK_MAX := 0.01     ## at most this share of the road points BASE_PIXEL or more darker at a higher level
const LIGHT_KEEP := 0.98        ## SSAO keeps at least this share of the luminance of the bright pixels
const BRIGHT := 0.45            ## a pixel this bright (luminance) without SSAO counts as a light, a marking, a sign
const SCENES := {
	"tag": {"stage_id": "kiel_hamburg", "from_city": "kiel", "start_km": 2.0, "hour": 12.0, "weather": "normal", "vehicle": "limousine", "seed": 11},
	"nacht": {"stage_id": "dortmund_frankfurt", "from_city": "dortmund", "start_km": 121.0, "hour": 22.0, "weather": "normal", "vehicle": "gran_turismo", "seed": 14},
	"tunnel": {"stage_id": "hamburg_hannover", "from_city": "hamburg", "start_km": 5.5, "hour": 22.0, "weather": "normal", "vehicle": "kombi", "seed": 12},
	"regen": {"stage_id": "dortmund_frankfurt", "from_city": "dortmund", "start_km": 121.0, "hour": 22.0, "weather": "rain", "vehicle": "gran_turismo", "seed": 14},
	"regen_tag": {"stage_id": "kiel_hamburg", "from_city": "kiel", "start_km": 2.0, "hour": 15.0, "weather": "rain", "vehicle": "limousine", "seed": 11},
}

var _failed: Array[String] = []
var _wall0 := 0


func _initialize() -> void:
	_wall0 = Time.get_ticks_msec()
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("RENDER-CHECK effects_levels FEHLER  braucht einen echten Renderer (Xvfb + --rendering-driver opengl3), nicht --headless")
		quit(1)
		return
	var cli := CliArgs.all()
	var had_no_traffic := cli.has("no-traffic")
	cli["no-traffic"] = true
	var only := str(cli.get("only", ""))
	for name: String in SCENES:
		if only == "" or only.split(",").has(name):
			await _check_scene(name, SCENES[name])
	if not had_no_traffic:
		cli.erase("no-traffic")
	ModernMaterials.drop_shared()
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	print("RENDER-CHECKS %s  (%d fehlgeschlagen, %.0f s)" % ["OK" if _failed.is_empty() else "FEHLER", _failed.size(), (Time.get_ticks_msec() - _wall0) / 1000.0])
	quit(0 if _failed.is_empty() else 1)


# --- helpers ---------------------------------------------------------------------------------------------------

func _report(check: String, problems: Array[String], msg: String) -> void:
	var ok := problems.is_empty()
	print("RENDER-CHECK %-11s %s  %s%s" % [check, "OK    " if ok else "FEHLER", msg, "" if ok else "  –  FEHLT: " + "; ".join(problems)])
	if not ok:
		_failed.append(check)


func _need(problems: Array[String], cond: bool, what: String) -> void:
	if not cond:
		problems.append(what)


func _launch(extra: Dictionary) -> Node:
	var setup := {"mode": "single", "race_id": "", "autopilot": true, "autopilot_refuel": "never", "no_countdown": true,
		"start_speed_kmh": 120.0, "traffic_warmup": false, "gfx": "modern"}
	for k: String in extra:
		if k == "hour":
			setup["start_world_minutes"] = float(extra[k]) * 60.0
		else:
			setup[k] = extra[k]
	var sc: Node = (load(RACE) as PackedScene).instantiate()
	sc.set("setup", setup)
	await physics_frame
	root.add_child(sc)
	return sc


func _free(sc: Node) -> void:
	sc.queue_free()
	await process_frame
	await process_frame
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP


func _until(cond: Callable, max_frames: int = 4000) -> int:
	var n := 0
	while not bool(cond.call()) and n < max_frames:
		await process_frame
		n += 1
	return n


func _capture() -> Image:
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


## -- --save=<absolute folder>: keeps the judged pictures.
func _save(img: Image, name: String) -> void:
	var dir := str(CliArgs.all().get("save", ""))
	if dir == "" or img == null:
		return
	DirAccess.make_dir_recursive_absolute(dir)
	img.save_png(dir.path_join(name + ".png"))


## Redraws the frozen view of `sc` and returns the picture.
func _redraw(sc: Node) -> Image:
	var r: Variant = sc.get("renderer")
	if r is ModernRenderer:
		(r as ModernRenderer).render((r as ModernRenderer).view)
	await process_frame
	return await _capture()


## Runs the stage of `scene` with "Mittel" and effects `level` to simulation step STEPS, stops the session there,
## hides the HUD and returns [scene node, picture of that step].
func _picture(scene: Dictionary, level: int) -> Array:
	CliArgs.all()["gfx-preset"] = "medium"
	CliArgs.all()["gfx"] = "effects=%d" % level
	var sc: Node = await _launch(scene)
	await _until(func() -> bool: return int(sc.get("_sim_steps")) >= STEPS)
	sc.set_process(false)
	sc.set_physics_process(false)
	for c: Node in sc.get_children():
		if c is CanvasLayer and (c as CanvasLayer).layer >= 5:
			(c as CanvasLayer).visible = false        # HUD, pause menu, loading overlay
	var img: Image = await _redraw(sc)
	CliArgs.all().erase("gfx")
	CliArgs.all().erase("gfx-preset")
	return [sc, img]


## Base of two pictures from row y0 down: {share, mean_a, mean_b, dev} (see the header).
static func _base(a: Image, b: Image, y0: int) -> Dictionary:
	var sum_a := 0.0
	var sum_b := 0.0
	var same := 0
	var n := 0
	for y in range(maxi(y0, 0), a.get_height()):
		for x in range(0, a.get_width()):
			var la := a.get_pixel(x, y).get_luminance()
			var lb := b.get_pixel(x, y).get_luminance()
			n += 1
			if absf(la - lb) < BASE_PIXEL:
				sum_a += la
				sum_b += lb
				same += 1
	var ma := sum_a / float(maxi(same, 1))
	var mb := sum_b / float(maxi(same, 1))
	return {"share": float(same) / float(maxi(n, 1)), "mean_a": ma, "mean_b": mb, "dev": (ma - mb) / maxf(mb, 1.0e-3)}


## Pixels whose luminance differs by more than BASE_PIXEL: [count, share, mean signed difference of those].
static func _changed(a: Image, b: Image) -> Array:
	var c := 0
	var d := 0.0
	for y in range(a.get_height()):
		for x in range(a.get_width()):
			var diff := a.get_pixel(x, y).get_luminance() - b.get_pixel(x, y).get_luminance()
			if absf(diff) >= BASE_PIXEL:
				c += 1
				d += diff
	return [c, float(c) / float(a.get_width() * a.get_height()), d / float(maxi(c, 1))]


# --- the scenes ------------------------------------------------------------------------------------------------

func _check_scene(name: String, scene: Dictionary) -> void:
	var p: Array[String] = []
	var pics: Array[Image] = []
	var states: Array[String] = []
	var hy := 324
	var road: Array[Vector2] = []
	var road_pics: Array[Image] = []      ## the same views without rain or snow in the air and without spray
	var ssao_txt := ""
	var post_txt: Array[String] = []
	for level in 3:
		var got: Array = await _picture(scene, level)
		var sc: Node = got[0]
		var r: Variant = sc.get("renderer")
		if not (r is ModernRenderer):
			_need(p, false, "Modern-Etappe läuft (Effekte %d)" % level)
			await _free(sc)
			_report(name, p, "")
			return
		var mr := r as ModernRenderer
		hy = int(mr.proj.horizon_y)
		var lv := mr.levels
		_need(p, int(lv.get("effects", -1)) == level, "Effekte %d gesetzt (%s)" % [level, str(lv.get("effects", "?"))])
		states.append("%d: Glow %s, SSAO %s, Himmel %s, Omni %d, Teilchen %d" % [level, "an" if bool(lv.get("glow", false)) else "aus",
			"an" if bool(lv.get("ssao", false)) else "aus", "an" if bool(lv.get("sky_reflections", false)) else "aus",
			int(lv.get("omni_pool", 0)), int(lv.get("particles", 0))])
		pics.append(got[1])
		_save(got[1], "%s_effekte%d" % [name, level])
		# the road limit is about the road surface: precipitation in the air and spray are effects whose amount grows
		# with the level (more streaks in front of a bright wet road read as "darker") – compared without them
		var wl: Variant = mr.layer("weather")
		if wl != null and str(scene.get("weather", "")) != "normal":
			wl.set("debug_particles", false)
			wl.set("debug_spray", false)
			road_pics.append(await _redraw(sc))
			wl.set("debug_particles", true)
			wl.set("debug_spray", true)
		else:
			road_pics.append(got[1])
		if road.is_empty():
			road = _road_points(mr)
		# the screen post: drops only at "Voll" in rain (the check drives at 120 km/h: no speed blur)
		var post: Variant = mr.layer("post")
		var ps: Dictionary = ((post.call("snapshot") as Dictionary).get("post", {}) as Dictionary) if post != null else {}
		var drops := int(ps.get("drops", 0))
		post_txt.append("%d: %d Tropfen" % [level, drops])
		if level < 2:
			_need(p, not bool(ps.get("visible", false)), "Effekte %d: Nachbearbeitung verborgen" % level)
		elif str(scene.get("weather", "")) == "rain":
			_need(p, drops > 0, "Voll im Regen: Tropfen auf der Linse (%d)" % drops)
		if level == 2:
			ssao_txt = await _ssao_limit(p, sc, got[1])
			if CliArgs.all().has("probe"):
				await _probe(name, sc, got[1])
		await _free(sc)
	var parts: Array[String] = []
	for pair: Array in [[1, 0], [2, 0], [2, 1]]:
		var a: Image = pics[pair[0]]
		var b: Image = pics[pair[1]]
		var ground := _base(a, b, hy + 2)
		var whole := _base(a, b, 0)
		var ch := _changed(a, b)
		parts.append("%d/%d: Boden %+.2f %% (%.0f %% vergleichbar), ganz %+.2f %% (%.0f %%), %.1f %% der Bildpunkte geändert (Ø %+.3f)" % [
			pair[0], pair[1], 100.0 * float(ground["dev"]), 100.0 * float(ground["share"]), 100.0 * float(whole["dev"]),
			100.0 * float(whole["share"]), 100.0 * float(ch[1]), float(ch[2])])
		var dark := _road_darker(road_pics[pair[0]], road_pics[pair[1]], road)
		parts.append("%d/%d Fahrbahn: %.1f %% der %d Punkte dunkler" % [pair[0], pair[1], 100.0 * dark, road.size()])
		_need(p, road.size() >= 40, "genug Fahrbahnpunkte im Bild (%d)" % road.size())
		_need(p, dark <= ROAD_DARK_MAX, "Fahrbahn %d gegen %d: höchstens %.0f %% der Punkte dunkler (%.1f %%)" % [pair[0], pair[1], 100.0 * ROAD_DARK_MAX, 100.0 * dark])
		for part: Array in [["Boden", ground], ["ganzes Bild", whole]]:
			var base: Dictionary = part[1]
			_need(p, absf(float(base["dev"])) <= BASE_LIMIT, "%s %d gegen %d höchstens ±2 %% (%+.2f %%)" % [part[0], pair[0], pair[1], 100.0 * float(base["dev"])])
			_need(p, float(base["share"]) >= MIN_BASE_SHARE, "%s %d gegen %d mindestens %.0f %% vergleichbar (%.1f %%)" % [part[0], pair[0], pair[1], 100.0 * MIN_BASE_SHARE, 100.0 * float(base["share"])])
	_report(name, p, "%s – %s; %s; Nachbearbeitung %s; Stufen %s" % [str(scene["stage_id"]), "; ".join(parts), ssao_txt,
		", ".join(post_txt), " · ".join(states)])


## Points on the road of the frozen view of `r` (the camera model of check_light_base): on each lane beside its centre
## and on every lane line, 25–60 m ahead – beyond the player's car.
static func _road_points(r: ModernRenderer) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var cam_z := float(r.view["camera_z"])
	var lw := r.track.lane_w
	var d := 25.0
	while d <= 60.0:
		var seg := r.track.get_segment(int((cam_z + d) / r.track.seg_len))
		var la := -seg.lanes * lw * 0.5
		var lanes := int(ceil(seg.lanes - 0.01))
		var xs: Array[float] = []
		for i in lanes:
			for off: float in [-0.9, -0.45, 0.45, 0.9]:
				xs.append(la + (float(i) + 0.5) * lw + off)
		for i in lanes + 1:
			xs.append(la + float(i) * lw)
		for x: float in xs:
			var s := r.world_to_screen(cam_z + d, x, 0.0)
			if s.z > 0.0 and s.x >= 0.0 and s.x < 1280.0 and s.y >= 0.0 and s.y < 720.0:
				out.append(Vector2(s.x, s.y))
		d += 1.5
	return out


## Share of the points where `hi` is BASE_PIXEL or more darker than `lo`.
static func _road_darker(hi: Image, lo: Image, pts: Array[Vector2]) -> float:
	var n := 0
	for q: Vector2 in pts:
		var x := int(q.x)
		var y := int(q.y)
		if x >= hi.get_width() or y >= hi.get_height():
			continue
		if hi.get_pixel(x, y).get_luminance() <= lo.get_pixel(x, y).get_luminance() - BASE_PIXEL:
			n += 1
	return float(n) / float(maxi(pts.size(), 1))


## At "Voll": the frozen view without SSAO against `full`; the bright pixels keep LIGHT_KEEP of their luminance.
func _ssao_limit(p: Array[String], sc: Node, full: Image) -> String:
	var mr := sc.get("renderer") as ModernRenderer
	var environment: Environment = mr.env.get("environment")
	if not environment.ssao_enabled:
		_need(p, false, "Voll: SSAO an")
		return "SSAO aus"
	environment.ssao_enabled = false
	var off: Image = await _redraw(sc)
	environment.ssao_enabled = true
	var s_on := 0.0
	var s_off := 0.0
	var n := 0
	for y in range(0, off.get_height(), 2):
		for x in range(0, off.get_width(), 2):
			var l_off := off.get_pixel(x, y).get_luminance()
			if l_off >= BRIGHT:
				s_off += l_off
				s_on += full.get_pixel(x, y).get_luminance()
				n += 1
	var keep := s_on / maxf(s_off, 1.0e-6)
	_need(p, n == 0 or keep >= LIGHT_KEEP, "Voll: die hellen Bildpunkte behalten mit SSAO mindestens %.0f %% (%.1f %%)" % [100.0 * LIGHT_KEEP, 100.0 * keep])
	return "SSAO: helle Bildpunkte %.1f %% (%d)" % [100.0 * keep, n]


## --probe: the share of pixels each effect of "Voll" changes on its own (switched off on the frozen view).
func _probe(name: String, sc: Node, full: Image) -> void:
	var mr := sc.get("renderer") as ModernRenderer
	var rig: Node = mr.env
	var environment: Environment = rig.get("environment")
	var out: Array[String] = []
	for item: Array in [["ssao", "ssao_enabled"], ["glow", "glow_enabled"]]:
		var was: bool = environment.get(item[1])
		environment.set(item[1], not was)
		var img: Image = await _redraw(sc)
		environment.set(item[1], was)
		var ch := _changed(img, full)
		_save(img, "%s_effekte2_ohne_%s" % [name, item[0]])
		out.append("%s %s → %.2f %% der Bildpunkte (Ø %+.3f)" % [item[0], "an" if was else "aus", 100.0 * float(ch[1]), float(ch[2])])
	var src := environment.reflected_light_source
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	var img2: Image = await _redraw(sc)
	environment.reflected_light_source = src
	var ch2 := _changed(img2, full)
	out.append("Himmelsreflexe aus → %.2f %% (Ø %+.3f)" % [100.0 * float(ch2[1]), float(ch2[2])])
	var again: Image = await _redraw(sc)
	var ch3 := _changed(again, full)
	out.append("dasselbe Bild noch einmal → %.2f %%" % (100.0 * float(ch3[1])))
	print("PROBE %s %s" % [name, "; ".join(out)])
