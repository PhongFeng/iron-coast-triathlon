extends Node3D

const STOPS := [0, 75, 150, 300, 550, 670, 800, 920, 1080, 1400, 1580, 1810, 1900, 2000]
var distance := 0.0
var lane := 0.0

func _ready() -> void:
	_view()

func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo() and event.keycode == KEY_SPACE:
		distance = STOPS[STOPS.bsearch(distance, false) % STOPS.size()]
		_view()

func _process(delta: float) -> void:
	var drive := Input.get_axis("move_back", "move_forward")
	var steer := Input.get_axis("move_left", "move_right")
	if drive or steer:
		distance = clampf(distance + drive * delta * 32, 0, 2000)
		lane = clampf(lane + steer * delta * 3, -3, 3)
		_view()

func _view() -> void:
	var t: Transform3D = $CoastalCourse.sample(distance, lane).transform
	$Camera3D.transform = t.translated_local(Vector3(0, 3.1, 11)).rotated_local(Vector3.RIGHT, -0.11)
