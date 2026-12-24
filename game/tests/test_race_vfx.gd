extends RefCounted

const S := RaceConfig.Stage
const Geometry = preload("res://tests/test_course.gd")
const DT := 1.0 / 60.0
var checks := []

func check(label: String, passed: bool) -> void:
	checks.append({"name":"vfx_" + label, "passed":passed})

func active(pool: Array) -> bool:
	return pool.any(func(part): return part.visible)

func run(main: Node) -> Array:
	GameState.start_race(42, false, main.course.sample)
	for i in 180:
		GameState.step_race()
	var race := GameState.race
	var p := race.player
	var view := main.get_node("Racers").get_child(0)
	var fx: Node = view.vfx
	var camera: Camera3D = main.camera
	var count := fx.get_child_count()
	p.stage_ticks = 150
	p.progress_m = 90
	p.speed_mps = 6
	main._present(DT)
	var foam: Material = fx.contacts[0].material_override
	check("left_entry", active(fx.contacts) and fx.contacts[0].position.x < 0 and active(main.course.currents))
	p.leg_distance = 3.1
	main._present(DT)
	check("right_entry", fx.contacts[0].position.x > 0)
	p.leg_distance = 6.18
	main._present(DT)
	check("between_strokes", not active(fx.contacts))
	p.stage = S.T1
	main._present(DT)
	check("transition_clear", not active(fx.contacts) and not active(main.course.currents))

	p.stage = S.BIKE
	p.progress_m = 500
	var leader := race.rivals[0]
	leader.stage = S.BIKE
	leader.lateral_offset = 1
	leader.progress_m = 504
	main._present(0, true)
	check("candidate_only", not active(fx.ribbons) and camera.fov == 61)
	p.draft_target_id = leader.id
	for gap in [1.49, 1.5, 9.5, 9.51]:
		leader.progress_m = p.progress_m + gap
		main._present(DT)
		check("gap_" + str(gap), active(fx.ribbons) == (gap >= 1.5 and gap <= 9.5))
	leader.progress_m = 505
	leader.lateral_offset = 1.01
	main._present(DT)
	check("lane_loss", not active(fx.ribbons))
	leader.lateral_offset = 0
	p.bonked = true
	main._present(DT)
	check("bonk", not active(fx.ribbons))
	p.bonked = false
	main._present(DT)
	var locked := active(fx.ribbons)
	p.clear_draft()
	main._present(DT)
	check("release", locked and not active(fx.ribbons))
	p.draft_target_id = leader.id
	main._present(DT)
	p.clear_draft()
	p.boost_ticks = 180
	main._present(DT)
	check("slingshot", locked and not active(fx.ribbons) and active(camera.streaks)
		and camera.fov > 61 and camera.fov < 66)
	var lens := camera.fov
	var streak: Transform3D = camera.streaks[2].transform
	GameState.set_state("PAUSED")
	main._process(1.0)
	check("paused", camera.fov == lens and camera.streaks[2].transform == streak)
	GameState.set_state("PLAYING")
	p.boost_ticks = 0
	main._present(DT)
	check("boost_end", camera.fov < lens and not active(camera.streaks))
	p.progress_m = 800
	main._present(2)
	check("descent", active(camera.streaks) and is_equal_approx(camera.fov, 64.25))
	p.progress_m = 1000
	main._present(2)
	check("descent_end", not active(camera.streaks) and camera.fov == 61)
	p.stage = S.RUN
	p.progress_m = 1900
	p.kick_active = true
	p.leg_distance = 0
	main._present(DT)
	check("foot_plant", active(fx.contacts) and fx.contacts[0].material_override != foam
		and fx.contacts[0].position.x < 0 and fx.kick_intensity == 1)
	p.leg_distance = 2.2
	main._present(DT)
	check("flight", not active(fx.contacts))
	p.leg_distance = 2.375
	main._present(DT)
	check("opposite_foot", active(fx.contacts) and fx.contacts[0].position.x > 0)
	p.stage = S.FINISH
	p.progress_m = 2000
	GameState.set_state("RESULTS")
	main._present(DT)
	check("crossing", active(fx.confetti) and not active(fx.contacts) and fx.kick_intensity == 0)
	var age: float = fx.burst_age
	main._present(DT)
	check("single_burst", fx.burst_age > age)
	main._present(3)
	main._present(DT)
	check("no_repeat", not active(fx.confetti))
	main._on_restart_pressed()
	check("restart", camera.fov == 58 and not active(camera.streaks) and not active(fx.get_children())
		and fx.get_child_count() == count)
	p = GameState.race.player
	p.stage = S.BIKE
	p.progress_m = 900
	camera.follow(main.course, p, DT, true)
	main._on_restart_pressed()
	check("retry_lens", camera.fov == 58 and not active(camera.streaks))
	for i in 3:
		GameState.start_race(42, false, main.course.sample)
		for stage in 2:
			main.Preview.advance(main.course)
		for tick in 180:
			GameState.step_race({"draft":true})
		main._present(DT)
		check("live_lock_%d" % i, GameState.race.player.charge_ticks == RaceConfig.CHARGE
			and active(fx.ribbons) and main.ui.arc.visible)
		main._on_restart_pressed()
		check("wind_cleanup_%d" % i, not active(fx.get_children()) and fx.get_child_count() == count
			and not active(camera.streaks) and not active(main.course.currents))
	var off := replay(main, false)
	var on := replay(main, true)
	var same := on.elapsed_ticks == off.elapsed_ticks and on.medal == off.medal and on.trace == off.trace
	for r in on.racers:
		same = same and r.snapshot() == off.racers[r.id].snapshot()
	check("authoritative_replay", same and on.phase == "RESULTS")
	var ghost := GameState.Ghost.new(on.trace).create_view()
	main.add_child(ghost)
	var total := Geometry.triangles(main)
	print("Race with ghost and all VFX pools (including hidden): ", total)
	check("full_budget", total < 150000 and ghost.get_node("VFX").get_child_count() == 0)
	ghost.free()
	main._on_restart_pressed()
	check("burst_interrupted", not active(fx.confetti) and fx.get_child_count() == count)
	GameState.set_state("MENU")
	return checks

func replay(main: Node, enabled: bool) -> RaceSimulation.RaceState:
	main.vfx_enabled = enabled
	GameState.start_race(42, false, main.course.sample)
	var race := GameState.race
	for tick in 20000:
		GameState.step_race({"draft":true, "push":true})
		if tick % 30 == 0 or race.phase == "RESULTS":
			main._present(0.5)
		if race.phase == "RESULTS":
			break
	return race
