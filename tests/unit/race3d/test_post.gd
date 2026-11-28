extends TestCase
## The screen post of the mode "Modern" (R8; scripts/race3d/layers/post.gd): drops of rain on the lens and the speed
## blur – only at "Effekte: Voll", from view time alone (the same time gives the same drops), as many drops as it
## rains, none in a tunnel, hidden while there is nothing to show.

const Post := preload("res://scripts/race3d/layers/post.gd")


func _levels(preset: String) -> Dictionary:
	var gfx: Dictionary = ConfigLoader.lookup(cfg(), "graphics", {})
	return Gfx.levels(Gfx.quality(preset, {}, gfx.get("presets", {})), gfx)


func _view(t: float, kmh: float, wet: float, tunnel: bool = false) -> Dictionary:
	return {"time": t, "speed": kmh, "palette": {"wet": wet}, "camera_in_tunnel": tunnel}


func test_speed_amount() -> void:
	assert_near(Post.speed_amount(120.0, 150.0, 240.0), 0.0, 1.0e-6, "unter 150 km/h nichts")
	assert_near(Post.speed_amount(150.0, 150.0, 240.0), 0.0, 1.0e-6, "bei 150 km/h noch nichts")
	assert_near(Post.speed_amount(240.0, 150.0, 240.0), 1.0, 1.0e-6, "ab 240 km/h ganz")
	var mid := Post.speed_amount(195.0, 150.0, 240.0)
	assert_true(mid > 0.3 and mid < 0.7, "dazwischen weich (%.3f)" % mid)


func test_drops_come_from_view_time_alone() -> void:
	var size := Vector2(1280.0, 720.0)
	var a := Post.drops(12.34, 1.0, 0.0, 0.55, size, 7.0, 19.0)
	var b := Post.drops(12.34, 1.0, 0.0, 0.55, size, 7.0, 19.0)
	assert_eq(a, b, "gleiche Zeit, gleiche Tropfen")
	assert_true(a.size() > 0 and a.size() <= Post.MAX_DROPS, "bei vollem Regen sind Tropfen da (%d)" % a.size())
	for d: Vector4 in a:
		assert_true(d.w > 0.0 and d.w <= 0.55 + 1.0e-6, "Deckung höchstens drop_strength (%.3f)" % d.w)
		assert_true(d.z >= 7.0 - 1.0e-4 and d.z <= 19.0 + 1.0e-4, "Halbmesser 7 … 19 px bei 720 Zeilen (%.2f)" % d.z)
		assert_true(d.x >= 0.0 and d.x <= size.x and d.y >= 0.0 and d.y <= size.y, "im Bild")
	var later := Post.drops(19.0, 1.0, 0.0, 0.55, size, 7.0, 19.0)
	assert_true(a != later, "die Tropfen wechseln mit der Zeit")
	# the cache changes nothing: back to the earlier time, the same drops
	assert_eq(Post.drops(12.34, 1.0, 0.0, 0.55, size, 7.0, 19.0), a, "zurück zur selben Zeit, dieselben Tropfen")


func test_more_rain_more_drops() -> void:
	var light := 0
	var heavy := 0
	for k in 40:
		var t := 0.37 * float(k)
		light += Post.drops(t, 0.25, 0.0, 0.55, Vector2(1280.0, 720.0), 7.0, 19.0).size()
		heavy += Post.drops(t, 1.0, 0.0, 0.55, Vector2(1280.0, 720.0), 7.0, 19.0).size()
	assert_true(heavy > light * 2, "starker Regen mehr Tropfen als leichter (%d gegen %d)" % [heavy, light])
	assert_eq(Post.drops(3.0, 0.0, 0.0, 0.55, Vector2(1280.0, 720.0), 7.0, 19.0).size(), 0, "trocken keine Tropfen")


func test_only_at_full_effects_and_not_in_a_tunnel() -> void:
	var post: CanvasLayer = Post.new()
	post.call("setup", null)
	post.call("apply_quality", _levels("medium"))
	post.call("update", _view(5.0, 230.0, 1.0), 0.016)
	assert_false(bool((post.call("snapshot") as Dictionary)["post"]["visible"]), "Mittel (Effekte Einfach): nichts")
	post.call("apply_quality", _levels("high"))
	post.call("update", _view(5.0, 100.0, 1.0), 0.016)
	var snap: Dictionary = (post.call("snapshot") as Dictionary)["post"]
	assert_true(bool(snap["visible"]) and int(snap["drops"]) > 0, "Hoch, Regen: Tropfen (%d)" % int(snap["drops"]))
	assert_near(float(snap["speed"]), 0.0, 1.0e-6, "100 km/h: kein Tempo-Effekt")
	post.call("update", _view(5.0, 100.0, 1.0, true), 0.016)
	snap = (post.call("snapshot") as Dictionary)["post"]
	assert_eq(int(snap["drops"]), 0, "im Tunnel keine Tropfen")
	assert_false(bool(snap["visible"]), "im Tunnel bei 100 km/h nichts zu zeigen – verborgen")
	post.call("update", _view(5.0, 260.0, 0.0), 0.016)
	snap = (post.call("snapshot") as Dictionary)["post"]
	assert_true(bool(snap["visible"]) and float(snap["speed"]) > 0.99, "trocken, 260 km/h: der Tempo-Effekt allein")
	post.call("update", _view(5.0, 90.0, 0.0), 0.016)
	assert_false(bool((post.call("snapshot") as Dictionary)["post"]["visible"]), "trocken, 90 km/h: verborgen")
	post.free()


