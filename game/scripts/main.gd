extends Node3D

const Racer := preload("res://scenes/race/racer.tscn")
const Preview := preload("res://scripts/race/stage_preview.gd")
const C = preload("res://scripts/race/race_config.gd")
const S := C.Stage
const KEYS := {"left": "A", "right": "D", "beat": "Space"}

@onready var course: CoastalCourse = $CoastalCourse
@onready var controls := $PlayerController
@onready var camera := $Camera3D
@onready var menu := $UI/MenuOverlay/Card/VBox
@onready var pause := $UI/PauseOverlay/Card/VBox
@onready var score: Label = $UI/HUD/TopBar/ScoreLabel
@onready var hint: Label = $UI/HUD/TopBar/HintLabel
@onready var prompt: Label = $UI/Prompt

var lineup := RaceSimulation.RaceState.new(42)
var pickup_until := 0
var stations: Array[Vector2] = []

func _ready() -> void:
	for marker in C.PICKUPS:
		var station := course.sample(marker.x)
		stations.append(Vector2(marker.x, station.aid_lane))
	for r in lineup.racers:
		var view := Racer.instantiate()
		$Racers.add_child(view)
		view.setup(r.id)
	GameState.state_changed.connect(_on_state_changed)
	GameState.stage_changed.connect(_on_stage_changed)
	GameState.pickup_taken.connect(_on_pickup)
	pause.get_node("VolumeSlider").value = GameState.master_volume
	pause.get_node("VolumeSlider").value_changed.connect(_on_volume_changed)
	var theme := Theme.new()
	theme.default_font_size = 20
	for type in ["Label", "Button"]:
		theme.set_color("font_color", type, Color("#f0f5fd"))
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("#0b1322eb")
	panel.set_content_margin_all(14)
	panel.set_corner_radius_all(10)
	theme.set_stylebox("panel", "PanelContainer", panel)
	theme.set_stylebox("normal", "Label", panel)
	for node in $UI.get_children():
		node.theme = theme
	for button in $UI.find_children("*", "Button"):
		button.custom_minimum_size.y = 44
	menu.get_node("Title").add_theme_font_size_override("font_size", 27)
	_on_state_changed(GameState.state)
	_present(0, true)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready():
		if GameState.state in ["COUNTDOWN", "PLAYING"]:
			GameState.set_state("PAUSED")

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("pause_game"):
		if GameState.state in ["PLAYING", "COUNTDOWN"]:
			GameState.set_state("PAUSED")
		elif GameState.state == "PAUSED":
			_on_resume_pressed()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("stage_preview") and GameState.state != "PAUSED":
		controls.reset()
		Preview.advance(course)
		_present(0, true)
		get_viewport().set_input_as_handled()
	elif GameState.state in ["PLAYING", "COUNTDOWN"]:
		controls.handle(event, GameState.race.player.stage)

func _physics_process(_delta: float) -> void:
	if GameState.state in ["PLAYING", "COUNTDOWN"]:
		GameState.step_race(controls.consume(GameState.race.player.stage))

func _process(delta: float) -> void:
	if GameState.state != "PAUSED":
		_present(delta)

func _present(delta: float, snap := false) -> void:
	var race := GameState.race if GameState.race else lineup
	var p := race.player
	var target := -1
	if p.stage == S.BIKE and not (p.bonked or p.cooldown_ticks or p.boost_ticks):
		target = GameState.simulation.draft_target(race)
	for r in race.racers:
		var view := $Racers.get_child(r.id)
		var gap := absf(r.progress_m-p.progress_m)
		view.visible = gap < 180
		if view.visible:
			var lane := r.lateral_offset
			# At the grid and shared gates, make room for a player in a rival's
			# lane. Never change the lane used for standings, drafting or aid.
			if r.id and gap < 2.0:
				var separation := lane - p.lateral_offset
				var side := -1.0 if separation < 0 else 1.0
				var overlap := maxf(0.0, 0.62 - absf(separation))
				lane += side * overlap * (1.0 - smoothstep(0, 2, gap))
			view.present(r, course, delta, lane, r.id == target)
	camera.follow(course, p, delta, snap)
	_hud(race, target)

