extends RefCounted

const F = preload("res://scripts/course/course_features.gd")
const WHITE := Color("#fff8e5")
const NAVY := Color("#12304b")
const RED := Color("#f44028")
const GOLD := Color("#ffb51c")
const MINT := Color("#53ffd0")
const SAND := Color("#efcc93")
const TEAL := Color("#126476")

var path: Path3D
var batches := {}
var materials := {}

func build(course: Path3D) -> void:
	path = course
	_bay()
	_road()
	_bridge()
	_promenade()
	for m in F.GATES:
		_gate(m, F.GATES[m])
	for p in F.AIDS:
		_aid(p.x, p.y)
	_flush()

func _frame(m: float, x := 0.0, y := 0.0) -> Transform3D:
	var t: Transform3D = path.sample(m).transform
	return t.translated_local(Vector3(x, y, -maxf(m - F.FINISH, 0)))

func _material(color: Color, glow := false) -> StandardMaterial3D:
	var key := color.to_html() + str(glow)
	if not materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.94
		mat.metallic_specular = 0.12
		mat.emission_enabled = glow
		mat.emission = color
		mat.emission_energy_multiplier = 0.55
		materials[key] = mat
	return materials[key]

# Batch repeated props by shape and sector so frustum culling still works.
func _prop(t: Transform3D, size: Vector3, color: Color, shape := "Box") -> void:
	var key := shape + "_" + str(floori(-t.origin.z / 150))
	if not batches.has(key):
		batches[key] = []
	batches[key].append([t.scaled_local(size), color])

