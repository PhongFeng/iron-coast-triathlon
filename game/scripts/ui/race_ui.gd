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
const GOLD := Color("#ffcf65")
const ZONES := [Color("#87caff"), MINT, Color("#d6ec78"), AMBER, Color("#ff8588")]

@export var ui_font: FontFile
var captions: Dictionary[Control, String] = {}
var targets: Dictionary[Label, int] = {}
var title_language: Button
var pause_language: Button
var ghost_toggle: Button
var levels: Dictionary[HSlider, Label] = {}
var last_result := {}
var last_target := -1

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
var volume: HSlider
var bgm_volume: HSlider
var sfx_volume: HSlider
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
var podium: VBoxContainer
var zones: Array[Label] = []
var arc := Control.new()
var arc_fraction := 0.0
var kick: Label
@onready var edges: ColorRect = $Edges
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
	safe.theme.default_font = ui_font
	bold.base_font = ui_font
	italic.base_font = ui_font
	italic.variation_transform = Transform2D(Vector2(1,0.18), Vector2.DOWN, Vector2.ZERO)
	title = _screen("Title")
	hud = _screen("HUD")
	pause = _screen("Pause")
	results = _screen("Podium")
	_build_title()
	_build_hud()
	_build_pause()
	_build_results()
	I18n.language_changed.connect(_translate)
	_translate()
	GameState.race_finished.connect(_finish)
	GameState.beat_judged.connect(qte.judged)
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
	if not value.is_empty():
		captions[label] = value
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
	if not caption.is_empty():
		captions[button] = caption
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
	# Start, restart and Title clear the old mix synchronously.
	button.pressed.connect(AudioManager.play_ui_click)
	return button

func _medal(parent: Node, ink: Color, px: int) -> Label:
	var row := _box(parent, true)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 7)
	var icon := Control.new()
	icon.custom_minimum_size = Vector2(px, px)
	row.add_child(icon)
	var label := _label(row, "", px, ink)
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
	var logo := _label(menu, "title.name", 64, INK, true)
	logo.add_theme_font_override("font", italic)
	_label(menu, "title.subtitle", 21, MINT, true)
	best = _label(menu, "", 19, MUTED, true)
	var spacing := Control.new()
	spacing.custom_minimum_size.y = 6
	menu.add_child(spacing)
	start = _button(menu, "title.start", start_requested.emit, true)
	start.name = "StartButton"
	title_language = _button(title, "settings.switch", _switch_language)
	title_language.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	title_language.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var info := _card(title, Control.PRESET_BOTTOM_WIDE, true)
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 34)
	var route := _box(info)
	_label(route, "title.course", 18, MINT)
	_label(route, "title.distance")
	_targets(route)
	info.add_child(VSeparator.new())
	var keys := _box(info)
	_label(keys, "title.controls", 18, MINT)
	_label(keys, "controls.movement")
	_label(keys, "controls.actions")

func _targets(parent: Node) -> void:
	var medals := _box(parent, true)
	medals.alignment = BoxContainer.ALIGNMENT_CENTER
	for ticks in C.MEDAL_TICKS:
		var medal := C.medal(ticks)
		targets[_medal(medals, MEDALS[medal], 19)] = ticks

func _input(event: InputEvent) -> void:
	# Handle the focused switch before Main's global Start shortcut.
	if title_language.has_focus() and event is InputEventKey and event.pressed and not event.echo and (
		event.is_action("ui_accept") or event.physical_keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]):
		get_viewport().set_input_as_handled()
		title_language.pressed.emit()

func _switch_language() -> void:
	I18n.set_language("zh" if I18n.language == "en" else "en")
	best.text = _best()

func _translate(_language := "") -> void:
	# Keep the counters of dense Chinese glyphs open at HUD sizes.
	bold.variation_embolden = 0.28 if I18n.language == "zh" else 0.75
	italic.variation_embolden = 0.38 if I18n.language == "zh" else 1.15
	for control in captions:
		control.text = I18n.t(captions[control])
	for label in targets:
		var ticks := targets[label]
		label.text = I18n.t("medal.target", [I18n.t("medal." + C.medal(ticks).to_lower()), _time(ticks).trim_suffix(".000")])
	for i in zones.size():
		zones[i].text = I18n.t("hud.zone", [i+1])
	best.text = _best()
	_settings()
	ribbon.queue_redraw()
	qte.queue_redraw()
	if GameState.race and GameState.state in ["PLAYING", "COUNTDOWN", "PAUSED"]:
		_update_hud(GameState.race, last_target)
	elif GameState.state == "RESULTS" and not last_result.is_empty():
		_finish(last_result)

