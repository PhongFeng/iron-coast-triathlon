extends RefCounted

const S := RaceConfig.Stage
const C = preload("res://scripts/race/race_config.gd")
var sim := RaceSimulation.new()
var cases := []
var terrain := {}

func check(label: String, ok: bool) -> void:
	cases.append({"name": label, "passed": ok})

func run() -> Array:
	cases.clear()
	_transitions()
	_movement()
	_drafting()
	_resources()
	_finishes()
	return cases

func _fixture(stage: int, meters: float) -> RaceSimulation.RaceState:
	var race := sim.reset()
	race.phase = "PLAYING"
	race.countdown_ticks = 0
	race.eligible = false
	var p := race.player
	p.stage = stage
	p.progress_m = meters
	p.leg_distance = meters - C.START[stage]
	return race

func _transitions() -> void:
	for stage in [S.T1, S.T2]:
		var durations := []
		for perfect in [true, false]:
			var race := _fixture(stage - 1, C.START[stage] - 0.001)
			var p := race.player
			p.speed_mps = 2
			sim.step(race)
			var duration := 132 if perfect else 330
			var locked := true
			for t in range(1, duration + 1):
				locked = locked and p.progress_m == C.START[stage] and p.stage == stage and p.speed_mps == 0
				var i := C.QTE_TICKS.find(t)
				sim.step(race, {"edges": [C.QTE_KEYS[stage][i]]} if perfect and i >= 0 else {})
			check("%s_lock_%d" % [C.STAGES[stage], duration], locked and p.stage == stage + 1
				and p.splits_ticks == [1, duration] and (p.launch_ticks > 0) == perfect)
			durations.append(p.splits_ticks.back())
			var grade := "Perfect" if perfect else "Miss"
			check("%s_grades_%s" % [C.STAGES[stage], grade], p.qte_grades == [grade, grade, grade]
				and p.qte_points == (6 if perfect else 0))
			sim.step(race)
			check("%s_launch_%d" % [C.STAGES[stage], duration],
				is_equal_approx(p.speed_mps, C.ACCEL[p.stage] / 60.0 * (1.5 if perfect else 1.0)))
		check(C.STAGES[stage] + "_perfect_saves_198_ticks", durations[1] - durations[0] == 198)
	for offset in [-13, -12, -6, -5, 5, 6, 12, 13]:
		var race := _fixture(S.T1, 300)
		race.player.stage_ticks = 35 + offset
		sim.step(race, {"edges": ["left"]})
		var points := 2 if absi(offset) <= 5 else (1 if absi(offset) <= 12 else 0)
		check("window_%d" % offset, race.player.qte_points == points)
	var wrong := _fixture(S.T2, 1400)
	wrong.player.stage_ticks = 35
	sim.step(wrong, {"edges": ["left", "right"]})
	sim.step(wrong, {"edges": ["right"]})
	check("first_edge_consumes_beat", wrong.player.qte_grades[0] == "Miss")

func _sample(_m: float, _lane: float) -> Dictionary:
	return terrain

func _speed(stage: int, taps: int, modifiers := {}) -> float:
	terrain = modifiers
	sim.sample = _sample
	var race := _fixture(stage, C.START[stage])
	for t in range(1, 361):
		sim.step(race, {"edges": ["beat"]} if taps > 0 and t % taps == 0 else {})
	sim.sample = Callable()
	return race.player.speed_mps

func _movement() -> void:
	for stage in [S.SWIM, S.BIKE, S.RUN]:
		var base := _speed(stage, 0)
		check("rhythm_and_spam_" + C.STAGES[stage], _speed(stage, C.PERIOD[stage]) > base
			and _speed(stage, 5) < base)
	check("current", _speed(S.SWIM, 0, {"current": -0.1}) < 6.2 and _speed(S.SWIM, 0, {"current": 0.1}) > 6.2)
	check("slope", is_equal_approx(_speed(S.BIKE, 0, {"grade": 0.04}), 10.648)
		and is_equal_approx(_speed(S.BIKE, 0, {"grade": -0.04}), 13.552))
	var race := sim.reset()
	for t in 180:
		sim.step(race)
	check("countdown_excluded", race.phase == "PLAYING" and race.elapsed_ticks == 0 and race.trace.size() == 1)
	race.phase = "PAUSED"
	var before := race.player.snapshot()
	sim.step(race, {"steer": 1})
	check("pause_freezes", race.elapsed_ticks == 0 and before == race.player.snapshot())
	race.phase = "PLAYING"
	sim.step(race)
	check("tie_by_id", race.player.rank == 1 and race.rivals.back().rank == 6)
	check("hr_rise", is_equal_approx(race.player.hr_bpm, 100.2))
	var resting := _fixture(S.T1, 300)
	resting.player.hr_bpm = 160
	for t in 60:
		sim.step(resting)
	check("transition_recovery", is_equal_approx(resting.player.hr_bpm, 152) and resting.player.stamina == 100)
	check("zones", [C.zone(119), C.zone(120), C.zone(135), C.zone(150), C.zone(170)] == [1,2,3,4,5])

