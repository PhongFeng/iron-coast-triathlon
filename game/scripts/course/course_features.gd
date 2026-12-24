class_name CourseFeatures
extends RefCounted

const Rules = preload("res://scripts/race/race_config.gd")
const T1 := 300
const T2 := 1400
const FINISH := 2000
const LANE_LIMIT := 3.0
const AIDS := Rules.PICKUPS
const CURRENTS := [Vector2i(75, 150), Vector2i(150, 225)]
const GATES := {T1: "T1", T2: "T2", FINISH: "FINISH"}

class CourseSample:
	var position: Vector3
	var forward: Vector3
	var right: Vector3
	var up: Vector3
	var transform: Transform3D
	var grade: float
	var current: float
	var surface: StringName
	var lane_min := -LANE_LIMIT
	var lane_max := LANE_LIMIT
	var gate: String = ""
	# Marker at this station, independent of the racer's pickup mask.
	var aid_index := -1
	var aid_lane := 0.0

	func _init(m: float) -> void:
		grade = Rules.grade_at(m)
		current = Rules.current_at(m)
		surface = &"water" if m < T1 else (&"asphalt" if m < T2 else &"promenade")
		if m == floor(m):
			gate = GATES.get(int(m), "")
			for i in AIDS.size():
				if AIDS[i].x == m:
					aid_index = i
					aid_lane = AIDS[i].y
