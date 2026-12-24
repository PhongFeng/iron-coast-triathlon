extends CanvasLayer

signal start_requested
signal resume_requested

const C = preload("res://scripts/race/race_config.gd")
const S := C.Stage
const Ribbon := preload("res://scripts/ui/progress_ribbon.gd")
const Transition := preload("res://scripts/ui/qte_overlay.gd")
const MINT := Color("#65e1c7")
const INK := Color("#f0f5fd")
const MUTED := Color("#bacfe2")
const AMBER := Color("#ffb454")
const DARK := Color("#0b1322")
const MEDALS := {"Gold":Color("#ffcf65"), "Silver":Color("#d9e9ff"), "Bronze":Color("#ffab7f"), "Finisher":MINT}
const TARGETS := RaceConfig.MEDAL_TICKS
const ADVICE := ["", "Recover", "Build", "Hold pace", "Watch reserves", "Redline"]

@onready var safe := $Safe
var menu: VBoxContainer
var title: Control
var hud: Control
var pause: Control
var results: Control
var start: Button
var resume: Button
var replay: Button
var best: Label
var volume_dirty := false
var volume: HSlider
var place: Label
var stage: Label
var elapsed: Label
var split: Label
var delta_pb: Label
var ribbon := Ribbon.new()
var countdown: Label
var lower: Control
var speed: Label
var heart: Label
var stamina: Label
var gauge: ProgressBar
var beat: Label
var tactic: Label
var terrain: Label
var qte := Transition.new()
var podium := Control.new()
var finish_rank: Label
var total: Label
var badge: Label
var rhythm_ring := Control.new()
var beat_fraction := 0.0
var in_window := false
var countdown_panel: Control
var transition_panel: Control
var gap: Label
var saved: Label
var improvement: Label
var times: Array[Label] = []
var stations: Array[Vector2] = []
var pickup_until := 0
var bold := FontVariation.new()
var italic := FontVariation.new()

func _ready() -> void:
	bold.base_font = ThemeDB.fallback_font
	bold.variation_embolden = 0.75
	italic.base_font = ThemeDB.fallback_font
	italic.variation_embolden = 1.15
	italic.variation_transform = Transform2D(Vector2(1,0.18), Vector2.DOWN, Vector2.ZERO)
	title = _screen("Title")
	hud = _screen("HUD")
	pause = _screen("Pause")
	results = _screen("Podium")
	_build_title()
	_build_hud()
	_build_pause()
	_build_results()
	GameState.race_finished.connect(_finish)
	GameState.pickup_taken.connect(_pickup)
	GameState.state_changed.connect(show_phase)
	show_phase(GameState.state)

func _screen(id: String) -> Control:
	var node := Control.new()
	node.name = id
	safe.add_child(node)
	return node

func _box(parent: Node, horizontal := false) -> BoxContainer:
	var box: BoxContainer = HBoxContainer.new() if horizontal else VBoxContainer.new()
	parent.add_child(box)
	return box

func _card(parent: Node, anchor := Control.PRESET_CENTER, horizontal := false) -> BoxContainer:
	var panel := PanelContainer.new()
	parent.add_child(panel)
	if not parent is Container:
		panel.set_anchors_and_offsets_preset(anchor)
		panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
		if anchor == Control.PRESET_CENTER:
			panel.grow_vertical = Control.GROW_DIRECTION_BOTH
		elif anchor in [Control.PRESET_CENTER_BOTTOM, Control.PRESET_BOTTOM_WIDE]:
			panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	return _box(panel, horizontal)

func _label(parent: Node, value := "", px := 20, ink := INK, center := false) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", ink)
	if px >= 24:
		label.add_theme_font_override("font", bold)
	if center:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(label)
	return label

