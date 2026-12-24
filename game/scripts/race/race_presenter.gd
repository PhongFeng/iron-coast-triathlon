extends Node3D

const S := RaceConfig.Stage
const COLORS := ["ff573d", "ffd237", "258aff", "ce53ec", "23e8aa", "ff89aa"]
const SKIN := ["bd704b", "784231", "efb883", "cc8456", "8d4a37", "e39c75"]
const CLIPS := [&"SwimStroke", &"TransitionAction", &"BikePedal", &"TransitionAction", &"RunSprint", &"Celebrate"]
const WHEEL_RADIUS := 0.340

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
var stage := -1
var previous_lane := 0.0
var lane_adjustment := 0.0
var lean := 0.0

func setup(id: int) -> void:
	vfx.setup(id == 0)
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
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
	var phase := 0.0
	var bike := r.stage == S.BIKE
	var swim := r.stage == S.SWIM
	var moving := r.speed_mps > 0
	var turn := clampf((r.lateral_offset-previous_lane)/maxf(delta*3, 0.001), -1, 1)
	previous_lane = r.lateral_offset
	lean = lerpf(lean, -turn*0.28, 1-exp(-8*delta)) if bike and moving else 0.0
	$Body.rotation.z = lean

	if stage != r.stage:
		stage = r.stage
		player.play(CLIPS[stage])
		# Both GLBs share a ground origin and a 0.96 m saddle contact.
		# Only the prone stroke needs its hips aligned to the lagoon.
		athlete.position.y = -0.025 if swim else 0.0
		cap.visible = swim
		bicycle.position.x = 0.0 if bike else 0.52
	helmet.visible = bike or (stage == S.T1 and r.stage_ticks >= RaceConfig.QTE_TICKS[1]) \
		or (stage == S.T2 and r.stage_ticks < RaceConfig.QTE_TICKS[1])
	bicycle.visible = bike or (stage == S.T1 and r.stage_ticks >= RaceConfig.QTE_TICKS[2]) \
		or (stage == S.T2 and r.stage_ticks < RaceConfig.QTE_TICKS[0])

	if stage == S.FINISH:
		# The results screen keeps presenting after the simulation clock stops.
		player.advance(delta)
	elif stage == S.T1 or stage == S.T2:
		player.seek(fmod(float(r.stage_ticks) / RaceConfig.HZ, player.current_animation_length), true)
	else:
		# leg_distance integrates actual speed, including acceleration and boosts.
		# Sample directly so skipped frames and off-camera racers never drift.
		var seconds: float = r.leg_distance / RaceConfig.BASE[stage]
		var duration := player.current_animation_length
		if stage == S.RUN:
			seconds += 0.25 * duration # Start on the planted left foot.
		var time := fmod(seconds, duration)
		phase = time / duration
		player.seek(time, true)
		if bike:
			# Imported +Z forward means rolling about local +X.
			for wheel in wheels:
				wheel.rotation.x = r.leg_distance / WHEEL_RADIUS
			var angle := TAU * time / duration
			crank.rotation.x = angle
			for pedal in pedals:
				pedal.rotation.x = -angle

	if not effects:
		vfx.reset()
	elif r.id >= 0:
		vfx.present(r, phase, leader, delta)
