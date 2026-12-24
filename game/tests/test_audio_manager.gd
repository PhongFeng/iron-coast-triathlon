extends RefCounted

const S := RaceConfig.Stage
const BEDS := {S.SWIM:"bgm_swim", S.BIKE:"bgm_bike", S.RUN:"bgm_run"}
const EXPECTED := {
	"countdown_beep": "countdown_beep", "race_horn": "countdown_go",
	"swim_stroke": "swim_splash", "swim_perfect": "ui_click",
	"qte_hit": "transition_bell", "qte_miss": "ui_click",
	"bike_freehub": "bike_freehub", "bike_draft_whoosh": "draft_whoosh",
	"bike_boost": "draft_whoosh", "run_step": "footstep_run",
	"aid_pickup": "aid_drink", "bonk_warning": "hit_bonk",
	"crowd_cheer": "crowd_cheer", "finish_fanfare": "finish_fanfare",
	"ui_click": "ui_click",
}
const CUES := [
	"countdown_beep", "countdown_beep", "countdown_beep", "race_horn",
	"swim_stroke", "swim_perfect", "qte_hit", "bike_freehub", "bike_draft_whoosh",
	"bike_boost", "aid_pickup", "bonk_warning", "qte_miss", "run_step",
	"crowd_cheer", "finish_fanfare",
]

var checks := []
var heard: Array[String] = []
var audio := AudioManager
var mapped := true

func check(label: String, ok: bool) -> void:
	checks.append({"name":"audio_" + label, "passed":ok})

func _wav(name: String, stream: AudioStream) -> void:
	var wav := load("res://assets/audio/%s.wav" % name) as AudioStreamWAV
	check("wav_" + name, wav != null and wav == stream and wav.mix_rate == 44100
		and wav.format == AudioStreamWAV.FORMAT_16_BITS and not wav.stereo and wav.get_length() > 0
		and wav.loop_mode == AudioStreamWAV.LOOP_DISABLED)

func _record(cue: String) -> void:
	heard.append(cue)
	var voice: AudioStreamPlayer = audio._voices.back()
	var pitch := 1.2 if cue in ["swim_perfect", "bike_boost"] else 1.0
	var gain := -6.0 if cue in ["bike_freehub", "crowd_cheer"] else 0.0
	mapped = mapped and voice.playing and voice.stream == audio._effects.get(EXPECTED.get(cue, ""))
	mapped = mapped and is_equal_approx(voice.pitch_scale, pitch) and voice.volume_db == gain

func _active() -> Array:
	return audio._voices.filter(func(v): return v.playing)

func run() -> Array:
	check("inventory", audio.MUSIC.size() == 3 and audio._effects.size() == 12)
	for stage in BEDS:
		var music := load("res://assets/audio/%s.ogg" % BEDS[stage]) as AudioStreamOggVorbis
		check(BEDS[stage], music != null and music == audio.MUSIC.get(stage)
			and music.loop and music.loop_offset == 0 and music.get_length() > 0)
	for cue in ["countdown_beep", "countdown_go", "swim_splash", "bike_freehub",
			"footstep_run", "aid_drink", "transition_bell", "draft_whoosh",
			"hit_bonk", "ui_click", "crowd_cheer", "finish_fanfare"]:
		_wav("sfx_" + cue, audio._effects.get(cue))

	# Synchronous event playback with the master muted, before mounting the UI.
	var volume := GameState.master_volume
	audio.apply_master_volume(0)
	audio.cue_played.connect(_record)
	GameState.start_race(42, false)
	check("muted_start", AudioServer.is_bus_mute(0) and audio._bed.playing
		and audio._bed.stream == audio.MUSIC[S.SWIM] and heard == ["countdown_beep"])
	GameState.set_state("PAUSED")
	GameState.step_race()
	check("paused_countdown", GameState.race.countdown_ticks == 180 and audio._bed.stream_paused)
	GameState.set_state("COUNTDOWN")
	for tick in 180:
		GameState.step_race()
	check("countdown_to_go", GameState.state == "PLAYING" and heard == CUES.slice(0, 4))
	var p := GameState.race.player
	for id in [1, -1]:
		GameState.stage_changed.emit(id, S.T1, 0)
		GameState.stage_changed.emit(id, S.BIKE, 0)
		GameState.pickup_taken.emit(id, 0)
	GameState.beat_judged.emit(S.SWIM, 1, "Good", 1)
	check("ignore_rivals_and_good_swim", heard == CUES.slice(0, 4)
		and audio._bed.volume_db == 0 and audio._bed.stream == audio.MUSIC[S.SWIM])
	p.stage_ticks = 60
	GameState.race_stepped.emit()
	GameState.beat_judged.emit(S.SWIM, 1, "Perfect", 2)
	_handoff(S.T1, S.BIKE)
	GameState.stage_changed.emit(0, S.BIKE, 0)
	for i in 120:
		p.stage_ticks += 1
		GameState.race_stepped.emit()
	check("single_freehub", heard.count("bike_freehub") == 1 and _active().size() <= 6
		and audio._outgoing.stream == null)
	p.draft_target_id = 1
	_steps()
	p.draft_target_id = -1
	p.boost_ticks = 180
	_steps()
	GameState.pickup_taken.emit(0, 0)
	p.boost_ticks = 0
	p.bonked = true
	_steps()
	check("sustained_edges_once", heard.count("bike_draft_whoosh") == 1
		and heard.count("bike_boost") == 1 and heard.count("bonk_warning") == 1)
	p.bonked = false
	_handoff(S.T2, S.RUN)
	p.stage_ticks = 30
	GameState.race_stepped.emit()
	GameState.set_state("RESULTS")
	GameState.race_finished.emit({})
	for i in 120:
		GameState.race_stepped.emit()
		audio._process(1.0 / 60)
	GameState.race_finished.emit({})
	check("single_crowd", heard.count("crowd_cheer") == 1 and audio._attempt == null)
	check("controlled_cue_order", heard == CUES)
	check("finish_cheer_and_fanfare", _active().size() == 2
		and _active()[0].stream == audio._effects.crowd_cheer
		and _active()[1].stream == audio._effects.finish_fanfare
		and audio._bed.stream == null and audio._outgoing.stream == null)
	_voice_limit_and_restart()
	GameState.set_state("MENU")
	GameState.pickup_taken.emit(0, 0)
	GameState.stage_changed.emit(0, S.BIKE, 0)
	check("menu_clears_streams", audio._attempt == null and _detached())
	await _ui_activation()
	check("controlled_cue_streams", mapped)
	audio.cue_played.disconnect(_record)
	audio.apply_master_volume(volume)
	return checks