func _button(parent: Node, caption: String, action: Callable, primary := false) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 50 if primary else 44
	button.add_theme_font_override("font", bold)
	if primary:
		for state in ["normal", "hover", "pressed"]:
			var style: StyleBoxFlat = safe.theme.get_stylebox("normal", "Button").duplicate()
			style.bg_color = MINT if state == "normal" else INK
			button.add_theme_stylebox_override(state, style)
			button.add_theme_color_override("font_color" if state == "normal" else "font_"+state+"_color", DARK)
		button.add_theme_color_override("font_focus_color", DARK)
	parent.add_child(button)
	button.pressed.connect(action)
	return button

func _medal(parent: Node, caption: String, ink: Color, px: int) -> Label:
	var row := _box(parent, true)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 7)
	var icon := Control.new()
	icon.custom_minimum_size = Vector2(px, px)
	row.add_child(icon)
	var label := _label(row, caption, px, ink)
	icon.draw.connect(func():
		var center := icon.size/2 + Vector2(0, px*0.13)
		var color := label.get_theme_color("font_color")
		for sign_x in [-1, 1]:
			var edge := center + Vector2(sign_x*px*0.31, -px*0.64)
			icon.draw_line(center, edge, color, px*0.21, true)
		icon.draw_circle(center, px*0.39, color, true, -1, true)
		icon.draw_circle(center, px*0.25, DARK, false, 1.5, true)
	)
	return label

func _build_title() -> void:
	menu = _card(title, Control.PRESET_CENTER_TOP)
	menu.add_theme_constant_override("separation", 4)
	var logo := _label(menu, "  IRON COAST  ", 64, INK, true)
	logo.add_theme_font_override("font", italic)
	_label(menu, "T R I A T H L O N     /     2   K M", 21, MINT, true)
	best = _label(menu, "", 19, MUTED, true)
	var spacing := Control.new()
	spacing.custom_minimum_size.y = 6
	menu.add_child(spacing)
	start = _button(menu, "Start", start_requested.emit, true)
	start.name = "StartButton"
	var info := _card(title, Control.PRESET_BOTTOM_WIDE, true)
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 34)
	var route := _box(info)
	_label(route, "COURSE", 18, MINT)
	_label(route, "Swim   300 m     /     Bike   1,100 m     /     Run   600 m")
	var medals := _box(route, true)
	for i in 3:
		var medal: String = MEDALS.keys()[i]
		_medal(medals, "%s   %s" % [medal, _time(TARGETS[i]).left(4)], MEDALS[medal], 20)
	info.add_child(VSeparator.new())
	var keys := _box(info)
	_label(keys, "CONTROLS     /     AUTO-PACE ON", 18, MINT)
	_label(keys, "A D   Steer      W S   Push / Ease      Shift   Sprint      Esc   Pause")
	_label(keys, "Space   Rhythm      W S   Cadence      E   Draft      F   Kick")

func _build_pause() -> void:
	var box := _card(pause)
	box.custom_minimum_size.x = 380
	box.add_theme_constant_override("separation", 16)
	_label(box, "Paused", 40, INK, true)
	resume = _button(box, "Resume", resume_requested.emit, true)
	var level := _label(box)
	volume = HSlider.new()
	volume.max_value = 1
	volume.step = 0.05
	volume.custom_minimum_size.y = 44
	box.add_child(volume)
	volume.focus_entered.connect(volume.queue_redraw)
	volume.focus_exited.connect(volume.queue_redraw)
	volume.draw.connect(func():
		if volume.has_focus():
			volume.draw_style_box(safe.theme.get_stylebox("focus", "Button"), Rect2(Vector2.ZERO, volume.size))
	)
	volume.value = GameState.master_volume
	level.text = "Master volume     %d%%" % roundi(volume.value*100)
	volume.value_changed.connect(func(value: float):
		volume_dirty = true
		AudioManager.apply_master_volume(value)
		level.text = "Master volume     %d%%" % roundi(value*100)
	)
	_button(box, "Restart", start_requested.emit)
	_button(box, "Title", GameState.set_state.bind("MENU"))

