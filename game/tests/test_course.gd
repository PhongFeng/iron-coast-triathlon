extends RefCounted

const Preview = preload("res://scenes/course/course_preview.tscn")
const Features = preload("res://scripts/course/course_features.gd")

func run() -> Array:
	var preview := Preview.instantiate()
	var course = preview.get_node("CoastalCourse")
	# Tests may run during the scene tree's ready notification.
	course._ready()
	var results := []
	var previous := Vector3.FORWARD
	var valid := true
	for m in range(0, 2001, 5):
		var s: Features.CourseSample = course.sample(m)
		valid = valid and s.transform.is_finite() and previous.dot(s.forward) > 0.99
		valid = valid and s.transform.basis.is_equal_approx(s.transform.basis.orthonormalized())
		valid = valid and s.lane_min == -3 and s.lane_max == 3
		for side in [-1, 1]:
			var edge: Vector3 = course.sample(m, side * 5).position
			valid = valid and edge.distance_to(s.position + s.right * side * 3) < 0.001
		previous = s.forward
	results.append({"name": "course_frames_and_bounds", "passed": valid})
	valid = course.sample(-1).position == Vector3.ZERO and course.sample(2010).gate == "FINISH"
	for m in 2000:
		var a: Vector3 = course.sample(m).position
		var b: Vector3 = course.sample(m + 1).position
		valid = valid and absf(a.distance_to(b) - 1) < 0.001
		valid = valid and course.sample(m + 0.5).position.distance_to(a.lerp(b, 0.5)) < 0.001
	results.append({"name": "course_arc_length", "passed": valid})
	valid = course.sample(299.99).surface == &"water" and course.sample(300).surface == &"asphalt"
	valid = valid and course.sample(300).gate == "T1" and course.sample(1400).gate == "T2"
	valid = valid and course.sample(1399.99).surface == &"asphalt" and course.sample(1400).surface == &"promenade"
	results.append({"name": "course_transitions", "passed": valid})
	valid = course.sample(600).grade == 0.04 and course.sample(800).grade == -0.04
	valid = valid and course.sample(800).position.y > 7.9 and absf(course.sample(1000).position.y) < 0.001
	results.append({"name": "course_bridge", "passed": valid})
	valid = course.sample(75).current == -0.05 and course.sample(150).current == 0.05 and course.sample(225).current == 0
	for i in Features.AIDS.size():
		var p: Vector2 = Features.AIDS[i]
		var s: Features.CourseSample = course.sample(p.x, p.y)
		valid = valid and s.aid_index == i and s.aid_lane == p.y
		var pad := course.get_node_or_null("Aid%d" % p.x) as MeshInstance3D
		valid = valid and pad != null and pad.position.distance_to(s.position + s.up * 0.035) < 0.001
	results.append({"name": "course_currents_and_aid_markers", "passed": valid})
	var triangles := 0
	for child in course.get_children():
		if child is MultiMeshInstance3D:
			triangles += child.multimesh.mesh.get_faces().size() / 3 * child.multimesh.instance_count
		elif child is MeshInstance3D:
			triangles += child.mesh.get_faces().size() / 3
		elif child is Label3D:
			triangles += child.text.length() * 2
	print("Course triangles (all sectors): ", triangles)
	results.append({"name": "course_scenery_budget", "passed": triangles > 0 and triangles <= 66000})
	preview.free()
	return results
