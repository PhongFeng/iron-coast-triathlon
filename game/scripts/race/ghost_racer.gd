extends RefCounted

const Racer := preload("res://scenes/race/racer.tscn")
const S := RaceConfig.Stage
const CULL_METRES := 180.0

# Only constructed from a validated v2 trace. This pose never joins RaceState.racers.
var _rows: Array
var _entries: Array[int] = []
var pose := RacerState.new(-1, "PB")

func _init(trace: Array) -> void:
	_rows = trace.duplicate(true)
	for row in _rows:
		if row[3] == _entries.size():
			_entries.append(int(row[0]))

func sample(ticks: int) -> RacerState:
	ticks = clampi(ticks, 0, _entries[S.FINISH])
	var lo := 0
	var hi := _rows.size() - 1
	while lo < hi:
		var mid := (lo + hi + 1) >> 1
		if _rows[mid][0] <= ticks:
			lo = mid
		else:
			hi = mid - 1
	var a: Array = _rows[lo]
	var b: Array = _rows[mini(lo + 1, _rows.size() - 1)]
	var weight := 0.0 if ticks == a[0] else inverse_lerp(a[0], b[0], ticks)
	pose.stage = int(a[3])
	pose.stage_ticks = ticks - _entries[pose.stage]
	pose.progress_m = lerpf(a[1], b[1], weight)
	pose.lateral_offset = lerpf(a[2], b[2], weight)
	pose.leg_distance = pose.progress_m - RaceConfig.START[pose.stage]
	return pose

# First arrival, including distinct entry times on either side of a shared pad.
func reference_ticks(stage: int, metres: float) -> float:
	if stage < S.SWIM or stage > S.FINISH or not is_finite(metres):
		return -1.0
	if metres < RaceConfig.START[stage] or metres > RaceConfig.START[mini(stage + 1, S.FINISH)]:
		return -1.0
	if metres == RaceConfig.START[stage]:
		return _entries[stage]
	var lo := 1
	var hi := _rows.size() - 1
	while lo < hi:
		var mid := (lo + hi) >> 1
		if _rows[mid][1] < metres:
			lo = mid + 1
		else:
			hi = mid
	var a: Array = _rows[lo - 1]
	var b: Array = _rows[lo]
	return lerpf(a[0], b[0], inverse_lerp(a[1], b[1], metres))

static func _tint(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 0.35
	return material

func create_view() -> Node3D:
	var view := Racer.instantiate() as Node3D
	view.name = "PBGhost"
	view.get_node("Body/Athlete/AnimationPlayer").callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var cyan := _tint(Color("24eaff80"))
	var gold := _tint(Color("ffce49b0"))
	for mesh: MeshInstance3D in view.get_node("Body").find_children("*", "MeshInstance3D", true, false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in mesh.mesh.get_surface_count():
			var source := mesh.mesh.surface_get_material(i)
			var accent := source.resource_name in ["TriSuit_Accent", "SwimCap", "AeroHelmet", "BikeFrame_Primary", "Shoes"]
			mesh.set_surface_override_material(i, gold if accent else cyan)
	return view

func present(view: Node3D, course: CoastalCourse, ticks: int, player_m: float) -> void:
	sample(ticks)
	view.visible = pose.stage != S.FINISH and absf(pose.progress_m - player_m) < CULL_METRES
	if view.visible:
		# Seek the authored clips and wheels directly. No wall-clock lean or wake.
		view.present(pose, course, 0.0, pose.lateral_offset, false)
