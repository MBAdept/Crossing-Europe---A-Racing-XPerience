class_name ResultScreen
extends UiScreen
## Stage result: time, average, penalties, record comparison and statistics; in a race also the
## standing, the start of the next stage and the tank it starts with (v0.7.0: the tank carries over). Top-10 time ->
## name entry (remembered in Settings) ->
## leaderboard with the new entry highlighted.
## v0.8.0 (D34 c, UI2): after a Modern stage that the slowness watchdog found slow, an offer under the statistics
## (watchdog_offer()): „Qualität senken“ keeps the preset it stepped down to, „Zu Arcade wechseln“ when even the
## lowest preset was too slow. It shows once the leaderboard does (after the name entry); „Weiter“ keeps the focus,
## ◀ reaches the offer. Both apply from the next stage (D33).

var result: Dictionary = {}
var _right: VBoxContainer
var _next: Button
var _board := ""
var _entry: Dictionary = {}
var _name_entry: NameEntry
var _offer_kind := ""             ## watchdog_offer() of this result
var _offer: Button
var _offer_note: Label


func build() -> void:
	result = params.get("result", {})
	var race: RaceState = GameFlow.race if GameFlow.mode == "race" else null
	_board = str(result.get("board_key", ""))
	add_header(tr("Etappe beendet"), str(result.get("stage_name", "")), race.race_name if race != null else "")
	hints = [[["Enter", "pad:A"], tr("Bestätigen")]]
	var c := cfg()
	var time_s := float(result.get("time_s", 0.0))
	var left := add_panel(Rect2(40, 104, 584, 508), UiTheme.ACCENT, 6)
	left.add_child(UiKit.label(tr("ZEIT"), UiTheme.F.BODY_BOLD, 18, UiTheme.TEXT_MUTED))
	var big := UiKit.label(UiFormat.time(time_s), UiTheme.F.MONO, 74, Color.WHITE)
	big.add_theme_color_override("font_shadow_color", Color(UiTheme.ACCENT, 0.55))
	big.add_theme_constant_override("shadow_offset_x", 3)
	big.add_theme_constant_override("shadow_offset_y", 3)
	left.add_child(big)
	var line := tr("Ø %s") % UiFormat.kmh(float(result.get("avg_speed_kmh", 0.0)))
	var pen := float(result.get("penalty_s", 0.0))
	if pen > 0.0:
		line += "   ·   " + tr("inkl. %s Strafe") % UiFormat.time(pen)
	left.add_child(UiKit.label(line, UiTheme.F.HEADING, 24, UiTheme.ACCENT_2))
	# record comparison (before submitting)
	var rec := UiData.record(_board)
	var cmp := UiKit.label("", UiTheme.F.BODY_BOLD, 22, UiTheme.GOLD)
	if rec.is_empty() or time_s < float(rec.get("time_s", INF)):
		cmp.text = tr("NEUER ETAPPENREKORD!")
	else:
		var d := time_s - float(rec.get("time_s", 0.0))
		cmp.text = tr("Rekord %s (%s)  %s") % [UiFormat.time(float(rec.get("time_s", 0.0))), str(rec.get("name", "")), UiFormat.delta(d)]
		cmp.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	left.add_child(cmp)
	var sep := HSeparator.new()
	sep.add_theme_constant_override("separation", 10)
	left.add_child(sep)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 34)
	grid.add_theme_constant_override("v_separation", 4)
	left.add_child(grid)
	var stats := [
		[tr("Kollisionen"), str(int(result.get("collisions", 0)))],
		[tr("Tankstopps"), tr("%d (%s)") % [int(result.get("refuels", 0)), UiFormat.liters(float(result.get("liters_refueled", 0.0)))]],
		[tr("Geblitzt"), str(int(result.get("radar_flashes", 0)))],
		[tr("Polizei entkommen"), str(int(result.get("police_escapes", 0)))],
		[tr("Polizeikontrollen"), str(int(result.get("police_stops", 0)))],
		[tr("Abschleppdienst"), str(int(result.get("tow_events", 0)))],
	]
	for st in stats:
		var row := UiKit.stat_line(str(st[0]), str(st[1]), UiTheme.TEXT, 20)
		row.custom_minimum_size = Vector2(250, 0)
		grid.add_child(row)
	var cond := _Conditions.new()
	cond.weather = str(result.get("weather", "normal"))
	cond.hour = float(result.get("start_hour", 8.0))
	cond.daytime = str(result.get("daytime", WorldClock.daytime_category(cond.hour, c)))
	cond.vehicle = UiFormat.vehicle_name(str(result.get("vehicle", "")), c)
	cond.custom_minimum_size = Vector2(540, 40)
	left.add_child(cond)
	if race != null:
		var s2 := HSeparator.new()
		left.add_child(s2)
		left.add_child(UiKit.stat_line(tr("Rennzeit nach Etappe %d") % race.stage_count(), UiFormat.time(race.total_time_s), UiTheme.GOLD, 22))
		if not race.is_finished():
			left.add_child(UiKit.stat_line(next_start_caption(c, race), tr("%s Uhr") % Units.format_clock(race.world_minutes), UiTheme.TEXT, 20))
			# v0.7.0: the tank at the finish goes into the next stage
			var fuel_end := float(result.get("fuel_end_l", -1.0))
			if fuel_end >= 0.0:
				var tank := float(result.get("tank_l", 0.0))
				var low := fuel_end < float(ConfigLoader.lookup(c, "fuel.reserve_warning_l", 8.0))
				left.add_child(UiKit.stat_line(tr("Tank für die nächste Etappe"), ("%d / %d L" % [SessionRules.shown_litres(fuel_end), roundi(tank)]) if tank > 0.0 else UiFormat.liters(fuel_end),
					UiTheme.WARN if low else UiTheme.TEXT, 20))
	# right: name entry or leaderboard
	_right = add_panel(Rect2(644, 104, 596, 508), UiTheme.GOLD, 10)
	_next = UiKit.button(tr("Weiter") if race == null or not race.is_finished() else tr("Zum Rennergebnis"), 28, HORIZONTAL_ALIGNMENT_CENTER)
	_next.pressed.connect(GameFlow.result_continue)
	UiKit.place(self, _next, Rect2(644, 622, 596, 50))
	var vehicle := str(result.get("vehicle", ""))
	var rank := UiData.would_rank(_board, time_s, "")
	var rank_v := UiData.would_rank(_board, time_s, vehicle) if vehicle != "" else 0
	if _board != "" and not bool(result.get("aborted", false)) and (rank > 0 or rank_v > 0):
		_entry = leaderboard_entry(result, cond.daytime)
		var head := UiFormat.placement_headline(false, rank, rank_v, UiFormat.vehicle_name(vehicle, c))
		_right.add_child(UiKit.label(head, UiTheme.F.TITLE, 34, UiTheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER))
		_right.add_child(UiKit.label(tr("Trag dich in die Bestenliste ein:"), UiTheme.F.BODY_MEDIUM, 21, UiTheme.TEXT_DIM, HORIZONTAL_ALIGNMENT_CENTER))
		var ne := NameEntry.new(str(Settings.player_name))
		ne.alignment = BoxContainer.ALIGNMENT_CENTER
		ne.submitted.connect(_on_name)
		ne.hints_changed.connect(set_hints)   # "Tippen" on the keys, "Eintragen" in the field
		_name_entry = ne
		_right.add_child(ne)
		_next.visible = false
		default_focus = ne.line
		hints = ne.current_hints()
	else:
		_show_board("", 0)
		default_focus = _next
	_offer_kind = _watchdog_offer_here()
	if _offer_kind != "" and _name_entry == null:
		_show_offer()
	# v0.8.0: the stage was meant for the mode "Modern" but ran in Arcade – say so (nothing changes otherwise)
	var fb_text := fallback_note(result)
	if fb_text != "":
		var fb := UiKit.label(fb_text, UiTheme.F.BODY_MEDIUM, 18, UiTheme.WARN)
		fb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		UiKit.place(self, fb, Rect2(40, 628, 584, 46))   # FIX1 (QA QS-07): clear of the panel frame (it ends at 612)