func _flush() -> void:
	var paint := _material(Color.WHITE).duplicate() as StandardMaterial3D
	paint.vertex_color_use_as_albedo = true
	var shapes := {"Box": BoxMesh.new()}
	for kind in ["Post", "Cone", "Rock"]:
		var mesh := CylinderMesh.new()
		mesh.radial_segments = 7
		mesh.rings = 0
		mesh.height = 1
		mesh.top_radius = {"Post": 0.5, "Cone": 0.0, "Rock": 0.33}[kind]
		shapes[kind] = mesh
	for key in batches:
		var items: Array = batches[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = shapes[key.get_slice("_", 0)]
		mm.instance_count = items.size()
		for i in items.size():
			mm.set_instance_transform(i, items[i][0])
			mm.set_instance_color(i, items[i][1])
		var node := MultiMeshInstance3D.new()
		node.name = key
		node.multimesh = mm
		node.material_override = paint
		path.add_child(node)

func _mesh(label: String, mesh: Mesh, color: Color, glow := false) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	node.material_override = _material(color, glow)
	path.add_child(node, true)
	return node

func _strip(label: String, a: int, b: int, left: float, right: float, height: float,
		color: Color, step := 5, glow := false) -> void:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for m in range(a, b + step, step):
		var t := _frame(mini(m, b), 0, height)
		var i := points.size()
		for x in [left, right]:
			points.append(t * Vector3(x, 0, 0))
			normals.append(t.basis.y)
		if i:
			indices.append_array([i-2, i, i-1, i-1, i, i+1])
		if m >= b:
			break
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_mesh(label, mesh, color, glow)

func _beam(a: Vector3, b: Vector3, width: float, color: Color) -> void:
	var axis := (b - a).normalized()
	var side := Vector3.RIGHT if absf(axis.y) > 0.99 else Vector3.UP
	var t := Transform3D(Basis.looking_at(axis, side), (a + b) / 2)
	_prop(t, Vector3(width, width, a.distance_to(b) + 0.03), color)

func _bay() -> void:
	var sea := PlaneMesh.new()
	sea.size = Vector2(4800, 4800)
	_mesh("Atlantic", sea, TEAL).position = Vector3(0, -0.32, -960)
	_strip("Lagoon", 0, 300, -65, 65, -0.035, Color("#09999e"))
	_prop(_frame(0, 0, -0.07).translated_local(Vector3(0, 0, 12)), Vector3(130, 0.07, 24), Color("#09999e"))
	for side in [-1, 1]:
		for m in range(0, 300, 25):
			var t := _frame(m, side * 4.6)
			_prop(t.translated_local(Vector3.UP * 0.38), Vector3(1, 1.1, 1), Color("#ff690c"), "Rock")
			_prop(t.translated_local(Vector3.UP * 0.52), Vector3(0.85, 0.18, 0.85), WHITE, "Post")
			_prop(t.translated_local(Vector3.UP * 1.05), Vector3(0.28, 0.32, 0.28), NAVY, "Post")
		for zone in F.CURRENTS:
			var assist := F.Rules.current_at(zone.x) > 0
			var x: float = side * 3.5
			var color := MINT if assist else GOLD
			_strip("Current", zone.x, zone.y, x - 0.11, x + 0.11, 0.01, color, 2, true)
			for m in range(zone.x + 3, zone.y, 6):
				for arm in [-1, 1]:
					_beam(_frame(m, x, 0.055).origin,
						_frame(m + (-1 if assist else 1), x + arm * 0.48, 0.055).origin, 0.095, color)
	var rng := RandomNumberGenerator.new()
	rng.seed = 421
	for i in 540:
		var x := rng.randf_range(-48, 48)
		if absf(x) > 5 or i % 3 == 0:
			_prop(_frame(rng.randf_range(1, 298), x, -0.015),
				Vector3(rng.randf_range(0.4, 3), 0.015, 0.12), Color("#91eeea"))
	for m in range(70, 2250, 95):
		for side in [-1, 1]:
			var t := Transform3D(Basis.IDENTITY, Vector3(side * rng.randf_range(340, 470), -9, -m))
			_prop(t, Vector3(270, rng.randf_range(40, 140), 260), Color("#528c93"), "Rock")
	for m in [205, 510, 940, 1300, 1700, 1990]:
		var t := _frame(m, -46)
		t.origin.y = 0
		_prop(t, Vector3(24, 6, 22), Color("#ad8965"), "Rock")
		_prop(t.translated_local(Vector3.UP * 10), Vector3(6, 16, 6), WHITE, "Rock")
		_prop(t.translated_local(Vector3.UP * 18), Vector3(5.6, 1, 5.6), RED, "Post")
		_prop(t.translated_local(Vector3.UP * 19.6), Vector3(3.2, 2.3, 3.2), NAVY, "Post")
		_prop(t.translated_local(Vector3.UP * 22), Vector3(5, 2.6, 5), RED, "Cone")

func _road() -> void:
	_strip("Beach", 300, 600, -30, 45, -0.06, SAND)
	_strip("Coast", 1000, 2030, -13, 52, -0.06, SAND)
	_strip("Highway", 300, 1400, -5, 5, 0, Color("#465565"), 2)
	for m in range(312, 1390, 10):
		_prop(_frame(m, 0, 0.012), Vector3(0.13, 0.02, 3.4), WHITE)
	for x in [-4.65, 4.65]:
		_strip("Edge", 300, 1400, x - 0.09, x + 0.09, 0.018, WHITE, 2)
		for m in range(320, 1380, 10):
			_prop(_frame(m, x, 0.42), Vector3(0.14, 0.84, 0.14), NAVY)
			_beam(_frame(m, x, 0.8).origin, _frame(m+10, x, 0.8).origin, 0.18, WHITE)
	for m in range(355, 1390, 17):
		if m > 580 and m < 1020:
			continue
		var h := 9 + 6 * sin(m * 0.1)
		_prop(_frame(m, 22, h / 2 - 1), Vector3(27, h, 28), Color("#d9bc91"), "Rock")
		_prop(_frame(m, 22, h - 1), Vector3(18, 1, 19), Color("#77a451"), "Post")

func _bridge() -> void:
	for side in [-1, 1]:
		var x: float = side * 5.3
		for m in range(600, 1000, 10):
			_beam(_frame(m, x, -0.4).origin, _frame(m+10, x, -0.4).origin, 0.9, RED)
			if m % 50 == 0:
				_prop(_frame(m, x, -5), Vector3(2, 10, 3), NAVY)
		var previous: Vector3
		for m in range(680, 921, 5):
			var foot := _frame(m, x, 0).origin
			var top := foot
			top.y = 3.2 + 34 * (1 - pow((m - 800) / 120.0, 2))
			if m > 680:
				_beam(previous, top, 1.55, RED)
			if m % 10 == 0:
				_beam(foot, top, 0.22, RED)
			if side == 1 and m % 30 == 0 and m > 680 and m < 920:
				_beam(top, top - Vector3.RIGHT * 10.6, 0.85, RED)
			previous = top

func _promenade() -> void:
	_strip("Paving", 1400, 2030, -6, 6, 0, Color("#dca578"), 2)
	for m in range(1410, 2030, 5):
		_prop(_frame(m, 0, 0.005), Vector3(12, 0.01, 0.18), SAND)
	for j in range(-4, 5):
		var end := _frame(2027, j * 4)
		_prop(end.translated_local(Vector3.UP * 0.6), Vector3(4, 1.2, 0.25), NAVY if j % 2 else RED)
		_prop(end.translated_local(Vector3.UP * 1.3), Vector3(4, 0.2, 0.25), WHITE)
	for side in [-1, 1]:
		var x: float = 5.7 * side
		_strip("Curb", 1400, 2030, x - 0.28, x + 0.28, 0.025, WHITE)
		for m in range(1426, 2025, 20):
			var tree := _frame(m, x * 1.26)
			var h := 6.4 + sin(m)
			_prop(tree.translated_local(Vector3.UP * h / 2), Vector3(0.51, h, 0.51), Color("#955738"), "Rock")
			for i in 7:
				var leaf := tree.translated_local(Vector3.UP * h).rotated_local(Vector3.UP, TAU * i / 7 + m)
				leaf = leaf.rotated_local(Vector3.RIGHT, 0.48 - (i % 3) * 0.19)
				_prop(leaf.translated_local(Vector3.FORWARD * 1.1), Vector3(0.84, 0.16, 2.3), Color("#209658"))
				leaf = leaf.translated_local(Vector3.FORWARD * 2.2).rotated_local(Vector3.RIGHT, -0.78)
				_prop(leaf.translated_local(Vector3.FORWARD * 0.85), Vector3(0.58, 0.11, 1.8), Color("#68bd48"))
		for m in range(1910, 2000, 8):
			_prop(_frame(m, x, 2.5), Vector3(0.08, 5, 0.08), NAVY)
			_prop(_frame(m, x + side * 0.54, 3.5), Vector3(1.08, 3, 0.08), RED if m % 16 == 6 else GOLD)
	for m in range(1426, 2025, 16):
		var h := 8 + 3 * cos(m)
		_prop(_frame(m, 19, h/2 - 0.1), Vector3(11, h, 14), WHITE if m % 3 else SAND)
		_prop(_frame(m, 19, h), Vector3(12, 0.5, 15), RED)
		for j in [2, 5]:
			_prop(_frame(m, 13.45, j), Vector3(0.2, 1.35, 10), TEAL)
	_prop(_frame(1900, 0, 0.02), Vector3(12, 0.02, 1), GOLD)

func _sign(t: Transform3D, caption: String, size: float) -> void:
	var node := Label3D.new()
	node.text = caption
	node.font_size = 96
	node.pixel_size = size / 96
	node.outline_size = 0
	node.transform = t
	path.add_child(node)

func _gate(m: int, title: String) -> void:
	var finish := m == F.FINISH
	var accent := GOLD if finish else MINT
	for side in [-1, 1]:
		var x: float = side * 4.8
		_prop(_frame(m, x, 2.6), Vector3(0.85, 5.2, 1.2), RED)
		for y in [0.55, 3.6, 3.95]:
			_prop(_frame(m, x, y), Vector3(0.9, 0.19, 1.25), WHITE)
		if finish:
			continue
		_prop(_frame(m+3, x + side, 0.49), Vector3(1, 0.98, 9), NAVY)
		_prop(_frame(m+3, x + side, 1), Vector3(1.1, 0.1, 9), accent)
		for i in 6:
			var rack := _frame(m + i * 1.4, x + side, 1.24)
			_prop(rack, Vector3(0.56, 0.4, 0.65), RED if i % 2 else GOLD, "Rock")
			_sign(rack.translated_local(Vector3(0, 0.5, 0)), str(i+1), 0.42)
	_prop(_frame(m, 0, 5.2), Vector3(10.5, 1.7, 1.2), NAVY)
	_prop(_frame(m, 0, 6.12), Vector3(10.5, 0.18, 1.2), accent)
	_sign(_frame(m, 0, 5.22).translated_local(Vector3.BACK * 0.62),
		title if finish else title + ("   /   BIKE" if m == F.T1 else "   /   RUN"), 1.34)
	if finish:
		for i in 16:
			for j in 3:
				_prop(_frame(m + (j-1)*0.55, (i-7.5)*0.55, 0.025),
					Vector3(0.55, 0.025, 0.55), WHITE if (i+j)%2 else NAVY)
	else:
		for i in 12:
			_prop(_frame(m + i - 3, 0, 0.015), Vector3(8.6, 0.024, 1), accent if i%2 else TEAL)

func _aid(m: float, lane: float) -> void:
	var x := signf(lane) * 6.5
	_prop(_frame(m, x, 0.5), Vector3(2, 1, 4), NAVY)
	for dz in [-1.8, 1.8]:
		_prop(_frame(m + dz, x, 1.5), Vector3(0.12, 3, 0.12), WHITE)
	_prop(_frame(m, x, 3), Vector3(3.8, 0.94, 4), TEAL)
	_sign(_frame(m-2.04, x, 3), "+  AID", 0.79)
	var bottle := m < F.T2
	var t := _frame(m, lane, 1.14)
	_prop(t, Vector3(0.85, 1.23, 0.8 if bottle else 0.28), TEAL, "Post" if bottle else "Box")
	_prop(t.translated_local(Vector3.UP * 0.71), Vector3(0.42 if bottle else 0.92, 0.22, 0.34), GOLD)
	for size in [Vector3(0.54, 0.15, 0.1), Vector3(0.15, 0.54, 0.1)]:
		_prop(t.translated_local(Vector3.BACK * (0.41 if bottle else 0.16)), size, WHITE)
	var pad := CylinderMesh.new()
	pad.top_radius = 0.75
	pad.bottom_radius = 0.75
	pad.height = 0.04
	pad.radial_segments = 12
	pad.rings = 0
	_mesh("Aid%d" % m, pad, MINT).transform = _frame(m, lane, 0.035)