func _hud(race: RaceSimulation.RaceState, target: int) -> void:
	var p := race.player
	var preview := "PREVIEW   " if not race.eligible else ""
	var time := "%d:%05.2f" % [floori(race.elapsed_ticks/3600.0), fmod(race.elapsed_ticks/60.0, 60)]
	score.text = "%s%s   /   %d m   /   #%d of 6    %s" % [preview, C.STAGES[p.stage], p.progress_m, p.rank, time]
	hint.text = "%.1f m/s    %s    %d%% stamina    %d bpm" % [p.speed_mps, C.Effort.keys()[p.effort], p.stamina, p.hr_bpm]
	if GameState.state == "MENU":
		prompt.text = "2 km    /    Swim   •   Bike   •   Run\nA D   Steer      W S   Effort      Shift   Sprint      Space   Rhythm      Esc   Pause"
	elif GameState.state == "COUNTDOWN":
		prompt.text = "Swim   /   %d" % ceili(race.countdown_ticks/60.0)
	elif p.stage == S.FINISH:
		prompt.text = "%s%s    •    %s    •    Place %d / 6" % [preview, race.medal, time, p.rank]
	elif p.stage in [S.T1, S.T2]:
		var tiles := PackedStringArray()
		for i in 3:
			var dt: int = C.QTE_TICKS[i]-p.stage_ticks
			var result: String = p.qte_grades[i]
			if result.is_empty():
				result = "NOW" if absi(dt) <= C.PERFECT else ("Late" if dt < 0 else "%.1fs" % (dt/60.0))
			tiles.append("%s   %s" % [KEYS[C.QTE_KEYS[p.stage][i]], result])
		var remaining := ""
		if p.duration_ticks:
			remaining = "    •    Go in %.1fs" % ((p.duration_ticks - p.stage_ticks)/60.0)
		prompt.text = "%s     /     %d of 6 points%s" % ["      /      ".join(tiles), p.qte_points, remaining]
	else:
		var period: int = C.PERIOD[p.stage]
		var ticks := period - p.stage_ticks % period
		var beat := "NOW" if ticks <= 5 or (p.stage_ticks >= period and ticks >= period-5) else "%.1fs" % (ticks/60.0)
		var key := "W / S" if p.stage == S.BIKE else "Space"
		var rhythm := "%s   %s    %s" % [key, beat, "Slow down" if p.spam_ticks else p.rhythm_grade]
		if p.bonked:
			rhythm = "Recover to 18%"
		elif p.launch_ticks:
			rhythm += "    Fast start"
		prompt.text = rhythm + "\n" + _tactics(p, target)

func _tactics(p: RacerState, target: int) -> String:
	if p.stage == S.SWIM:
		return "A D   Steer     /     Current  %+.0f%%" % (p.current*100)
	var aid := ""
	for station in stations:
		var gap: float = station.x-p.progress_m
		if gap > 0 and gap <= 40:
			var lane: float = station.y
			aid = "    Aid %s  %d m" % ["left" if lane < 0 else "right", ceili(gap)]
	if GameState.race.elapsed_ticks < pickup_until:
		aid = "    Aid collected"
	if p.stage == S.RUN:
		if p.kick_active:
			return "Final kick!" + aid
		if p.kick_used:
			return "Kick spent" + aid
		return ("Shift / F   Kick   (30% stamina)" if p.progress_m >= C.KICK_M else "Kick at %d m" % C.KICK_M) + aid
	var draft := "Follow a wheel   •   Hold Space / E"
	if p.boost_ticks:
		draft = "Slingshot   %.1fs" % (p.boost_ticks/60.0)
	elif p.cooldown_ticks:
		draft = "Cooldown   %.1fs" % (p.cooldown_ticks/60.0)
	elif p.charge_ticks == C.CHARGE:
		draft = "Release or tap Shift to launch"
	elif target >= 0:
		draft = "Hold Space / E   •   Draft %.1f / 2s" % (p.charge_ticks/60.0)
	return "Grade %+.0f%%    /    " % (p.grade*100) + draft + aid

func _on_stage_changed(id: int, _stage: int, _ticks: int) -> void:
	if id == 0:
		controls.clear_edges()

func _on_pickup(id: int, _index: int) -> void:
	if id == 0:
		pickup_until = GameState.race.elapsed_ticks + 90

func _on_state_changed(state: String) -> void:
	# Keep steering and effort held through GO. Pause already cleared all holds.
	if state == "PLAYING":
		controls.clear_edges()
	else:
		controls.reset()
	if state == "RESULTS":
		$UI/MenuOverlay.anchor_bottom = 0.47
	elif state == "MENU":
		$UI/MenuOverlay.anchor_bottom = 0.58
	if state == "COUNTDOWN":
		pickup_until = 0
	$UI/HUD.visible = state != "MENU"
	$UI/MenuOverlay.visible = state in ["MENU", "RESULTS"]
	$UI/PauseOverlay.visible = state == "PAUSED"
	prompt.visible = state != "PAUSED"
	if $UI/MenuOverlay.visible:
		menu.get_node("Title").text = "IRON COAST   /   TRIATHLON" if state == "MENU" else "FINISH"
		menu.get_node("StartButton").text = "Start" if state == "MENU" else "Retry"
		menu.get_node("StartButton").grab_focus()
	elif state == "PAUSED":
		pause.get_node("ResumeButton").grab_focus()

func _on_start_pressed() -> void:
	var from_title := GameState.state == "MENU"
	GameState.start_race(42, true, course.sample)
	_present(0, not from_title)

func _on_resume_pressed() -> void:
	GameState.set_state(GameState.race.phase)

func _on_restart_pressed() -> void:
	_on_start_pressed()

func _on_volume_changed(value: float) -> void:
	AudioManager.apply_master_volume(value)
	GameState.save_data()
