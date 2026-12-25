extends Node3D

const S := RaceConfig.Stage
const COLORS := ["ff573d", "ffd237", "258aff", "ce53ec", "23e8aa", "ff89aa"]
const SKIN := ["bd704b", "784231", "efb883", "cc8456", "8d4a37", "e39c75"]
const CLIPS := [&"SwimStroke", &"TransitionAction", &"BikePedal", &"TransitionAction", &"RunSprint", &"Celebrate"]
const STAGE_BLEND := 0.22
const MAX_CADENCE := 1.8 # Includes downhill sprint with rhythm and slingshot.
const WHEEL_RADIUS := 0.340

# Course-local clearance above each pose, independent of steering and the rig.
const MARKER_HEIGHT := [0.85, 2.19, 2.17, 2.19, 2.21, 2.35]

@onready var athlete: Node3D = $Body/Athlete
@onready var skeleton: Skeleton3D = $Body/Athlete/ARM_Athlete/Skeleton3D
@onready var player: AnimationPlayer = $Body/Athlete/AnimationPlayer
@onready var cap: MeshInstance3D = skeleton.get_node("SwimCapMesh")
@onready var helmet: MeshInstance3D = skeleton.get_node("AeroHelmetMesh")
@onready var bicycle: Node3D = $Body/Bicycle
@onready var wheels: Array[Node3D] = [$Body/Bicycle/RoadBike/FrontWheel, $Body/Bicycle/RoadBike/RearWheel]
@onready var crank: Node3D = $Body/Bicycle/RoadBike/Crankset
@onready var pedals: Array[Node3D] = [crank.get_node("PedalLeft"), crank.get_node("PedalRight")]

@onready var vfx := $VFX
var _tag_key := ""
var stage := -1
var previous_lane := 0.0
var lane_adjustment := 0.0
var lean := 0.0
var _last_ticks := 0
var _last_distance := 0.0
var _blend_left := 0.0

func _ready() -> void:
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	# GLTF imports these cycles as one-shots. All views share the same clips.
	for clip in [&"SwimStroke", &"BikePedal", &"RunSprint", &"TransitionAction"]:
		player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR

func _refresh_tag(_language := "") -> void:
	$Marker/Tag.text = I18n.t(_tag_key)

func _show_marker(key: String) -> void:
	_tag_key = key
	$Marker.show()
	I18n.language_changed.connect(_refresh_tag)
	_refresh_tag()

func setup_ghost() -> void:
	_show_marker("tag.ghost")
	$Marker/Tag.modulate = Color("ffda68")
	$Marker/Tag.font_size = 26

func setup(id: int) -> void:
	if id == 0:
		_show_marker("tag.you")
		# Draw the outlined pointer once, at twice the label resolution.
		var image := Image.new()
		image.load_svg_from_string('''<svg xmlns="http://www.w3.org/2000/svg" width="72" height="44">
			<path d="M6 5 L36 18 L66 5 V21 L36 39 L6 21 Z" fill="#4dffca"
				stroke="#041021" stroke-width="5" stroke-linejoin="round"/></svg>''')
		$Marker/Chevron.texture = ImageTexture.create_from_image(image)
		$Marker/Chevron.show()
	vfx.setup(id == 0)
	var kit := Color(COLORS[id])
	var colors := {"TriSuit_Primary": kit, "SwimCap": kit, "AeroHelmet": kit,
		"BikeFrame_Primary": kit, "Skin": Color(SKIN[id])}
	for mesh: MeshInstance3D in $Body.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			var source := mesh.mesh.surface_get_material(i)
			if colors.has(source.resource_name):
				var material := source.duplicate() as StandardMaterial3D
				material.albedo_color = colors[source.resource_name]
				mesh.set_surface_override_material(i, material)

