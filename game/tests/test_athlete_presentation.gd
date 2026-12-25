extends RefCounted

const C = preload("res://scripts/race/race_config.gd")
const S := C.Stage
const DT := 1.0 / C.HZ
const Ghost := preload("res://scripts/race/ghost_racer.gd")
var checks := []
var starts := []

func check(label: String, passed: bool) -> void:
	checks.append({"name": "athlete_" + label, "passed": passed})

func run(main: Node) -> Array:
	var view = main.get_node("Racers").get_child(0)
	_markers(main)
	var on_start := func(clip): starts.append(clip)
	view.player.animation_started.connect(on_start)
	_stages(view, main.course)
	for stage in [S.SWIM, S.BIKE, S.RUN]:
		_cadence(view, main.course, stage)
		_poses(view, main.course, stage)
	view.player.animation_started.disconnect(on_start)
	_replay(view, main)
	return checks

func _markers(main: Node) -> void:
	var fresh := Ghost.Racer.instantiate()
	check("marker_opt_in", not fresh.get_node("Marker").visible)
	fresh.free()
	var racers := main.get_node("Racers")
	var marker := racers.get_child(0).get_node("Marker")
	var tag: Label3D = marker.get_node("Tag")
	var arrow: Sprite3D = marker.get_node("Chevron")
	check("marker_style", tag.font == preload("res://assets/fonts/ui_cjk.ttf")
		and tag.outline_size > 0 and tag.fixed_size and tag.no_depth_test
		and tag.billboard == BaseMaterial3D.BILLBOARD_ENABLED
		and arrow.texture != null and arrow.fixed_size and arrow.billboard == tag.billboard)
	main._present(0, true)
	for phase in ["MENU", "COUNTDOWN"]:
		if phase == "COUNTDOWN":
			main._on_start_pressed()
		var unique := true
		for racer in racers.get_children():
			var mine := racer.get_index() == 0
			unique = unique and racer.get_node("Marker/Tag").is_visible_in_tree() == mine \
				and racer.get_node("Marker/Chevron").is_visible_in_tree() == mine
		check("marker_" + phase, GameState.state == phase and unique and not main.ghost_view
			and tag.text == I18n.t("tag.you"))
	GameState.set_state("MENU")
	var r := RacerState.new()
	for stage in range(S.FINISH):
		r.stage = stage
		r.progress_m = C.START[stage]
		r.speed_mps = 8
		r.lateral_offset = 0.25 if stage == S.BIKE else 0.0
		var view = racers.get_child(0)
		view.present(r, main.course, DT, r.lateral_offset)
		check("marker_" + C.STAGES[stage], tag.is_visible_in_tree() and arrow.is_visible_in_tree()
			and marker.position.y > (0.6 if stage == S.SWIM else 1.8)
			and marker.global_basis.is_equal_approx(view.global_basis)
			and (stage != S.BIKE or view.lean != 0))

func _bone(rig: Skeleton3D, bone: String) -> Vector3:
	return rig.get_bone_global_pose(rig.find_bone(bone)).origin

# build_athlete.py plants the ball of the shoe 11 mm above the spindle.
# The retargeted ankle flexes, so rotate the rest offset with the foot.
static func shoe_contact(rig: Skeleton3D, foot: int) -> Vector3:
	var pose := rig.get_bone_global_pose(foot)
	var rotation := pose.basis * rig.get_bone_global_rest(foot).basis.inverse()
	return rig.to_global(pose.origin + rotation * Vector3(0, -0.102, 0.105))

func _stages(view, course: CoastalCourse) -> void:
	var r := RacerState.new()
	var clips := ["SwimStroke", "TransitionAction", "BikePedal", "TransitionAction", "RunSprint", "Celebrate"]
	for attempt in 3:
		r.stage = S.SWIM
		r.progress_m = 0
		r.leg_distance = 0
		r.stage_ticks = 0
		view.present(r, course, 0, 0)
		check("reset_%d" % attempt, view.player.current_animation_position == 0 and view.cap.visible
			and not view.helmet.visible and not view.bicycle.visible and view.lean == 0
			and view.crank.rotation.x == 0 and absf(_bone(view.skeleton, "Hips").y) < 0.03)
		for stage in range(1, 6):
			r.stage = stage
			r.stage_ticks = 0
			r.leg_distance = 0
			r.progress_m = C.START[stage]
			view.present(r, course, 0.11, 0)
			var halfway := _bone(view.skeleton, "Hips").y
			var valid: bool = view.player.current_animation == clips[stage] and not view.cap.visible \
				and view.helmet.visible == (stage in [S.BIKE, S.T2]) and is_equal_approx(view._blend_left, 0.11)
			view.present(r, course, 0.11, 0)
			if stage == S.T1:
				# Check the mixed pose itself, including the zero-speed departure.
				var upright := _bone(view.skeleton, "Hips").y
				valid = valid and upright > 0.8 and absf(halfway - upright * 0.5) < 0.025
			check("blend_%d_%d" % [attempt, stage], valid and view._blend_left == 0)
			if stage == S.BIKE:
				r.stage_ticks = 10
				r.leg_distance = 1.0
				view.present(r, course, 10 * DT, 0)
			if stage in [S.T1, S.T2]:
				for tick in [35, 36, 71, 72, 107, 108]:
					r.stage_ticks = tick
					view.present(r, course, DT, 0)
					valid = valid and view.helmet.visible == (tick >= 72 if stage == S.T1 else tick < 72) \
						and view.bicycle.visible == (tick >= 108 if stage == S.T1 else tick < 36)
				check("gear_%d_%d" % [attempt, stage], valid)
		view.present(r, course, 2.0, 0)
		check("one_shot_%d" % attempt, not view.player.is_playing())

