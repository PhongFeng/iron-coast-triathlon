extends Node3D

const S := RaceConfig.Stage
const PAPER := ["ff4369", "ffe043", "32ffca", "57beff", "ff852c", "d480ff"]
const BURST_SECONDS := 2.2

var contacts: Array[MeshInstance3D] = []
var ribbons: Array[MeshInstance3D] = []
var confetti: Array[MeshInstance3D] = []
var kick_intensity := 0.0
var burst_age := BURST_SECONDS
var _stage := -1
var _foam: StandardMaterial3D
var _dust: StandardMaterial3D

static func paint(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = color
	if color.a < 1:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return mat

static func pool(parent: Node3D, label: String, count: int, mesh: Mesh, colors: Array) -> Array[MeshInstance3D]:
	var parts: Array[MeshInstance3D] = []
	for i in count:
		var part := MeshInstance3D.new()
		part.name = label + str(i)
		part.mesh = mesh
		part.material_override = colors[i % colors.size()]
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.visible = false
		parent.add_child(part)
		parts.append(part)
	return parts

func setup(is_player: bool) -> void:
	_foam = paint(Color("efffffed"))
	_dust = paint(Color("fff1badd"))
	# A six-sided fleck shared by the two mutually exclusive contact effects.
	var fleck := CylinderMesh.new()
	fleck.radial_segments = 6
	fleck.rings = 0
	fleck.cap_bottom = false
	fleck.top_radius = 0.0
	fleck.height = 0.2
	contacts = pool(self, "Contact", 10, fleck, [_foam])
	if is_player:
		var quad := QuadMesh.new()
		ribbons = pool(self, "Wind", 20, quad, [paint(Color("ffbc25ec")), paint(Color("ffdf59f0"))])
		var colors := PAPER.map(func(hex): return paint(Color(hex)))
		confetti = pool(self, "Paper", 96, quad, colors)

func reset() -> void:
	_stage = -1
	kick_intensity = 0.0
	burst_age = BURST_SECONDS
	for part in get_children():
		part.visible = false

func present(r: RacerState, phase: float, leader: RacerState, delta: float) -> void:
	if _stage != r.stage:
		var crossed := _stage == S.RUN and r.stage == S.FINISH and r.id == 0
		reset()
		_stage = r.stage
		if crossed:
			burst_age = 0.0
		if _stage in [S.SWIM, S.RUN]:
			for part in contacts:
				part.material_override = _foam if _stage == S.SWIM else _dust
	match _stage:
		S.SWIM, S.RUN:
			_contact(r, phase)
			if r.id == 0 and r.kick_active and _stage == S.RUN and not r.bonked:
				kick_intensity = 0.7 - 0.3 * cos(TAU * phase * 2)
			else:
				kick_intensity = 0.0
		S.BIKE:
			if r.id == 0:
				_wind(r, leader)
		S.FINISH:
			if burst_age < BURST_SECONDS:
				burst_age = minf(BURST_SECONDS, burst_age + delta)
				_burst()

# SwimStroke hand entries at 0 and 1/2, RunSprint plants at 1/4 and 3/4.
# Reconstruct distance since contact, even when a render skips the exact frame.
func _contact(r: RacerState, phase: float) -> void:
	var swim := _stage == S.SWIM
	var step := fposmod(phase - (0.0 if swim else 0.25), 1.0) * 2.0
	var side := -1.0 if step < 1 else 1.0
	var age := fmod(step, 1.0)
	var t := age / (0.93 if swim else 0.8)
	var travel: float = age * RaceConfig.BASE[_stage] * RaceConfig.PERIOD[_stage] / (2 * RaceConfig.HZ)
	for i in contacts.size():
		var part := contacts[i]
		part.visible = r.speed_mps > 0 and t < 1.0
		if not part.visible:
			continue
		var angle := i * 2.4
		var size := (0.08 + 0.035 * (i % 4)) * (1.0 - t * t)
		var spread := 0.05 + 0.26 * t
		var x := side * ((0.29 if swim else 0.095) + t * 0.25) + spread * cos(angle)
		var y := 0.035 + (0.12 + 0.09 * (i % 3)) * (4 * t * (1 - t) if swim else t)
		var z := travel + (-1.06 if swim else 0.08) + spread * sin(angle)
		if swim and i < 4:
			y = 0.012
			size *= 1.9
		part.position = Vector3(x, y, z)
		part.rotation = Vector3.ZERO if swim and i < 4 else Vector3(1.2, 0.0, angle)
		part.scale = Vector3(size, size, size * 1.4)

func _wind(r: RacerState, leader: RacerState) -> void:
	var locked := leader != null and leader.id > 0 and leader.id == r.draft_target_id \
		and leader.stage == S.BIKE and not (r.bonked or r.boost_ticks or r.cooldown_ticks) \
		and absf(leader.lateral_offset - r.lateral_offset) <= 1.0
	var gap := leader.progress_m - r.progress_m if locked else 0.0
	if gap < RaceConfig.DRAFT_MIN or gap > RaceConfig.DRAFT_MAX:
		for part in ribbons:
			part.visible = false
		return
	for row in 2:
		var side := 2 * row - 1
		var previous := Vector3.ZERO
		for i in 11:
			var u := i / 10.0
			var wave := sin(8 * u - r.stage_ticks * 0.12 + side)
			var x := (leader.lateral_offset - r.lateral_offset) * (1 - u)
			var point := Vector3(x + side * (0.26 + 0.58*u + 0.09*wave),
				0.64 + 0.14*wave + 0.24*sin(PI*u), lerpf(-gap + 0.38, 1.3, u))
			if i:
				var part := ribbons[row * 10 + i - 1]
				var axis := point - previous
				var width := 0.105 * sin(PI * (u - 0.05))
				part.visible = true
				part.position = (point + previous) * 0.5
				var eye := Vector3(1.4, 2.65, 5.3) - part.position
				var normal := eye.slide(axis.normalized()).normalized()
				part.basis = Basis(axis.normalized(), normal.cross(axis.normalized()), normal) \
					.scaled_local(Vector3(axis.length() + 0.01, width, 1))
			previous = point

# Closed-form trajectories keep the burst independent of the race RNG.
func _burst() -> void:
	for i in confetti.size():
		var part := confetti[i]
		var t := burst_age
		var side := 1 if i % 2 else -1
		var x := side * (3.8 + (3.2 * sin(i * 42.1) - 0.8) * t)
		var y := 1.6 + (3.2 + 4.7 * absf(cos(i * 1.7))) * t - 5.0 * t * t
		part.visible = y > 0.0
		part.position = Vector3(x, y, -0.3 + 2.2 * sin(i * 9.3) * t)
		part.rotation = Vector3(i + t*7, t*4 + i*2, i*2.4 + t*5)
		part.scale = Vector3(0.085, 0.18, 1)
