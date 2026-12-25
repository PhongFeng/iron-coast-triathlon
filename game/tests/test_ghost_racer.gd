extends RefCounted

const S := RaceConfig.Stage
var checks := []
var result: Dictionary

func check(label: String, passed: bool) -> void:
	checks.append({"name": "ghost_" + label, "passed": passed})

func _finished(data: Dictionary) -> void:
	result = data

func _race(main: Node, push := false) -> RaceSimulation.RaceState:
	main.vfx_enabled = GameState.ghost_enabled
	main._on_start_pressed()
	var race := GameState.race
	var visible_stages := {}
	var saw_splash := false
	for i in 20000:
		GameState.step_race({"steer": 1 if race.elapsed_ticks < 35 else 0, "push": push, "draft": true})
		if race.phase == "RESULTS":
			break
		if race.elapsed_ticks % 60 == 1 or race.player.stage_ticks == 1:
			main._present(0.0)
			if race.player.stage == S.SWIM:
				var fx = main.get_node("Racers/Racer/VFX")
				saw_splash = saw_splash or fx.contacts.any(func(part): return part.visible)
			var view = main.ghost_view
			if view and view.visible and view.get_node("Marker/Tag").is_visible_in_tree() \
					and view.get_node("Marker/Tag").text == I18n.t("tag.ghost"):
				visible_stages[view.stage] = String(view.player.current_animation)
	if not push and result.previous_pb != null:
		check("splash_%s" % str(GameState.ghost_enabled), saw_splash == GameState.ghost_enabled)
		check("clips" if GameState.ghost_enabled else "disabled", visible_stages == (
			{0:"SwimStroke", 1:"TransitionAction", 2:"BikePedal", 3:"TransitionAction", 4:"RunSprint"}
			if GameState.ghost_enabled else {}))
	return race

func _samples(main: Node) -> void:
	var ghost := GameState.ghost
	var prev := -1
	var ordered := true
	var matched := true
	var entries := [0]
	for duration in GameState.pb_splits_ticks:
		entries.append(entries.back() + duration)
	var boundaries := []
	for row in GameState.pb_trace:
		var tick := int(row[0])
		ordered = ordered and tick > prev and tick - prev <= 6
		prev = tick
		var pose := ghost.sample(tick)
		matched = matched and pose.progress_m == row[1] and pose.lateral_offset == row[2] and pose.stage == row[3]
		if tick in entries:
			boundaries.append(tick)
			matched = matched and pose.stage == entries.find(tick) and pose.stage_ticks == 0 \
				and pose.progress_m == RaceConfig.START[pose.stage] \
				and ghost.reference_ticks(pose.stage, pose.progress_m) == tick
	check("ordered_boundaries", ordered and boundaries == entries and prev == GameState.pb_ticks)
	check("exact_samples_and_hud", matched)
	var first: Array = GameState.pb_trace[1]
	var midpoint := ghost.sample(3)
	check("interpolation", first[0] == 6 and midpoint.progress_m == first[1]/2.0 \
		and midpoint.lateral_offset == first[2]/2.0 and ghost.reference_ticks(0, midpoint.progress_m) == 3)
	# Last interval can be shorter than the six-tick sample cadence.
	for stage in [S.SWIM, S.BIKE, S.RUN]:
		var tick: int = entries[stage+1] - 1
		var approaching := ghost.sample(tick)
		check("approach_%d" % stage, approaching.stage == stage
			and approaching.progress_m < RaceConfig.START[stage+1]
			and is_equal_approx(ghost.reference_ticks(stage, approaching.progress_m), tick))
	for stage in [S.T1, S.T2]:
		var held := true
		for tick in range(entries[stage], entries[stage+1]):
			var pose := ghost.sample(tick)
			held = held and pose.stage == stage and pose.progress_m == RaceConfig.START[stage] \
				and pose.stage_ticks == tick - entries[stage]
		check("pad_%d" % stage, held)
	var view = main.ghost_view
	ghost.present(view, main.course, entries[S.BIKE], 0)
	check("cull", not view.visible and not view.get_node("Marker/Tag").is_visible_in_tree())
	ghost.present(view, main.course, entries[S.BIKE], 300)
	check("bike", view.visible and view.bicycle.visible and view.helmet.visible and not view.cap.visible \
		and view.transform == main.course.sample(300, ghost.pose.lateral_offset).transform)

