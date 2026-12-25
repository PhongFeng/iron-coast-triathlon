extends RefCounted

const S := RaceConfig.Stage
var checks := []

func check(label: String, passed: bool) -> void:
	checks.append({"name":"ui_" + label, "passed":passed})

func _podium(ui: CanvasLayer, race: RaceSimulation.RaceState) -> bool:
	if ui.podium.get_child_count() != 7:
		return false
	for i in 6:
		var racer := race.racers[i]
		if racer.id != i or racer.rank not in range(1, 7):
			return false
		var row: Node = ui.podium.get_child(racer.rank).get_child(0)
		var status := I18n.t("results.left", [ceili(2000 - racer.progress_m)])
		if racer.finish_ticks != null:
			status = ui._time(racer.finish_ticks)
		var rank: String = ["1st", "2nd", "3rd", "4th", "5th", "6th"][racer.rank-1]
		var athlete := "YOU" if i == 0 else racer.profile
		if I18n.language == "zh":
			rank = "第%d名" % racer.rank
			athlete = "你" if i == 0 else I18n.ZH["rival.%d" % i]
		if row.get_child(0).text != rank or row.get_child(1).text != athlete or row.get_child(2).text != status:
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
	check("judgment", ui.qte.calls.has(0) and ui.qte.judgment_text(0).begins_with("PERFECT!"))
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
	await _qa_clicks(main)
	await _settings(main)
	main.set_physics_process(true)
	GameState.set_state("MENU")
	if FileAccess.file_exists(GameState.save_path):
		DirAccess.remove_absolute(GameState.save_path)
	GameState.save_path = original
	GameState.load_save()
	AudioManager.apply_master_volume(GameState.master_volume)
	AudioManager.apply_bgm_volume(GameState.bgm_volume)
	AudioManager.apply_sfx_volume(GameState.sfx_volume)
	return checks

func _bounds(ui: CanvasLayer, screen: String) -> void:
	var window := ui.get_window()
	var previous := window.size
	for resolution in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		window.size = resolution
		await ui.get_tree().process_frame
		await ui.get_tree().process_frame
		var viewport := window.get_visible_rect()
		var overflow := []
		for node in ui.safe.find_children("*", "Control", true, false):
			if not node.is_visible_in_tree():
				continue
			if not viewport.grow(1).encloses(node.get_global_rect()):
				overflow.append(str(node.get_path()))
		var name := "%s_%s_%d" % [screen, I18n.language, resolution.x]
		check("bounds_" + name + str(overflow), overflow.is_empty())
		if ui.title.visible:
			check("start_hit_" + name, ui.start.get_global_rect().has_point(viewport.size * Vector2(0.5, 0.33))
				and ui.title_language.get_global_rect().end.x <= viewport.end.x - 31)
		if ui.hud.visible:
			check("ribbon_" + name, ui.ribbon.size.x >= 500 and ui.ribbon.get_theme_default_font() == ui.ui_font)
	window.size = previous

