extends Node

signal score_changed(new_score: int)
signal state_changed(new_state: String)

signal stage_changed(id: int, stage: int, elapsed_ticks: int)
signal split_recorded(id: int, stage: int, ticks: int)
signal beat_judged(stage: int, index: int, grade: String, points: int)
signal pickup_taken(id: int, index: int)
signal race_stepped
signal race_finished(result: Dictionary)
signal language_changed(lang: String)
signal save_failed(reason: String)

const Ghost := preload("res://scripts/race/ghost_racer.gd")
const SAVE_VERSION := 2
const SAVE_PATH := "user://smitharness_save.json"

var state: String = "MENU"
var score: int = 0
var best_score: int = 0
var master_volume: float = 0.85

var simulation := RaceSimulation.new()
var race: RaceSimulation.RaceState
var pb_ticks = null
var pb_splits_ticks: Array = []
var pb_trace: Array = []
var ghost: Ghost
var ghost_enabled := true
var sfx_volume := 1.0
var bgm_volume := 1.0
var language := "en":
	set(value):
		if value in ["en", "zh"] and language != value:
			language = value
			language_changed.emit(value)
var session_only := false
var save_path := SAVE_PATH
var _legacy_v1: Dictionary = {}

func _ready() -> void:
	load_save()

func set_state(next_state: String) -> void:
	if next_state == "MENU":
		race = null
	if not race or next_state == "RESULTS":
		ghost = null
	state = next_state
	state_changed.emit(state)

func add_score(delta: int) -> void:
	score += delta
	if score > best_score:
		best_score = score
		save_data()
	score_changed.emit(score)

func reset_run() -> void:
	race = null
	score = 0
	score_changed.emit(score)
	set_state("PLAYING")

func start_race(seed := 42, eligible := true, sampler := Callable()) -> void:
	simulation = RaceSimulation.new(sampler)
	race = simulation.reset(seed)
	race.eligible = eligible
	ghost = Ghost.new(pb_trace) if eligible and _valid_trace(pb_trace) else null
	set_state(race.phase)

func step_race(frame: Dictionary = {}) -> void:
	if not race or state not in ["COUNTDOWN", "PLAYING"]:
		return
	var events := simulation.step(race, frame)
	for event in events:
		match event.kind:
			"stage": stage_changed.emit(event.id, event.stage, event.ticks)
			"split": split_recorded.emit(event.id, event.stage, event.ticks)
			"beat": beat_judged.emit(event.stage, event.index, event.grade, event.points)
			"pickup": pickup_taken.emit(event.id, event.index)
	if race.phase == "RESULTS":
		var previous = pb_ticks
		var previous_splits := pb_splits_ticks.duplicate()
		var improved := record_finish(race)
		set_state("RESULTS")
		race_finished.emit({"ticks": race.elapsed_ticks, "place": race.player.rank,
			"medal": race.medal, "splits": race.player.splits_ticks.duplicate(),
			"previous_pb": previous, "previous_pb_splits": previous_splits, "new_pb": improved, "session_only": session_only})
	elif state != race.phase:
		set_state(race.phase)
	race_stepped.emit()

func record_finish(attempt: RaceSimulation.RaceState) -> bool:
	if not attempt.eligible or attempt.phase != "RESULTS" or attempt.course_id != RaceConfig.COURSE_ID:
		return false
	var p := attempt.player
	if p.stage != RaceConfig.Stage.FINISH or p.finish_ticks != attempt.elapsed_ticks:
		return false
	if pb_ticks != null and p.finish_ticks >= pb_ticks:
		return false
	if not _valid_splits(p.finish_ticks, p.splits_ticks):
		return false
	pb_ticks = p.finish_ticks
	pb_splits_ticks = p.splits_ticks.duplicate()
	pb_trace = attempt.trace.duplicate(true) if _valid_trace(attempt.trace) else []
	save_data()
	return true

func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value)

func _whole(value: Variant) -> bool:
	return _number(value) and value == int(value)

func _valid_splits(ticks: Variant, splits: Variant) -> bool:
	if not _whole(ticks) or ticks <= 0 or not splits is Array or splits.size() != 5:
		return false
	var total := 0
	for duration in splits:
		if not _whole(duration) or duration <= 0 or duration > ticks:
			return false
		total += int(duration)
	return total == ticks

