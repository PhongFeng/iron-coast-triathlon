extends RefCounted

const F = preload("res://scripts/course/course_features.gd")
const BUOY = preload("res://assets/models/swim_buoy.glb")
const PALM = preload("res://assets/models/palm_tree.glb")
const RACK = preload("res://assets/models/transition_rack.glb")
const BRIDGE = preload("res://assets/models/coastal_bridge_arch.glb")
const FINISH = preload("res://assets/models/finish_arch.glb")
const TENT = preload("res://assets/models/aid_station.glb")
const LIGHTHOUSE = preload("res://assets/models/coastal_lighthouse.glb")
const PALM_HERO = preload("res://assets/models/palm_tree_hero.glb")
const VILLA = preload("res://assets/models/coastal_villa.glb")
const WHITE := Color("#fff8e5")
const NAVY := Color("#12304b")
const RED := Color("#f44028")
const GOLD := Color("#ffb51c")
const MINT := Color("#53ffd0")
const SAND := Color("#d4ad73")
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
	_hero_landmarks()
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
		mat.roughness = 0.92
		mat.metallic_specular = 0.14
		mat.emission_enabled = glow
		mat.emission = color
		mat.emission_energy_multiplier = 0.55
		materials[key] = mat
	return materials[key]

func _vertex_material(rough := 0.92) -> StandardMaterial3D:
	var key := "vcol_" + str(rough)
	if not materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color.WHITE
		mat.vertex_color_use_as_albedo = true
		mat.roughness = rough
		mat.metallic_specular = 0.10
		materials[key] = mat
	return materials[key]

# Batch repeated props by shape and sector so frustum culling still works.
func _prop(t: Transform3D, size: Vector3, color: Color, shape := "Box") -> void:
	var key := shape + "_" + str(floori(-t.origin.z / 150))
	if not batches.has(key):
		batches[key] = []
	batches[key].append([t.scaled_local(size), color])

func _place(scene: PackedScene, t: Transform3D, label: String) -> void:
	var prop := scene.instantiate() as Node3D
	prop.name = label
	prop.transform = t
	path.add_child(prop, true)

# Repeated PBR assets authored at the origin, preserving imported surface materials.
func _batch_model(scene: PackedScene, transforms: Array[Transform3D], label: String) -> void:
	var model := scene.instantiate()
	var source := model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = source.mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i] * source.transform)
	model.free()
	var node := MultiMeshInstance3D.new()
	node.name = label
	node.multimesh = mm
	path.add_child(node)

func _flush() -> void:
	var paint := _vertex_material(0.92)
	var marking := PlaneMesh.new()
	marking.size = Vector2.ONE
	var shapes := {"Box": BoxMesh.new(), "Paint": marking}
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