func present(r: RacerState, course: CoastalCourse, delta: float, lane: float,
		leader: RacerState = null, effects := true) -> void:
	var blend := 1.0 - exp(-10.0 * delta) if delta > 0 else 1.0
	lane_adjustment = lerpf(lane_adjustment, lane - r.lateral_offset, blend)
	transform = course.sample(r.progress_m, r.lateral_offset + lane_adjustment).transform
	var bike := r.stage == S.BIKE
	var swim := r.stage == S.SWIM
	var moving := r.speed_mps > 0
	var turn := clampf((r.lateral_offset-previous_lane)/maxf(delta*3, 0.001), -1, 1)
	previous_lane = r.lateral_offset
	lean = lerpf(lean, -turn*0.28, 1-exp(-8*delta)) if bike and moving and delta > 0 else 0.0
	$Body.rotation.z = lean

	var changed := stage != r.stage
	var rewind := not changed and (r.stage_ticks < _last_ticks or
		(r.stage_ticks == _last_ticks and r.leg_distance != _last_distance))
	var snap := delta == 0 or stage < 0 or r.stage < stage or rewind
	if changed or (snap and _blend_left > 0):
		stage = r.stage
		if not _tag_key.is_empty():
			$Marker.visible = stage != S.FINISH
			$Marker.position.y = MARKER_HEIGHT[stage]
		_blend_left = 0.0 if snap else STAGE_BLEND
		if snap:
			player.stop()
		player.play(CLIPS[stage], _blend_left)
		_last_ticks = 0
		_last_distance = 0.0
		# Both GLBs share a ground origin and a 0.96 m saddle contact.
		# Only the prone stroke needs its hips aligned to the lagoon.
		athlete.position.y = -0.025 if swim else 0.0
		cap.visible = swim
		bicycle.position.x = 0.0 if bike else 0.52
	helmet.visible = bike or (stage == S.T1 and r.stage_ticks >= RaceConfig.QTE_TICKS[1]) \
		or (stage == S.T2 and r.stage_ticks < RaceConfig.QTE_TICKS[1])
	bicycle.visible = bike or (stage == S.T1 and r.stage_ticks >= RaceConfig.QTE_TICKS[2]) \
		or (stage == S.T2 and r.stage_ticks < RaceConfig.QTE_TICKS[0])

	var phase := _animate(r, delta, snap, changed)
	_blend_left = maxf(0.0, _blend_left - delta)
	_last_ticks = r.stage_ticks
	_last_distance = r.leg_distance
	if bike or snap:
		# Imported +Z forward means rolling about local +X.
		for wheel in wheels:
			wheel.rotation.x = r.leg_distance / WHEEL_RADIUS if bike else 0.0
		var angle := TAU * phase if bike else 0.0
		crank.rotation.x = angle
		for pedal in pedals:
			pedal.rotation.x = -angle

	if not effects:
		vfx.reset()
	elif r.id >= 0:
		vfx.present(r, phase, leader, delta)

func _animate(r: RacerState, delta: float, snap: bool, changed: bool) -> float:
	if stage == S.FINISH:
		# The results screen keeps presenting after the simulation clock stops.
		player.advance(delta)
		if _blend_left > 0:
			player.advance(0.0) # Apply the updated blend weight on this frame.
		return 0.0

	var duration := player.current_animation_length
	var ticks := r.stage_ticks if snap else r.stage_ticks - _last_ticks
	var offset := duration * 0.25 if stage == S.RUN else 0.0 # Planted left foot.
	var step := float(ticks) / RaceConfig.HZ
	if stage != S.T1 and stage != S.T2:
		var base: float = RaceConfig.BASE[stage]
		# Distance integrates speed across skipped physics ticks. A repeated
		# render of the same tick must not add a second stride.
		if snap:
			step = r.leg_distance / base
		elif ticks == 1:
			step *= clampf(r.speed_mps / base, 0.0, MAX_CADENCE)
		elif ticks > 1:
			step = clampf((r.leg_distance - _last_distance) / base, 0.0, step * MAX_CADENCE)

	if snap:
		# Preview, rewind or random-access ghost sample.
		player.seek(fposmod(offset + step, duration), true)
	elif _blend_left > 0:
		# AnimationPlayer scales its fade with animation time. Advance the
		# blend in real seconds, then sample the incoming clip at race time.
		var position_before := offset if changed else player.current_animation_position
		player.advance(delta)
		player.seek(fposmod(position_before + step, duration), true)
	elif step > 0:
		player.advance(step)
	return fposmod(player.current_animation_position / duration, 1.0)
