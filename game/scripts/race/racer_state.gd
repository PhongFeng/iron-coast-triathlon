class_name RacerState
extends RefCounted

var id: int
var profile: String
var stage := RaceConfig.Stage.SWIM
var stage_ticks := 0
var progress_m := 0.0
var leg_distance := 0.0
var lateral_offset := 0.0
var speed_mps := 0.0
var grade := 0.0
var current := 0.0
var effort := RaceConfig.Effort.STEADY
var stamina := 100.0
var hr_bpm := 100.0
var zone := 1
var bonked := false
var rhythm_grade := ""
var expiry_tick := 0
var judged_beat := 0
var last_tap := -100
var spam_ticks := 0
var qte_grades := ["", "", ""]
var qte_points := 0
var duration_ticks := 0
var launch_ticks := 0
var draft_target_id := -1
var charge_ticks := 0
var boost_ticks := 0
var cooldown_ticks := 0
var pickup_mask := 0
var kick_used := false
var kick_active := false
var splits_ticks: Array[int] = []
var finish_ticks = null
var rank := 1

func _init(index := 0, label := "Player", lane := 0.0) -> void:
	id = index
	profile = label
	lateral_offset = lane

func clear_draft() -> void:
	draft_target_id = -1
	charge_ticks = 0

func clear_bonuses() -> void:
	clear_draft()
	boost_ticks = 0
	launch_ticks = 0
	kick_active = false
	rhythm_grade = ""
	expiry_tick = 0
	spam_ticks = 0

func snapshot() -> Dictionary:
	var data := {}
	for prop in get_property_list():
		if prop.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			data[prop.name] = get(prop.name)
	return data.duplicate(true)
