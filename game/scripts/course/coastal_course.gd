class_name CoastalCourse
extends Path3D

const Features = preload("res://scripts/course/course_features.gd")
const Builder = preload("res://scripts/course/course_builder.gd")

const VFX = preload("res://scripts/race/race_vfx.gd")
var currents: Array[MeshInstance3D] = []
var _current_colors: Array[StandardMaterial3D] = []
var _stations := PackedInt32Array()
var _tangents := PackedVector3Array()

func _init() -> void:
	curve = Curve3D.new()
	curve.bake_interval = 1.0
	var point := Vector3.ZERO
	var previous := Vector3.FORWARD
	for m in Features.FINISH + 1:
		curve.add_point(point)
		# Keep the central span straight. Integrate unit steps so curve point
		# indices are exact metre stations even at changes of slope.
		var yaw := 0.44 * sin(TAU * m / 600.0) if m < 600 else 0.0
		if m >= 1000:
			yaw = -0.68 * sin(TAU * (m - 1000) / 1000.0)
		var step := Vector3(sin(yaw), Features.Rules.grade_at(m), -cos(yaw)).normalized()
		_tangents.append((previous + step).normalized())
		point += step
		previous = step

func _ready() -> void:
	Builder.new().build(self)
	_build_currents()

## Course-local frame. Positive offset goes right. Local -Z points down-course.
func sample(progress_m: float, lateral_offset := 0.0) -> Features.CourseSample:
	var m := clampf(progress_m, 0, Features.FINISH)
	var i := mini(int(m), Features.FINISH - 1)
	var s := Features.CourseSample.new(m)
	s.forward = _tangents[i].lerp(_tangents[i + 1], m - i).normalized()
	s.right = s.forward.cross(Vector3.UP).normalized()
	s.up = s.right.cross(s.forward)
	s.position = curve.get_point_position(i).lerp(curve.get_point_position(i + 1), m - i)
	s.position += s.right * clampf(lateral_offset, s.lane_min, s.lane_max)
	s.transform = Transform3D(Basis(s.right, s.up, -s.forward), s.position)
	return s

# Inset chevrons echo the course builder's gold and mint boundary markings.
func _build_currents() -> void:
	var shape := SurfaceTool.new()
	shape.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1, 1]:
		var arm := Vector3(0.46 * side, 0, 0.44)
		var base := Vector3.BACK * 0.17
		for point in [Vector3.ZERO, arm, base, base, arm, arm + base]:
			shape.add_vertex(point)
	var chevron := shape.commit()
	for band in Features.CURRENTS:
		for m in range(band.x + 3, band.y, 9):
			_stations.append(m)
	var gold := VFX.paint(Color("ffe9a5db"))
	var mint := VFX.paint(Color("b8fff7db"))
	_current_colors = [gold, mint]
	currents = VFX.pool(self, "Flow", _stations.size() * 2, chevron, [gold])
	for i in currents.size():
		var frame := sample(_stations[i / 2], -2.4 if i % 2 else 2.4)
		currents[i].transform = frame.transform
		if frame.current > 0:
			currents[i].material_override = mint
		else:
			currents[i].rotate_y(PI)

func present_currents(p: RacerState, enabled: bool) -> void:
	var swim := enabled and p.stage == RaceConfig.Stage.SWIM
	if swim:
		for color in _current_colors:
			color.albedo_color.a = 0.73 + 0.24 * sin(p.stage_ticks * 0.17)
	for i in currents.size():
		var part := currents[i]
		var station := _stations[i / 2]
		part.visible = swim and station > p.progress_m - 5 and station < p.progress_m + 48
		if part.visible:
			var pulse := sin(p.stage_ticks * 0.1 - station * signf(RaceConfig.current_at(station)))
			part.scale = Vector3.ONE * (0.93 + 0.18 * pulse)