func _tags(main: Node) -> void:
	var language := I18n.language
	var player: Label3D = main.get_node("Racers/Racer/Marker/Tag")
	var label: Label3D = main.ghost_view.get_node("Marker/Tag")
	check("identity", label.is_visible_in_tree() and label.fixed_size and label.outline_size > 0
		and label.billboard == BaseMaterial3D.BILLBOARD_ENABLED and label.modulate != player.modulate
		and not main.ghost_view.get_node("Marker/Chevron").is_visible_in_tree())
	check("close_labels", absf(label.offset.x) > 95)
	GameState.set_state("PAUSED")
	GameState.language = "zh"
	check("paused_zh", player.text == "你" and label.text == "PB 幽灵")
	GameState.language = "en"
	check("paused_en", player.text == "YOU" and label.text == "PB GHOST")
	GameState.language = language
	main._clear_ghost()
	check("cleared_tag", not is_instance_valid(label))
	var children := main.get_child_count()
	var listeners := I18n.language_changed.get_connections().size()
	var clean := true
	for i in 3:
		main._process(0)
		var view = main.ghost_view
		clean = clean and view != null and main.get_child_count() == children + 1 \
			and I18n.language_changed.get_connections().size() == listeners + 1
		GameState.ghost_enabled = false
		main._process(0)
		clean = clean and not is_instance_valid(view) and main.get_child_count() == children \
			and I18n.language_changed.get_connections().size() == listeners
		GameState.ghost_enabled = true
	check("toggle_cleanup", clean)
	main._on_resume_pressed()
	main._present(0)
	var total := preload("res://tests/test_course.gd").triangles(main)
	# The counter includes glyph faces. Add the outline pass and the Sprite3D quad.
	var outlines: int = 2 * (player.text.length() + main.ghost_view.get_node("Marker/Tag").text.length())
	check("tag_budget", total + outlines + 2 <= 150000)

func _restart(main: Node) -> void:
	main._clear_ghost()
	var listeners := I18n.language_changed.get_connections().size()
	var children := main.get_child_count()
	var descendants := main.find_children("*", "", true, false).size()
	var released := true
	for i in 3:
		main._on_restart_pressed()
		for tick in 195:
			GameState.step_race()
		main._present(0.0)
		var view = main.ghost_view
		var playback := weakref(GameState.ghost) as WeakRef
		var suit = view.skeleton.get_node("AthleteMesh")
		var tint: WeakRef = weakref(suit.get_active_material(0))
		var before: Transform3D = view.transform
		GameState.set_state("PAUSED")
		GameState.step_race()
		main._process(1.0)
		main._on_resume_pressed()
		main._present(0.0)
		released = released and GameState.race.elapsed_ticks == 15 and view.transform == before \
			and main.get_node("Racers").get_child_count() == 6 and main.get_node("PBGhost") == view \
			and tint.get_ref().albedo_color.a < 1 and suit.mesh.surface_get_material(0).albedo_color.a == 1
		GameState.set_state("PAUSED")
		var action := "pause.title" if i == 2 else "pause.restart"
		for button in main.ui.pause.find_children("*", "Button", true, false):
			if button.text == I18n.t(action):
				button.pressed.emit()
				break
		var reset := GameState.state == "MENU" and not GameState.race and not GameState.ghost
		if i != 2:
			reset = GameState.state == "COUNTDOWN" and GameState.race.countdown_ticks == 180 and GameState.ghost != null
		check("control_release_%d" % i, reset and playback.get_ref() == null
			and main.find_children("*", "", true, false).size() == descendants)
		released = released and not is_instance_valid(view) and tint.get_ref() == null \
			and I18n.language_changed.get_connections().size() == listeners and main.get_child_count() == children
	check("pause_restart_menu_release", released)