func _build_pause() -> void:
	var box := _card(pause)
	box.custom_minimum_size.x = 460
	box.add_theme_constant_override("separation", 12)
	_label(box, "pause.heading", 36, INK, true)
	resume = _button(box, "pause.resume", resume_requested.emit, true)
	volume = _slider(box, "settings.master", AudioManager.apply_master_volume)
	bgm_volume = _slider(box, "settings.music", AudioManager.apply_bgm_volume)
	sfx_volume = _slider(box, "settings.sfx", AudioManager.apply_sfx_volume)
	ghost_toggle = _button(box, "", _toggle_ghost)
	pause_language = _button(box, "", _switch_language)
	_button(box, "pause.restart", start_requested.emit)
	_button(box, "pause.title", GameState.set_state.bind("MENU"))

func _slider(box: Control, key: String, apply: Callable) -> HSlider:
	var row := _box(box, true)
	var level := _label(row, "", 19)
	level.custom_minimum_size.x = 206
	level.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var slider := HSlider.new()
	slider.max_value = 1
	slider.step = 0.05
	slider.custom_minimum_size.y = 44
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(slider)
	levels[slider] = level
	slider.focus_entered.connect(slider.queue_redraw)
	slider.focus_exited.connect(slider.queue_redraw)
	slider.draw.connect(func():
		if slider.has_focus():
			slider.draw_style_box(safe.theme.get_stylebox("focus", "Button"), Rect2(Vector2.ZERO, slider.size))
	)
	slider.value_changed.connect(func(value: float):
		apply.call(value)
		level.text = I18n.t(key, [roundi(value*100)])
		GameState.save_data()
	)
	return slider

func _toggle_ghost() -> void:
	GameState.ghost_enabled = not GameState.ghost_enabled
	GameState.save_data()
	_settings()

func _settings() -> void:
	_sync_level(volume, "settings.master", GameState.master_volume)
	_sync_level(bgm_volume, "settings.music", GameState.bgm_volume)
	_sync_level(sfx_volume, "settings.sfx", GameState.sfx_volume)
	ghost_toggle.text = I18n.t("settings.choice", [I18n.t("settings.ghost"),
		I18n.t("settings.on" if GameState.ghost_enabled else "settings.off")])
	pause_language.text = I18n.t("settings.choice", [I18n.t("settings.language"),
		I18n.t("settings.english" if I18n.language == "en" else "settings.chinese")])

func _sync_level(slider: HSlider, key: String, value: float) -> void:
	slider.set_value_no_signal(value)
	levels[slider].text = I18n.t(key, [roundi(value*100)])

func _build_hud() -> void:
	var top := _box(hud, true)
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	var left := _card(top)
	left.custom_minimum_size.x = 210
	place = _label(left, "", 36, MINT)
	stage = _label(left, "", 18)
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
	vitals.custom_minimum_size.x = 310
	vitals.add_theme_constant_override("separation", 4)
	speed = _label(vitals, "", 23)
	stamina = _label(vitals)
	gauge = ProgressBar.new()
	gauge.show_percentage = false
	gauge.custom_minimum_size.y = 10
	var fill := StyleBoxFlat.new()
	fill.bg_color = MINT
	gauge.add_theme_stylebox_override("fill", fill)
	vitals.add_child(gauge)
	heart = _label(vitals, "", 18)
	var bar := _box(vitals, true)
	bar.add_theme_constant_override("separation", 5)
	for i in ZONES.size():
		var zone := _label(bar, "", 16, DARK, true)
		zone.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		zone.add_theme_font_override("font", bold)
		var style := StyleBoxFlat.new()
		style.set_corner_radius_all(4)
		style.bg_color = ZONES[i]
		zone.add_theme_stylebox_override("normal", style)
		zones.append(zone)
	lower.add_spacer(false)
	var hints := _card(lower)
	hints.custom_minimum_size.x = 420
	hints.alignment = BoxContainer.ALIGNMENT_CENTER
	var rhythm := _box(hints, true)
	rhythm.alignment = BoxContainer.ALIGNMENT_CENTER
	rhythm_ring.custom_minimum_size = Vector2(48,48)
	rhythm.add_child(rhythm_ring)
	rhythm_ring.draw.connect(_draw_ring)
	beat = _label(rhythm, "", 24, MINT, true)
	var action := _box(hints, true)
	action.alignment = BoxContainer.ALIGNMENT_CENTER
	arc.custom_minimum_size = Vector2(38,38)
	action.add_child(arc)
	arc.draw.connect(_draw_charge)
	tactic = _label(action, "", 19, INK, true)
	kick = _label(action, "event.kick", 24, DARK, true)
	var banner := StyleBoxFlat.new()
	banner.bg_color = GOLD
	banner.set_corner_radius_all(6)
	kick.add_theme_stylebox_override("normal", banner)
	terrain = _label(hints, "", 18, MUTED, true)
	var pause_button := _button(top, "pause.button", GameState.set_state.bind("PAUSED"))
	pause_button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	pause_button.name = "PauseButton"
	pause_button.focus_mode = Control.FOCUS_NONE
	var transitions := _card(hud, Control.PRESET_CENTER_BOTTOM)
	transitions.add_child(qte)
	transition_panel = transitions.get_parent()

