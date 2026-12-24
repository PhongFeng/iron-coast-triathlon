extends Node

const S := RaceConfig.Stage
const ACTIONS := ["move_left", "move_right", "move_forward", "move_back", "beat", "draft", "sprint", "kick"]
var held := {}
var edges: Array[String] = []
var released := false

func clear_edges() -> void:
	edges.clear()
	released = false

func reset() -> void:
	clear_edges()
	held.clear()

func handle(event: InputEvent, stage: int) -> void:
	if event.is_echo():
		return
	for action in ACTIONS:
		if event.is_action_released(action):
			held.erase(action)
			if action in ["draft", "beat"] and not (held.has("draft") or held.has("beat")):
				released = true
		elif event.is_action_pressed(action) and not held.has(action):
			held[action] = true
			match action:
				"move_left": edges.append("left")
				"move_right": edges.append("right")
				"beat", "kick": edges.append(action)
				"move_forward", "move_back":
					if stage == S.BIKE:
						edges.append("beat")
				"sprint":
					if stage == S.RUN:
						edges.append("kick")
					elif stage == S.BIKE:
						released = true

func consume(stage: int) -> Dictionary:
	var bike := stage == S.BIKE
	var frame := {
		"steer": int(held.has("move_right")) - int(held.has("move_left")),
		"push": held.has("move_forward"), "ease": held.has("move_back"),
		"sprint": held.has("sprint"),
		"draft": bike and (held.has("draft") or held.has("beat")),
		"draft_released": bike and released, "edges": edges.duplicate(),
	}
	clear_edges()
	return frame