func run(main: Node) -> Array:
	var original := GameState.save_path
	GameState.save_path = "user://ghost_%d_%d.json" % [get_instance_id(), Time.get_ticks_usec()]
	GameState.load_save()
	GameState.race_finished.connect(_finished)
	GameState.ghost_enabled = false
	var baseline := _race(main)
	GameState.load_save()
	check("roundtrip", not GameState.session_only and not GameState.ghost_enabled \
		and GameState.pb_ticks == baseline.elapsed_ticks and GameState.pb_splits_ticks == baseline.player.splits_ticks \
		and GameState.pb_trace.size() == baseline.trace.size())
	var rows_match := GameState.pb_trace.size() == baseline.trace.size()
	for i in mini(GameState.pb_trace.size(), baseline.trace.size()):
		var row: Array = GameState.pb_trace[i]
		var source: Array = baseline.trace[i]
		rows_match = rows_match and row[0] == source[0] and row[3] == source[3] \
			and absf(row[1]-source[1]) < 1e-9 and absf(row[2]-source[2]) < 1e-9
	check("eligible_trace_values", baseline.eligible and baseline.phase == "RESULTS" and rows_match)
	var saved := FileAccess.get_sha256(GameState.save_path)
	var off := _race(main)
	GameState.ghost_enabled = true
	main._on_start_pressed()
	for i in 181:
		GameState.step_race()
	main._present(0.0)
	if GameState.ghost and main.ghost_view:
		_tags(main)
		_samples(main)
		var p := GameState.race.player
		p.progress_m = GameState.ghost.sample(61).progress_m
		main._present(0)
		check("delta_ahead", main.ui.delta_pb.text.ends_with("-1.00 s"))
		p.progress_m = 0
		main.Preview.advance(main.course)
		main._present(0)
		check("preview_detaches", not GameState.ghost and not main.ghost_view
			and main.ui.delta_pb.text.ends_with("—"))
		main._on_start_pressed()
		GameState.pb_trace[1][1] = 100
		check("snapshot", GameState.ghost.sample(6).progress_m < 1)
		GameState.load_save()
		GameState.ghost_enabled = true
		_restart(main)
	else:
		check("mounted", false)
	var on := _race(main)
	check("both_presentations", off.phase == "RESULTS" and on.phase == "RESULTS"
		and on.player.splits_ticks.size() == 5 and on.player.splits_ticks == off.player.splits_ticks
		and on.player.finish_ticks == off.player.finish_ticks and on.player.stamina == off.player.stamina
		and on.trace == off.trace)
	var same := on.medal == off.medal and on.elapsed_ticks == off.elapsed_ticks and on.racers.size() == 6
	for racer in on.racers:
		same = same and racer.rank == off.racers[racer.id].rank and racer.snapshot() == off.racers[racer.id].snapshot()
	check("outcome_independent", same and not main.ghost_view and not GameState.ghost)
	check("abandon_and_tie", not result.new_pb and saved == FileAccess.get_sha256(GameState.save_path))
	var fast := _race(main, true)
	check("pb_podium", main.ui.improvement.visible and main.ui.improvement.text.contains("New personal best!")
		and main.ui.improvement.text.contains(main.ui._time(baseline.elapsed_ticks))
		and main.ui.saved.text.contains(main.ui._time(fast.elapsed_ticks)))
	check("previous_splits", result.new_pb and result.previous_pb_splits == baseline.player.splits_ticks \
		and result.previous_pb == baseline.elapsed_ticks and not GameState.record_finish(baseline))
	GameState.load_save()
	check("fastest", GameState.pb_ticks == fast.elapsed_ticks and GameState.pb_trace.back()[1] == 2000 \
		and GameState.pb_trace.back()[0] == fast.elapsed_ticks)
	var payload := GameState._read(GameState.save_path)
	var bad := GameState.pb_trace.duplicate(true)
	bad.remove_at(1)
	var rejected := true
	for trace in [null, bad, [[0, 0, 0, 0], ["oops"]], fast.trace]:
		payload.pb_trace = trace
		if trace == fast.trace:
			payload.version = 1
		var file := FileAccess.open(GameState.save_path, FileAccess.WRITE)
		file.store_string(JSON.stringify(payload))
		file.close()
		GameState.load_save()
		main._on_start_pressed()
		rejected = rejected and not GameState.ghost and GameState.pb_trace.is_empty()
	check("invalid_and_legacy", rejected)
	GameState.set_state("MENU")
	GameState.race_finished.disconnect(_finished)
	DirAccess.remove_absolute(GameState.save_path)
	GameState.save_path = original
	GameState.load_save()
	return checks