func _detached() -> bool:
	return audio.get_children().all(func(v): return not v.playing and v.stream == null)

func _ui_activation() -> void:
	var ui := preload("res://scenes/ui/race_ui.tscn").instantiate()
	var tree := audio.get_tree()
	tree.current_scene.add_child(ui)
	ui.start_requested.connect(GameState.start_race.bind(42, false))
	heard.clear()
	ui.start.mouse_entered.emit()
	ui.start.grab_focus()
	check("focus_silent", heard.is_empty())
	ui.start.pressed.emit()
	check("confirmed_start", heard == ["countdown_beep", "ui_click"] and _active().size() == 2)
	GameState.set_state("PAUSED")
	var title: Button = ui.resume.get_parent().get_child(-1)
	title.pressed.emit()
	check("title_only_click", GameState.state == "MENU" and audio._attempt == null
		and _active().size() == 1 and audio._voices.back().stream == audio._effects.ui_click
		and heard == ["countdown_beep", "ui_click", "ui_click"])
	ui.free()
	var deadline := Time.get_ticks_msec() + 2000
	while not _detached() and Time.get_ticks_msec() < deadline:
		await tree.process_frame
	check("one_shot_detaches", _detached())
	GameState.set_state("MENU")

func _steps() -> void:
	for i in 3:
		GameState.race.player.stage_ticks += 1
		GameState.race_stepped.emit()

func _handoff(transition: int, next: int) -> void:
	var label: String = RaceConfig.STAGES[transition]
	var p := GameState.race.player
	var old := audio._bed
	p.stage = transition
	p.stage_ticks = 0
	GameState.stage_changed.emit(0, transition, 0)
	if transition == S.T1:
		GameState.beat_judged.emit(transition, 0, "Perfect", 2)
	else:
		GameState.beat_judged.emit(transition, 0, "Miss", 0)
	audio._process(0.5)
	check(label + "_duck", old.playing and old.stream == audio.MUSIC[transition - 1]
		and old.volume_db == -6 and not audio._outgoing.playing)
	p.stage = next
	GameState.stage_changed.emit(0, next, 0)
	var bed := audio._bed
	check(label + "_start", old == audio._outgoing and bed.stream == audio.MUSIC[next]
		and bed.playing and is_zero_approx(bed.volume_linear))
	audio._process(0.125)
	var half := db_to_linear(-6) * 0.5
	check(label + "_midpoint", old.playing and is_equal_approx(old.volume_linear, half)
		and is_equal_approx(bed.volume_linear, 0.5))
	var count := heard.size()
	GameState.set_state("PAUSED")
	audio._process(1.0)
	check(label + "_frozen", old.stream_paused and bed.stream_paused and audio._voices.back().stream_paused
		and is_equal_approx(old.volume_linear, half) and is_equal_approx(bed.volume_linear, 0.5))
	GameState.set_state("PLAYING")
	audio._process(0.125)
	check(label + "_resumed", heard.size() == count and not old.playing and old.stream == null and bed.playing
		and not bed.stream_paused and not audio._voices.back().stream_paused and bed.volume_db == 0)

func _voice_limit_and_restart() -> void:
	GameState.start_race(42, false)
	GameState.set_state("PLAYING")
	for i in 4:
		GameState.pickup_taken.emit(0, i)
	var pool := audio._voices.duplicate()
	var full := _active().size() == 6
	GameState.beat_judged.emit(S.T1, 0, "Miss", 0)
	check("six_voice_steal_oldest", full and _active().size() == 6 and audio._voices.size() == 6
		and audio._voices.back() == pool.front() and pool.front().stream == audio._effects.ui_click
		and audio._voices.slice(0, 5) == pool.slice(1))
	GameState.stage_changed.emit(0, S.T1, 0)
	GameState.stage_changed.emit(0, S.BIKE, 0)
	audio._process(0.1)
	GameState.set_state("PAUSED")
	heard.clear()
	var previous: WeakRef = weakref(GameState.race)
	GameState.start_race(42, false)
	audio._process(1.0)
	check("previous_attempt_released", previous.get_ref() == null and audio._attempt == GameState.race)
	check("restart_mid_fade", heard == ["countdown_beep"] and _active().size() == 1
		and audio._bed.playing and not audio._bed.stream_paused and audio._bed.volume_db == 0
		and audio._bed.stream == audio.MUSIC[S.SWIM] and audio._outgoing.stream == null)
