extends Node3D

const Racer := preload("res://scenes/race/racer.tscn")
const Preview := preload("res://scripts/race/stage_preview.gd")
const C = preload("res://scripts/race/race_config.gd")
const S := C.Stage
@onready var course: CoastalCourse = $CoastalCourse
@onready var controls := $PlayerController
@onready var camera := $Camera3D
@onready var ui := $UI
@onready var menu: VBoxContainer = ui.menu

var vfx_enabled := true
var ghost_view: Node3D
var lineup := RaceSimulation.RaceState.new(42)

func _ready() -> void:
	# Keep the starting signal above the swimmer's name.
	ui.countdown_panel.anchor_top = 0.31
	ui.countdown_panel.anchor_bottom = 0.31
	for marker in C.PICKUPS:
		var station := course.sample(marker.x)
		ui.stations.append(Vector2(marker.x, station.aid_lane))
	for r in lineup.racers:
		var view := Racer.instantiate()
		$Racers.add_child(view)
		view.setup(r.id)
	GameState.state_changed.connect(_on_state_changed)
	GameState.stage_changed.connect(_on_stage_changed)
	ui.start_requested.connect(_on_start_pressed)
	ui.resume_requested.connect(_on_resume_pressed)
	_on_state_changed(GameState.state)
	_present(0, true)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready():
		if GameState.state in ["COUNTDOWN", "PLAYING"]:
			GameState.set_state("PAUSED")

func _input(event: InputEvent) -> void:
	if GameState.state == "MENU" and event is InputEventKey and event.pressed and not event.echo and (
		event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE] or
		event.physical_keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]):
		get_viewport().set_input_as_handled()
		_on_start_pressed()
	elif event.is_action_pressed("pause_game"):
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
	elif GameState.ghost and GameState.ghost_enabled != is_instance_valid(ghost_view):
		_present_ghost(GameState.race)

func _present(delta: float, snap := false) -> void:
	var race := GameState.race if GameState.race else lineup
	var p := race.player
	var target := -1
	if p.stage == S.BIKE and not (p.bonked or p.cooldown_ticks or p.boost_ticks):
		target = GameState.simulation.draft_target(race)
	# The prompt can advertise a new candidate before the next simulation tick.
	# Render only the rider the simulation actually locked.
	var leader: RacerState
	if p.draft_target_id > 0 and p.draft_target_id < race.racers.size():
		leader = race.racers[p.draft_target_id]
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
			view.present(r, course, delta, lane, leader, vfx_enabled)
	course.present_currents(p, vfx_enabled)
	camera.follow(course, p, delta, snap, vfx_enabled)
	_present_ghost(race)
	ui.present(race, target)

func _present_ghost(race: RaceSimulation.RaceState) -> void:
	if not (GameState.ghost and GameState.ghost_enabled and race.eligible and race.phase == "PLAYING"):
		_clear_ghost()
		return
	if not ghost_view:
		ghost_view = GameState.ghost.create_view()
		add_child(ghost_view)
	GameState.ghost.present(ghost_view, course, race.elapsed_ticks, race.player.progress_m)
	if ghost_view.visible:
		_separate_tags()

func _separate_tags() -> void:
	var marker: Node3D = ghost_view.get_node("Marker")
	var tag: Label3D = marker.get_node("Tag")
	if camera.is_position_behind(marker.global_position):
		return
	var player_marker: Node3D = $Racers.get_child(0).get_node("Marker")
	# Compare projected anchors in fixed-size Label3D units, including FOV changes.
	var gap: Vector2 = camera.unproject_position(marker.global_position) \
		- camera.unproject_position(player_marker.global_position)
	gap *= 2.0 * tan(deg_to_rad(camera.fov * 0.5)) / (get_viewport().get_visible_rect().size.y * tag.pixel_size)
	const CLEARANCE := 120.0 # Half widths of YOU and PB GHOST plus outline and gutter.
	var shift := 0.0
	if gap.y > -34 and gap.y < 60 and absf(gap.x) < CLEARANCE:
		shift = -CLEARANCE - gap.x if gap.x < -1 else CLEARANCE - gap.x
	tag.offset.x = shift

func _on_stage_changed(id: int, _stage: int, _ticks: int) -> void:
	if id == 0:
		controls.clear_edges()

func _clear_ghost() -> void:
	if ghost_view:
		ghost_view.free()
		ghost_view = null

func _on_state_changed(state: String) -> void:
	if state in ["MENU", "COUNTDOWN", "RESULTS"]:
		_clear_ghost()
	# Keep steering and effort held through GO. Pause already cleared all holds.
	if state == "PLAYING":
		controls.clear_edges()
	else:
		controls.reset()

func _on_start_pressed() -> void:
	var from_title := GameState.state == "MENU"
	GameState.start_race(42, true, course.sample)
	_present(0, not from_title)

func _on_resume_pressed() -> void:
	GameState.set_state(GameState.race.phase)

func _on_restart_pressed() -> void:
	_on_start_pressed()
