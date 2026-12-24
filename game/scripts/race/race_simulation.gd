class_name RaceSimulation
extends RefCounted

const C = preload("res://scripts/race/race_config.gd")
const S := C.Stage
const E := C.Effort
const TRACE_INTERVAL := 6
const DT := 1.0 / C.HZ

class RaceState:
	var course_id := C.COURSE_ID
	var seed: int
	var phase := "COUNTDOWN"
	var countdown_ticks := 180
	var elapsed_ticks := 0
	var player := RacerState.new()
	var rivals := RivalAI.roster()
	var racers: Array[RacerState] = [player]
	var events: Array[Dictionary] = []
	var trace: Array = []
	var eligible := true
	var medal := ""

	func _init(value: int) -> void:
		seed = value
		racers.append_array(rivals)

# Optional deterministic sample(distance, lane) returning grade and/or current.
var sample: Callable

func _init(sampler := Callable()) -> void:
	sample = sampler

func reset(seed := 42) -> RaceState:
	return RaceState.new(seed)

func step(state: RaceState, frame: Dictionary = {}) -> Array[Dictionary]:
	if state.phase != "PLAYING" and state.phase != "COUNTDOWN":
		return []
	state.events = []
	if state.phase == "COUNTDOWN":
		state.countdown_ticks -= 1
		if state.countdown_ticks == 0:
			state.phase = "PLAYING"
			_record(state)
		return state.events

	state.elapsed_ticks += 1
	# Player moves first so every draft query sees the previous tick's field.
	for r in state.racers:
		if r.stage == S.FINISH:
			continue
		r.stage_ticks += 1
		if r.stage in [S.T1, S.T2]:
			_transition(state, r, frame)
		else:
			_move(state, r, frame if r.id == 0 else {})
	var standings := state.racers.duplicate()
	standings.sort_custom(_ahead)
	for i in standings.size():
		standings[i].rank = i + 1
	if state.elapsed_ticks % TRACE_INTERVAL == 0 or state.player.stage_ticks == 0:
		_record(state)
	if state.player.stage == S.FINISH:
		state.phase = "RESULTS"
		state.medal = C.medal(state.elapsed_ticks)
	return state.events

func _record(state: RaceState) -> void:
	var p := state.player
	state.trace.append([state.elapsed_ticks, p.progress_m, p.lateral_offset, p.stage])

func _ahead(a: RacerState, b: RacerState) -> bool:
	if a.finish_ticks != b.finish_ticks:
		return b.finish_ticks == null or (a.finish_ticks != null and a.finish_ticks < b.finish_ticks)
	if a.progress_m != b.progress_m:
		return a.progress_m > b.progress_m
	if a.stage != b.stage:
		return a.stage > b.stage
	if a.stage_ticks != b.stage_ticks:
		return a.stage_ticks > b.stage_ticks
	return a.id < b.id

func _advance(state: RaceState, r: RacerState) -> void:
	state.events.append({"kind": "split", "id": r.id, "stage": r.stage, "ticks": r.stage_ticks})
	r.splits_ticks.append(r.stage_ticks)
	r.stage += 1
	r.stage_ticks = 0
	r.leg_distance = 0
	r.progress_m = C.START[r.stage]
	r.speed_mps = 0
	r.clear_bonuses()
	r.cooldown_ticks = 0
	r.last_tap = -100
	r.judged_beat = 0
	r.duration_ticks = 0
	r.grade = 0
	r.current = 0
	if r.stage in [S.T1, S.T2]:
		r.qte_grades = ["", "", ""]
		r.qte_points = 0 if r.id == 0 else RivalAI.points(r)
	elif r.stage == S.FINISH:
		r.finish_ticks = state.elapsed_ticks
	elif r.qte_points == 6 and not r.bonked:
		r.launch_ticks = C.LAUNCH
	state.events.append({"kind": "stage", "id": r.id, "stage": r.stage, "ticks": state.elapsed_ticks})

func _heart(r: RacerState, target: float) -> void:
	r.hr_bpm = move_toward(r.hr_bpm, target, (C.HR_RISE if target > r.hr_bpm else C.HR_FALL) * DT)
	r.zone = C.zone(r.hr_bpm)

func _transition(state: RaceState, r: RacerState, frame: Dictionary) -> void:
	_heart(r, 100)
	if r.id == 0 and r.duration_ticks == 0:
		for i in C.QTE_TICKS.size():
			var offset: int = r.stage_ticks - C.QTE_TICKS[i]
			if r.qte_grades[i] != "" or offset < -C.WINDOW:
				continue
			var key := ""
			for edge in frame.get("edges", []):
				if edge in ["left", "right", "beat"]:
					key = edge
					break
			if offset <= C.WINDOW and key.is_empty():
				break
			var points := 0
			if offset <= C.WINDOW and key == C.QTE_KEYS[r.stage][i]:
				points = 2 if absi(offset) <= C.PERFECT else 1
			r.qte_points += points
			r.qte_grades[i] = ["Miss", "Good", "Perfect"][points]
			_judgment(state, r, i, r.qte_grades[i], points)
			break
	if r.stage_ticks == C.QTE_TICKS.back() + C.WINDOW + 1:
		r.duration_ticks = C.transition_ticks(r.qte_points)
	if r.duration_ticks > 0 and r.stage_ticks >= r.duration_ticks:
		_advance(state, r)

func _judgment(state: RaceState, r: RacerState, index: int, grade: String, points: int) -> void:
	state.events.append({"kind": "beat", "stage": r.stage, "index": index, "grade": grade, "points": points})