func _build_results() -> void:
	var box := _card(results)
	box.custom_minimum_size.x = 880
	box.add_theme_constant_override("separation", 10)
	finish_rank = _label(box, "", 30, MINT, true)
	_targets(box)
	box.add_child(HSeparator.new())
	var columns := _box(box, true)
	podium = _box(columns)
	podium.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	podium.alignment = BoxContainer.ALIGNMENT_CENTER
	_label(podium, "results.standings", 17, MUTED)
	columns.add_child(VSeparator.new())
	var result := _box(columns)
	result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	result.alignment = BoxContainer.ALIGNMENT_CENTER
	var headline := _box(result, true)
	headline.alignment = BoxContainer.ALIGNMENT_CENTER
	badge = _medal(headline, MINT, 26)
	total = _label(headline, "", 38, INK)
	gap = _label(result, "", 18, MUTED, true)
	result.add_child(HSeparator.new())
	for i in 5:
		var row := _box(result, true)
		var transition := i in [S.T1, S.T2]
		var caption: String = ["stage.swim", "results.t1", "stage.bike", "results.t2", "stage.run"][i]
		var heading := _label(row, caption, 18 if transition else 21, MUTED if transition else INK)
		heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		times.append(_label(row, "", 20, MUTED if transition else MINT))
	box.add_child(HSeparator.new())
	saved = _label(box, "", 22, INK, true)
	improvement = _label(box, "", 19, MINT, true)
	var buttons := _box(box, true)
	replay = _button(buttons, "results.replay", start_requested.emit, true)
	replay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(buttons, "pause.title", GameState.set_state.bind("MENU"))

func _standings() -> void:
	# Keep the simulation roster in ID order. Its ranks already include tie breaks.
	for child in podium.get_children().slice(1):
		child.free()
	var field := GameState.race.racers.duplicate()
	field.sort_custom(func(a, b): return a.rank < b.rank)
	for racer: RacerState in field:
		var player := racer.id == 0
		var panel := PanelContainer.new()
		var style := StyleBoxFlat.new()
		style.bg_color = MINT if player else Color("#1c3349")
		style.set_corner_radius_all(6)
		style.content_margin_left = 12
		style.content_margin_right = 12
		panel.add_theme_stylebox_override("panel", style)
		panel.custom_minimum_size.y = 38
		podium.add_child(panel)
		var row := _box(panel, true)
		var ink := DARK if player else INK
		var rank := _label(row, "", 19, ink)
		rank.text = I18n.ordinal(racer.rank)
		rank.custom_minimum_size.x = 58
		var athlete := _label(row, "", 19, ink)
		athlete.text = I18n.racer_name(racer.id)
		athlete.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var status := I18n.t("results.left", [ceili(C.START[S.FINISH] - racer.progress_m)])
		if racer.finish_ticks != null:
			status = _time(racer.finish_ticks)
		_label(row, "", 19, ink if racer.finish_ticks != null else MUTED).text = status