func _sprint_cost(draft: bool) -> float:
	var race := _fixture(S.BIKE, 400)
	var lead := race.rivals[0]
	lead.stage = S.BIKE
	lead.progress_m = 405
	lead.leg_distance = 105
	lead.lateral_offset = 0
	for tick in 60:
		sim.step(race, {"draft": draft, "sprint": true})
	return 100.0 - race.player.stamina

func _drafting() -> void:
	var solo := _sprint_cost(false)
	var aligned := _sprint_cost(true)
	check("draft_saves_45_percent", is_equal_approx(solo, 4.0)
		and is_equal_approx((solo - aligned) / solo, 0.45))
	for pair in [[1.5, 1.0], [9.5, -1.0], [1.49, 0], [9.51, 0], [5, 1.01]]:
		var race := _fixture(S.BIKE, 400)
		var lead := race.rivals[0]
		lead.stage = S.BIKE
		lead.progress_m = 400 + pair[0]
		lead.lateral_offset = pair[1]
		sim.step(race, {"draft": true, "sprint": true})
		var cost := (100 - race.player.stamina) * 60 / 4.0
		check("draft_" + str(pair), is_equal_approx(cost, 0.55 if pair[1] in [1.0, -1.0] else 1.0))
	var race := _fixture(S.BIKE, 400)
	var lead := race.rivals[0]
	var p := race.player
	lead.stage = S.BIKE
	lead.progress_m = 405
	lead.leg_distance = 105
	lead.lateral_offset = 0
	for t in 120:
		sim.step(race, {"draft": true})
	check("charge", p.charge_ticks == 120)
	lead.lateral_offset = 2
	sim.step(race, {"draft": true})
	check("alignment_loss", p.charge_ticks == 0)
	lead.lateral_offset = 0
	for t in 120:
		sim.step(race, {"draft": true})
	sim.step(race, {"draft_released": true})
	check("slingshot", p.boost_ticks == 179 and p.charge_ticks == 0)
	for t in 179:
		sim.step(race, {"draft": true})
	check("slingshot_speed", is_equal_approx(p.speed_mps, C.BASE[S.BIKE] * 1.15))
	check("cooldown", p.cooldown_ticks == 300 and p.charge_ticks == 0)

func _resources() -> void:
	for i in C.PICKUPS.size():
		var marker: Vector2 = C.PICKUPS[i]
		for offset in [0.75, 0.76]:
			var attempt := _fixture(S.BIKE if i < 2 else S.RUN, marker.x - 0.01)
			var athlete := attempt.player
			athlete.speed_mps = 5
			athlete.stamina = 50
			athlete.lateral_offset = marker.y + offset
			sim.step(attempt)
			var hit: bool = offset == 0.75
			check("aid_%d_offset_%.2f" % [marker.x, offset],
				athlete.pickup_mask == ((1 << i) if hit else 0)
				and is_equal_approx(athlete.stamina, (65.0 if hit else 50.0) + 0.2 / 60))
	var tired := _fixture(S.RUN, 1800)
	tired.player.stamina = 29.99
	sim.step(tired, {"edges": ["kick"]})
	check("kick_requires_30_stamina", not tired.player.kick_used)
	var race := _fixture(S.RUN, 1799.99)
	var p := race.player
	p.speed_mps = 5
	p.stamina = 30
	sim.step(race, {"edges": ["kick"]})
	check("early_kick", not p.kick_used)
	sim.step(race, {"edges": ["kick"]})
	check("kick_1800", p.kick_active and p.kick_used)
	p.stamina = 0.01
	sim.step(race)
	check("exhaustion", p.bonked and not p.kick_active and p.kick_used)
	for t in 360:
		sim.step(race, {"sprint": true})
	check("six_second_bonk", p.bonked and p.stamina == 18)
	sim.step(race, {"sprint": true})
	check("recovered", not p.bonked and p.stamina < 18)
	p.stamina = 50
	sim.step(race, {"edges": ["kick"]})
	check("spent_kick_stays_spent", p.kick_used and not p.kick_active)
	race = _fixture(S.RUN, 1579.99)
	p = race.player
	p.lateral_offset = -2
	p.stamina = 10
	p.speed_mps = 5
	sim.step(race)
	var after := p.stamina
	p.progress_m = 1579.99
	p.leg_distance = 179.99
	sim.step(race)
	check("single_use_gel", p.pickup_mask == 4 and is_equal_approx(after, 25.0 + 0.2 / 60) and p.stamina < 26)

