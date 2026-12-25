extends Node

const AthletePresentation := preload("res://tests/test_athlete_presentation.gd")

func _ready() -> void:
	# Stopped voices can still be owned by the mixer after players detach.
	var streams := AudioManager.MUSIC.values() + AudioManager._effects.values()
	var baseline := _stream_refs(streams)
	var listeners := _listeners()
	var results: Array
	if "--audio-only" in OS.get_cmdline_user_args():
		results = await preload("res://tests/test_audio_manager.gd").new().run()
	else:
		results = await _run_all()

	# Cross a complete frame for deferred calls and queued node deletion.
	await get_tree().process_frame
	await get_tree().process_frame
	results.append({"name": "autoload_connections_released", "passed": _listeners() == listeners})
	var passed := results.all(func(result): return result.passed)
	var deadline := Time.get_ticks_msec() + 5000
	while _stream_refs(streams) != baseline:
		if Time.get_ticks_msec() >= deadline:
			push_error("Mixer did not release test streams: %s vs %s" % [_stream_refs(streams), baseline])
			passed = false
			break
		await get_tree().process_frame
	var summary := {"passed": passed, "total": results.size(), "cases": results}
	print("SMITHARNESS_TESTS_JSON: " + JSON.stringify(summary))
	get_tree().quit(0 if passed else 1)

func _listeners() -> Array:
	var counts := []
	for source in [GameState, I18n, AudioManager]:
		for entry in source.get_script().get_script_signal_list():
			counts.append(source.get_signal_connection_list(entry.name).size())
	return counts

func _stream_refs(streams: Array) -> Array:
	return streams.map(func(stream: AudioStream): return stream.get_reference_count())

