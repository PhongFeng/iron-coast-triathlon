class_name RaceConfig
extends RefCounted

const COURSE_ID := "iron_coast_v1"
const HZ := 60
enum Stage { SWIM, T1, BIKE, T2, RUN, FINISH }
enum Effort { EASE, STEADY, PUSH, SPRINT, KICK, BONK }
const STAGES := ["Swim", "T1", "Bike", "T2", "Run", "Finish"]
const START := [0.0, 300.0, 300.0, 1400.0, 1400.0, 2000.0]
const BASE := [2.4, 0.0, 12.0, 0.0, 5.0]
const ACCEL := [1.2, 0.0, 3.0, 0.0, 2.0]
const PERIOD := [60, 0, 40, 0, 30]
const SPEED := [0.78, 1.0, 1.10, 1.20, 1.30, 0.60]
const ENERGY := [1.50, 0.12, -0.25, -2.50, -2.00, 3.00]
const BPM := [110, 140, 162, 182, 190, 105]
const QTE_KEYS := {Stage.T1: ["left", "beat", "right"], Stage.T2: ["right", "beat", "left"]}
const QTE_TICKS := [36, 72, 108]
const WINDOW := 12
const PERFECT := 5
const LAUNCH := 120
const DRAFT_MIN := 1.5
const DRAFT_MAX := 9.5
const DRAFT_COST := 0.55
const CHARGE := 120
const BOOST := 180
const COOLDOWN := 300
const PICKUPS := [Vector2(550, -2), Vector2(1080, 2), Vector2(1580, -2), Vector2(1810, 2)]
const KICK_M := 1800.0

static func transition_ticks(points: int) -> int:
	return 330 - 33 * points

static func zone(bpm: float) -> int:
	return 1 + [120, 135, 150, 170].bsearch(bpm, false)

static func medal(ticks: int) -> String:
	if ticks <= 19200:
		return "Gold"
	if ticks <= 20400:
		return "Silver"
	return "Bronze" if ticks <= 21300 else "Finisher"

static func grade_at(m: float) -> float:
	if m >= 600 and m < 800:
		return 0.04
	return -0.04 if m >= 800 and m < 1000 else 0.0

static func current_at(m: float) -> float:
	if m >= 75 and m < 150:
		return -0.05
	return 0.05 if m >= 150 and m < 225 else 0.0
