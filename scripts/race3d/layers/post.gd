extends CanvasLayer
## Screen post of the mode "Modern" (R8, contract wave 7, §4.4.4 slot "post"): canvas layer 1 – above the 3D picture,
## below the overlays (2) and the HUD (5); assets/shaders/modern/post.gdshader.
##  * Drops of rain on the lens while it rains (palette "wet", not in a tunnel): MAX_DROPS places, each drop appears,
##    stays and fades in its own rhythm of view time (no wall clock, no random state – the same view time gives the
##    same picture, Rule 10); with speed the drops are pushed outwards. As many places are used as it rains (wet).
##  * Speed: from speed_from_kmh to speed_full_kmh a light zoom blur grows in the outer seventh of each side, fading out
##    below the horizon; none in a tunnel (its walls and lamps fill the sides there).
## Neither darkens the road: a drop only brightens (max); the blur stays off the middle and the road surface (about 1 %
## there at most) – a roadside sign gets it only in its last moments at the very edge, when it leaves the picture.
## Only at "Effekte: Voll" (levels.post_drops / levels.post_speed) and only when config graphics.modern.post allows
## it; hidden while there is nothing to show (no copy of the picture then).
## Drawing order on canvas layer 1: Godot sorts canvases of the same layer by the node's index in its own parent. The
## tunnel exit's after-glow (environment rig, created on its first exit) is a child of the rig with an index of 2 or 3,
## this layer the renderer's tenth child – today the after-glow is drawn first. Each reads the picture it gets, so
## either order keeps both effects (docs/renderer-modern.md §21.4).
## Duck-typed layer: setup(renderer), apply_quality(levels), quality_lowered(levels), update(view, dt),
## warmup_nodes(), snapshot(). Owner: R8 (wave 7), then PERF.

const POST_LAYER := 1
const MAX_DROPS := 16                  ## = MAX_DROPS of post.gdshader
const WARM_FRAMES := 12                ## frames drawn at strength 0 behind the loading cover (shader warm-up, D10)

var rect: ColorRect
var material: ShaderMaterial

var _renderer: Node
var _drops_level := false
var _speed_level := false
var _cfg := {"drops": true, "speed": true, "drop_strength": 0.55, "drop_px": [7.0, 19.0], "speed_from_kmh": 150.0,
	"speed_full_kmh": 240.0, "blur_max": 0.25}
var _buf := PackedVector4Array()          ## MAX_DROPS entries for the shader (the rest zero)
var _shown_drops := 0
var _speed01 := 0.0
var _warm := 0
var _size := Vector2.ZERO


func _init() -> void:
	layer = POST_LAYER
	rect = ColorRect.new()
	rect.name = "Post"
	rect.color = Color.BLACK
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.visible = false
	add_child(rect)
	_buf.resize(MAX_DROPS)


func setup(renderer: Node) -> void:
	_renderer = renderer
	material = ShaderMaterial.new()
	material.shader = ModernMaterials.shared().shader("post")
	rect.material = material
	var all: Variant = renderer.get("cfg") if renderer != null else null
	var cfg: Variant = ConfigLoader.lookup(all, "graphics.modern.post", {}) if all is Dictionary else {}
	if cfg is Dictionary:
		for k: String in (cfg as Dictionary):
			if _cfg.has(k):
				_cfg[k] = (cfg as Dictionary)[k]
	_cfg = sanitized(_cfg)
	material.set_shader_parameter(&"blur_max", float(_cfg["blur_max"]))


## The post settings with damaged entries back at their start values (a wrong type or range must never cost a frame):
## drops/speed bool, drop_strength 0 … 1, drop_px [min, max] 1 … 64 px, speed_from_kmh 0 … 400, speed_full_kmh above
## it, blur_max 0 … 0.6. Pure.
static func sanitized(c: Dictionary) -> Dictionary:
	var out := {"drops": true, "speed": true, "drop_strength": 0.55, "drop_px": [7.0, 19.0], "speed_from_kmh": 150.0,
		"speed_full_kmh": 240.0, "blur_max": 0.25}
	for k: String in ["drops", "speed"]:
		if c.get(k) is bool:
			out[k] = c[k]
	for k: String in ["drop_strength", "speed_from_kmh", "speed_full_kmh", "blur_max"]:
		var v: Variant = c.get(k)
		if v is float or v is int:
			out[k] = float(v)
	out["drop_strength"] = clampf(out["drop_strength"], 0.0, 1.0)
	out["blur_max"] = clampf(out["blur_max"], 0.0, 0.6)
	out["speed_from_kmh"] = clampf(out["speed_from_kmh"], 0.0, 400.0)
	out["speed_full_kmh"] = maxf(out["speed_full_kmh"], out["speed_from_kmh"] + 1.0)
	var px: Variant = c.get("drop_px")
	if px is Array and (px as Array).size() == 2 and ((px as Array)[0] is float or (px as Array)[0] is int) \
			and ((px as Array)[1] is float or (px as Array)[1] is int):
		var lo := clampf(float((px as Array)[0]), 1.0, 64.0)
		out["drop_px"] = [lo, clampf(float((px as Array)[1]), lo, 64.0)]
	return out


func apply_quality(levels: Dictionary) -> void:
	_drops_level = bool(levels.get("post_drops", false)) and bool(_cfg["drops"])
	_speed_level = bool(levels.get("post_speed", false)) and bool(_cfg["speed"])


## The slowness watchdog lowered the preset: the post follows (it selects no shader variant).
func quality_lowered(levels: Dictionary) -> void:
	apply_quality(levels)


