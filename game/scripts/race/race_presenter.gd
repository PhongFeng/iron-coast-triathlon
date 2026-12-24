extends Node3D

const S := RaceConfig.Stage
const COLORS := ["ff573d", "ffd237", "258aff", "ce53ec", "23e8aa", "ff89aa"]
const SKIN := ["bd704b", "784231", "efb883", "cc8456", "8d4a37", "e39c75"]
const NAVY := Color("#102039")
const WHITE := Color("#f5fcff")
const MINT := Color("#62ffe2")
var kit: Color
var skin: Color
var parts := {}
var wheels: Array[Node3D] = []
var previous_lane := 0.0
var lane_adjustment := 0.0
var lean := 0.0

func _part(parent: Node3D, key: String, mesh: Mesh, color: Color, size: Vector3, pos := Vector3.ZERO) -> MeshInstance3D:
	var model := MeshInstance3D.new()
	model.name = key
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.78
	if color == MINT or color == kit:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 0.28
	model.mesh = mesh
	model.material_override = mat
	model.scale = size
	model.position = pos
	parent.add_child(model)
	parts[key] = model
	return model

func _oval(parent: Node3D, key: String, color: Color, size: Vector3, pos := Vector3.ZERO) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radial_segments = 10
	mesh.rings = 5
	return _part(parent, key, mesh, color, size, pos)

func _link(key: String, a: Vector3, b: Vector3, width: float, depth := 0.0) -> void:
	var axis := b - a
	var side := axis.cross(Vector3.BACK)
	if side.length_squared() < 0.00001:
		side = Vector3.RIGHT
	side = side.normalized()
	var frame := Basis(side, axis.normalized(), side.cross(axis.normalized()))
	parts[key].transform = Transform3D(frame.scaled_local(Vector3(width, axis.length(), depth if depth else width)), (a+b)*0.5)

func setup(id: int) -> void:
	kit = Color(COLORS[id])
	skin = Color(SKIN[id])
	var torso := _part($Body, "Suit", BoxMesh.new(), kit, Vector3.ONE)
	for i in [1, 2, 2, 3, 2, 1][id]:
		var stripe := _part(torso, "Mark%d" % i, BoxMesh.new(), WHITE, Vector3(0.92, 0.13, 0.05), Vector3(0, 0, 0.51))
		match id:
			0: stripe.rotation.z = 0.56
			1: stripe.position.y = i*0.3 - 0.15
			2, 4:
				stripe.position.x = i*0.4 - 0.2
				stripe.scale.x = 0.49
				stripe.rotation.z = (2*i-1)*0.52 if id == 4 else 0.0
			3:
				stripe.scale.x = 0.15
				stripe.position.x = (i-1)*0.28
			5: stripe.scale.y = 0.28
	_oval($Body, "Head", skin, Vector3(0.29, 0.34, 0.32))
	_oval($Body, "Cap", kit, Vector3(0.33, 0.27, 0.37))
	_oval(parts.Cap, "Band", WHITE, Vector3(0.24, 1.03, 1.02))
	_oval($Body, "Shorts", NAVY, Vector3(0.41, 0.31, 0.32))
	for side in ["L", "R"]:
		for limb in ["Arm", "Forearm", "Thigh", "Calf"]:
			var tube := CylinderMesh.new()
			tube.radial_segments = 7
			tube.rings = 0
			tube.top_radius = 0.39
			tube.bottom_radius = 0.53
			_part($Body, side+limb, tube, NAVY if limb == "Thigh" else skin, Vector3.ONE)
		_oval($Body, side+"Shoe", WHITE, Vector3(0.14, 0.13, 0.28))
		_part($Wake, side, BoxMesh.new(), MINT, Vector3.ONE).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_build_bike()

func _build_bike() -> void:
	var crank := Vector3(0, 0.32, 0)
	var seat := Vector3(0, 0.91, 0.19)
	var bar := Vector3(0, 0.94, -0.55)
	var rear := Vector3(0, 0.35, 0.60)
	var front := Vector3(0, 0.35, -0.60)
	for hub in [rear, front]:
		var wheel := Node3D.new()
		$Body/Bicycle.add_child(wheel)
		wheel.position = hub
		wheels.append(wheel)
		var tire := TorusMesh.new()
		tire.inner_radius = 0.29
		tire.outer_radius = 0.35
		tire.rings = 20
		tire.ring_segments = 6
		var label := str(wheels.size())
		_part(wheel, "Tire"+label, tire, NAVY, Vector3.ONE).rotation.z = PI/2
		for i in 3:
			_part(wheel, "Spoke"+label+str(i), BoxMesh.new(), WHITE, Vector3(0.022, 0.61, 0.024)).rotation.x = i*PI/3
	for pair in [[rear, seat], [rear, crank], [seat, crank], [seat, bar], [crank, bar], [bar, front], [bar+Vector3.LEFT*0.29, bar+Vector3.RIGHT*0.29]]:
		var key := "Frame%d" % parts.size()
		_part($Body/Bicycle, key, BoxMesh.new(), kit, Vector3.ONE)
		_link(key, pair[0], pair[1], 0.06)

