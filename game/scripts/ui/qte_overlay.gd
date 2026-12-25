extends Control

const C = preload("res://scripts/race/race_config.gd")
const ACTIONS := {C.Stage.T1: ["wetsuit", "helmet", "mount"],
	C.Stage.T2: ["rack", "shoes", "sprint"]}
const MINT := Color("#65e1c7")
const AMBER := Color("#ffb454")
var player: RacerState
var calls := {}

func reset() -> void:
	player = null
	calls.clear()

func judged(stage: int, index: int, grade: String, points: int) -> void:
	if not ACTIONS.has(stage):
		return
	var p := GameState.race.player
	if index == 0:
		calls.clear()
	var args := []
	if points > 0:
		var saved := C.transition_ticks(p.qte_points-points) - C.transition_ticks(p.qte_points)
		var seconds := ("%.2f" % (float(saved)/C.HZ)).trim_suffix("0")
		args.append(seconds)
	calls[index] = {"key": "qte." + grade.to_lower(), "args": args, "tick": p.stage_ticks, "stage": stage}

func judgment_text(index: int) -> String:
	var call: Dictionary = calls[index]
	return I18n.t(call.key, call.args)

func _callout(index: int, x: float, grade: String) -> void:
	var ink := MINT if grade == "Perfect" else AMBER if grade == "Good" else Color("#ff9393")
	var call: Dictionary = calls.get(index, {})
	if call.is_empty() or call.stage != player.stage:
		_caption(x, 133, I18n.t("grade." + grade.to_lower()), 22, ink)
		return
	# Age each tile independently on the race clock, including across pause.
	var age := clampf((player.stage_ticks-call.tick)/15.0, 0, 1)
	var pop := 1.0 + 0.18*sin(PI*age)
	draw_set_transform(Vector2(x,125), 0, Vector2.ONE*pop)
	_caption(0, 8, judgment_text(index), 22, ink)
	draw_set_transform(Vector2.ZERO)


func _init() -> void:
	custom_minimum_size = Vector2(860, 146)

func _caption(x: float, y: float, caption: String, px: int, ink := Color.WHITE) -> void:
	draw_string(get_theme_default_font(), Vector2(x-200, y), caption, HORIZONTAL_ALIGNMENT_CENTER, 400, px, ink)

func _draw() -> void:
	var p := player
	if not p or not ACTIONS.has(p.stage):
		return
	var current := p.qte_grades.find("")
	var cue := I18n.t("qte.tap")
	if p.duration_ticks:
		cue = I18n.t("qte.depart", [(p.duration_ticks-p.stage_ticks)/float(C.HZ)])
	_caption(size.x/2, 20, I18n.t("qte.points", [cue, p.qte_points]), 19)
	var cell := size.x/3
	for i in 3:
		var x := (i+0.5)*cell
		var active := i == current
		var ink := MINT if active else Color("#c4d4e4")
		var grade: String = p.qte_grades[i]
		var offset: int = p.stage_ticks + 1 - C.QTE_TICKS[i]
		var key: String = I18n.t("qte." + C.QTE_KEYS[p.stage][i])
		if active:
			draw_rect(Rect2(x-cell/2+5, 32, cell-10, 113), Color("#214156"))
			grade = I18n.t("qte.now") if absi(offset) <= C.WINDOW else I18n.t("qte.timer", [-offset/float(C.HZ)])
		_caption(x, 62, I18n.t("qte.tile", [key, I18n.t("qte." + ACTIONS[p.stage][i])]), 23, ink)
		# Each tick is three pixels. Judge the upcoming input tick.
		for band in [[36, Color("#486078")], [C.WINDOW, AMBER], [C.PERFECT, MINT]]:
			var half: int = band[0]*3
			draw_rect(Rect2(x-half, 84, half*2+1, 9), band[1])
		draw_line(Vector2(x,77), Vector2(x,100), Color.WHITE, 2)
		if active:
			draw_circle(Vector2(x+3*clampi(offset,-36,36),88), 8, Color.WHITE, true,-1,true)
		if active:
			_caption(x, 133, grade, 22, MINT)
		elif not grade.is_empty():
			_callout(i, x, grade)
