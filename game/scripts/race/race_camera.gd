extends Camera3D

const S := RaceConfig.Stage
# Course-local offsets stay below the gantries even at the top of the climb.
const OFFSETS := [
	Vector3(0, 2.05, 4.65), Vector3(0, 2.25, 5.0), Vector3(0, 2.65, 5.3),
	Vector3(0, 2.25, 5.0), Vector3(0.46, 2.15, 4.6), Vector3(0, 2.45, 5.8)
]
const VFX = preload("res://scripts/race/race_vfx.gd")
var streaks: Array[MeshInstance3D] = []
var orbit := 0.0
var offset := Vector3.ZERO
var aim := Vector3.ZERO

func _ready() -> void:
	streaks = VFX.pool(self, "Streak", 24, QuadMesh.new(), [VFX.paint(Color("ebffff9a")), VFX.paint(Color("fff4b969"))])

func follow(course: CoastalCourse, p: RacerState, delta: float, snap := false, effects := true) -> void:
	if snap:
		orbit = 0.0
	var frame := course.sample(p.progress_m, p.lateral_offset)
	var desired: Vector3 = OFFSETS[p.stage]
	var target := Vector3(0, 0.94, -1.6)
	var lens := 58.0
	var speed := 0.0
	match p.stage:
		S.SWIM:
			target = Vector3(0, 0.13, -1.55)
		S.BIKE:
			desired.x = clampf(1.4 - p.lateral_offset * 0.36, 0.25, 1.6)
			target = Vector3(0, 1.0, -2.65)
			if p.boost_ticks > 0 and not p.bonked:
				speed = 1.0
			elif RaceConfig.grade_at(p.progress_m) < 0:
				speed = 0.65
			if not effects:
				speed = 0.0
			lens = 61.0 + 5.0 * speed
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
	if absf(fov - lens) < 0.001:
		fov = lens
	_streaks(p.stage_ticks, speed)
	position = frame.transform * offset
	look_at(frame.transform * aim, Vector3.UP)

# Short dashes radiate through the outer edges of the camera plane.
func _streaks(ticks: int, speed: float) -> void:
	var half_height := tan(deg_to_rad(fov * 0.5))
	for i in streaks.size():
		var part := streaks[i]
		part.visible = speed > 0.0
		if not part.visible:
			continue
		var t := fmod(i * 0.618 + ticks * (0.018 + speed * 0.021), 1.0)
		var side := 1 if i % 2 else -1
		var ray := Vector2(side * 1.78, sin(i * 8.42) * 0.91)
		var xy := ray * half_height * (0.63 + 0.54 * t)
		part.position = Vector3(xy.x, xy.y, -1.0)
		part.rotation.z = ray.angle()
		part.scale = Vector3((0.14 + 0.17 * speed) * t, 0.005 * sin(PI*t) + 0.0001, 1)