func _finish(frame: Dictionary) -> RaceSimulation.RaceState:
	var race := sim.reset(42)
	for i in 30000:
		sim.step(race, frame)
		if race.phase == "RESULTS":
			break
	return race

func _paced(optimized: bool) -> RaceSimulation.RaceState:
	var race := sim.reset()
	var p := race.player
	for t in 24000:
		var frame := {"push": p.progress_m < 1800 if optimized else p.stage == S.BIKE}
		var local := p.stage_ticks + 1
		if p.stage in [S.T1, S.T2]:
			var i := C.QTE_TICKS.find(local)
			if i >= 0:
				frame.edges = [C.QTE_KEYS[p.stage][i]]
		elif optimized:
			frame.edges = ["beat"] if local % C.PERIOD[p.stage] == 0 else []
			if p.progress_m >= 1900 and not p.kick_used:
				frame.edges.append("kick")
		sim.step(race, frame)
		if race.phase == "RESULTS":
			break
	return race

func _finishes() -> void:
	var slow := _finish({"ease": true})
	var replay := _finish({"ease": true})
	var times := {}
	var stable := slow.trace == replay.trace
	for r in slow.racers:
		stable = stable and r.snapshot() == replay.racers[r.id].snapshot() and r.stage == S.FINISH
		times[r.finish_ticks] = true
	check("deterministic_six_finishers", stable and times.size() == 6)
	var names := ["Strong Swimmer", "Aero Cyclist", "Marathon Closer", "Balanced Pro", "Tactical Pacer"]
	var transitions := [[165, 231], [198, 198], [231, 132], [132, 132], [264, 264]]
	check("five_rivals", slow.rivals.size() == 5)
	for i in slow.rivals.size():
		var rival := slow.rivals[i]
		var splits := rival.splits_ticks
		check("profile_" + names[i], rival.profile == names[i] and rival.id == i + 1
			and rival.lateral_offset == (i - 2) * 1.25 and rival.kick_used
			and splits.size() == 5 and [splits[1], splits[3]] == transitions[i])
	var sorted_times := times.keys()
	sorted_times.sort()
	var ranked := slow.player.rank == 6
	for r in slow.racers:
		ranked = ranked and r.rank == sorted_times.find(r.finish_ticks) + 1
	check("ranking_by_finish_time", ranked)
	var neutral := _finish({})
	var p := neutral.player
	var stages := []
	for row in neutral.trace:
		if stages.is_empty() or stages.back() != row[3]:
			stages.append(row[3])
	var clean := _paced(false)
	var optimized := _paced(true)
	check("v2_clock_and_pb", Engine.physics_ticks_per_second == 60 and C.HZ == 60
		and C.COURSE_ID == "iron_coast_v2" and neutral.course_id == "iron_coast_v2")
	check("baseline_result", neutral.elapsed_ticks == 13070 and p.finish_ticks == 13070 and neutral.medal == "Bronze")
	check("clean_result", clean.elapsed_ticks == 12124 and clean.player.finish_ticks == 12124 and clean.medal == "Silver")
	check("optimized_result", optimized.elapsed_ticks == 10700 and optimized.player.finish_ticks == 10700 and optimized.medal == "Gold")
	check("baseline_splits", p.splits_ticks == [2967, 330, 5586, 330, 3857])
	check("clean_splits", clean.player.splits_ticks == [2967, 132, 5062, 132, 3831])
	check("optimized_splits", optimized.player.splits_ticks == [2518, 132, 4700, 132, 3218])
	check("stage_order_and_clock", stages == [0,1,2,3,4,5] and p.splits_ticks.size() == 5
		and p.splits_ticks.reduce(func(a,b): return a+b) == p.finish_ticks and neutral.medal == "Bronze")
	check("course_boundaries", C.START == [0.0, 300.0, 300.0, 1400.0, 1400.0, 2000.0])
	for attempt in [neutral, clean, optimized]:
		var durations: Array = attempt.player.splits_ticks
		check("split_total_" + attempt.medal, durations.size() == 5
			and durations.reduce(func(a,b): return a+b) == attempt.elapsed_ticks)
	var legs := optimized.player.splits_ticks
	check("optimized_bands", legs[0] >= 40*C.HZ and legs[0] <= 45*C.HZ
		and legs[2] >= 75*C.HZ and legs[2] <= 85*C.HZ and legs[4] >= 50*C.HZ and legs[4] <= 60*C.HZ
		and legs[1]+legs[3] >= 4*C.HZ and legs[1]+legs[3] <= 6*C.HZ)
	check("field_competition", p.rank == 5 and clean.player.rank == 4 and optimized.player.rank == 1
		and optimized.elapsed_ticks < sorted_times[0] and sorted_times[0] < clean.elapsed_ticks)
	check("reserves", p.stamina == 100 and is_equal_approx(clean.player.stamina, 77.336)
		and is_equal_approx(optimized.player.stamina, 11.53216667) and optimized.player.kick_used)
	var caps := C.MEDAL_TICKS
	check("medal_order", caps[0] >= 10200 and caps[0] <= 12600 and optimized.elapsed_ticks <= caps[0]
		and caps[0] < clean.elapsed_ticks and clean.elapsed_ticks <= caps[1]
		and caps[1] < neutral.elapsed_ticks and neutral.elapsed_ticks <= caps[2])
	check("medal_cutoffs", C.medal(11400) == "Gold" and C.medal(11401) == "Silver"
		and C.medal(12300) == "Silver" and C.medal(12301) == "Bronze"
		and C.medal(13200) == "Bronze" and C.medal(13201) == "Finisher")
	# Cross the line on the boundary tick to catch clock/award ordering errors.
	for ticks in [11400, 11401, 12300, 12301, 13200, 13201]:
		var finish := _fixture(S.RUN, 1999.99)
		finish.elapsed_ticks = ticks - 1
		finish.player.speed_mps = 9.5
		sim.step(finish)
		check("finish_tick_%d" % ticks, finish.phase == "RESULTS"
			and finish.player.finish_ticks == ticks and finish.medal == C.medal(ticks))
	var store := preload("res://scripts/game_state.gd").new()
	store.save_path = "user://race_test_%d.json" % store.get_instance_id()
	# A structurally valid trace must still be isolated by version and course.
	var legacy := {"version": 1, "course_id": "iron_coast_v1", "master_volume": 0.6,
		"bgm_volume": 0.3, "sfx_volume": 0.4, "ghost_enabled": false, "best_score": 42,
		"pb_ticks": p.finish_ticks, "pb_splits_ticks": p.splits_ticks, "pb_trace": neutral.trace}
	_write_save(store.save_path, legacy)
	var original := store._read(store.save_path)
	store.load_save()
	check("legacy_preferences", store.master_volume == 0.6 and store.bgm_volume == 0.3
		and store.sfx_volume == 0.4 and not store.ghost_enabled and store.best_score == 42)
	check("legacy_isolated", store.pb_ticks == null and store.pb_splits_ticks.is_empty() and store.pb_trace.is_empty())
	store.save_data()
	store.load_save()
	store.start_race()
	store.set_state("PAUSED")
	store.step_race()
	check("autoload_pause", store.race.countdown_ticks == 180)
	store.set_state("COUNTDOWN")
	for i in 30000:
		store.step_race({"ease": true})
		if store.state == "RESULTS":
			break
	check("first_pb", store.state == "RESULTS" and store.pb_ticks == slow.elapsed_ticks and not store.session_only)
	neutral.eligible = false
	check("ineligible_and_equal", not store.record_finish(neutral) and not store.record_finish(replay))
	neutral.eligible = true
	store.master_volume = 0.42
	check("faster_only", store.record_finish(neutral) and not store.record_finish(slow))
	store.load_save()
	check("pb_round_trip", store.pb_ticks == p.finish_ticks and store.master_volume == 0.42
		and store.pb_splits_ticks == p.splits_ticks and store.pb_trace.size() == neutral.trace.size())
	var saved := store._read(store.save_path)
	check("v2_preserves_v1", saved.get("course_id") == "iron_coast_v2" and saved.get("version") == 2
		and saved.get("legacy_v1") == original and store.best_score == 42 and not store.ghost_enabled)
	for identity in [[2, "iron_coast_v1"], [1, "iron_coast_v2"]]:
		var mismatched := saved.duplicate(true)
		mismatched.version = identity[0]
		mismatched.course_id = identity[1]
		_write_save(store.save_path, mismatched)
		store.load_save()
		store.start_race()
		check("reject_v%d_%s" % identity, store.pb_ticks == null and store.pb_splits_ticks.is_empty()
			and store.pb_trace.is_empty() and not store.ghost)
	_write_save(store.save_path, saved)
	store.load_save()
	store.pb_trace = [[0, -1, 0, 0]]
	store.save_data()
	store.load_save()
	check("invalid_trace", store.pb_ticks == p.finish_ticks and store.pb_trace.is_empty())
	store.pb_splits_ticks = [0, 1, 2, 3, 4]
	store.save_data()
	store.load_save()
	check("invalid_pb", store.pb_ticks == null and store.master_volume == 0.42)
	DirAccess.remove_absolute(store.save_path)
	store.free()

func _write_save(path: String, payload: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(payload, "", true, true))
	file.close()
