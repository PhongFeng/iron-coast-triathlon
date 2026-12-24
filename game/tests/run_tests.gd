extends Node

func _ready() -> void:
	var results := []
	var passed := true

	# 1. Verify Autoloads are live
	if GameState != null and AudioManager != null:
		results.append({"name": "autoloads_ready", "passed": true})
	else:
		passed = false
		results.append({"name": "autoloads_ready", "passed": false, "error": "autoloads missing"})

	# 2. Verify main 3D scene instantiates cleanly
	var packed = load("res://scenes/main.tscn")
	if packed is PackedScene:
		var inst = packed.instantiate()
		if inst is Node3D:
			results.append({"name": "main_scene_load", "passed": true})
		else:
			passed = false
			results.append({"name": "main_scene_load", "passed": false, "error": "root is not Node3D"})
		inst.free()
	else:
		passed = false
		results.append({"name": "main_scene_load", "passed": false, "error": "failed to load res://scenes/main.tscn"})

	# 3. Verify Compatibility renderer is active for WebGL 2.0
	var method = ProjectSettings.get_setting("rendering/renderer/rendering_method", "")
	if method == "gl_compatibility":
		results.append({"name": "webgl_compatibility_renderer", "passed": true})
	else:
		passed = false
		results.append({"name": "webgl_compatibility_renderer", "passed": false, "error": "renderer is " + str(method)})

	# 4. Verify GameState score logic
	var original_path := GameState.save_path
	GameState.save_path = "user://score_test_%d.json" % get_instance_id()
	GameState.reset_run()
	GameState.add_score(10)
	if GameState.score == 10 and GameState.state == "PLAYING":
		results.append({"name": "game_state_score", "passed": true})
	else:
		passed = false
		results.append({"name": "game_state_score", "passed": false, "error": "score update failed"})

	if FileAccess.file_exists(GameState.save_path):
		DirAccess.remove_absolute(GameState.save_path)
	GameState.save_path = original_path

	var checks := preload("res://tests/test_race_simulation.gd").new().run()
	checks.append_array(preload("res://tests/test_course.gd").new().run())
	for result in checks:
		results.append(result)
		passed = passed and result.passed

	var summary := {"passed": passed, "total": results.size(), "cases": results}
	print("SMITHARNESS_TESTS_JSON: " + JSON.stringify(summary))
	get_tree().quit(0 if passed else 1)