func _settings(main: Node) -> void:
	var ui: CanvasLayer = main.ui
	GameState.set_state("MENU")
	GameState.pb_ticks = 30
	GameState.pb_splits_ticks = [6,6,6,6,6]
	GameState.pb_trace = [[0,0,0,0],[6,300,0,1],[12,300,0,2],[18,1400,0,3],[24,1400,0,4],[30,2000,0,5]]
	var trace: Array = JSON.parse_string(JSON.stringify(GameState.pb_trace))
	await _bounds(ui, "title")
	ui.title_language.grab_focus()
	var key := InputEventKey.new()
	key.keycode = KEY_ENTER
	key.pressed = true
	main.get_viewport().push_input(key)
	check("title_switch", GameState.state == "MENU" and ui.start.text == "开始比赛"
		and ui.best.text.contains("个人最佳") and main.get_node("Racers/Racer/Marker/Tag").text == "你")
	await _bounds(ui, "title")
	ui.start.pressed.emit()
	check("zh_countdown", ui.countdown.text == "3" and ui.stage.text.contains("游泳")
		and ui.place.text.contains("名") and ui.heart.text.contains("恢复"))
	await _bounds(ui, "countdown")
	GameState.set_state("PAUSED")
	ui.pause_language.pressed.emit()
	check("paused_countdown", GameState.race.countdown_ticks == 180 and ui.stage.text.contains("Swim")
		and ui.countdown.text == "3" and ui.resume.has_focus())
	ui.pause_language.pressed.emit()
	ui.resume.pressed.emit()
	for i in 181:
		GameState.step_race()
	main._present(0)
	check("zh_go", ui.countdown.text == "出发" and ui.speed.text.contains("匀速")
		and ui.beat.text.contains("跟拍") and ui.terrain.text.contains("水流"))
	GameState.set_state("PAUSED")
	var race := GameState.race
	var distance := race.player.progress_m
	var count: int = ui.pause.find_children("*", "", true, false).size()
	await _bounds(ui, "pause")
	ui.pause_language.grab_focus()
	ui.pause_language.pressed.emit()
	check("live_switch", ui.pause_language.has_focus() and ui.resume.text == "Resume"
		and ui.stage.text.contains("Swim") and ui.countdown.text == "GO"
		and main.ghost_view.get_node("Marker/Tag").text == "PB GHOST")
	await _bounds(ui, "pause")
	ui.pause_language.pressed.emit()
	check("frozen", race == GameState.race and race.elapsed_ticks == 1 and race.player.progress_m == distance
		and ui.pause.find_children("*", "", true, false).size() == count and ui.resume.text == "继续比赛"
		and main.ghost_view.get_node("Marker/Tag").text == "PB 幽灵")
	var sliders := [ui.volume, ui.bgm_volume, ui.sfx_volume]
	var buses := ["Master", "BGM", "SFX"]
	var trims := [0.0, AudioManager.BGM_TRIM_DB, AudioManager.SFX_TRIM_DB]
	var expected := [GameState.master_volume, GameState.bgm_volume, GameState.sfx_volume]
	for i in 3:
		var slider: HSlider = sliders[i]
		slider.grab_focus()
		expected[i] = (i+1)*0.25
		slider.value = expected[i]
		var independent := slider.has_focus()
		for j in 3:
			var db := AudioServer.get_bus_volume_db(AudioServer.get_bus_index(buses[j]))
			independent = independent and is_equal_approx(db, trims[j] + linear_to_db(expected[j]))
		check("slider_" + buses[i], independent)
	ui.ghost_toggle.pressed.emit()
	await main.get_tree().process_frame
	check("ghost_hidden", not main.ghost_view and ui.ghost_toggle.text.ends_with("关"))
	var listeners := I18n.language_changed.get_connections().size()
	var nodes := main.find_children("*", "", true, false).size()
	for i in 3:
		ui.ghost_toggle.pressed.emit()
		await main.get_tree().process_frame
		var view: Node = main.ghost_view
		check("paused_ghost_on_%d" % i, is_instance_valid(view)
			and view.get_node("Marker/Tag").text == "PB 幽灵"
			and I18n.language_changed.get_connections().size() == listeners + 1)
		ui.ghost_toggle.pressed.emit()
		await main.get_tree().process_frame
		check("paused_ghost_off_%d" % i, not is_instance_valid(view) and not main.ghost_view
			and main.find_children("*", "", true, false).size() == nodes
			and I18n.language_changed.get_connections().size() == listeners
			and GameState.race == race and race.elapsed_ticks == 1)
	GameState.language = "en"
	GameState.ghost_enabled = true
	GameState.master_volume = 1
	GameState.bgm_volume = 1
	GameState.sfx_volume = 1
	GameState.load_save()
	check("preferences_reload", I18n.language == "zh" and not GameState.ghost_enabled
		and [GameState.master_volume, GameState.bgm_volume, GameState.sfx_volume] == expected
		and GameState.pb_ticks == 30 and GameState.pb_trace == trace and GameState.pb_splits_ticks == [6,6,6,6,6])
	ui.resume.pressed.emit()
	_preview(main)
	check("zh_t1", ui.split.text.contains("游泳") and ui.transition_panel.visible)
	await _bounds(ui, "transition")
	_preview(main)
	check("zh_bike", ui.stage.text.contains("骑行") and ui.beat.text.contains("踩准节拍"))
	await _bounds(ui, "bike")
	var rider := RacerState.new()
	rider.stage = S.BIKE
	rider.progress_m = 530
	rider.draft_target_id = 1
	rider.charge_ticks = 60
	check("zh_draft", ui._tactics(rider, 1).contains("跟骑蓄力") and ui._conditions(rider, 0).contains("补给"))
	rider.boost_ticks = 60
	check("zh_slingshot", ui._tactics(rider, -1).contains("加速超车"))
	_preview(main)
	for i in 36:
		GameState.step_race({"edges":["right"]} if i == 35 else {})
	main._present(0)
	GameState.set_state("PAUSED")
	check("zh_t2", ui.split.text.contains("骑行") and ui.qte.judgment_text(0).contains("完美"))
	ui.pause_language.pressed.emit()
	check("qte_refresh", ui.qte.judgment_text(0).contains("PERFECT") and race.player.stage_ticks == 36)
	ui.pause_language.pressed.emit()
	ui.resume.pressed.emit()
	_preview(main)
	check("zh_run", ui.stage.text.contains("跑步") and ui.tactic.text.contains("冲刺"))
	_preview(main)
	_preview(main)
	check("zh_results", ui.replay.has_focus() and ui.finish_rank.text.contains("预览")
		and ui.badge.text == I18n.t("medal." + race.medal.to_lower()) and _podium(ui, race))
	await _bounds(ui, "results")
	GameState.language = "en"
	check("results_refresh", _podium(ui, race) and ui.replay.has_focus())
	await _bounds(ui, "results")

