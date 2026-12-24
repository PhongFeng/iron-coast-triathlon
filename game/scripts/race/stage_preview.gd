extends RefCounted

# Skip rendering, never the simulation's stage entry, standings or finish path.
static func advance(course: CoastalCourse) -> void:
	if GameState.state in ["MENU", "RESULTS"]:
		GameState.start_race(42, false, course.sample)
		while GameState.state == "COUNTDOWN":
			GameState.step_race()
	elif GameState.state in ["COUNTDOWN", "PLAYING"]:
		var race := GameState.race
		race.eligible = false
		var stage := race.player.stage
		while race.player.stage == stage:
			GameState.step_race()