func _run_all() -> Array:
	var results := []

	# 1. Verify Autoloads are live
	if GameState != null and AudioManager != null:
		results.append({"name": "autoloads_ready", "passed": true})
	else:
		results.append({"name": "autoloads_ready", "passed": false, "error": "autoloads missing"})

	# 2. Verify main 3D scene instantiates cleanly
	var packed = load("res://scenes/main.tscn")
	var main: Node
	if packed is PackedScene:
		main = packed.instantiate()
		if main is Node3D:
			results.append({"name": "main_scene_load", "passed": true})
		else:
			results.append({"name": "main_scene_load", "passed": false, "error": "root is not Node3D"})
			if main:
				main.free()
	else:
		results.append({"name": "main_scene_load", "passed": false, "error": "failed to load res://scenes/main.tscn"})

	# 3. Verify Compatibility renderer is active for WebGL 2.0
	var method = ProjectSettings.get_setting("rendering/renderer/rendering_method", "")
	if method == "gl_compatibility":
		results.append({"name": "webgl_compatibility_renderer", "passed": true})
	else:
		results.append({"name": "webgl_compatibility_renderer", "passed": false, "error": "renderer is " + str(method)})

	var checks := preload("res://tests/test_race_simulation.gd").new().run()
	checks.append_array(preload("res://tests/test_i18n.gd").new().run())
	checks.append_array(preload("res://tests/test_course.gd").new().run())
	checks.append_array(await preload("res://tests/test_audio_manager.gd").new().run())
	# Mount the checked instance so its UI owns and frees its controls.
	if is_instance_valid(main) and main is Node3D:
		checks.append_array(_race_flow(main))
		checks.append_array(AthletePresentation.new().run(main))
		checks.append_array(preload("res://tests/test_ghost_racer.gd").new().run(main))
		checks.append_array(preload("res://tests/test_race_vfx.gd").new().run(main))
		checks.append_array(await preload("res://tests/test_race_ui.gd").new().run(main))
		main.free()
	results.append_array(checks)
	return results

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
	checks.append_array(preload("res://tests/test_coastal_assets.gd").new().run(main))
	checks.append_array(_racer_models(main))
	var cues: Array[String] = []
	var record := func(cue: String): cues.append(cue)
	AudioManager.cue_played.connect(record)
	checks.append_array(_audio_setup())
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
	checks.append({"name":"audio_countdown_resume", "passed":cues == [
		"countdown_beep", "ui_click", "countdown_beep", "countdown_beep", "race_horn"]})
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
			if p.stage in [1, 3]:
				checks.append({"name":"duck_%d" % p.stage, "passed":AudioManager._bed.volume_db == -6})
			elif p.stage in [2, 4]:
				checks.append({"name":"fade_%d" % p.stage, "passed":_check_handoff(p.stage)})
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
		and GameState.race.course_id == "iron_coast_v2"
		and GameState.race.medal == RaceConfig.medal(p.finish_ticks)
		and GameState.pb_splits_ticks == p.splits_ticks and GameState.pb_ticks == p.finish_ticks
		and p.splits_ticks[1] == 132 and p.splits_ticks[3] == 132})
	checks.append({"name":"audio_player_events", "passed":cues.count("swim_perfect") == 1
		and cues.count("swim_stroke") == floori((p.splits_ticks[0]-1)/60.0)
		and cues.count("run_step") == floori((p.splits_ticks[4]-1)/60.0)
		and cues.count("qte_hit") == 6 and cues.count("aid_pickup") == 2
		and cues.count("bike_boost") == 1 and cues.count("finish_fanfare") == 1
		and not AudioManager._bed.playing and not AudioManager._outgoing.playing})
	cues.clear()
	var saved := FileAccess.get_sha256(GameState.save_path)
	var stages := true
	var charged := false
	var leaning := false
	for stage in 6:
		_tap(main, KEY_F7)
		_key(main, KEY_F7, true, true)
		stages = stages and GameState.race.player.stage == stage and not GameState.race.eligible
		stages = stages and GameState.race.player.splits_ticks.size() == stage
		if stage == RaceConfig.Stage.RUN:
			_tap(main, KEY_F7)
			_tap(main, KEY_F)
			main._physics_process(1.0/60)
			main._present(1.0/60)
			checks.append({"name":"preview_kick", "passed":GameState.race.player.kick_active
				and main.ui.kick.visible and not GameState.race.eligible})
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
	checks.append({"name":"audio_preview_events", "passed":cues.count("qte_miss") == 6
		and cues.count("bike_draft_whoosh") == 1 and cues.count("bike_boost") == 2
		and cues.count("finish_fanfare") == 1})
	var finished := GameState.race
	main.ui.replay.pressed.emit()
	var fresh := GameState.race
	checks.append({"name":"eligible_restart", "passed":fresh != finished and fresh.eligible
		and GameState.state == "COUNTDOWN" and fresh.countdown_ticks == 180 and fresh.elapsed_ticks == 0
		and fresh.player.snapshot() == RacerState.new().snapshot() and fresh.trace.is_empty()
		and GameState.pb_ticks == p.finish_ticks})
	cues.clear()
	fresh.eligible = false
	fresh.player.stamina = 0.01
	for i in 190:
		GameState.step_race({"sprint":true})
	checks.append({"name":"audio_bonk_once", "passed":cues.count("bonk_warning") == 1})
	GameState.set_state("PAUSED")
	cues.clear()
	GameState.start_race(42, false)
	checks.append({"name":"audio_restart_paused", "passed":cues == ["countdown_beep"]
		and AudioManager._bed.playing and not AudioManager._bed.stream_paused
		and AudioManager._voices.filter(func(v): return v.playing).size() == 1})
	GameState.set_state("MENU")
	checks.append({"name":"audio_menu_silent", "passed":AudioManager.get_children().all(
		func(v): return not v.playing and v.stream == null)})
	AudioManager.cue_played.disconnect(record)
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
		view.present(r, main.course, 0, 0)
		var valid: bool = view.player.current_animation == clips[stage] and view.cap.visible == (stage == 0) \
			and view.helmet.visible == (stage in [2, 3]) and view.bicycle.visible == (stage in [2, 3])
		checks.append({"name":"model_" + RaceConfig.STAGES[stage], "passed":valid})
		if stage == RaceConfig.Stage.BIKE:
			var synced := true
			for phase in 8:
				r.leg_distance = phase * RaceConfig.BASE[stage] * RaceConfig.PERIOD[stage] / RaceConfig.HZ / 8
				view.present(r, main.course, 1.0/60, 0)
				for wheel in view.wheels:
					synced = synced and is_equal_approx(wheel.rotation.x, r.leg_distance / 0.34)
				for side in 2:
					var foot := rig.find_bone(["Foot.L", "Foot.R"][side])
					var sole := AthletePresentation.shoe_contact(rig, foot)
					var pedal: Node3D = view.pedals[side]
					synced = synced and pedal.global_basis.y.is_equal_approx(view.global_basis.y) \
						and sole.distance_to(pedal.to_global(Vector3(0, 0.011, 0))) < 0.005
			checks.append({"name":"wheel_and_pedal_contact", "passed":synced})
		if stage == RaceConfig.Stage.RUN:
			var sprint := true
			for phase in 8:
				r.leg_distance = phase * RaceConfig.BASE[stage] * RaceConfig.PERIOD[stage] / RaceConfig.HZ / 8
				view.present(r, main.course, 1.0/60, 0)
				for side in [".L", ".R"]:
					var wrist := rig.get_bone_global_pose(rig.find_bone("Hand" + side)).origin
					var shoulder := rig.get_bone_global_pose(rig.find_bone("UpperArm" + side)).origin
					sprint = sprint and wrist.y < shoulder.y
			checks.append({"name":"sprint_wrists_below_shoulders", "passed":sprint})
	return checks