func _build_hud() -> void:
	var top := _box(hud, true)
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	var left := _card(top)
	left.custom_minimum_size.x = 210
	place = _label(left, "", 36, MINT)
	stage = _label(left, "", 20)
	var strip := _card(top)
	strip.add_child(ribbon)
	var right := _card(top)
	right.add_theme_constant_override("separation", 0)
	right.custom_minimum_size.x = 222
	elapsed = _label(right, "", 32)
	split = _label(right, "", 18, MINT)
	delta_pb = _label(right, "", 17, MUTED)
	var center := _card(hud)
	countdown_panel = center.get_parent()
	countdown = _label(center, "", 64, MINT, true)
	center.custom_minimum_size.x = 125
	lower = _box(hud, true)
	lower.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	lower.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var vitals := _card(lower)
	vitals.custom_minimum_size.x = 295
	speed = _label(vitals, "", 23)
	stamina = _label(vitals)
	gauge = ProgressBar.new()
	gauge.show_percentage = false
	gauge.custom_minimum_size.y = 10
	var fill := StyleBoxFlat.new()
	fill.bg_color = MINT
	gauge.add_theme_stylebox_override("fill", fill)
	vitals.add_child(gauge)
	heart = _label(vitals)
	lower.add_spacer(false)
	var hints := _card(lower)
	hints.custom_minimum_size.x = 530
	hints.alignment = BoxContainer.ALIGNMENT_CENTER
	var rhythm := _box(hints, true)
	rhythm.alignment = BoxContainer.ALIGNMENT_CENTER
	rhythm_ring.custom_minimum_size = Vector2(48,48)
	rhythm.add_child(rhythm_ring)
	rhythm_ring.draw.connect(_draw_ring)
	beat = _label(rhythm, "", 24, MINT, true)
	tactic = _label(hints, "", 21, INK, true)
	terrain = _label(hints, "", 18, MUTED, true)
	var pause_button := _button(top, "Pause", GameState.set_state.bind("PAUSED"))
	pause_button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	pause_button.focus_mode = Control.FOCUS_NONE
	var transitions := _card(hud, Control.PRESET_CENTER_BOTTOM)
	transitions.add_child(qte)
	transition_panel = transitions.get_parent()

func _build_results() -> void:
	var box := _card(results)
	box.custom_minimum_size.x = 790
	box.add_theme_constant_override("separation", 14)
	finish_rank = _label(box, "", 30, MINT, true)
	podium.custom_minimum_size.y = 130
	podium.draw.connect(_draw_podium)
	box.add_child(podium)
	var columns := _box(box, true)
	var result := _box(columns)
	result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	result.alignment = BoxContainer.ALIGNMENT_CENTER
	total = _label(result, "", 56, INK, true)
	badge = _medal(result, "", MINT, 28)
	gap = _label(result, "", 19, MUTED, true)
	columns.add_child(VSeparator.new())
	var splits := _box(columns)
	splits.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for name in ["Swim", "T1    /    Swim to bike", "Bike", "T2    /    Bike to run", "Run"]:
		var row := _box(splits, true)
		var heading := _label(row, name)
		heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		times.append(_label(row, "", 21, MINT))
	box.add_child(HSeparator.new())
	saved = _label(box, "", 22, INK, true)
	improvement = _label(box, "", 19, MUTED, true)
	var buttons := _box(box, true)
	replay = _button(buttons, "Play Again", start_requested.emit, true)
	replay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(buttons, "Title", GameState.set_state.bind("MENU"))

func _draw_podium() -> void:
	var race := GameState.race
	if not race:
		return
	var width := podium.size.x / 3
	for racer in race.racers:
		if racer.rank > 3:
			continue
		var x: float = [0,1,0,2][racer.rank] * width
		var y := 36 + 20*(racer.rank-1)
		var color := MINT if racer.id == 0 else MUTED
		var name := "You" if racer.id == 0 else racer.profile
		podium.draw_string(bold, Vector2(x,y-10), name, HORIZONTAL_ALIGNMENT_CENTER, width, 20, color)
		podium.draw_rect(Rect2(x+3,y,width-6,130-y), Color("#213a52"))
		podium.draw_rect(Rect2(x+3,y,width-6,4), color)
		podium.draw_string(italic, Vector2(x, y+41), _ordinal(racer.rank), HORIZONTAL_ALIGNMENT_CENTER, width, 30, color)

