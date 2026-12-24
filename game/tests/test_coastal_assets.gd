extends RefCounted

const CourseTests = preload("res://tests/test_course.gd")
const WATER = preload("res://shaders/coastal_water.gdshader")
# Representative mounted instance for each import, including both batched props.
const PROPS := {
	"aid_station":"Tent550", "coastal_bridge_arch":"BridgeArch", "finish_arch":"FinishArch",
	"palm_tree":"PalmsLeft", "swim_buoy":"Buoys0", "transition_rack":"T1Rack1",
}

func run(main: Node) -> Array:
	var checks := []
	var course := main.get_node("CoastalCourse")
	var nested := true
	for prop in PROPS:
		var packed := load("res://assets/models/%s.glb" % prop) as PackedScene
		var model := packed.instantiate() if packed else null
		checks.append({"name":"coastal_pbr_" + prop, "passed":model != null and _has_pbr(model)})
		var placed := course.get_node_or_null(PROPS[prop])
		var copies := 1
		if placed is MultiMeshInstance3D:
			copies = placed.multimesh.instance_count
		nested = nested and model != null and placed != null and copies > 0 \
			and CourseTests.triangles(placed) == copies * CourseTests.triangles(model)
		if model:
			model.free()
	checks.append({"name":"nested_coastal_triangles", "passed":nested})


	for label in ["Atlantic", "Lagoon"]:
		var water := course.get_node_or_null(label) as MeshInstance3D
		var mat := water.get_active_material(0) as ShaderMaterial if water and water.mesh else null
		checks.append({"name":"race_water_" + label, "passed":mat != null and mat.shader == WATER
			and mat.get_shader_parameter("lagoon") == (label == "Lagoon")})

	# Count the mounted hierarchy, including hidden equipment and all MultiMesh copies.
	var racers := main.get_node("Racers")
	var equipped := racers.get_child_count() == 6
	for racer in racers.get_children():
		equipped = equipped and CourseTests.triangles(racer.athlete) == 6868 \
			and CourseTests.triangles(racer.bicycle) == 4972
	var field := CourseTests.triangles(racers)
	var scenery := CourseTests.triangles(course)
	var total := CourseTests.triangles(main)
	print("Race triangles (all stages): ", total, " scenery: ", scenery, " racers: ", field)
	checks.append({"name":"six_equipped_racer_triangles", "passed":equipped and field >= 6 * 11840})
	checks.append({"name":"race_scene_budget", "passed":scenery > 0 and field > 0
		and total >= scenery + field and total <= 150000})
	return checks

func _has_pbr(model: Node) -> bool:
	var meshes := model.find_children("*", "MeshInstance3D", true, false)
	if model is MeshInstance3D:
		meshes.append(model)
	for part: MeshInstance3D in meshes:
		if not part.mesh or part.mesh.get_surface_count() == 0:
			return false
		for i in part.mesh.get_surface_count():
			var mat := part.get_active_material(i) as StandardMaterial3D
			if not mat or mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED \
					or not (mat.metallic >= 0 and mat.metallic <= 1 and mat.roughness >= 0 and mat.roughness <= 1):
				return false
	return not meshes.is_empty() and CourseTests.triangles(model) > 0