## Leaderboard entry of a stage result. v0.8.0: "gfx" (the mode the stage was drawn in) and, after a fallback from
## Modern, "gfx_fallback" – hidden fields for later analysis, never shown and never a filter (contract D15); the
## leaderboards are shared by both modes.
static func leaderboard_entry(res: Dictionary, daytime: String) -> Dictionary:
	var e := {"time_s": float(res.get("time_s", 0.0)), "avg_kmh": float(res.get("avg_speed_kmh", 0.0)),
		"vehicle": str(res.get("vehicle", "")), "weather": str(res.get("weather", "normal")),
		"start_hour": float(res.get("start_hour", 8.0)), "daytime": daytime, "date": Time.get_date_string_from_system(),
		"gfx": str(res.get("gfx", Gfx.ARCADE))}
	if str(res.get("gfx_fallback", "")) != "":
		e["gfx_fallback"] = str(res["gfx_fallback"])
	return e


## Note under the stage result when the stage was meant for the mode "Modern" but ran in Arcade ("" = none).
static func fallback_note(res: Dictionary) -> String:
	if str(res.get("gfx_fallback", "")) == "":
		return ""
	return UiFormat.t("Diese Etappe lief im Modus „Arcade“: „Modern“ ließ sich auf diesem Rechner nicht starten.")


