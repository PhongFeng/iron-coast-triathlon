extends RefCounted

const S := RaceConfig.Stage
var checks := []

func check(label: String, passed: bool) -> void:
	checks.append({"name":"ui_" + label, "passed":passed})

func _podium(ui: CanvasLayer, race: RaceSimulation.RaceState) -> bool:
	if ui.podium.get_child_count() != 7:
		return false
	var ordinals := ["1st", "2nd", "3rd", "4th", "5th", "6th"]
	for i in 6:
		var racer := race.racers[i]
		if racer.id != i or racer.rank not in range(1, 7):
			return false
		var row: Node = ui.podium.get_child(racer.rank).get_child(0)
		var status := "%d m left" % ceili(2000 - racer.progress_m)
		if racer.finish_ticks != null:
			status = ui._time(racer.finish_ticks)
		if row.get_child(0).text != ordinals[racer.rank-1] or row.get_child(1).text != (
			"YOU" if i == 0 else racer.profile) or row.get_child(2).text != status:
			return false
	return true

func _preview(main: Node) -> void:
	main.Preview.advance(main.course)
	main._present(0, true)

func run(main: Node) -> Array:
	var original := GameState.save_path
	GameState.save_path = "user://ui_%d.json" % Time.get_ticks_usec()
	GameState.load_save()
	GameState.set_state("MENU")
	var ui: CanvasLayer = main.ui
	check("title", ui.title.visible and ui.start.has_focus() and ui.best.text == "No finish yet")
	ui.start.pressed.emit()
	var race := GameState.race
	var p := race.player
	check("countdown", ui.hud.visible and ui.countdown.text == "3" and ui.elapsed.text == "0:00.000"
		and ui.ribbon.race == race and ui.delta_pb.text.ends_with("—"))
	for i in 210:
		GameState.step_race()
	p.stamina = 29
	p.zone = 4
	main._present(0)
	check("low_and_pulse", ui.stamina.text.begins_with("Low stamina") and ui.gauge.value == 29
		and ui.zones[3].scale.x > 1 and ui.zones[2].scale == Vector2.ONE and ui.heart.text.contains("Z4"))
	p.bonked = true
	p.stamina = 9
	main._present(0)
	check("recovery", ui.edges.visible and ui.gauge.max_value == 18 and ui.gauge.value == 9
		and ui.beat.text.begins_with("BONK"))
	GameState.set_state("PAUSED")
	main.Preview.advance(main.course)
	check("pause", ui.pause.visible and ui.resume.has_focus() and not ui.hud.visible
		and not ui.edges.visible and race.eligible and race.elapsed_ticks == 30)
	ui.resume.pressed.emit()
	check("resume", GameState.state == "PLAYING" and ui.hud.visible and not ui.pause.visible)
	# Start the same neutral preview as the browser after returning to Title.
	GameState.set_state("MENU")
	_preview(main)
	race = GameState.race
	p = race.player
	_preview(main)
	check("t1", ui.stage.text.begins_with("Preview  T1") and ui.split.text.begins_with("Swim")
		and ui.transition_panel.visible and not ui.lower.visible and ui.qte.player == p)
	_preview(main)
	check("bike", p.stage == S.BIKE and ui.lower.visible and not ui.arc.visible)
	for i in 600:
		GameState.step_race({"draft":true})
		if p.charge_ticks == RaceConfig.CHARGE:
			break
	main._present(0)
	check("charged", ui.arc.visible and ui.arc_fraction == 1 and ui.tactic.text.contains("Release"))
	GameState.step_race({"draft_released":true})
	main._present(0)
	check("launch", ui.arc.visible and ui.arc_fraction > 0 and ui.arc_fraction < 1
		and ui.tactic.text.contains("Slingshot"))
	_preview(main)
	check("t2", p.stage == S.T2 and ui.transition_panel.visible and not ui.arc.visible)
	for i in 36:
		GameState.step_race({"edges":["right"]} if i == 35 else {})
	check("judgment", ui.qte.calls.has(0) and ui.qte.calls[0].caption.begins_with("PERFECT!"))
	_preview(main)
	check("run", p.stage == S.RUN and ui.lower.visible and ui.tactic.text.contains("1800"))
	_preview(main)
	check("kick_ready", p.stage == S.RUN and p.progress_m >= 1800 and not ui.kick.visible)
	GameState.step_race({"edges":["kick"]})
	main._present(0)
	check("kick", ui.kick.visible and ui.edges.visible and not ui.tactic.visible)
	_preview(main)
	check("preview_no_first_save", not race.eligible and GameState.pb_ticks == null
		and not FileAccess.file_exists(GameState.save_path) and not ui.improvement.visible)
	check("finish_burst", main.get_node("Racers/Racer/VFX").confetti.any(func(part): return part.visible))
	check("results", ui.results.visible and ui.replay.has_focus() and not ui.hud.visible
		and ui.finish_rank.text.begins_with("PREVIEW") and ui.total.text == ui._time(p.finish_ticks)
		and ui.badge.text == race.medal.to_upper())
	check("podium", _podium(ui, race))
	var splits_match: bool = ui.times.size() == 5
	for i in 5:
		splits_match = splits_match and ui.times[i].text == ui._time(p.splits_ticks[i])
	check("splits", splits_match)
	ui.replay.pressed.emit()
	check("play_again", GameState.race.eligible and ui.ribbon.race == GameState.race
		and ui.qte.calls.is_empty() and not ui.edges.visible and not ui.arc.visible and not ui.kick.visible)
	# Drain deferred deletions without advancing the new countdown.
	main.set_physics_process(false)
	var baseline := main.find_children("*", "", true, false).size()
	for i in 3:
		_preview(main)
		main._on_restart_pressed()
		await main.get_tree().process_frame
		await main.get_tree().process_frame
		check("restart_%d" % i, main.find_children("*", "", true, false).size() == baseline
			and GameState.race.countdown_ticks == 180 and not main.ghost_view)
	main.set_physics_process(true)
	GameState.set_state("MENU")
	if FileAccess.file_exists(GameState.save_path):
		DirAccess.remove_absolute(GameState.save_path)
	GameState.save_path = original
	GameState.load_save()
	return checks