func _cadence(view, course: CoastalCourse, stage: int) -> void:
	var r := RacerState.new()
	r.stage = stage
	view.present(r, course, 0, 0)
	starts.clear()
	var player: AnimationPlayer = view.player
	var duration := player.current_animation_length
	var continuous := true
	var previous := 0.0
	for factor in [0.78, 1.0, 1.20, 10.0]:
		var total := 0.0
		for tick in 60:
			r.stage_ticks += 1
			r.speed_mps = C.BASE[stage] * factor
			r.leg_distance += r.speed_mps * DT
			var before := player.current_animation_position
			view.present(r, course, DT, 0)
			var step := fposmod(player.current_animation_position - before, duration)
			continuous = continuous and is_equal_approx(step, DT * minf(factor, 1.8))
			total += step
		continuous = continuous and total > previous
		previous = total
	var end := player.current_animation_position
	view.present(r, course, DT, 0)
	check("cadence_" + C.STAGES[stage], continuous and starts.is_empty()
		and player.is_playing() and player.current_animation_position == end)

func _poses(view, course: CoastalCourse, stage: int) -> void:
	var r := RacerState.new()
	r.stage = stage
	var sprint: float = C.SPEED[C.Effort.SPRINT]
	var ticks_per_sample: float = C.PERIOD[stage] / (8 * sprint)
	r.speed_mps = C.BASE[stage] * sprint
	view.present(r, course, 0, 0)
	var rig: Skeleton3D = view.skeleton
	var frame: Node3D = view.bicycle.get_node("RoadBike/AeroFrame")
	var bars: Node3D = view.bicycle.get_node("RoadBike/Handlebar")
	var parked := frame.global_transform
	var steering := bars.global_transform
	var swings := []
	var valid := true
	for i in 8:
		r.leg_distance = C.BASE[stage] * view.player.current_animation_length * i / 8
		r.stage_ticks = roundi(i * ticks_per_sample)
		view.present(r, course, DT * ticks_per_sample, 0)
		var head := _bone(rig, "Head")
		if stage == S.SWIM:
			var axis := head - _bone(rig, "Hips")
			valid = valid and absf(axis.y) < 0.05 and axis.z > 0.60
		elif stage == S.RUN:
			for side in [".L", ".R"]:
				var shoulder := _bone(rig, "UpperArm" + side)
				valid = valid and head.y - shoulder.y > 0.12 and _bone(rig, "Hand" + side).y < shoulder.y
			var swing := _bone(rig, "Hand.L").z - _bone(rig, "Hand.R").z
			if i >= 4:
				valid = valid and swing * swings[i-4] < 0 and absf(swing) > 0.1
			swings.append(swing)
		else:
			valid = valid and frame.global_transform.is_equal_approx(parked) \
				and bars.global_transform.is_equal_approx(steering) \
				and is_equal_approx(view.crank.rotation.x, TAU * i / 8)
			for side in 2:
				var pedal: Node3D = view.pedals[side]
				var sole := shoe_contact(rig, rig.find_bone(["Foot.L", "Foot.R"][side]))
				valid = valid and sole.distance_to(pedal.to_global(Vector3(0, 0.011, 0))) < 0.005 \
					and pedal.global_basis.y.is_equal_approx(view.global_basis.y) \
					and is_equal_approx(view.wheels[side].rotation.x, r.leg_distance / 0.34)
	check("eight_poses_" + C.STAGES[stage], valid)

func _replay(view, main: Node) -> void:
	var sim := RaceSimulation.new(main.course.sample)
	var baseline := sim.reset()
	var shown := sim.reset()
	var input := {"push": true, "draft": true}
	for tick in 20000:
		sim.step(baseline, input)
		if baseline.phase == "RESULTS":
			break
	if baseline.phase != "RESULTS":
		check("baseline_finished", false)
		return
	var ghost := Ghost.new(baseline.trace)
	var echo := ghost.create_view()
	main.add_child(echo)
	for tick in baseline.elapsed_ticks + 180:
		sim.step(shown, input)
		if tick % 6 == 0 or shown.player.stage_ticks == 0:
			view.present(shown.player, main.course, DT * 6, shown.player.lateral_offset)
			ghost.present(echo, main.course, shown.elapsed_ticks, shown.player.progress_m)
	var same := shown.medal == baseline.medal and shown.elapsed_ticks == baseline.elapsed_ticks
	for racer in shown.racers:
		same = same and racer.snapshot() == baseline.racers[racer.id].snapshot()
	check("replay_standings_splits_finish_stamina_medal", same)
	var bike_tick: int = baseline.player.splits_ticks[0] + baseline.player.splits_ticks[1] + 123
	ghost.present(echo, main.course, bike_tick, 320)
	var foot := _bone(echo.skeleton, "Foot.L")
	ghost.present(echo, main.course, 12, 0)
	ghost.present(echo, main.course, bike_tick, 320)
	check("ghost_rewind", echo.visible and echo.helmet.visible and foot == _bone(echo.skeleton, "Foot.L"))
	echo.free()
