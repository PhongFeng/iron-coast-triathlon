class_name RivalAI
extends RefCounted

# Stable roster order doubles as the tie-breaker for drafting and place.
const PROFILES := [
	{"name": "Strong Swimmer", "pace": [1.21, 1.02, 0.96], "points": [5, 3], "kick": 1960},
	{"name": "Aero Cyclist", "pace": [1.00, 1.21, 1.03], "points": [4, 4], "kick": 1950},
	{"name": "Marathon Closer", "pace": [0.975, 1.04, 1.21], "points": [3, 6], "kick": 1900},
	{"name": "Balanced Pro", "pace": [1.14, 1.16, 1.14], "points": [6, 6], "kick": 1910},
	{"name": "Tactical Pacer", "pace": [0.97, 1.01, 0.96], "points": [2, 2], "kick": 1980},
]

static func roster() -> Array[RacerState]:
	var field: Array[RacerState] = []
	for i in PROFILES.size():
		field.append(RacerState.new(i + 1, PROFILES[i].name, (i - 2) * 1.25))
	return field

static func pace(r: RacerState) -> float:
	return PROFILES[r.id - 1].pace[r.stage >> 1]

static func kick(r: RacerState) -> bool:
	return r.progress_m >= PROFILES[r.id - 1].kick

static func points(r: RacerState) -> int:
	return PROFILES[r.id - 1].points[r.stage >> 1]