func test_warm_up_draws_a_few_frames() -> void:
	var post: CanvasLayer = Post.new()
	post.call("setup", null)
	post.call("apply_quality", _levels("high"))
	assert_eq((post.call("warmup_nodes") as Array).size(), 0, "keine 3D-Knoten")
	post.call("update", _view(1.0, 50.0, 0.0), 0.016)
	assert_true(bool((post.call("snapshot") as Dictionary)["post"]["visible"]), "zum Aufwärmen gezeichnet, obwohl nichts zu zeigen ist")
	for i in Post.WARM_FRAMES:
		post.call("update", _view(1.0, 50.0, 0.0), 0.016)
	assert_false(bool((post.call("snapshot") as Dictionary)["post"]["visible"]), "danach verborgen")
	post.free()


## Damaged entries of graphics.modern.post fall back to their start values (a wrong type must never cost a frame).
func test_damaged_config_falls_back() -> void:
	var c: Dictionary = Post.sanitized({"drops": "ja", "speed": 1, "drop_strength": 7.0, "drop_px": 12, "speed_from_kmh": -5.0,
		"speed_full_kmh": 10.0, "blur_max": "viel"})
	assert_true(bool(c["drops"]) and bool(c["speed"]), "drops/speed ohne bool: an")
	assert_near(float(c["drop_strength"]), 1.0, 1.0e-6, "drop_strength auf 0 … 1 begrenzt")
	assert_eq(c["drop_px"], [7.0, 19.0], "drop_px als Zahl: Startwert")
	assert_near(float(c["speed_from_kmh"]), 0.0, 1.0e-6, "speed_from_kmh nicht unter 0")
	assert_near(float(c["speed_full_kmh"]), 10.0, 1.0e-6, "speed_full_kmh über speed_from_kmh")
	assert_near(float(c["blur_max"]), 0.25, 1.0e-6, "blur_max als Text: Startwert")
	assert_eq(Post.sanitized({"drop_px": [30.0, 5.0]})["drop_px"], [30.0, 30.0], "drop_px: das Größte nicht unter dem Kleinsten")
	assert_eq(Post.sanitized({"drop_px": [3.0]})["drop_px"], [7.0, 19.0], "drop_px mit einem Wert: Startwert")
	var post: CanvasLayer = Post.new()
	post.call("setup", null)
	post.call("apply_quality", _levels("high"))
	post.call("update", _view(5.0, 200.0, 1.0), 0.016)
	assert_true(int((post.call("snapshot") as Dictionary)["post"]["drops"]) > 0, "mit Startwerten läuft ein Regenbild")
	post.free()


## The drops are pushed outwards with speed even when the blur is switched off; the watchdog's step switches the
## post off; in a tunnel there is no blur.
func test_speed_push_watchdog_and_tunnel() -> void:
	var size := Vector2(1280.0, 720.0)
	var slow := Post.drops(4.2, 1.0, 0.0, 0.55, size, 7.0, 19.0)
	var fast := Post.drops(4.2, 1.0, 1.0, 0.55, size, 7.0, 19.0)
	assert_eq(slow.size(), fast.size(), "gleich viele Tropfen")
	var moved := 0
	for i in slow.size():
		var c := Vector2(640.0, 324.0)
		if Vector2(fast[i].x, fast[i].y).distance_to(c) > Vector2(slow[i].x, slow[i].y).distance_to(c) + 0.5:
			moved += 1
	assert_true(moved > 0, "bei Tempo wandern Tropfen nach außen (%d)" % moved)
	var post: CanvasLayer = Post.new()
	post.call("setup", null)
	post.call("apply_quality", _levels("high"))
	post.call("update", _view(5.0, 260.0, 0.0, true), 0.016)
	var snap: Dictionary = (post.call("snapshot") as Dictionary)["post"]
	assert_near(float(snap["speed"]), 0.0, 1.0e-6, "im Tunnel keine Rand-Unschärfe")
	assert_false(bool(snap["visible"]), "im Tunnel, trocken: nichts zu zeigen")
	post.call("quality_lowered", _levels("medium"))
	post.call("update", _view(5.0, 260.0, 1.0), 0.016)
	assert_false(bool((post.call("snapshot") as Dictionary)["post"]["visible"]), "nach dem Wächter (Mittel): nichts")
	post.free()


## The shader's array holds MAX_DROPS drops, and neither post.gdshader nor sky2d.gdshader reads TIME (Rule 10).
func test_shader_matches_and_reads_no_time() -> void:
	var code := FileAccess.get_file_as_string("res://assets/shaders/modern/post.gdshader")
	assert_true(code.contains("const int MAX_DROPS = %d;" % Post.MAX_DROPS), "post.gdshader MAX_DROPS = post.gd MAX_DROPS")
	for path: String in ["res://assets/shaders/modern/post.gdshader", "res://assets/shaders/modern/sky2d.gdshader"]:
		for line: String in FileAccess.get_file_as_string(path).split("\n"):
			assert_false(line.get_slice("//", 0).contains("TIME"), "nur aus Sichtzeit, nie TIME (Regel 10): " + line)