func _rhythm(state: RaceState, r: RacerState, tap: bool) -> float:
	var period: int = C.PERIOD[r.stage]
	var t := r.stage_ticks
	var beat := maxi(1, roundi(float(t) / period))
	var offset := t - beat * period
	if t >= r.expiry_tick or (offset > C.WINDOW and beat > r.judged_beat):
		r.rhythm_grade = ""
	if tap:
		if t - r.last_tap < 15:
			r.spam_ticks = 30
			r.rhythm_grade = ""
		r.last_tap = t
		if absi(offset) > C.WINDOW:
			r.rhythm_grade = ""
		elif beat != r.judged_beat and not r.spam_ticks:
			r.judged_beat = beat
			r.expiry_tick = t + period
			var perfect := absi(offset) <= C.PERFECT
			r.rhythm_grade = "Perfect" if perfect else "Good"
			_judgment(state, r, beat, r.rhythm_grade, 2 if perfect else 1)
	if r.spam_ticks:
		r.spam_ticks -= 1
		return 0.80
	match r.rhythm_grade:
		"Perfect": return 1.08
		"Good": return 1.04
	return 1.0

func draft_target(state: RaceState) -> int:
	var p := state.player
	var nearest := INF
	var target := -1
	for other in state.rivals:
		var gap := other.progress_m - p.progress_m
		if other.stage != S.BIKE or gap < C.DRAFT_MIN or gap > C.DRAFT_MAX:
			continue
		if absf(other.lateral_offset - p.lateral_offset) <= 1.0 and gap < nearest:
			target = other.id
			nearest = gap
	return target

func _draft(state: RaceState, r: RacerState, frame: Dictionary) -> void:
	if r.boost_ticks or r.cooldown_ticks:
		return
	var target := draft_target(state)
	if target != r.draft_target_id:
		r.clear_draft()
	if target >= 0 and frame.get("draft_released", false) and r.charge_ticks == C.CHARGE:
		r.boost_ticks = C.BOOST
		r.clear_draft()
	elif target >= 0 and frame.get("draft", false):
		r.draft_target_id = target
		r.charge_ticks = mini(r.charge_ticks + 1, C.CHARGE)
	else:
		r.clear_draft()

func _effort(r: RacerState, frame: Dictionary) -> int:
	if r.bonked:
		return E.BONK
	if r.stage == S.RUN and not r.kick_used and r.progress_m >= C.KICK_M and r.stamina >= 30:
		var requested: bool = RivalAI.kick(r) if r.id else "kick" in frame.get("edges", [])
		if requested:
			r.kick_used = true
			r.kick_active = true
	if r.kick_active:
		return E.KICK
	if frame.get("ease", false):
		return E.EASE
	if frame.get("sprint", false):
		return E.SPRINT
	return E.PUSH if frame.get("push", false) else E.STEADY

func _move(state: RaceState, r: RacerState, frame: Dictionary) -> void:
	if r.bonked and r.stamina >= 18:
		r.bonked = false
	r.effort = _effort(r, frame)
	var factor: float = C.SPEED[r.effort]
	if r.id:
		factor *= RivalAI.pace(r)
	elif not r.bonked:
		factor *= _rhythm(state, r, "beat" in frame.get("edges", []))
		if r.stage == S.BIKE:
			_draft(state, r, frame)
	var old := r.progress_m
	if r.stage != S.RUN:
		var terrain = sample.call(old, r.lateral_offset) if sample.is_valid() else {}
		if r.stage == S.BIKE:
			r.grade = terrain.grade if "grade" in terrain else C.grade_at(old)
			factor *= clampf(1 - 3 * r.grade, 0.4, 1.6)
		else:
			r.current = terrain.current if "current" in terrain else C.current_at(old)
			factor *= clampf(1 + r.current, 0.5, 1.5)
	var accel: float = C.ACCEL[r.stage]
	if r.launch_ticks:
		accel *= 1.5
		factor *= 1.12
		r.launch_ticks -= 1
	if r.boost_ticks:
		factor *= 1.15
		r.boost_ticks -= 1
		if not r.boost_ticks:
			r.cooldown_ticks = C.COOLDOWN
	elif r.cooldown_ticks:
		r.cooldown_ticks -= 1
	r.lateral_offset = clampf(r.lateral_offset + clampf(frame.get("steer", 0), -1, 1) * 3 * DT, -3, 3)
	r.speed_mps = move_toward(r.speed_mps, C.BASE[r.stage] * factor, accel * DT)
	r.leg_distance += r.speed_mps * DT
	r.progress_m = C.START[r.stage] + r.leg_distance
	_energy(state, r, old)
	_heart(r, C.BPM[r.effort])
	if r.progress_m >= C.START[r.stage + 1]:
		_advance(state, r)

func _energy(state: RaceState, r: RacerState, old: float) -> void:
	var rate: float = C.ENERGY[r.effort]
	if rate < 0 and r.draft_target_id >= 0:
		rate *= C.DRAFT_COST
	r.stamina = clampf(r.stamina + rate * DT, 0, 100)
	if not r.id:
		for i in C.PICKUPS.size():
			var marker: Vector2 = C.PICKUPS[i]
			if old < marker.x and marker.x <= r.progress_m and not (r.pickup_mask & (1 << i)):
				if absf(r.lateral_offset - marker.y) <= 0.75:
					r.pickup_mask |= 1 << i
					r.stamina = minf(100, r.stamina + 15)
					state.events.append({"kind": "pickup", "id": r.id, "index": i})
	if absf(r.stamina - roundf(r.stamina)) < 1e-9:
		r.stamina = roundf(r.stamina)
	if r.stamina == 0:
		r.bonked = true
		r.clear_bonuses()