## UI2 (D34 c): what the slowness watchdog of a Modern stage offers on the result screen – "lower" („Qualität
## senken“: the preset it stepped down to, gfx_lowered, for the next stages too), "arcade" („Zu Arcade wechseln“: even
## the lowest preset was too slow, gfx_watchdog "too_slow") or "" (nothing). Pure:
##   stored_q      the player's quality (Settings.stored_quality(): "preset" and the five values)
##   lowered_q     the values of the preset gfx_lowered (Gfx.quality(gfx_lowered, …))
##   chosen_mode   the player's graphics choice – nothing when it is not Modern
##   mode_forced   the mode came from the command line or graphics.force_mode – no „Zu Arcade wechseln“ (the next
##                 start is Modern again whatever is stored)
##   quality_forced  the stage ran with --gfx-preset= / --gfx= – no „Qualität senken“ (it stepped down from values the
##                 player has not stored)
## „Qualität senken“ only when the lowered preset is lower than the stored quality in no value higher and in one
## lower: "custom" with a resolution of 50 % stepped down to „Niedrig“ (75 %) would otherwise raise it.
static func watchdog_offer(res: Dictionary, stored_q: Dictionary, lowered_q: Dictionary, chosen_mode: String,
		mode_forced: bool = false, quality_forced: bool = false) -> String:
	if str(res.get("gfx", "")) != Gfx.MODERN or chosen_mode != Gfx.MODERN or bool(res.get("aborted", false)):
		return ""
	if str(res.get("gfx_watchdog", "")) == "too_slow":
		return "" if mode_forced else "arcade"
	var lowered := str(res.get("gfx_lowered", ""))
	if lowered == "" or not Gfx.PRESET_ORDER.has(lowered) or quality_forced or lowered == str(stored_q.get("preset", "")):
		return ""
	var any_lower := false
	for k: String in Gfx.QUALITY_KEYS:
		if not lowered_q.has(k) or not stored_q.has(k):
			return ""
		if int(lowered_q[k]) > int(stored_q[k]):
			return ""
		any_lower = any_lower or int(lowered_q[k]) < int(stored_q[k])
	return "lower" if any_lower else ""


