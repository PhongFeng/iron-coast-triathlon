extends Node

signal cue_played(cue: String)

const S := RaceConfig.Stage
const FADE_SECONDS := 0.25
const DUCK_DB := -6.0
const BGM_TRIM_DB := -2.5
const SFX_TRIM_DB := -9.5
const VOICE_GAIN_DB := {
	"swim_stroke": -6.0, "run_step": -8.0,
	"bike_freehub": -8.0, "crowd_cheer": -7.0,
}
const MUSIC := {
	S.SWIM: preload("res://assets/audio/bgm_swim.ogg"),
	S.BIKE: preload("res://assets/audio/bgm_bike.ogg"),
	S.RUN: preload("res://assets/audio/bgm_run.ogg"),
}
# Keep gameplay event names independent of the sound library.
const CUES := {
	"countdown_beep": "countdown_beep", "race_horn": "countdown_go",
	"swim_stroke": "swim_splash", "swim_perfect": "ui_click",
	"qte_hit": "transition_bell", "qte_miss": "ui_click",
	"bike_freehub": "bike_freehub", "bike_draft_whoosh": "draft_whoosh",
	"bike_boost": "draft_whoosh", "run_step": "footstep_run",
	"aid_pickup": "aid_drink", "bonk_warning": "hit_bonk",
	"ui_click": "ui_click", "crowd_cheer": "crowd_cheer", "finish_fanfare": "finish_fanfare",
}

var _effects: Dictionary[String, AudioStreamWAV] = {}
var _voices: Array[AudioStreamPlayer] = []
var _bed: AudioStreamPlayer
var _outgoing: AudioStreamPlayer
var _fade := FADE_SECONDS
var _attempt: RaceSimulation.RaceState
var _paused := false
var _drafting := false
var _boosting := false
var _bonked := false

func _ready() -> void:
	_bed = _player("BGM")
	_outgoing = _player("BGM")
	for i in 6:
		var voice := _player("SFX")
		voice.finished.connect(_release.bind(voice))
		_voices.append(voice)
	for cue in CUES.values():
		if not _effects.has(cue):
			_effects[cue] = load("res://assets/audio/sfx_%s.wav" % cue) as AudioStreamWAV
	apply_master_volume(GameState.master_volume)
	apply_bgm_volume(GameState.bgm_volume)
	apply_sfx_volume(GameState.sfx_volume)
	GameState.state_changed.connect(_state_changed)
	GameState.stage_changed.connect(_stage_changed)
	GameState.beat_judged.connect(_beat_judged)
	GameState.pickup_taken.connect(_pickup_taken)
	GameState.race_stepped.connect(_after_step)
	GameState.race_finished.connect(_finished)

func _exit_tree() -> void:
	_reset()
	_effects.clear()
	_voices.clear()
	_bed = null
	_outgoing = null

static func _playback_type(web: bool) -> AudioServer.PlaybackType:
	return AudioServer.PLAYBACK_TYPE_SAMPLE if web else AudioServer.PLAYBACK_TYPE_DEFAULT

func _player(bus: StringName) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = bus
	player.playback_type = _playback_type(OS.has_feature("web"))
	add_child(player)
	return player

func _gain(bus: StringName, gain: float, trim: float) -> void:
	var index := AudioServer.get_bus_index(bus)
	AudioServer.set_bus_mute(index, gain == 0)
	AudioServer.set_bus_volume_db(index, trim + (linear_to_db(gain) if gain > 0 else 0.0))

func apply_master_volume(linear: float) -> void:
	GameState.master_volume = clampf(linear, 0.0, 1.0)
	_gain("Master", GameState.master_volume, 0.0)

func apply_bgm_volume(linear: float) -> void:
	GameState.bgm_volume = clampf(linear, 0.0, 1.0)
	_gain("BGM", GameState.bgm_volume, BGM_TRIM_DB)

func apply_sfx_volume(linear: float) -> void:
	GameState.sfx_volume = clampf(linear, 0.0, 1.0)
	_gain("SFX", GameState.sfx_volume, SFX_TRIM_DB)

func play_ui_click() -> void:
	_play("ui_click")

func _release(player: AudioStreamPlayer) -> void:
	player.stop()
	player.stream_paused = false
	player.stream = null