func _finish(result: Dictionary) -> void:
	podium.queue_redraw()
	finish_rank.text = "%s   /   %s of 6" % ["FINISH" if GameState.race.eligible else "PREVIEW", _ordinal(result.place)]
	total.text = _time(result.ticks)
	badge.text = result.medal.to_upper()
	badge.add_theme_color_override("font_color", MEDALS[result.medal])
	badge.get_parent().get_child(0).queue_redraw()
	gap.text = "Fastest medal earned"
	for i in 3:
		if result.ticks > TARGETS[i]:
			gap.text = "%s to %s" % [_time(result.ticks-TARGETS[i]), MEDALS.keys()[i]]
	for i in 5:
		times[i].text = _time(result.splits[i])
	saved.text = _best()
	improvement.text = "New personal best!" if result.new_pb else ""
	if result.previous_pb != null:
		improvement.text += "   Previous PB   %s     %+.3f s" % [_time(result.previous_pb), (result.ticks-result.previous_pb)/60.0]

func _best() -> String:
	var pb := "No finish yet" if GameState.pb_ticks == null else "Personal best    " + _time(GameState.pb_ticks)
	return pb + ("    •    Session only" if GameState.session_only else "")

func _time(ticks: int) -> String:
	var ms := roundi(ticks*1000.0/C.HZ)
	return "%d:%02d.%03d" % [floori(ms/60000.0), floori(ms/1000.0)%60, ms%1000]

func _ordinal(rank: int) -> String:
	return str(rank) + ["", "st", "nd", "rd", "th", "th", "th"][rank]

func show_phase(state: String) -> void:
	if volume_dirty:
		GameState.save_data()
		volume_dirty = false
	title.visible = state == "MENU"
	pause.visible = state == "PAUSED"
	hud.visible = state in ["COUNTDOWN", "PLAYING"]
	results.visible = state == "RESULTS"
	if title.visible:
		best.text = _best()
		start.grab_focus()
	elif pause.visible:
		resume.grab_focus()
	elif results.visible:
		replay.grab_focus()
	elif state == "COUNTDOWN" and GameState.race.countdown_ticks == 180:
		pickup_until = 0

func _pickup(id: int, _index: int) -> void:
	if id == 0:
		pickup_until = GameState.race.elapsed_ticks + 90

func present(race: RaceSimulation.RaceState, target: int) -> void:
	if not hud.visible:
		return
	var p := race.player
	place.text = "%s  /  6" % _ordinal(p.rank)
	stage.text = "%s%s   •   %d m" % ["" if race.eligible else "Preview  ", C.STAGES[p.stage], p.progress_m]
	elapsed.text = _time(race.elapsed_ticks)
	split.text = "Split   " + _time(p.stage_ticks)
	if p.stage_ticks < 120 and p.stage > 0:
		split.text = C.STAGES[p.stage-1] + "   " + _time(p.splits_ticks.back())
	delta_pb.text = _pb_delta(p, race.elapsed_ticks)
	ribbon.race = race
	ribbon.queue_redraw()
	countdown_panel.visible = race.elapsed_ticks < 45
	countdown.text = str(ceili(race.countdown_ticks/60.0)) if race.countdown_ticks else "GO"
	lower.visible = p.stage not in [S.T1, S.T2]
	transition_panel.visible = not lower.visible
	if not lower.visible:
		qte.player = p
		qte.queue_redraw()
		return
	speed.text = "%.1f m/s    •    %s" % [p.speed_mps, C.Effort.keys()[p.effort].capitalize()]
	heart.text = "%d bpm   /   Z%d   %s" % [p.hr_bpm, p.zone, ADVICE[p.zone]]
	stamina.text = "%s    %d / 100" % ["Low stamina" if p.stamina < 30 else "Stamina", p.stamina]
	stamina.add_theme_color_override("font_color", AMBER if p.stamina < 30 else INK)
	gauge.max_value = 18 if p.bonked else 100
	gauge.value = p.stamina
	beat.text = _rhythm(p)
	tactic.text = _tactics(p, target)
	terrain.text = _conditions(p, race.elapsed_ticks)
	if p.bonked:
		stamina.text = "Recovery    %d / 18" % p.stamina
		beat.text = "BONK    /    Recover to 18"
		tactic.text = "Keep steering while stamina refills"
	beat.add_theme_color_override("font_color", AMBER if p.bonked else MINT)

