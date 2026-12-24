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
		GameState.ghost = null
		var stage := race.player.stage
		# Stop at the unlock so QA can use the normal kick input before Finish.
		if stage == RaceConfig.Stage.RUN and race.player.progress_m < RaceConfig.KICK_M:
			while race.player.progress_m < RaceConfig.KICK_M:
				GameState.step_race()
			return
		while race.player.stage == stage:
			GameState.step_race()