func _play(cue: String) -> void:
	# Keep oldest first. Prefer any idle voice before stealing a live one.
	var voice := _voices.front() as AudioStreamPlayer
	for candidate in _voices:
		if not candidate.playing:
			voice = candidate
			break
	_voices.erase(voice)
	_voices.append(voice)
	_release(voice)
	voice.stream = _effects[CUES[cue]]
	voice.pitch_scale = 1.2 if cue in ["bike_boost", "swim_perfect"] else 1.0
	voice.volume_db = VOICE_GAIN_DB.get(cue, 0.0)
	voice.play()
	cue_played.emit(cue)

func _reset() -> void:
	_attempt = null
	for player: AudioStreamPlayer in get_children():
		_release(player)
	_paused = false
	_fade = FADE_SECONDS
	_drafting = false
	_boosting = false
	_bonked = false

func _state_changed(state: String) -> void:
	if state == "MENU":
		_reset()
	elif state == "PAUSED":
		_paused = true
		for player: AudioStreamPlayer in get_children():
			player.stream_paused = true
	elif _paused and GameState.race and GameState.race == _attempt:
		_paused = false
		for player: AudioStreamPlayer in get_children():
			player.stream_paused = false
	elif state == "COUNTDOWN":
		_reset()
		_attempt = GameState.race
		_bed.stream = MUSIC[S.SWIM]
		_bed.volume_db = 0
		_bed.play()
		_play("countdown_beep")
	elif state == "PLAYING" and GameState.race:
		_play("race_horn")

func _stage_changed(id: int, stage: int, _ticks: int) -> void:
	if id != 0 or not _attempt or _paused:
		return
	if stage in [S.T1, S.T2]:
		_release(_outgoing)
		_fade = FADE_SECONDS
		_bed.volume_db = DUCK_DB
	elif stage in [S.BIKE, S.RUN] and _bed.stream != MUSIC[stage]:
		var spare := _outgoing
		_outgoing = _bed
		_bed = spare
		_bed.stream = MUSIC[stage]
		_bed.volume_linear = 0
		_bed.play()
		_fade = 0
		if stage == S.BIKE:
			_play("bike_freehub")

func _process(delta: float) -> void:
	if _paused or _fade >= FADE_SECONDS:
		return
	_fade = minf(_fade + delta, FADE_SECONDS)
	var weight := _fade / FADE_SECONDS
	_bed.volume_linear = weight
	_outgoing.volume_linear = db_to_linear(DUCK_DB) * (1.0 - weight)
	if _fade >= FADE_SECONDS:
		_release(_outgoing)

func _beat_judged(stage: int, _index: int, grade: String, points: int) -> void:
	if not _attempt or _paused:
		return
	if stage in [S.T1, S.T2]:
		_play("qte_hit" if points > 0 else "qte_miss")
	elif stage == S.SWIM and grade == "Perfect":
		_play("swim_perfect")

func _pickup_taken(id: int, _index: int) -> void:
	if id == 0 and _attempt and not _paused:
		_play("aid_pickup")

func _after_step() -> void:
	var race := _attempt
	if not race or _paused:
		return
	if GameState.state == "COUNTDOWN":
		if race.countdown_ticks % RaceConfig.HZ == 0:
			_play("countdown_beep")
		return
	if GameState.state != "PLAYING":
		return
	var p := race.player
	if p.stage_ticks > 0:
		if p.stage == S.SWIM and p.stage_ticks % RaceConfig.PERIOD[S.SWIM] == 0:
			_play("swim_stroke")
		elif p.stage == S.RUN and p.stage_ticks % (RaceConfig.PERIOD[S.RUN] * 2) == 0:
			_play("run_step")
	var drafting := p.draft_target_id >= 0
	var boosting := p.boost_ticks > 0 or p.kick_active
	if drafting and not _drafting:
		_play("bike_draft_whoosh")
	if boosting and not _boosting:
		_play("bike_boost")
	if p.bonked and not _bonked:
		_play("bonk_warning")
	_drafting = drafting
	_boosting = boosting
	_bonked = p.bonked

func _finished(_result: Dictionary) -> void:
	if not _attempt:
		return
	_reset()
	_play("crowd_cheer")
	_play("finish_fanfare")