func _audio_setup() -> Array:
	var a := AudioManager
	var tempos := {0:112, 2:134, 4:152}
	var loops := true
	for stage in tempos:
		var track: AudioStreamOggVorbis = a.MUSIC[stage]
		loops = loops and track.loop and track.loop_offset == 0 \
			and absf(track.get_length() - 32.0 * 60 / tempos[stage]) < 0.001
	var bgm := AudioServer.get_bus_index("BGM")
	var sfx := AudioServer.get_bus_index("SFX")
	var volume := GameState.master_volume
	a.apply_master_volume(0)
	var muted := AudioServer.is_bus_mute(0) and GameState.master_volume == 0
	a.apply_master_volume(0.5)
	var restored := not AudioServer.is_bus_mute(0) and is_equal_approx(AudioServer.get_bus_volume_db(0), linear_to_db(0.5))
	a.apply_master_volume(volume)
	return [
		{"name":"audio_loops", "passed":loops},
		{"name":"audio_gain", "passed":muted and restored},
		{"name":"audio_routing", "passed":a._voices.size() == 6 and a.get_child_count() == 8
			and a._voices.all(func(v): return v.bus == &"SFX") and a._bed.bus == &"BGM"
			and a._outgoing.bus == &"BGM" and a._effects.size() == 12 and not a._effects.values().has(null)
			and AudioServer.get_bus_send(bgm) == &"Master" and AudioServer.get_bus_send(sfx) == &"Master"
			and AudioServer.get_bus_effect(0, 0) is AudioEffectHardLimiter},
	]

func _check_handoff(stage: int) -> bool:
	var a := AudioManager
	a._process(0.125)
	var overlap: bool = a._outgoing.playing and a._bed.playing and a._bed.stream == a.MUSIC[stage]
	GameState.set_state("PAUSED")
	a._process(1.0)
	var frozen := a._bed.stream_paused and a._outgoing.stream_paused and is_equal_approx(a._bed.volume_linear, 0.5)
	GameState.set_state("PLAYING")
	a._process(0.125)
	return overlap and frozen and not a._outgoing.playing and a._bed.volume_db == 0