# Use logical viewport coordinates, matching click_rel in the browser script.
func _click(ui: CanvasLayer, x: float, y: float) -> void:
	var viewport := ui.get_viewport()
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = viewport.get_visible_rect().size * Vector2(x, y)
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		viewport.push_input(event, true)

func _qa_clicks(main: Node) -> void:
	var ui: CanvasLayer = main.ui
	var window := ui.get_window()
	var previous := window.size
	GameState.set_state("MENU")
	var listeners := I18n.language_changed.get_connections().size()
	var nodes := main.find_children("*", "", true, false).size()
	for resolution in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		var suffix := "_%d" % resolution.x
		window.size = resolution
		await main.get_tree().process_frame
		await main.get_tree().process_frame
		_click(ui, 0.925, 0.075)
		check("qa_title_zh" + suffix, ui.title.visible and ui.start.text == "开始比赛")
		_click(ui, 0.925, 0.075)
		check("qa_title_en" + suffix, ui.title.visible and ui.start.text == I18n.EN["title.start"])
		_click(ui, 0.5, 0.33)
		check("qa_start" + suffix, GameState.state == "COUNTDOWN" and GameState.race != null)
		if not GameState.race:
			break
		for tick in 210:
			GameState.step_race()
		var race := GameState.race
		GameState.set_state("PAUSED")
		await main.get_tree().process_frame
		await main.get_tree().process_frame
		_click(ui, 0.5, 0.666)
		_click(ui, 0.5, 0.588)
		for y in [0.355, 0.433, 0.510]:
			_click(ui, 0.587, y)
		var data := GameState._read(GameState.save_path)
		check("qa_pause_zh" + suffix, ui.pause.visible and ui.resume.text == "继续比赛"
			and ui.ghost_toggle.text.ends_with("关") and data.language == "zh" and not data.ghost_enabled
			and [data.master_volume, data.bgm_volume, data.sfx_volume] == [0.5, 0.5, 0.5])
		_click(ui, 0.647, 0.355)
		_click(ui, 0.678, 0.433)
		_click(ui, 0.678, 0.510)
		_click(ui, 0.5, 0.588)
		_click(ui, 0.5, 0.666)
		GameState.load_save()
		check("qa_restored" + suffix, GameState.language == "en" and GameState.ghost_enabled
			and is_equal_approx(GameState.master_volume, 0.85) and GameState.bgm_volume == 1
			and GameState.sfx_volume == 1 and race == GameState.race and race.elapsed_ticks == 30)
		ui.resume.pressed.emit()
		GameState.set_state("PAUSED")
		await main.get_tree().process_frame
		_click(ui, 0.5, 0.822)
		await main.get_tree().process_frame
		check("qa_menu" + suffix, GameState.state == "MENU" and not GameState.race and ui.start.has_focus()
			and I18n.language_changed.get_connections().size() == listeners
			and main.find_children("*", "", true, false).size() == nodes)
	window.size = previous