func _valid_trace(trace: Variant) -> bool:
	if not trace is Array or trace.is_empty() or not _valid_splits(pb_ticks, pb_splits_ticks):
		return false
	var tick := -1
	var distance := 0.0
	var lane := 0.0
	var stage := 0
	var boundary := int(pb_splits_ticks[0])
	for row in trace:
		if not row is Array or row.size() != 4:
			return false
		if not _whole(row[0]) or row[0] <= tick or row[0] > boundary:
			return false
		if not _number(row[1]) or not _number(row[2]) or absf(row[2]) > 3 or not _whole(row[3]):
			return false
		if tick >= 0 and row[0] - tick > RaceSimulation.TRACE_INTERVAL:
			return false
		if tick == -1 and (row[0] != 0 or row[1] != 0):
			return false
		if stage in [RaceConfig.Stage.T1, RaceConfig.Stage.T2] and row[2] != lane:
			return false
		lane = row[2]
		tick = int(row[0])
		if tick == boundary:
			stage += 1
			if stage < 5:
				boundary += int(pb_splits_ticks[stage])
			if row[1] != RaceConfig.START[stage]:
				return false
		if row[3] != stage or row[1] < distance or row[1] > RaceConfig.START[mini(stage + 1, 5)]:
			return false
		distance = row[1]
	return tick == pb_ticks and stage == 5

func _volume(value: Variant, fallback: float) -> float:
	return clampf(value, 0, 1) if _number(value) else fallback

func _read(path: String) -> Dictionary:
	if FileAccess.file_exists(path):
		var file := FileAccess.open(path, FileAccess.READ)
		if file:
			var parsed = JSON.parse_string(file.get_as_text())
			if parsed is Dictionary:
				return parsed
	return {}

static func resolve_language(saved: Variant, locale: String, headless: bool) -> String:
	if saved is String and saved in ["en", "zh"]:
		return saved
	return "zh" if not headless and locale.to_lower().begins_with("zh") else "en"

func load_save() -> void:
	var data := _read(save_path)
	language = resolve_language(data.get("language"), OS.get_locale(), DisplayServer.get_name() == "headless")
	master_volume = _volume(data.get("master_volume"), 0.85)
	sfx_volume = _volume(data.get("sfx_volume"), 1)
	bgm_volume = _volume(data.get("bgm_volume"), 1)
	ghost_enabled = data.ghost_enabled if data.get("ghost_enabled") is bool else true
	best_score = maxi(0, int(data.best_score)) if _whole(data.get("best_score")) else 0
	pb_ticks = null
	pb_splits_ticks = []
	pb_trace = []
	# Keep the original payload opaque. Only active fields feed PB and ghost playback.
	_legacy_v1 = data.legacy_v1 if data.get("legacy_v1") is Dictionary else {}
	if _whole(data.get("version")) and data.version == 1:
		_legacy_v1 = data
		return
	if not _whole(data.get("version")) or data.version != SAVE_VERSION:
		return
	if not data.get("course_id") is String or data.course_id != RaceConfig.COURSE_ID:
		return
	if _valid_splits(data.get("pb_ticks"), data.get("pb_splits_ticks")):
		pb_ticks = int(data.pb_ticks)
		for duration in data.pb_splits_ticks:
			pb_splits_ticks.append(int(duration))
		if _valid_trace(data.get("pb_trace")):
			pb_trace = data.pb_trace

func save_data() -> void:
	var payload := {
		"version": SAVE_VERSION, "course_id": RaceConfig.COURSE_ID, "best_score": best_score,
		"master_volume": master_volume, "sfx_volume": sfx_volume, "bgm_volume": bgm_volume,
		"language": language, "ghost_enabled": ghost_enabled, "pb_ticks": pb_ticks,
		"pb_splits_ticks": pb_splits_ticks, "pb_trace": pb_trace,
	}
	if not _legacy_v1.is_empty():
		payload.legacy_v1 = _legacy_v1
	var temp := save_path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	session_only = true
	if file:
		var encoded := JSON.stringify(payload, "", true, true)
		var written := file.store_string(encoded)
		file.close()
		if written and _read(temp) == JSON.parse_string(encoded):
			if DirAccess.rename_absolute(temp, save_path) == OK:
				session_only = false
				return
	save_failed.emit("Could not save race data")