func _pb_delta(p: RacerState, ticks: int) -> String:
	var trace := GameState.pb_trace
	if trace.is_empty():
		return "PB    —"
	var lo := 0
	var hi := trace.size()-1
	while lo < hi:
		var mid := (lo+hi) >> 1
		if trace[mid][3] < p.stage or trace[mid][1] < p.progress_m:
			lo = mid+1
		else:
			hi = mid
	var reference: float = trace[lo][0]
	if lo and trace[lo][1] > trace[lo-1][1]:
		var weight := inverse_lerp(trace[lo-1][1], trace[lo][1], p.progress_m)
		reference = lerpf(trace[lo-1][0], reference, weight)
	return "PB    %+.2f s" % ((ticks-reference)/60.0)

func _draw_ring() -> void:
	var center := rhythm_ring.size/2
	rhythm_ring.draw_circle(center, 10, MINT, false, 2, true)
	rhythm_ring.draw_circle(center, 10+beat_fraction*12, MINT if in_window else INK, false, 3, true)

func _rhythm(p: RacerState) -> String:
	var period: int = C.PERIOD[p.stage]
	var tick := p.stage_ticks+1
	var index := maxi(1, roundi(float(tick)/period))
	var left := index*period-tick
	if index == p.judged_beat or left < -C.WINDOW:
		left += period
	beat_fraction = clampf(float(left)/period, 0, 1)
	in_window = absi(left) <= C.WINDOW
	rhythm_ring.visible = not p.bonked
	rhythm_ring.queue_redraw()
	var cue := "NOW" if in_window else "%.2f s" % (left/60.0)
	var grade := "Slow down" if p.spam_ticks else p.rhythm_grade
	return "%s     %s     %s" % ["W / S   Cadence" if p.stage == S.BIKE else "Space   Rhythm", cue, grade]

func _tactics(p: RacerState, target: int) -> String:
	if p.stage == S.SWIM:
		return "A / D   Steer     W / S   Effort     Shift   Sprint"
	if p.stage == S.RUN:
		if p.kick_active:
			return "Final kick!"
		if p.kick_used:
			return "Kick spent"
		return "Shift / F   Kick   •   Requires 30 stamina" if p.progress_m >= C.KICK_M else "Kick at %d m" % C.KICK_M
	if p.boost_ticks:
		return "Slingshot   %.1f s" % (p.boost_ticks/60.0)
	if p.cooldown_ticks:
		return "Cooldown   %.1f s" % (p.cooldown_ticks/60.0)
	if p.charge_ticks == C.CHARGE:
		return "Release or tap Shift to launch"
	if target >= 0:
		return "Hold Space / E   •   Draft %.1f / 2 s" % (p.charge_ticks/60.0)
	return "Follow a wheel   •   Hold Space / E to draft"

func _conditions(p: RacerState, ticks: int) -> String:
	if p.stage == S.SWIM:
		return "Current   %+.0f%%" % (p.current*100)
	var detail := "Grade   %+.0f%%" % (p.grade*100) if p.stage == S.BIKE else "%d m remaining" % ceili(2000-p.progress_m)
	if p.launch_ticks:
		detail += "    •    Fast start"
	for station in stations:
		var distance := station.x-p.progress_m
		if distance > 0 and distance <= 40:
			detail += "    •    Aid %s  %d m" % ["left" if station.y < 0 else "right", ceili(distance)]
	if ticks < pickup_until:
		detail += "    •    Aid collected"
	return detail
