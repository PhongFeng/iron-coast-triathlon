extends Control

const MINT := Color("#65e1c7")
const INK := Color("#f0f5fd")
const C = preload("res://scripts/race/race_config.gd")
const LENGTH := C.START[C.Stage.FINISH]
var race: RaceSimulation.RaceState

func _init() -> void:
	custom_minimum_size = Vector2(500, 90)

func _draw() -> void:
	if not race:
		return
	var width := size.x - 20
	var font := get_theme_default_font()
	var p := race.player
	for i in 5:
		var x: float = [0.055, 0.16, 0.425, 0.7, 0.87][i] * width
		draw_string(font, Vector2(x-32, 17), RaceConfig.STAGES[i].to_upper(),
			HORIZONTAL_ALIGNMENT_CENTER, 84, 17, MINT if i == p.stage else INK)
	var origin := Vector2(10, 57)
	draw_line(origin, origin + Vector2(width, 0), Color("#40556c"), 5)
	draw_line(origin, origin + Vector2(width*p.progress_m/LENGTH, 0), MINT, 5)
	for stage in [C.Stage.T1, C.Stage.T2, C.Stage.FINISH]:
		var fraction: float = C.START[stage]/LENGTH
		var gate := origin + Vector2(width*fraction, 0)
		draw_line(gate-Vector2(0, 10), gate+Vector2(0, 10), INK, 2)
	# Separate lanes keep all six markers visible even at a shared gate.
	for r in race.racers:
		var pos := Vector2(10 + width*r.progress_m/LENGTH, 30 + r.id*11)
		if r.id == 0:
			draw_line(pos, Vector2(pos.x, 57), MINT, 2)
			draw_colored_polygon(PackedVector2Array([pos+Vector2(-8,-5), pos+Vector2(8,-5), pos+Vector2(0,5)]), MINT)
		else:
			draw_circle(pos, 5.5, Color("#0b1322"), true, -1, true)
			draw_circle(pos, 4, INK, true, -1, true)
