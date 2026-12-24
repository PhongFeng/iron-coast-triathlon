class_name CoastalCourse
extends Path3D

const Features = preload("res://scripts/course/course_features.gd")
const Builder = preload("res://scripts/course/course_builder.gd")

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