## watchdog_offer() with this run's settings. Sample screens (--sample-gfx-lowered / --sample-gfx-too-slow) show the
## offer whatever this machine has stored.
func _watchdog_offer_here() -> String:
	var lowered := str(result.get("gfx_lowered", ""))
	var lowered_q: Dictionary = Gfx.quality(lowered, {}, _presets()) if lowered != "" else {}
	if GameFlow.sample_mode:
		return watchdog_offer(result, {"preset": "high", "shadows": 9, "details": 9, "scale": 999, "aa": 9, "effects": 9},
			lowered_q, Gfx.MODERN)
	var reason := str(Settings.effective_graphics().get("reason", ""))
	var quality_forced := CliArgs.has("gfx-preset") or CliArgs.has("gfx")
	return watchdog_offer(result, Settings.stored_quality(), lowered_q, str(Settings.graphics_mode),
		reason == "cli" or reason == "config", quality_forced)


func _presets() -> Dictionary:
	var p: Variant = ConfigLoader.lookup(cfg(), "graphics.presets", {})
	return p if p is Dictionary else {}


## The text next to the offer (`done` = taken: what happens from the next stage on).
static func offer_text(kind: String, lowered: String, done: bool) -> String:
	if kind == "lower":
		if done:
			return UiFormat.t("Ab der nächsten Etappe „%s“ – in den Optionen änderbar.") % OptionsScreen.preset_name(lowered)
		return UiFormat.t("Das Bild lief zu langsam. Die Grafik wurde für diese Etappe auf „%s“ gesenkt.") % OptionsScreen.preset_name(lowered)
	if kind == "arcade":
		if done:
			return UiFormat.t("Ab der nächsten Etappe „Arcade“ – „Modern“ lässt sich in den Optionen wieder wählen.")
		return UiFormat.t("Das Bild lief selbst mit der niedrigsten Grafikqualität zu langsam.")
	return ""


func _show_offer() -> void:
	var lowered := str(result.get("gfx_lowered", ""))
	_offer_note = UiKit.label(offer_text(_offer_kind, lowered, false), UiTheme.F.BODY_MEDIUM, 18, UiTheme.WARN)
	_offer_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_offer_note.custom_minimum_size = Vector2(584, 0)   # wrapped at its width from the start (else one letter per line)
	UiKit.place(self, _offer_note, Rect2(40, 628, 584, 46))   # where the fallback note goes (never both: Arcade drew)
	# the offer left of „Weiter“ in the row of the buttons
	_offer = UiKit.button(tr("Qualität senken") if _offer_kind == "lower" else tr("Zu Arcade wechseln"), 24, HORIZONTAL_ALIGNMENT_CENTER)
	_offer.pressed.connect(_on_offer)
	UiKit.place(self, _offer, Rect2(644, 622, 286, 50))
	_next.position = Vector2(942, 622)
	_next.size = Vector2(298, 50)
	# „Weiter“ keeps the focus; ◀ / ▶ switch between the two
	_offer.focus_neighbor_right = _offer.get_path_to(_next)
	_offer.focus_neighbor_left = _offer.get_path_to(_offer)
	_offer.focus_neighbor_top = _offer.get_path_to(_offer)
	_offer.focus_neighbor_bottom = _offer.get_path_to(_offer)
	_next.focus_neighbor_left = _next.get_path_to(_offer)
	set_hints([[["lr"], tr("Wählen")], [["Enter", "pad:A"], tr("Bestätigen")]])


