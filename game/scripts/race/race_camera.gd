extends Camera3D

const S := RaceConfig.Stage
# Course-local offsets stay below the gantries even at the top of the climb.
const OFFSETS := [
	Vector3(0, 2.05, 4.65), Vector3(0, 2.25, 5.0), Vector3(0, 2.65, 5.3),
	Vector3(0, 2.25, 5.0), Vector3(0.46, 2.15, 4.6), Vector3(0, 2.45, 5.8)
]
var orbit := 0.0
var offset := Vector3.ZERO
var aim := Vector3.ZERO

func follow(course: CoastalCourse, p: RacerState, delta: float, snap := false) -> void:
	var frame := course.sample(p.progress_m, p.lateral_offset)
	var desired: Vector3 = OFFSETS[p.stage]
	var target := Vector3(0, 0.94, -1.6)
	var lens := 58.0
	match p.stage:
		S.SWIM:
			target = Vector3(0, 0.13, -1.55)
		S.BIKE:
			desired.x = clampf(1.4 - p.lateral_offset * 0.36, 0.25, 1.6)
			target = Vector3(0, 1.0, -2.65)
			lens = 66 if p.boost_ticks else 61
		S.T1, S.T2, S.FINISH:
			target = Vector3(0, 1.1, -0.2)
	if GameState.state == "MENU":
		orbit += delta * 0.24
		desired = Vector3(0, 2.4, 5.4).rotated(Vector3.UP, 0.65 * sin(orbit))
		target = Vector3(0, 0.15, -1.2)
	var weight := 1.0 if snap else 1.0 - exp(-5.0 * delta)
	offset = offset.lerp(desired, weight)
	aim = aim.lerp(target, weight)
	fov = lerpf(fov, lens, weight)
	position = frame.transform * offset
	look_at(frame.transform * aim, Vector3.UP)