func _finish(result: Dictionary) -> void:
	last_result = result
	_standings()
	var heading := I18n.t("results.finish" if GameState.race.eligible else "results.preview")
	finish_rank.text = I18n.t("results.rank", [heading, I18n.ordinal(result.place)])
	total.text = _time(result.ticks)
	var medal := C.medal(result.ticks)
	badge.text = I18n.t("medal." + medal.to_lower()).to_upper()
	badge.add_theme_color_override("font_color", MEDALS[medal])
	badge.get_parent().get_child(0).queue_redraw()
	gap.text = I18n.t("results.fastest")
	for limit in C.MEDAL_TICKS:
		if result.ticks > limit:
			gap.text = I18n.t("results.gap", [_time(result.ticks-limit), I18n.t("medal." + C.medal(limit).to_lower())])
	for i in 5:
		times[i].text = _time(result.splits[i])
	saved.text = _best()
	improvement.visible = GameState.race.eligible and (result.new_pb or result.previous_pb != null)
	improvement.text = I18n.t("pb.new") if result.new_pb else ""
	if result.previous_pb != null:
		var difference: float = (result.ticks-int(result.previous_pb))/float(C.HZ)
		improvement.text += I18n.t("pb.previous", [_time(result.previous_pb), difference])
		improvement.add_theme_color_override("font_color", AMBER if difference > 0 else MINT)
	else:
		improvement.add_theme_color_override("font_color", MINT)

func _best() -> String:
	var pb := I18n.t("pb.none") if GameState.pb_ticks == null else I18n.t("pb.best", [_time(GameState.pb_ticks)])
	return pb + (I18n.t("pb.session") if GameState.session_only else "")

func _time(ticks: int) -> String:
	var ms := roundi(ticks*1000.0/C.HZ)
	return I18n.t("hud.time", [floori(ms/60000.0), floori(ms/1000.0)%60, ms%1000])

func show_phase(state: String) -> void:
	edges.visible = false
	title.visible = state == "MENU"
	pause.visible = state == "PAUSED"
	hud.visible = state in ["COUNTDOWN", "PLAYING"]
	results.visible = state == "RESULTS"
	if title.visible:
		best.text = _best()
		start.grab_focus()
	elif pause.visible:
		_settings()
		resume.grab_focus()
	elif results.visible:
		replay.grab_focus()
	elif state == "COUNTDOWN" and GameState.race.elapsed_ticks == 0:
		pickup_until = 0
		qte.reset()
		kick.hide()
		arc.hide()
		arc_fraction = 0.0

func _pickup(id: int, _index: int) -> void:
	if id == 0:
		pickup_until = GameState.race.elapsed_ticks + 90

func present(race: RaceSimulation.RaceState, target: int) -> void:
	if not hud.visible:
		return
	last_target = target
	_update_hud(race, target)

func _update_hud(race: RaceSimulation.RaceState, target: int) -> void:
	var p := race.player
	place.text = I18n.t("hud.place", [I18n.ordinal(p.rank)])
	var prefix := "" if race.eligible else I18n.t("hud.preview")
	stage.text = I18n.t("hud.stage", [prefix, I18n.stage_name(p.stage), p.progress_m])
	elapsed.text = _time(race.elapsed_ticks)
	split.text = I18n.t("hud.split", [_time(p.stage_ticks)])
	if p.stage_ticks < 120 and p.stage > 0:
		split.text = I18n.t("hud.last_split", [I18n.stage_name(p.stage-1), _time(p.splits_ticks.back())])
	delta_pb.text = _pb_delta(p, race.elapsed_ticks)
	ribbon.race = race
	ribbon.queue_redraw()
	countdown_panel.visible = race.elapsed_ticks < 45
	countdown.text = I18n.t("hud.countdown", [ceili(race.countdown_ticks/float(C.HZ))]) if race.countdown_ticks else I18n.t("hud.go")
	lower.visible = p.stage not in [S.T1, S.T2]
	transition_panel.visible = not lower.visible
	_feedback(p, race.elapsed_ticks)
	if not lower.visible:
		qte.player = p
		qte.queue_redraw()
		return
	var effort := I18n.t("effort." + C.Effort.keys()[p.effort].to_lower())
	speed.text = I18n.t("hud.speed", [p.speed_mps, effort])
	heart.text = I18n.t("hud.heart", [p.hr_bpm, p.zone, I18n.t("zone.%d" % p.zone)])
	stamina.text = I18n.t("hud.gauge", [I18n.t("hud.low" if p.stamina < 30 else "hud.stamina"), p.stamina])
	stamina.add_theme_color_override("font_color", AMBER if p.stamina < 30 else INK)
	gauge.max_value = 18 if p.bonked else 100
	gauge.value = p.stamina
	beat.text = _rhythm(p)
	tactic.text = _tactics(p, target)
	terrain.text = _conditions(p, race.elapsed_ticks)
	if p.bonked:
		stamina.text = I18n.t("hud.recovery", [p.stamina])
		beat.text = I18n.t("hud.bonk")
		tactic.text = I18n.t("hud.steer")
	beat.add_theme_color_override("font_color", AMBER if p.bonked else MINT)

