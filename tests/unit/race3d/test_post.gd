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
	var a: Array[Vector4] = []
	a.resize(Post.MAX_DROPS)
	var b: Array[Vector4] = []
	b.resize(Post.MAX_DROPS)
	var size := Vector2(1280.0, 720.0)
	var na := Post.drops(12.34, 1.0, 0.0, 0.55, size, 7.0, 19.0, a)
	var nb := Post.drops(12.34, 1.0, 0.0, 0.55, size, 7.0, 19.0, b)
	assert_eq(na, nb, "gleiche Zeit, gleiche Zahl")
	assert_eq(a, b, "gleiche Zeit, gleiche Tropfen")
	assert_true(na > 0, "bei vollem Regen sind Tropfen da (%d)" % na)
	for i in na:
		assert_true(a[i].w > 0.0 and a[i].w <= 0.55 + 1.0e-6, "Deckung höchstens drop_strength (%.3f)" % a[i].w)
		assert_true(a[i].z >= 7.0 - 1.0e-4 and a[i].z <= 19.0 + 1.0e-4, "Halbmesser 7 … 19 px bei 720 Zeilen (%.2f)" % a[i].z)
		assert_true(a[i].x >= 0.0 and a[i].x <= size.x and a[i].y >= 0.0 and a[i].y <= size.y, "im Bild")
	var later: Array[Vector4] = []
	later.resize(Post.MAX_DROPS)
	Post.drops(19.0, 1.0, 0.0, 0.55, size, 7.0, 19.0, later)
	assert_true(a != later, "die Tropfen wechseln mit der Zeit")


func test_more_rain_more_drops() -> void:
	var buf: Array[Vector4] = []
	buf.resize(Post.MAX_DROPS)
	var light := 0
	var heavy := 0
	for k in 40:
		var t := 0.37 * float(k)
		light += Post.drops(t, 0.25, 0.0, 0.55, Vector2(1280.0, 720.0), 7.0, 19.0, buf)
		heavy += Post.drops(t, 1.0, 0.0, 0.55, Vector2(1280.0, 720.0), 7.0, 19.0, buf)
	assert_true(heavy > light * 2, "starker Regen mehr Tropfen als leichter (%d gegen %d)" % [heavy, light])
	assert_eq(Post.drops(3.0, 0.0, 0.0, 0.55, Vector2(1280.0, 720.0), 7.0, 19.0, buf), 0, "trocken keine Tropfen")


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