# Continuous smooth-shaded coastal bluff ridge with stratified Mediterranean limestone & scrub vertex colors.
func _bluff(label: String, a: int, b: int, side: float, base_x: float,
		width: float, peak_h: float, step := 20) -> void:
	var stations := PackedFloat32Array()
	var m := float(a)
	while m < float(b):
		stations.append(m)
		m += float(step)
	stations.append(float(b))

	var rows := stations.size()
	var cols := 5
	var grid: Array[Array] = []
	var cols_rgb: Array[Array] = []
	var strata: Array[Color] = [
		Color("#e4c796"), # warm sand apron
		Color("#d6b482"), # sun-baked limestone lower wall
		Color("#c49669"), # terracotta ochre mid-cliff strata
		Color("#7d9b54"), # olive-sage coastal macchia crest
		Color("#5a7c45"), # deep Mediterranean hillside backslope
	]
	for r in rows:
		var sm: float = stations[r]
		var end_taper := clampf(minf(sm - float(a), float(b) - sm) / 48.0, 0.0, 1.0)
		end_taper = end_taper * end_taper * (3.0 - 2.0 * end_taper)
		var ridge := peak_h * (0.68 + 0.32 * sin(sm * 0.043) + 0.16 * cos(sm * 0.107)) * end_taper
		var jitter_x := 2.4 * sin(sm * 0.071 + side)
		var row_pts: Array[Vector3] = []
		var row_col: Array[Color] = []
		var prof_x: PackedFloat32Array = PackedFloat32Array([0.0, 0.18, 0.44, 0.72, 1.0])
		var prof_y: PackedFloat32Array = PackedFloat32Array([-0.35, 0.44, 0.88, 1.0, 0.22])
		for c in cols:
			var lat: float = side * (base_x + jitter_x + prof_x[c] * width)
			var elev: float = -0.35 if c == 0 else maxf(-0.2, ridge * prof_y[c] + 0.8 * sin(sm * 0.13 + c * 1.4) * end_taper)
			row_pts.append(_frame(sm, lat, elev).origin)
			var shade := 0.94 + 0.06 * sin(sm * 0.09 + c)
			row_col.append(strata[c] * Color(shade, shade, shade, 1.0))
		grid.append(row_pts)
		cols_rgb.append(row_col)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in rows - 1:
		for c in cols - 1:
			var p00: Vector3 = grid[r][c]
			var p10: Vector3 = grid[r + 1][c]
			var p01: Vector3 = grid[r][c + 1]
			var p11: Vector3 = grid[r + 1][c + 1]
			var c00: Color = cols_rgb[r][c]
			var c10: Color = cols_rgb[r + 1][c]
			var c01: Color = cols_rgb[r][c + 1]
			var c11: Color = cols_rgb[r + 1][c + 1]
			if side > 0.0:
				st.set_color(c00); st.add_vertex(p00)
				st.set_color(c01); st.add_vertex(p01)
				st.set_color(c10); st.add_vertex(p10)
				st.set_color(c10); st.add_vertex(p10)
				st.set_color(c01); st.add_vertex(p01)
				st.set_color(c11); st.add_vertex(p11)
			else:
				st.set_color(c00); st.add_vertex(p00)
				st.set_color(c10); st.add_vertex(p10)
				st.set_color(c01); st.add_vertex(p01)
				st.set_color(c10); st.add_vertex(p10)
				st.set_color(c11); st.add_vertex(p11)
				st.set_color(c01); st.add_vertex(p01)
	st.generate_normals()
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = st.commit()
	node.material_override = _vertex_material(0.94)
	path.add_child(node, true)