func _pb_delta(p: RacerState, ticks: int) -> String:
	if not GameState.ghost or not GameState.race or not GameState.race.eligible:
		return I18n.t("pb.missing")
	var reference := GameState.ghost.reference_ticks(p.stage, p.progress_m)
	if not is_finite(reference) or reference < 0:
		return I18n.t("pb.missing")
	return I18n.t("pb.delta", [(ticks-reference)/float(C.HZ)])

func _feedback(p: RacerState, ticks: int) -> void:
	var pulse := 0.5 - 0.5*cos(TAU*ticks/C.HZ)
	kick.visible = p.stage == S.RUN and p.kick_active and not p.bonked
	tactic.visible = not kick.visible
	edges.visible = hud.visible and (p.bonked or kick.visible)
	edges.color = Color("#ff253580") if p.bonked else Color(GOLD, 0.18 + 0.2*pulse)
	arc.visible = p.stage == S.BIKE and not p.bonked and (p.draft_target_id > 0 or p.boost_ticks > 0)
	tactic.add_theme_color_override("font_color", GOLD if arc.visible else INK)
	if arc.visible:
		arc_fraction = float(p.boost_ticks)/C.BOOST if p.boost_ticks else float(p.charge_ticks)/C.CHARGE
		arc.queue_redraw()
	for i in zones.size():
		var active := i+1 == p.zone
		zones[i].modulate.a = 1.0 if active else 0.84
		zones[i].pivot_offset = zones[i].size/2
		zones[i].scale = Vector2.ONE * (1.0 + 0.07*pulse if active and p.zone >= 4 else 1.0)
	heart.add_theme_color_override("font_color", ZONES[p.zone-1])

func _draw_charge() -> void:
	var center := arc.size/2
	arc.draw_circle(center, 15, Color("#485360"), false, 4, true)
	arc.draw_arc(center, 15, -PI/2, TAU*arc_fraction-PI/2, 48, GOLD, 4, true)
	arc.draw_colored_polygon(PackedVector2Array([center+Vector2(-3,-6), center+Vector2(6,0), center+Vector2(-3,6)]), GOLD)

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
	var cue := I18n.t("qte.now") if in_window else I18n.t("hud.timer", [left/float(C.HZ)])
	var grade := ""
	if p.spam_ticks:
		grade = I18n.t("event.slow")
	elif not p.rhythm_grade.is_empty():
		grade = I18n.t("grade." + p.rhythm_grade.to_lower())
	return I18n.t("hud.beat", [I18n.t("controls.bike" if p.stage == S.BIKE else "controls.rhythm"), cue, grade])

func _tactics(p: RacerState, target: int) -> String:
	if p.stage == S.SWIM:
		return I18n.t("controls.swim")
	if p.stage == S.RUN:
		if p.kick_used:
			return I18n.t("event.spent")
		return I18n.t("controls.kick") if p.progress_m >= C.KICK_M else I18n.t("event.unlock", [C.KICK_M])
	if p.boost_ticks:
		return I18n.t("event.boost", [p.boost_ticks/float(C.HZ)])
	if p.cooldown_ticks:
		return I18n.t("event.cooldown", [p.cooldown_ticks/float(C.HZ)])
	if p.charge_ticks == C.CHARGE:
		return I18n.t("controls.launch")
	if p.draft_target_id > 0:
		return I18n.t("event.drafting", [floori(100.0*p.charge_ticks/C.CHARGE)])
	if target >= 0:
		return I18n.t("controls.draft")
	return I18n.t("event.follow")

func _conditions(p: RacerState, ticks: int) -> String:
	if p.stage == S.SWIM:
		return I18n.t("event.current", [p.current*100])
	var detail := I18n.t("event.grade", [p.grade*100]) if p.stage == S.BIKE else I18n.t("event.remaining", [ceili(2000-p.progress_m)])
	if p.launch_ticks:
		detail += I18n.t("event.fast_start")
	for station in stations:
		var distance := station.x-p.progress_m
		if distance > 0 and distance <= 40:
			detail += I18n.t("event.aid", [I18n.t("event.left" if station.y < 0 else "event.right"), ceili(distance)])
	if ticks < pickup_until:
		detail += I18n.t("event.collected")
	return detail