func _on_offer() -> void:
	if not GameFlow.sample_mode:
		if _offer_kind == "lower":
			Settings.choose_preset(str(result.get("gfx_lowered", "")))
		elif _offer_kind == "arcade":
			Settings.graphics_mode = Gfx.ARCADE   # stored; the sound follows while "Klang" is "Wie Grafik"
		Settings.save_if_changed()
	_offer_note.text = offer_text(_offer_kind, str(result.get("gfx_lowered", "")), true)
	_offer.visible = false
	_next.position = Vector2(644, 622)
	_next.size = Vector2(596, 50)
	_next.focus_neighbor_left = NodePath()
	_focus_later(_next)
	set_hints([[["Enter", "pad:A"], tr("Weiter")]])


## "Nächster Start (8 h Pause)" – the pause is time.stage_pause_hours (what RaceState adds). With the race: the pause
## really between the end of its last stage and the next start – a race continued from v0.6.0 on its pending stage
## result keeps the start time v0.6.0 showed, 12 h after the stage (QA v0.7.0: the caption said 8 h).
static func next_start_caption(config: Dictionary, race: RaceState = null) -> String:
	var pause_h := float(ConfigLoader.lookup(config, "time.stage_pause_hours", 12.0))
	if race != null:
		var leg := race.last_leg()
		if str(leg.get("kind", "")) == "stage" and leg.has("end_world_minutes"):
			var real_h := (race.world_minutes - float(leg["end_world_minutes"])) / 60.0
			if real_h > 0.0:
				pause_h = snappedf(real_h, 0.1)
	return UiFormat.t("Nächster Start (%s h Pause)") % UiFormat.number(pause_h)


func _on_name(player_name: String) -> void:
	# "Unbekannt" (OK on an empty field) goes into the list, but is not remembered as the player's name
	if _name_entry == null or _name_entry.typed_name() != "":
		GameFlow.remember_player_name(player_name)
	_entry["name"] = player_name
	UiKit.sound("finish")
	UiData.submit(_board, _entry)
	GameFlow.stage_result_done()   # entry stored -> the save no longer needs the pending result
	var filter := UiData.board_filter_for(_board, _entry)
	for ch in _right.get_children():
		ch.queue_free()
	_show_board(filter, -1)
	_next.visible = true
	_focus_later(_next)
	set_hints([[["Enter", "pad:A"], tr("Weiter")]])
	if _offer_kind != "" and _offer == null:
		_show_offer()


func _find(list: Array) -> int:
	return UiData.entry_index(list, _entry)


func _show_board(filter: String, highlight: int) -> void:
	var head := UiKit.hbox(8)
	var t := UiKit.label(tr("TOP 10"), UiTheme.F.TITLE, 30, UiTheme.GOLD)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	head.add_child(UiKit.label(UiFormat.vehicle_name(filter, cfg()), UiTheme.F.BODY_BOLD, 19, UiTheme.TEXT_DIM, HORIZONTAL_ALIGNMENT_RIGHT))
	_right.add_child(head)
	var table := LeaderboardTable.new()
	table.custom_minimum_size = Vector2(556, 420)
	var list := UiData.top(_board, filter, 10)
	var hl := highlight
	if hl < 0:
		hl = _find(list) + 1
	table.set_entries(list, hl)
	_right.add_child(table)


func on_cancel() -> void:
	pass


class _Conditions extends Control:
	var weather := "normal"
	var hour := 8.0
	var daytime := "day"
	var vehicle := ""

	func _draw() -> void:
		var f := UiTheme.font(UiTheme.F.BODY_BOLD)
		var cy := size.y * 0.5
		UiIcons.weather(self, weather, Vector2(16, cy), 28.0)
		draw_string(f, Vector2(36, cy + 7), UiFormat.weather_name(weather), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, UiTheme.TEXT)
		UiIcons.daytime(self, daytime, Vector2(150, cy), 28.0)
		draw_string(f, Vector2(170, cy + 7), tr("Start %s Uhr") % UiFormat.clock_hour(hour), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, UiTheme.TEXT)
		draw_string(f, Vector2(340, cy + 7), vehicle, HORIZONTAL_ALIGNMENT_LEFT, size.x - 340, 20, UiTheme.TEXT_DIM)