func present(r: RacerState, course: CoastalCourse, delta: float, lane: float, drafting: bool) -> void:
	var blend := 1.0 - exp(-10.0 * delta) if delta > 0 else 1.0
	lane_adjustment = lerpf(lane_adjustment, lane - r.lateral_offset, blend)
	transform = course.sample(r.progress_m, r.lateral_offset + lane_adjustment).transform
	var bike := r.stage == S.BIKE
	var swim := r.stage == S.SWIM
	var run := r.stage == S.RUN
	var moving := r.speed_mps > 0
	var turn := clampf((r.lateral_offset-previous_lane)/maxf(delta*3, 0.001), -1, 1)
	previous_lane = r.lateral_offset
	lean = lerpf(lean, -turn*0.28, 1-exp(-8*delta)) if bike and moving else 0.0
	$Body.rotation.z = lean
	var mounting := r.stage == S.T1 and r.stage_ticks >= RaceConfig.QTE_TICKS[2]
	var dismounting := r.stage == S.T2 and r.stage_ticks < RaceConfig.QTE_TICKS[0]
	$Body/Bicycle.visible = bike or mounting or dismounting
	for wheel in wheels:
		wheel.rotation.x = -r.leg_distance/0.35
	var phase := 0.0
	if swim or bike or run:
		phase = PI * r.stage_ticks / RaceConfig.PERIOD[r.stage]
	if bike:
		phase *= 2
	var wave := sin(phase)
	var hip := Vector3(0, 0.94, 0)
	var shoulder := hip + Vector3(0, 0.52, -0.05)
	if swim:
		hip = Vector3(0, 0.06, 0.32)
		shoulder = Vector3(0, 0.12, -0.28)
	elif $Body/Bicycle.visible:
		hip = Vector3(0, 0.98, 0.19)
		shoulder = Vector3(0, 1.31, -0.26)
	elif run:
		hip.y += 0.08*absf(wave)
		shoulder = hip + Vector3(0, 0.53, -0.16 if r.kick_active else -0.09)
	elif r.stage != S.FINISH:
		shoulder.z -= 0.22*absf(sin(PI*minf(108,r.stage_ticks)/36))
	_link("Suit", hip, shoulder, 0.43, 0.28)
	parts.Shorts.position = hip
	parts.Head.position = shoulder + (Vector3(0, 0.05, -0.22) if swim else Vector3(0, 0.19, -0.09))
	parts.Cap.position = parts.Head.position + Vector3.UP*0.095
	var helmet := bike or (r.stage == S.T1 and r.stage_ticks >= RaceConfig.QTE_TICKS[1])
	helmet = helmet or (r.stage == S.T2 and r.stage_ticks < RaceConfig.QTE_TICKS[1])
	parts.Cap.scale = Vector3(0.39, 0.32, 0.48) if helmet else Vector3(0.33, 0.27, 0.37)
	$Wake.visible = moving and (swim or drafting or r.boost_ticks > 0 or r.kick_active)
	for sign_x in [-1.0, 1.0]:
		var key := "L" if sign_x < 0 else "R"
		var side: Vector3 = Vector3.RIGHT * sign_x
		var swing: float = wave*sign_x
		var lift: float = cos(phase)*sign_x
		var arm := shoulder + side*0.225
		var leg := hip + side*0.103
		var elbow := arm + Vector3(0, -0.32, 0.08)
		var hand := elbow + Vector3(0, -0.27, -0.15)
		var foot := Vector3(leg.x, 0.1, 0)
		var knee := leg.lerp(foot, 0.5) + Vector3.FORWARD*0.05
		if swim:
			elbow = arm + side*0.12 + Vector3(0, swing*0.34, lift*0.36)
			hand = elbow + Vector3(0, -0.14, lift*0.33)
			knee = leg + Vector3(0, 0.05*swing, 0.41)
			foot = knee + Vector3(0, 0.11*swing, 0.41)
		elif $Body/Bicycle.visible:
			elbow = arm + Vector3(0, -0.29, -0.05)
			hand = Vector3(arm.x, 0.94, -0.55)
			foot = Vector3(leg.x, 0.37 + lift*0.16, -swing*0.16)
			var reach := foot - leg
			knee = leg.lerp(foot, 0.5) + Vector3.RIGHT.cross(reach).normalized()*sqrt(maxf(0, 0.21-reach.length_squared()*0.25))
		elif run:
			elbow = arm + Vector3(0, -0.27, swing*0.25)
			hand = elbow + Vector3(0, 0.10-swing*0.12, -0.29)
			foot += Vector3(0, maxf(0, lift)*0.35, -swing*0.45)
			knee = leg.lerp(foot, 0.5) + Vector3.FORWARD*(0.10+maxf(0,lift)*0.22)
		elif r.stage == S.FINISH or r.stage_ticks < 80:
			hand = parts.Head.position + side*0.19
			elbow = arm + side*0.21
			if r.stage == S.FINISH:
				hand += side*0.34 + Vector3.UP*0.37
				elbow += Vector3.UP*0.22
		_link(key+"Arm", arm, elbow, 0.145)
		_link(key+"Forearm", elbow, hand, 0.115)
		_link(key+"Thigh", leg, knee, 0.19)
		_link(key+"Calf", knee, foot, 0.14)
		parts[key+"Shoe"].position = foot
		parts[key+"Shoe"].visible = not swim
		_link(key, side*0.21+Vector3(0,0.06,0.65), side*0.65+Vector3(0,0.06,1.55+0.18*swing if swim else 4.0), 0.055)