# Sculpted limestone island outcrop for coastal lighthouses (smooth normals, low tris).
func _outcrop(label: String, center: Transform3D, rx: float, rz: float, h: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 3
	var segs := 14
	var ring_pts: Array[Array] = []
	var ring_cols: Array[Color] = [Color("#a98c68"), Color("#c8ad83"), Color("#899d5d")]
	for ri in rings:
		var t_r := float(ri) / float(rings - 1)
		var rad := lerpf(1.0, 0.56, t_r)
		var elev := lerpf(-0.9, h, t_r)
		var pts: Array[Vector3] = []
		for si in segs:
			var ang := TAU * float(si) / float(segs)
			var lump := 1.0 + 0.14 * sin(ang * 3.0 + ri) + 0.08 * cos(ang * 5.0)
			pts.append(center * Vector3(cos(ang) * rx * rad * lump, elev, sin(ang) * rz * rad * lump))
		ring_pts.append(pts)
	var top_center := center * Vector3(0, h + 0.18, 0)
	for ri in rings - 1:
		for si in segs:
			var nxt := (si + 1) % segs
			var a: Vector3 = ring_pts[ri][si]
			var b: Vector3 = ring_pts[ri][nxt]
			var c: Vector3 = ring_pts[ri + 1][si]
			var d: Vector3 = ring_pts[ri + 1][nxt]
			st.set_color(ring_cols[ri]); st.add_vertex(a)
			st.set_color(ring_cols[ri + 1]); st.add_vertex(c)
			st.set_color(ring_cols[ri]); st.add_vertex(b)
			st.set_color(ring_cols[ri]); st.add_vertex(b)
			st.set_color(ring_cols[ri + 1]); st.add_vertex(c)
			st.set_color(ring_cols[ri + 1]); st.add_vertex(d)
	for si in segs:
		var nxt := (si + 1) % segs
		st.set_color(ring_cols[2]); st.add_vertex(top_center)
		st.set_color(ring_cols[2]); st.add_vertex(ring_pts[rings - 1][nxt])
		st.set_color(ring_cols[2]); st.add_vertex(ring_pts[rings - 1][si])
	st.generate_normals()
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = st.commit()
	node.material_override = _vertex_material(0.95)
	path.add_child(node, true)

func _beam(a: Vector3, b: Vector3, width: float, color: Color) -> void:
	var axis := (b - a).normalized()
	var side := Vector3.RIGHT if absf(axis.y) > 0.99 else Vector3.UP
	var t := Transform3D(Basis.looking_at(axis, side), (a + b) / 2)
	_prop(t, Vector3(width, width, a.distance_to(b) + 0.03), color)

func _bay() -> void:
	# Concentrate vertices in the swim lanes and extend behind the starting grid.
	var grid := PlaneMesh.new()
	grid.size = Vector2(130, F.T1 + 24)
	grid.subdivide_width = 11
	grid.subdivide_depth = 110
	var arrays := grid.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in points.size():
		var m := (F.T1 - 24) * 0.5 - points[i].z
		var x := points[i].x / 65.0
		x = x * (9.0 + 56.0 * pow(x, 4.0))
		points[i] = _frame(m, x, -0.035) * (Vector3.BACK * maxf(-m, 0))
	arrays[Mesh.ARRAY_VERTEX] = points
	var lagoon := ArrayMesh.new()
	lagoon.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	path.get_node("Lagoon").mesh = lagoon
	for start in [0, 150]:
		var buoys: Array[Transform3D] = []
		for m in range(start, start + 150, 25):
			for side in [-1, 1]:
				buoys.append(_frame(m, side * 4.6, -0.09))
		_batch_model(BUOY, buoys, "Buoys%d" % start)
	for side in [-1, 1]:
		for zone in F.CURRENTS:
			var assist := F.Rules.current_at(zone.x) > 0
			var x: float = side * 3.5
			var color := MINT if assist else GOLD
			_strip("Current", zone.x, zone.y, x - 0.11, x + 0.11, 0.01, color, 2, true)
			for m in range(zone.x + 3, zone.y, 6):
				for arm in [-1, 1]:
					_beam(_frame(m, x, 0.055).origin,
						_frame(m + (-1 if assist else 1), x + arm * 0.48, 0.055).origin, 0.095, color)
	# Distant sunlit coastal headland silhouettes framing the horizon
	var rng := RandomNumberGenerator.new()
	rng.seed = 421
	for m in range(120, 2200, 180):
		for side in [-1, 1]:
			var t := Transform3D(Basis.IDENTITY, Vector3(side * rng.randf_range(350, 470), -9, -m))
			_prop(t, Vector3(280, rng.randf_range(44, 128), 260), Color("#63949c"), "Rock")

func _road() -> void:
	_strip("Beach", 300, 600, -30, 45, -0.06, SAND)
	_strip("Coast", 1000, 2030, -13, 52, -0.06, SAND)
	_strip("Highway", 300, 1400, -5, 5, 0, Color("#465565"), 2)
	for m in range(312, 1390, 10):
		_prop(_frame(m, 0, 0.022), Vector3(0.13, 1, 3.4), WHITE, "Paint")
	for x in [-4.65, 4.65]:
		_strip("Edge", 300, 1400, x - 0.09, x + 0.09, 0.018, WHITE, 2)
		for m in range(320, 1380, 10):
			_prop(_frame(m, x, 0.42), Vector3(0.14, 0.84, 0.14), NAVY)
			_beam(_frame(m, x, 0.8).origin, _frame(m+10, x, 0.8).origin, 0.18, WHITE)
	# Continuous sculpted Mediterranean coastal limestone bluffs (replaces blocky stepped boxes)
	_bluff("BluffBayHeadland", 40, 285, 1.0, 28.0, 32.0, 13.5, 25)
	_bluff("BluffRoadSouth", 315, 585, 1.0, 13.5, 36.0, 15.5, 20)
	_bluff("BluffRoadNorth", 1020, 1390, 1.0, 13.5, 36.0, 16.0, 20)
	_bluff("BluffPromenade", 1410, 2025, 1.0, 29.0, 38.0, 14.5, 25)

func _bridge() -> void:
	for side in [-1, 1]:
		var x: float = side * 5.3
		for m in range(600, 1000, 10):
			_beam(_frame(m, x, -0.4).origin, _frame(m+10, x, -0.4).origin, 0.9, RED)
			if m % 50 == 0:
				_prop(_frame(m, x, -5), Vector3(2, 10, 3), NAVY)
		_prop(_frame(800, side * 5.65, -0.5), Vector3(2.8, 1, 6), NAVY)
	_place(BRIDGE, _frame(800, 0, -0.08), "BridgeArch")

func _promenade() -> void:
	_strip("Paving", 1400, 2030, -6, 6, 0, Color("#b97e52"), 2)
	for m in range(1410, 2030, 5):
		_prop(_frame(m, 0, 0.01), Vector3(12, 1, 0.18), SAND, "Paint")
	for j in range(-4, 5):
		var end := _frame(2027, j * 4)
		_prop(end.translated_local(Vector3.UP * 0.6), Vector3(4, 1.2, 0.25), NAVY if j % 2 else RED)
		_prop(end.translated_local(Vector3.UP * 1.3), Vector3(4, 0.2, 0.25), WHITE)
	for side in [-1, 1]:
		var x: float = 5.7 * side
		_strip("Curb", 1400, 2030, x - 0.28, x + 0.28, 0.025, WHITE)
		var palms: Array[Transform3D] = []
		for m in range(1480 if side < 0 else 1550, 2005, 220):
			var tree := _frame(m, side * 7.8, -0.07)
			tree = tree.rotated_local(Vector3.UP, m * 0.37)
			palms.append(tree.scaled_local(Vector3.ONE * (1.06 + 0.13 * sin(m))))
		_batch_model(PALM, palms, "PalmsLeft" if side < 0 else "PalmsRight")
		for m in range(1910, 2000, 8):
			_prop(_frame(m, x, 2.5), Vector3(0.08, 5, 0.08), NAVY)
			_prop(_frame(m, x + side * 0.54, 3.5), Vector3(1.08, 3, 0.08), RED if m % 16 == 6 else GOLD)
	_prop(_frame(1900, 0, 0.02), Vector3(12, 0.02, 1), GOLD)

func _hero_landmarks() -> void:
	# 1. AI-sculpted Mediterranean red-and-white striped coastal lighthouses on bay outcrops
	var lighthouses: Array[Transform3D] = []
	for spec: Array in [[215.0, -26.0, 2.1, 0.45]]:
		var base_t: Transform3D = _frame(float(spec[0]), float(spec[1]), 0.0)
		base_t.origin.y = 0.0
		_outcrop("LighthouseRock%d" % int(spec[0]), base_t, 10.5, 9.5, float(spec[2]))
		var lh_t: Transform3D = base_t.translated_local(Vector3(0, float(spec[2]), 0)).rotated_local(Vector3.UP, float(spec[3]))
		lighthouses.append(lh_t)
	_batch_model(LIGHTHOUSE, lighthouses, "CoastalLighthouses")

	# 2. Lush AI-sculpted hero coastal palms anchoring T1 beach, T2 entry, mid-promenade & finish
	var hero_palms: Array[Transform3D] = []
	var palm_specs := [
		[314.0, -8.6, 0.4, 1.10],
		[1978.0, -8.4, -0.5, 1.15],
	]
	for sp: Array in palm_specs:
		var pt: Transform3D = _frame(float(sp[0]), float(sp[1]), -0.06).rotated_local(Vector3.UP, float(sp[2])).scaled_local(Vector3.ONE * float(sp[3]))
		hero_palms.append(pt)
	_batch_model(PALM_HERO, hero_palms, "HeroPalms")

	# 3. Sunlit Mediterranean limestone & terracotta coastal villas replacing primitive boxes
	var villas: Array[Transform3D] = []
	var villa_specs := [
		[1485.0, 18.2, -0.05, -PI * 0.50, 1.08],
		[1835.0, 18.8, -0.05, -PI * 0.48, 1.12],
	]
	for vs: Array in villa_specs:
		var vt: Transform3D = _frame(float(vs[0]), float(vs[1]), float(vs[2])).rotated_local(Vector3.UP, float(vs[3])).scaled_local(Vector3.ONE * float(vs[4]))
		villas.append(vt)
	_batch_model(VILLA, villas, "CoastalVillas")

func _sign(t: Transform3D, caption: String, size: float) -> void:
	var node := Label3D.new()
	node.text = caption
	node.font_size = 96
	node.pixel_size = size / 96
	node.outline_size = 0
	node.transform = t
	path.add_child(node)

func _gate(m: int, title: String) -> void:
	if m == F.FINISH:
		_place(FINISH, _frame(m), "FinishArch")
		for i in 16:
			for j in 3:
				_prop(_frame(m + (j-1)*0.55, (i-7.5)*0.55, 0.025),
					Vector3(0.55, 1, 0.55), WHITE if (i+j)%2 else NAVY, "Paint")
		return
	for side in [-1, 1]:
		var x: float = side * 4.8
		_prop(_frame(m, x, 2.6), Vector3(0.85, 5.2, 1.2), RED)
		for y in [0.55, 3.6, 3.95]:
			_prop(_frame(m, x, y), Vector3(0.9, 0.19, 1.25), WHITE)
		var rack := _frame(m, side * 6.1, -0.06).rotated_local(Vector3.UP, PI / 2)
		_place(RACK, rack, "%sRack%d" % [title, side])
		# Continue past the gate posts so the row is visible during the QTE.
		var row := _frame(m + 4.2, side * 6.1, -0.06).rotated_local(Vector3.UP, PI / 2)
		_place(RACK, row, "%sRow%d" % [title, side])
	_prop(_frame(m, 0, 5.2), Vector3(10.5, 1.7, 1.2), NAVY)
	_prop(_frame(m, 0, 6.12), Vector3(10.5, 0.18, 1.2), MINT)
	_sign(_frame(m, 0, 5.22).translated_local(Vector3.BACK * 0.62),
		title + ("   /   BIKE" if m == F.T1 else "   /   RUN"), 1.34)
	for i in 12:
		_prop(_frame(m + i - 3, 0, 0.015), Vector3(8.6, 0.024, 1), MINT if i%2 else TEAL)

func _aid(m: float, lane: float) -> void:
	_place(TENT, _frame(m, signf(lane) * 7.6, -0.06), "Tent%d" % m)
	var bottle := m < F.T2
	# Keep in-lane pickup marker compact and low (<0.95m) so follow-camera sightline stays unobstructed at 1813m.
	var t := _frame(m, lane, 0.48)
	_prop(t, Vector3(0.46, 0.64, 0.44 if bottle else 0.22), TEAL, "Post" if bottle else "Box")
	_prop(t.translated_local(Vector3.UP * 0.38), Vector3(0.26 if bottle else 0.52, 0.14, 0.24), GOLD)
	for size in [Vector3(0.32, 0.10, 0.08), Vector3(0.10, 0.32, 0.08)]:
		_prop(t.translated_local(Vector3.BACK * (0.24 if bottle else 0.13)), size, WHITE)
	var pad := CylinderMesh.new()
	pad.top_radius = 0.75
	pad.bottom_radius = 0.75
	pad.height = 0.04
	pad.radial_segments = 12
	pad.rings = 0
	_mesh("Aid%d" % m, pad, MINT).transform = _frame(m, lane, 0.035)
