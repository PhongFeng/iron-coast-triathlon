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
	var main: Node
	if packed is PackedScene:
		main = packed.instantiate()
		if main is Node3D:
			results.append({"name": "main_scene_load", "passed": true})
		else:
			passed = false
			results.append({"name": "main_scene_load", "passed": false, "error": "root is not Node3D"})
			if main:
				main.free()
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

	var checks := preload("res://tests/test_race_simulation.gd").new().run()
	checks.append_array(preload("res://tests/test_course.gd").new().run())
	# Mount the checked instance so its UI owns and frees its controls.
	if is_instance_valid(main) and main is Node3D:
		checks.append_array(_race_flow(main))
		main.free()
	for result in checks:
		results.append(result)
		passed = passed and result.passed

	var summary := {"passed": passed, "total": results.size(), "cases": results}
	print("SMITHARNESS_TESTS_JSON: " + JSON.stringify(summary))
	get_tree().quit(0 if passed else 1)

func _key(main: Node, code: Key, down := true, echo := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	event.echo = echo
	main._input(event)

func _tap(main: Node, code: Key) -> void:
	_key(main, code)
	_key(main, code, false)

func _race_flow(main: Node) -> Array:
	var checks := []
	var original := GameState.save_path
	GameState.save_path = "user://flow_%d.json" % get_instance_id()
	GameState.load_save()
	GameState.set_state("MENU")
	add_child(main)
	var total := preload("res://tests/test_course.gd").triangles(main)
	print("Race triangles (all stages): ", total)
	checks.append({"name":"race_scene_budget", "passed":total > 0 and total <= 150000})
	checks.append_array(_racer_models(main))
	main.menu.get_node("StartButton").pressed.emit()
	checks.append({"name":"start_from_menu", "passed":GameState.state == "COUNTDOWN"
		and GameState.race.eligible and GameState.race.player.stage == RaceConfig.Stage.SWIM
		and GameState.race.countdown_ticks == 180 and GameState.race.elapsed_ticks == 0})
	_tap(main, KEY_ESCAPE)
	main._physics_process(1.0/60)
	var paused := GameState.state == "PAUSED" and GameState.race.countdown_ticks == 180
	_tap(main, KEY_ESCAPE)
	for i in 180:
		main._physics_process(1.0/60)
	checks.append({"name":"countdown_pause_resume", "passed":paused and GameState.state == "PLAYING"})
	var p := GameState.race.player
	var order := [p.stage]
	var rhythm := false
	var kick := false
	var grade := false
	var current := false
	var visible_field := true
	var beats := {1:[KEY_A,KEY_SPACE,KEY_D], 3:[KEY_D,KEY_SPACE,KEY_A]}
	_key(main, KEY_A)
	for tick in 25000:
		if tick == 40:
			_key(main, KEY_A, false)
		if p.stage in beats:
			var index := RaceConfig.QTE_TICKS.find(p.stage_ticks+1)
			if index >= 0:
				_tap(main, beats[p.stage][index])
		elif p.stage_ticks == RaceConfig.PERIOD[p.stage]-1:
			_tap(main, KEY_W if p.stage == 2 else KEY_SPACE)
		if p.stage == 4 and p.progress_m >= RaceConfig.KICK_M and not p.kick_used:
			_tap(main, KEY_SHIFT)
		main._physics_process(1.0/60)
		if p.stage != order.back():
			order.append(p.stage)
		if tick % 30 == 0 or p.stage_ticks == 0:
			main._present(1.0/60)
			var position: Vector3 = main.course.sample(p.progress_m, p.lateral_offset).position
			visible_field = visible_field and main.camera.is_position_in_frustum(position)
		rhythm = rhythm or p.rhythm_grade == "Perfect"
		current = current or p.current < 0
		grade = grade or p.grade > 0
		kick = kick or p.kick_active
		if GameState.state == "RESULTS":
			break
	checks.append({"name":"input_course_chase", "passed":visible_field and rhythm and current and grade and kick and p.pickup_mask == 5})
	checks.append({"name":"unassisted_stage_order", "passed":order == [0, 1, 2, 3, 4, 5]
		and p.progress_m == 2000 and p.splits_ticks.size() == 5})
	checks.append({"name":"normal_finish", "passed":GameState.state == "RESULTS" and GameState.race.eligible
		and GameState.pb_ticks == p.finish_ticks and p.splits_ticks[1] == 132 and p.splits_ticks[3] == 132})
	var saved := FileAccess.get_sha256(GameState.save_path)
	var stages := true
	var charged := false
	var leaning := false
	for stage in 6:
		_tap(main, KEY_F7)
		_key(main, KEY_F7, true, true)
		stages = stages and GameState.race.player.stage == stage and not GameState.race.eligible
		stages = stages and GameState.race.player.splits_ticks.size() == stage
		if stage == RaceConfig.Stage.BIKE:
			var cyclist := GameState.race.player
			_key(main, KEY_SPACE)
			for tick in 600:
				main._physics_process(1.0/60)
				if cyclist.charge_ticks == RaceConfig.CHARGE:
					break
			_tap(main, KEY_SHIFT)
			main._physics_process(1.0/60)
			charged = cyclist.boost_ticks == RaceConfig.BOOST-1
			_key(main, KEY_SPACE, false)
			_key(main, KEY_D)
			main._physics_process(1.0/60)
			main._present(1.0/60)
			leaning = main.get_node("Racers/Racer/Body").rotation.z < 0
			_key(main, KEY_D, false)
	checks.append({"name":"space_shift_draft", "passed":charged and leaning})
	checks.append({"name":"explicit_preview_no_pb", "passed":stages and saved != "" and FileAccess.get_sha256(GameState.save_path) == saved})
	var finished := GameState.race
	main.ui.replay.pressed.emit()
	var fresh := GameState.race
	checks.append({"name":"eligible_restart", "passed":fresh != finished and fresh.eligible
		and GameState.state == "COUNTDOWN" and fresh.countdown_ticks == 180 and fresh.elapsed_ticks == 0
		and fresh.player.snapshot() == RacerState.new().snapshot() and fresh.trace.is_empty()
		and GameState.pb_ticks == p.finish_ticks})
	GameState.set_state("MENU")
	DirAccess.remove_absolute(GameState.save_path)
	GameState.save_path = original
	GameState.load_save()
	return checks

func _racer_models(main: Node) -> Array:
	var checks := []
	var field := main.get_node("Racers")
	var kits := {}
	var models_ok := field.get_child_count() == 6
	for racer in field.get_children():
		var suit: MeshInstance3D = racer.skeleton.get_node("AthleteMesh")
		var frame: MeshInstance3D = racer.bicycle.get_node("RoadBike/AeroFrame")
		var kit: Color = suit.get_active_material(0).albedo_color
		kits[kit] = true
		models_ok = models_ok and suit.skin != null and racer.skeleton.get_bone_count() == 20 \
			and kit == Color(racer.COLORS[racer.get_index()]) and frame.get_active_material(0).albedo_color == kit \
			and suit.get_active_material(2).albedo_color == Color(racer.SKIN[racer.get_index()])
	checks.append({"name":"six_skinned_racer_palettes", "passed":models_ok and kits.size() == 6})

	var view = field.get_child(0)
	var rig: Skeleton3D = view.skeleton
	var r := RacerState.new()
	var clips := ["SwimStroke", "TransitionAction", "BikePedal", "TransitionAction", "RunSprint", "Celebrate"]
	for stage in clips.size():
		r.stage = stage
		r.progress_m = RaceConfig.START[stage]
		r.leg_distance = 0
		view.present(r, main.course, 0, 0, false)
		var valid: bool = view.player.current_animation == clips[stage] and view.cap.visible == (stage == 0) \
			and view.helmet.visible == (stage in [2, 3]) and view.bicycle.visible == (stage in [2, 3])
		checks.append({"name":"model_" + RaceConfig.STAGES[stage], "passed":valid})
		if stage == RaceConfig.Stage.BIKE:
			var synced := true
			for phase in 8:
				r.leg_distance = float(phase) # Eight metres per revolution at base speed.
				view.present(r, main.course, 1.0/60, 0, false)
				for wheel in view.wheels:
					synced = synced and is_equal_approx(wheel.rotation.x, r.leg_distance / 0.34)
				for side in 2:
					var foot := rig.find_bone(["Foot.L", "Foot.R"][side])
					var ankle := rig.to_global(rig.get_bone_global_pose(foot).origin)
					var pedal: Node3D = view.pedals[side]
					synced = synced and pedal.global_basis.y.is_equal_approx(view.global_basis.y) \
						and ankle.distance_to(pedal.to_global(Vector3(0, 0.113, -0.105))) < 0.005
			checks.append({"name":"wheel_and_pedal_contact", "passed":synced})
		if stage == RaceConfig.Stage.RUN:
			var sprint := true
			for phase in 8:
				r.leg_distance = phase * 2.5 / 8
				view.present(r, main.course, 1.0/60, 0, false)
				for side in [".L", ".R"]:
					var wrist := rig.get_bone_global_pose(rig.find_bone("Hand" + side)).origin
					var shoulder := rig.get_bone_global_pose(rig.find_bone("UpperArm" + side)).origin
					sprint = sprint and wrist.y < shoulder.y
			checks.append({"name":"sprint_wrists_below_shoulders", "passed":sprint})
	return checks