## Drawn at strength 0 (the identity) through the next frames so the program is compiled behind the loading cover.
func warmup_nodes() -> Array:
	if _drops_level or _speed_level:
		_warm = WARM_FRAMES
	return []


func update(view: Dictionary, _dt: float) -> void:
	if material == null:
		return
	var size := rect.size
	if size != _size and size.x > 0.0:
		_size = size
		material.set_shader_parameter(&"rect_size", _size)
	var t := float(view.get("time", 0.0))
	var kmh := float(view.get("speed", 0.0))
	var pal: Dictionary = view.get("palette", {})
	var wet := clampf(float(pal.get("wet", 0.0)), 0.0, 1.0)
	var tunnel01 := 1.0 if bool(view.get("camera_in_tunnel", false)) else 0.0
	if _renderer != null:
		var env: Node = _renderer.get("env")
		if env != null:
			var st: Variant = env.get("state")
			if st is Dictionary and not (st as Dictionary).is_empty():
				tunnel01 = float((st as Dictionary).get("tunnel01", tunnel01))
	# the speed: drives the blur (not in a tunnel) and pushes the drops outwards (independent of the blur's switch)
	var fast := speed_amount(kmh, float(_cfg["speed_from_kmh"]), float(_cfg["speed_full_kmh"]))
	_speed01 = fast * (1.0 - tunnel01) if _speed_level else 0.0
	_shown_drops = 0
	if _drops_level and wet > 0.0 and tunnel01 < 0.999:
		var strength := float(_cfg["drop_strength"]) * (1.0 - tunnel01)
		var px: Array = _cfg["drop_px"]
		_buf = drops(t, wet, fast, strength, _size if _size.x > 0.0 else Vector2(1280.0, 720.0),
			float(px[0]), float(px[1]))
		_shown_drops = _buf.size()
		_buf.resize(MAX_DROPS)
	var warm := _warm > 0
	if warm:
		_warm -= 1
	var show := _shown_drops > 0 or _speed01 > 0.001 or warm
	if rect.visible != show:
		rect.visible = show
	if not show:
		return
	material.set_shader_parameter(&"speed", _speed01)
	material.set_shader_parameter(&"drop_count", _shown_drops)
	if _shown_drops > 0:
		material.set_shader_parameter(&"drops", _buf)


## 0 below `from_kmh`, 1 from `full_kmh`, smooth between (pure).
static func speed_amount(kmh: float, from_kmh: float, full_kmh: float) -> float:
	if kmh <= from_kmh:
		return 0.0
	return smoothstep(from_kmh, maxf(full_kmh, from_kmh + 1.0), kmh)


## A fixed pseudo-random number 0 … 1 of three integers (pure – the same arguments give the same number).
static func hash3(a: int, b: int, c: int) -> float:
	var h := (a * 73856093) ^ (b * 19349663) ^ (c * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xffffff) / float(0x1000000)


## Rhythm of each place (period in seconds, phase 0 … 1) – fixed, computed once.
static var _rhythm := PackedVector2Array()
## The shape of the drop a place shows in its current cycle (x, y 0 … 1, radius 0 … 1) and that cycle: computed when
## a new drop appears, not every frame (a cache only – the result is the same with or without it).
static var _shape := PackedVector3Array()
static var _shape_cycle := PackedInt32Array()


## The drops at view time `t` (pure, apart from the cache above): the active drops as (centre x, y in pixels of `size`,
## radius in pixels, strength). `wet` 0 … 1 decides how many places are used, `speed01` pushes each drop outwards over
## its life (the air stream), `strength` is the most a drop covers.
static func drops(t: float, wet: float, speed01: float, strength: float, size: Vector2, r_min: float, r_max: float) -> PackedVector4Array:
	if _rhythm.is_empty():
		_rhythm.resize(MAX_DROPS)
		_shape.resize(MAX_DROPS)
		_shape_cycle.resize(MAX_DROPS)
		for i in MAX_DROPS:
			_rhythm[i] = Vector2(2.6 + 2.2 * hash3(i, 0, 1), hash3(i, 0, 2))
			_shape_cycle[i] = -2147483648
	var out := PackedVector4Array()
	var places := clampi(int(ceil(float(MAX_DROPS) * clampf(wet, 0.0, 1.0))), 0, MAX_DROPS)
	var scale := size.y / 720.0
	var centre := size * Vector2(0.5, 0.45)
	for i in places:
		var period := _rhythm[i].x
		var tt := t + _rhythm[i].y * period
		var cycle := int(floor(tt / period))
		var u := (tt - float(cycle) * period) / period
		var life := smoothstep(0.0, 0.06, u) * (1.0 - smoothstep(0.55, 1.0, u))
		if life <= 0.0:
			continue
		if _shape_cycle[i] != cycle:
			_shape_cycle[i] = cycle
			_shape[i] = Vector3(0.06 + 0.88 * hash3(i, cycle, 3), 0.05 + 0.62 * hash3(i, cycle, 4), hash3(i, cycle, 5))
		var sh := _shape[i]
		var pos := Vector2(sh.x, sh.y) * size
		pos += (pos - centre).normalized() * u * speed01 * 60.0 * scale
		out.append(Vector4(pos.x, pos.y, lerpf(r_min, r_max, sh.z) * scale, strength * life))
	return out


func snapshot() -> Dictionary:
	return {"post": {"visible": rect.visible, "drops": _shown_drops, "speed": snappedf(_speed01, 0.0001),
		"drops_level": _drops_level, "speed_level": _speed_level, "warm": _warm}}
