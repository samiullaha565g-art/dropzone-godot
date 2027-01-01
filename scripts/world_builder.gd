class_name WorldBuilder
extends RefCounted

const WORLD_HALF := 54.0
static var minimap_rects: Array[Dictionary] = []
static var _model_cache: Dictionary = {}

static func _load_cc0_pbr(name: String, uv_scale: Vector3, tint: Color = Color(1, 1, 1), metal: float = 0.0, rough_mult: float = 1.0, norm_scale: float = 1.05) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	var base := "res://assets/pbr/%s" % name
	if ResourceLoader.exists(base + "/albedo.jpg"):
		m.albedo_texture = load(base + "/albedo.jpg")
	if ResourceLoader.exists(base + "/normal.jpg"):
		m.normal_enabled = true
		m.normal_texture = load(base + "/normal.jpg")
		m.normal_scale = norm_scale
	if ResourceLoader.exists(base + "/rough.jpg"):
		m.roughness_texture = load(base + "/rough.jpg")
		m.roughness = rough_mult
	else:
		m.roughness = 0.85 * rough_mult
	if ResourceLoader.exists(base + "/ao.jpg"):
		m.ao_enabled = true
		m.ao_texture = load(base + "/ao.jpg")
		m.ao_light_affect = 0.55
	m.metallic = metal
	m.uv1_scale = uv_scale
	return m

static func _get_cc0_model(mod_id: String, custom_path: String = "") -> PackedScene:
	var path := custom_path if custom_path != "" else "res://assets/models/cc0/%s/%s.gltf" % [mod_id, mod_id]
	if not _model_cache.has(path) and ResourceLoader.exists(path):
		_model_cache[path] = load(path)
	return _model_cache.get(path)

static func _place_model(root: Node3D, mod_id: String, pos: Vector3, rot_y: float = 0.0, sc: float = 1.0, custom_path: String = "", collide_box: Vector3 = Vector3.ZERO, mat_tag: String = "wood", map_col: Color = Color(0, 0, 0, 0)) -> Node3D:
	var scn := _get_cc0_model(mod_id, custom_path)
	if scn == null:
		return null
	var inst := scn.instantiate() as Node3D
	inst.position = pos
	inst.rotation.y = rot_y
	inst.scale = Vector3.ONE * sc
	root.add_child(inst)
	if collide_box != Vector3.ZERO:
		var sb := StaticBody3D.new()
		sb.position = pos + Vector3(0, collide_box.y * 0.5, 0)
		sb.rotation.y = rot_y
		sb.set_meta("mat", mat_tag)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = collide_box
		cs.shape = bs
		sb.add_child(cs)
		root.add_child(sb)
	if map_col.a > 0.01:
		var w := maxf(0.8, collide_box.x) if collide_box != Vector3.ZERO else 1.8 * sc
		var h := maxf(0.8, collide_box.z) if collide_box != Vector3.ZERO else 1.8 * sc
		minimap_rects.append({"x": pos.x - w * 0.5, "z": pos.z - h * 0.5, "w": w, "h": h, "c": map_col})
	return inst

static func _add_box(root: Node3D, mat: Material, cx: float, y0: float, cz: float, sx: float, sy: float, sz: float, collide: bool = true, mat_tag: String = "concrete", map_col: Color = Color(0, 0, 0, 0)) -> Node3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(sx, sy, sz)
	mi.mesh = bm
	mi.material_override = mat
	mi.position = Vector3(cx, y0 + sy * 0.5, cz)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)
	if collide:
		var sb := StaticBody3D.new()
		sb.position = mi.position
		sb.set_meta("mat", mat_tag)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(sx, sy, sz)
		cs.shape = bs
		sb.add_child(cs)
		root.add_child(sb)
	if map_col.a > 0.01:
		minimap_rects.append({"x": cx - sx * 0.5, "z": cz - sz * 0.5, "w": sx, "h": sz, "c": map_col})
	return mi

static func _add_ramp(root: Node3D, mat: Material, x0: float, z0: float, x1: float, z1: float, y0: float, y1: float) -> void:
	var dz := z1 - z0
	var dy := y1 - y0
	var length := sqrt(dz * dz + dy * dy)
	var width := absf(x1 - x0)
	var ang := atan2(dy, -dz)
	var sb := StaticBody3D.new()
	sb.position = Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5 - 0.1, (z0 + z1) * 0.5)
	sb.rotation.x = ang
	sb.set_meta("mat", "concrete")
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(width, 0.24, length)
	mi.mesh = bm
	mi.material_override = mat
	sb.add_child(mi)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = bm.size
	cs.shape = bs
	sb.add_child(cs)
	root.add_child(sb)
	minimap_rects.append({"x": minf(x0, x1), "z": minf(z0, z1), "w": width, "h": absf(dz), "c": Color(0.55, 0.51, 0.44)})

static func _terrain_height(x: float, z: float) -> float:
	# Keep entire 108x108m tactical compound flat so buildings, roads, and props sit perfectly flush
	var d := maxf(absf(x), absf(z))
	if d <= WORLD_HALF + 2.0:
		return 0.0
	var t := clampf((d - (WORLD_HALF + 2.0)) / 42.0, 0.0, 1.0)
	var sm := t * t * (3.0 - 2.0 * t)
	var ridge := sin(x * 0.045) * cos(z * 0.038) * 14.0 + sin((x + z) * 0.025) * 9.0 + 11.5
	return maxf(0.0, ridge * sm)

static func _build_sculpted_terrain(parent: Node3D, grass_mat: Material) -> void:
	# Flat compound floor collider + mesh
	var g_sb := StaticBody3D.new(); g_sb.set_meta("mat", "grass")
	var g_cs := CollisionShape3D.new(); var g_bs := BoxShape3D.new(); g_bs.size = Vector3(WORLD_HALF * 2.0 + 8.0, 1.0, WORLD_HALF * 2.0 + 8.0)
	g_cs.shape = g_bs; g_cs.position.y = -0.5; g_sb.add_child(g_cs)
	parent.add_child(g_sb)

	# Displaced surrounding landscape mesh (real rolling hills & valleys!)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const GRID := 56
	const EXT := 148.0
	var step := (EXT * 2.0) / float(GRID)
	for gz in range(GRID):
		for gx in range(GRID):
			var x0 := -EXT + float(gx) * step
			var z0 := -EXT + float(gz) * step
			var x1 := x0 + step
			var z1 := z0 + step
			var p00 := Vector3(x0, _terrain_height(x0, z0), z0)
			var p10 := Vector3(x1, _terrain_height(x1, z0), z0)
			var p01 := Vector3(x0, _terrain_height(x0, z1), z1)
			var p11 := Vector3(x1, _terrain_height(x1, z1), z1)
			var uv00 := Vector2(x0, z0) * 0.16
			var uv10 := Vector2(x1, z0) * 0.16
			var uv01 := Vector2(x0, z1) * 0.16
			var uv11 := Vector2(x1, z1) * 0.16
			st.set_uv(uv00); st.add_vertex(p00)
			st.set_uv(uv10); st.add_vertex(p10)
			st.set_uv(uv11); st.add_vertex(p11)
			st.set_uv(uv00); st.add_vertex(p00)
			st.set_uv(uv11); st.add_vertex(p11)
			st.set_uv(uv01); st.add_vertex(p01)
	st.generate_normals()
	var tmesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = tmesh
	mi.material_override = grass_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

static func _add_real_tree(root: Node3D, x: float, z: float, s: float, rot_y: float) -> void:
	# Use real photoscanned Poly Haven CC0 simplified fir_sapling_mobile.glb!
	var node := _place_model(root, "fir_sapling", Vector3(x, 0.0, z), rot_y, s * 2.4, "res://assets/models/cc0/fir_sapling_mobile.glb")
	if node != null:
		var sb := StaticBody3D.new()
		sb.position = Vector3(x, 1.5 * s, z)
		sb.set_meta("mat", "wood")
		var cs := CollisionShape3D.new()
		var cy := CylinderShape3D.new()
		cy.radius = 0.28 * s
		cy.height = 3.0 * s
		cs.shape = cy
		sb.add_child(cs)
		root.add_child(sb)
		minimap_rects.append({"x": x - 1.6 * s, "z": z - 1.6 * s, "w": 3.2 * s, "h": 3.2 * s, "c": Color(0.14, 0.28, 0.11, 0.9)})

static func _add_suv(root: Node3D, body_mat: Material, win_mat: Material, tire_mat: Material, cx: float, cz: float) -> void:
	_add_box(root, body_mat, cx, 0.34, cz, 2.05, 0.78, 4.4, true, "metal", Color(0.29, 0.35, 0.24))
	_add_box(root, body_mat, cx, 1.12, cz - 0.35, 1.88, 0.68, 2.55, true, "metal")
	_add_box(root, win_mat, cx, 1.18, cz + 0.92, 1.72, 0.52, 0.08, false)
	_add_box(root, win_mat, cx, 1.18, cz - 1.64, 1.66, 0.46, 0.08, false)
	_add_box(root, win_mat, cx - 0.95, 1.18, cz - 0.35, 0.08, 0.44, 2.1, false)
	_add_box(root, win_mat, cx + 0.95, 1.18, cz - 0.35, 0.08, 0.44, 2.1, false)
	for wp in [Vector2(-0.95, 1.35), Vector2(0.95, 1.35), Vector2(-0.95, -1.35), Vector2(0.95, -1.35)]:
		var w := MeshInstance3D.new()
		var c := CylinderMesh.new(); c.top_radius = 0.36; c.bottom_radius = 0.36; c.height = 0.28; c.radial_segments = 16
		w.mesh = c; w.material_override = tire_mat; w.rotation.z = PI * 0.5; w.position = Vector3(cx + wp.x, 0.36, cz + wp.y)
		root.add_child(w)

static func _extract_first_mesh(scn: PackedScene) -> Array:
	if scn == null: return [null, null]
	var inst := scn.instantiate()
	var stack: Array[Node] = [inst]
	var found_mesh: Mesh = null
	var found_mat: Material = null
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and n.mesh != null:
			found_mesh = n.mesh
			found_mat = n.get_active_material(0)
			break
		for c in n.get_children():
			stack.append(c)
	inst.free()
	return [found_mesh, found_mat]

static func build(parent: Node3D) -> MultiMeshInstance3D:
	minimap_rects.clear()
	# Real 1K Poly Haven CC0 PBR texture sets (Albedo + Normal + Roughness + AO!)
	var mats := {
		"grass": _load_cc0_pbr("grass", Vector3(1, 1, 1), Color(0.92, 0.96, 0.88), 0.0, 0.98, 1.15),
		"dirt": _load_cc0_pbr("dirt", Vector3(5, 5, 1), Color(0.95, 0.90, 0.82), 0.0, 0.96, 1.25),
		"gravel": _load_cc0_pbr("gravel", Vector3(6, 6, 1), Color(0.92, 0.90, 0.86), 0.0, 0.95, 1.3),
		"asphalt_v": _load_cc0_pbr("asphalt", Vector3(2.2, 22, 1), Color(0.78, 0.80, 0.82), 0.0, 0.88, 1.2),
		"asphalt_h": _load_cc0_pbr("asphalt", Vector3(22, 2.2, 1), Color(0.78, 0.80, 0.82), 0.0, 0.88, 1.2),
		"concrete": _load_cc0_pbr("concrete", Vector3(2, 1.4, 1), Color(0.94, 0.93, 0.90), 0.0, 0.92, 1.2),
		"plaster": _load_cc0_pbr("plaster", Vector3(3, 1.2, 1), Color(0.95, 0.89, 0.78), 0.0, 0.92, 1.15),
		"metal": _load_cc0_pbr("metal", Vector3(3, 1, 1), Color(0.84, 0.87, 0.90), 0.58, 0.65, 1.35),
		"container_r": _load_cc0_pbr("metal", Vector3(1.4, 1, 1), Color(0.68, 0.22, 0.18), 0.45, 0.72, 1.4),
		"container_b": _load_cc0_pbr("metal", Vector3(1.4, 1, 1), Color(0.20, 0.36, 0.52), 0.45, 0.72, 1.4),
		"container_g": _load_cc0_pbr("metal", Vector3(1.4, 1, 1), Color(0.32, 0.40, 0.26), 0.38, 0.76, 1.4),
		"wood": _load_cc0_pbr("wood", Vector3(1, 1, 1), Color(0.92, 0.84, 0.72), 0.0, 0.88, 1.25),
		"sandbag": _load_cc0_pbr("sandbag", Vector3(3, 1.5, 1), Color(0.88, 0.80, 0.64), 0.0, 0.98, 1.4),
		"roof_tile": _load_cc0_pbr("roof_tile", Vector3(4, 3, 1), Color(0.95, 0.82, 0.76), 0.0, 0.86, 1.3),
		"bark": _load_cc0_pbr("bark", Vector3(1, 2.5, 1), Color(0.92, 0.88, 0.82), 0.0, 0.96, 1.35),
	}
	var win_mat := StandardMaterial3D.new(); win_mat.albedo_color = Color(0.08, 0.14, 0.20); win_mat.metallic = 0.85; win_mat.roughness = 0.12
	var tire_mat := StandardMaterial3D.new(); tire_mat.albedo_color = Color(0.09, 0.10, 0.11); tire_mat.roughness = 0.92
	var paint_mat := StandardMaterial3D.new(); paint_mat.albedo_color = Color(0.88, 0.82, 0.62); paint_mat.roughness = 0.84

	# Sculpted real landscape surrounding the flat compound!
	_build_sculpted_terrain(parent, mats["grass"])

	# Dirt yards, gravel range & asphalt crossroads
	for info in [
		[Vector2(30, 29), Vector3(-21, 0.015, -20.5), mats["dirt"]],
		[Vector2(26, 36), Vector3(-23, 0.015, 26), mats["gravel"]],
		[Vector2(9.2, 108), Vector3(0, 0.025, 0), mats["asphalt_v"]],
		[Vector2(108, 9.2), Vector3(0, 0.025, 0), mats["asphalt_h"]],
	]:
		var mi := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = info[0]
		mi.mesh = pm; mi.material_override = info[2]; mi.position = info[1]; parent.add_child(mi)

	for i in range(-48, 49, 6):
		if abs(i) < 6: continue
		for d in [0, 1]:
			var ln := MeshInstance3D.new(); var pm := PlaneMesh.new()
			pm.size = Vector2(0.24, 3.0) if d == 0 else Vector2(3.0, 0.24)
			ln.mesh = pm; ln.material_override = paint_mat
			ln.position = Vector3(0, 0.036, i) if d == 0 else Vector3(i, 0.036, 0)
			parent.add_child(ln)

	# NW Metal Warehouse
	_add_box(parent, mats["metal"], -21, 0, -31, 20.6, 5.4, 0.55, true, "metal", Color(0.42, 0.46, 0.49))
	_add_box(parent, mats["metal"], -31, 0, -24, 0.55, 5.4, 14, true, "metal", Color(0.42, 0.46, 0.49))
	_add_box(parent, mats["metal"], -11, 0, -28, 0.55, 5.4, 6.2, true, "metal", Color(0.42, 0.46, 0.49))
	_add_box(parent, mats["metal"], -11, 0, -19.2, 0.55, 5.4, 4.4, true, "metal", Color(0.42, 0.46, 0.49))
	_add_box(parent, mats["metal"], -11, 3.0, -23.1, 0.55, 2.4, 3.8, true, "metal")
	_add_box(parent, mats["metal"], -27.5, 0, -17, 7.2, 5.4, 0.55, true, "metal", Color(0.42, 0.46, 0.49))
	_add_box(parent, mats["metal"], -14.5, 0, -17, 7.2, 5.4, 0.55, true, "metal", Color(0.42, 0.46, 0.49))
	_add_box(parent, mats["metal"], -21, 3.5, -17, 6.2, 1.9, 0.55, true, "metal")
	_add_box(parent, mats["metal"], -21, 5.4, -24, 21.8, 0.45, 15.2, true, "metal")
	_add_box(parent, mats["sandbag"], -21, 0, -23.5, 3.2, 1.12, 1.0, true, "sandbag")

	# NE Two-story Stucco House
	_add_box(parent, mats["plaster"], 19, 0, -27, 16.4, 3.4, 0.55, true, "concrete", Color(0.77, 0.70, 0.58))
	_add_box(parent, mats["plaster"], 11, 0, -23.6, 0.55, 3.4, 6.8, true, "concrete", Color(0.77, 0.70, 0.58))
	_add_box(parent, mats["plaster"], 11, 0, -14.8, 0.55, 3.4, 3.6, true, "concrete", Color(0.77, 0.70, 0.58))
	_add_box(parent, mats["plaster"], 11, 2.6, -18.4, 0.55, 0.8, 3.8, true, "concrete")
	_add_box(parent, mats["plaster"], 27, 0, -20, 0.55, 3.4, 14, true, "concrete", Color(0.77, 0.70, 0.58))
	_add_box(parent, mats["plaster"], 14, 0, -13, 6.0, 3.4, 0.55, true, "concrete", Color(0.77, 0.70, 0.58))
	_add_box(parent, mats["plaster"], 20.6, 0, -13, 2.8, 1.0, 0.55, true, "concrete")
	_add_box(parent, mats["plaster"], 20.6, 2.5, -13, 2.8, 0.9, 0.55, true, "concrete")
	_add_box(parent, mats["plaster"], 24.5, 0, -13, 5.2, 3.4, 0.55, true, "concrete", Color(0.77, 0.70, 0.58))
	_add_box(parent, win_mat, 14.5, 1.1, -12.7, 1.5, 1.3, 0.08, false)
	_add_box(parent, win_mat, 24.5, 1.1, -12.7, 1.5, 1.3, 0.08, false)
	_add_box(parent, mats["concrete"], 18, 3.15, -20, 14, 0.35, 14.4, true, "concrete")
	_add_box(parent, mats["plaster"], 18, 3.5, -13, 14, 0.95, 0.42, true, "concrete")
	_add_box(parent, mats["plaster"], 11, 3.5, -20, 0.42, 0.95, 14.4, true, "concrete")
	_add_box(parent, mats["plaster"], 19, 3.5, -27, 16, 3.0, 0.55, true, "concrete")
	_add_box(parent, mats["wood"], 11.2, 3.5, -13.2, 0.52, 3.0, 0.52, true, "wood")
	_add_box(parent, mats["wood"], 26.8, 3.5, -13.2, 0.52, 3.0, 0.52, true, "wood")
	_add_box(parent, mats["roof_tile"], 19, 6.45, -20, 16.8, 0.48, 14.8, true, "concrete")
	_add_ramp(parent, mats["concrete"], 27.2, -10, 30, -20.5, 0, 3.5)
	_add_box(parent, mats["concrete"], 28.6, 3.15, -23, 3.0, 0.35, 5.2, true, "concrete")
	_add_box(parent, mats["concrete"], 27, 3.15, -23, 0.8, 0.35, 5.2, true, "concrete")

	# Stacked Shipping Containers + SUV + Real CC0 Props!
	_add_box(parent, mats["container_r"], -10.5, 0, -9.5, 2.6, 2.5, 6.0, true, "metal", Color(0.56, 0.17, 0.13))
	_add_box(parent, mats["container_b"], -15.5, 0, -9.5, 2.6, 2.5, 5.4, true, "metal", Color(0.16, 0.29, 0.42))
	_add_box(parent, mats["container_g"], -10.5, 2.5, -9.5, 2.6, 2.4, 5.6, true, "metal")
	_add_box(parent, mats["container_b"], 10.5, 0, -8.5, 5.8, 2.4, 2.5, true, "metal", Color(0.16, 0.29, 0.42))
	_add_box(parent, mats["container_r"], 9.2, 0, 10.5, 2.5, 2.4, 6.2, true, "metal", Color(0.56, 0.17, 0.13))
	_add_box(parent, mats["container_g"], 13.8, 0, 12, 2.4, 2.3, 5.6, true, "metal", Color(0.27, 0.34, 0.21))
	_add_suv(parent, mats["container_g"], win_mat, tire_mat, -2.3, -15.5)

	# Real photoscanned CC0 Military Crates, Concrete Road Barriers, Barrels & Boulders!
	_place_model(parent, "old_military_crate", Vector3(-3.4, 0, 2.8), 0.25, 1.5, "", Vector3(1.25, 0.95, 0.85), "wood", Color(0.50, 0.42, 0.28))
	_place_model(parent, "old_military_crate", Vector3(3.8, 0, -2.5), -0.35, 1.6, "", Vector3(1.3, 1.0, 0.9), "wood", Color(0.50, 0.42, 0.28))
	_place_model(parent, "old_military_crate", Vector3(-26.5, 0, -27.5), 0.1, 2.0, "", Vector3(1.8, 1.3, 1.2), "wood", Color(0.50, 0.42, 0.28))
	_place_model(parent, "old_military_crate", Vector3(-15.5, 0, -27.0), 1.4, 1.9, "", Vector3(1.7, 1.2, 1.15), "wood", Color(0.50, 0.42, 0.28))

	_place_model(parent, "concrete_road_barrier", Vector3(0.0, 0, -9.5), 0.0, 1.3, "", Vector3(3.2, 1.05, 0.65), "concrete", Color(0.60, 0.59, 0.54))
	_place_model(parent, "concrete_road_barrier", Vector3(0.0, 0, 12.0), 0.0, 1.4, "", Vector3(3.5, 1.1, 0.7), "concrete", Color(0.60, 0.59, 0.54))
	_place_model(parent, "concrete_road_barrier", Vector3(-5.5, 0, -13.5), 0.3, 1.2, "", Vector3(2.8, 1.0, 0.65), "concrete")

	_place_model(parent, "Barrel_01", Vector3(5.2, 0, -1.6), 0.0, 1.15, "", Vector3(0.68, 0.95, 0.68), "metal")
	_place_model(parent, "Barrel_01", Vector3(5.9, 0, -2.1), 1.2, 1.15, "", Vector3(0.68, 0.95, 0.68), "metal")
	_place_model(parent, "Barrel_01", Vector3(-8.2, 0, -6.5), 0.5, 1.15, "", Vector3(0.68, 0.95, 0.68), "metal")

	_place_model(parent, "boulder_01", Vector3(-36.0, -0.2, 6.0), 0.4, 1.8, "", Vector3(2.4, 1.6, 2.2), "concrete")
	_place_model(parent, "boulder_01", Vector3(32.0, -0.2, -16.0), 1.8, 2.2, "", Vector3(2.8, 1.9, 2.5), "concrete")
	_place_model(parent, "boulder_01", Vector3(26.0, -0.2, 34.0), 2.5, 2.0, "", Vector3(2.6, 1.8, 2.3), "concrete")

	_add_box(parent, mats["sandbag"], -5.8, 0, 6.8, 3.6, 1.02, 0.72, true, "sandbag")
	_add_box(parent, mats["sandbag"], 5.6, 0, 6.2, 3.2, 1.02, 0.72, true, "sandbag")

	for pp in [Vector2(-6, -28), Vector2(6, -16), Vector2(-6, 16), Vector2(6, 28)]:
		_add_box(parent, mats["bark"], pp.x, 0, pp.y, 0.24, 7.2, 0.24, false)
		_add_box(parent, mats["bark"], pp.x, 6.6, pp.y, 2.0, 0.16, 0.16, false)

	# Firing range + watchtower + perimeter walls
	_add_box(parent, mats["concrete"], -23, 0, 10, 14, 0.95, 0.85, true, "concrete", Color(0.56, 0.54, 0.50))
	_add_box(parent, mats["dirt"], -23, 0, 46, 26, 4.2, 3.2, true, "dirt", Color(0.48, 0.41, 0.29))
	var tx := 24.0; var tz := 24.0
	for p in [Vector2(tx - 2.1, tz - 2.1), Vector2(tx + 2.1, tz - 2.1), Vector2(tx - 2.1, tz + 2.1), Vector2(tx + 2.1, tz + 2.1)]:
		_add_box(parent, mats["wood"], p.x, 0, p.y, 0.45, 4.2, 0.45, true, "wood")
	_add_box(parent, mats["wood"], tx, 3.85, tz, 5.2, 0.35, 5.2, true, "wood", Color(0.55, 0.40, 0.23))
	_add_box(parent, mats["sandbag"], tx, 4.2, tz - 2.4, 5.0, 0.95, 0.35, true, "sandbag")
	_add_box(parent, mats["sandbag"], tx - 2.4, 4.2, tz, 0.35, 0.95, 4.8, true, "sandbag")
	_add_box(parent, mats["metal"], tx, 6.2, tz, 5.8, 0.32, 5.8, true, "metal")
	_add_ramp(parent, mats["wood"], tx + 2.6, tz + 10.5, tx + 5.0, tz + 1.2, 0.0, 4.2)
	_add_box(parent, mats["wood"], tx + 3.8, 3.85, tz, 2.5, 0.35, 2.8, true, "wood")
	_add_box(parent, mats["concrete"], 0, 0, -WORLD_HALF, WORLD_HALF * 2, 2.2, 1.2, true, "concrete")
	_add_box(parent, mats["concrete"], 0, 0, WORLD_HALF, WORLD_HALF * 2, 2.2, 1.2, true, "concrete")
	_add_box(parent, mats["concrete"], -WORLD_HALF, 0, 0, 1.2, 2.2, WORLD_HALF * 2, true, "concrete")
	_add_box(parent, mats["concrete"], WORLD_HALF, 0, 0, 1.2, 2.2, WORLD_HALF * 2, true, "concrete")

	# Real photoscanned CC0 Fir Trees (kept strictly off asphalt roads!)
	var rng := RandomNumberGenerator.new(); rng.seed = 2027
	for tr in [
		[-40,-38,1.15],[-44,-14,1.35],[-42,10,1.05],[-43,32,1.25],
		[-12,-42,1.25],[6,-40,1.15],[24,-40,1.35],[42,-34,1.2],
		[40,-8,1.10],[42,14,1.25],[40,36,1.18],[12,38,1.30],
		[-4,38,1.08],[-6.8,-26,0.95],[18,6.8,0.95],[-22,6.8,1.05],
		[34,34,1.35],[-34,-7.0,1.0],[38,-22,1.25],[-38,22,1.15]
	]:
		_add_real_tree(parent, tr[0], tr[1], tr[2], rng.randf() * TAU)

	# Real CC0 Ferns (instanced clusters around cover & trees!)
	var fern_scn := _get_cc0_model("fern_02")
	var fern_pair := _extract_first_mesh(fern_scn)
	if fern_pair[0] != null:
		var fmm := MultiMesh.new(); fmm.transform_format = MultiMesh.TRANSFORM_3D; fmm.mesh = fern_pair[0]
		var fts: Array[Transform3D] = []
		for bp in [Vector2(-6.8,-4.8),Vector2(7,-5.2),Vector2(-8.5,14),Vector2(7.5,19),Vector2(-33,-12),Vector2(33,12),Vector2(-18,-36),Vector2(14,-35),Vector2(18,16),Vector2(-10,22),Vector2(29,-6),Vector2(-38,-28),Vector2(36,28)]:
			for k in range(3):
				var ox: float = bp.x + rng.randf_range(-1.8, 1.8)
				var oz: float = bp.y + rng.randf_range(-1.8, 1.8)
				var sc := rng.randf_range(1.1, 2.0)
				fts.append(Transform3D(Basis.from_euler(Vector3(0, rng.randf()*TAU, 0)).scaled(Vector3.ONE*sc), Vector3(ox, 0, oz)))
		fmm.instance_count = fts.size()
		for i in range(fts.size()): fmm.set_instance_transform(i, fts[i])
		var fmmi := MultiMeshInstance3D.new(); fmmi.multimesh = fmm; fmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if fern_pair[1] != null: fmmi.material_override = fern_pair[1]
		parent.add_child(fmmi)

	# Real CC0 3D Grass Clumps via Single-Draw-Call MultiMeshInstance3D!
	var g_scn := _get_cc0_model("grass_medium_01")
	var g_pair := _extract_first_mesh(g_scn)
	var mmi := MultiMeshInstance3D.new()
	if g_pair[0] != null:
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = g_pair[0]
		var transforms: Array[Transform3D] = []
		for i in range(1600):
			if transforms.size() >= 650: break
			var gx := rng.randf_range(-(WORLD_HALF - 2.5), WORLD_HALF - 2.5)
			var gz := rng.randf_range(-(WORLD_HALF - 2.5), WORLD_HALF - 2.5)
			if absf(gx) < 5.6 or absf(gz) < 5.6: continue
			if gx > -37 and gx < -5 and gz > -36 and gz < -5: continue
			if gx > -37 and gx < -9 and gz > 7 and gz < 44: continue
			if gx > 9.5 and gx < 31 and gz > -28.5 and gz < -11.5: continue
			var s := rng.randf_range(1.2, 2.5)
			transforms.append(Transform3D(Basis.from_euler(Vector3(0, rng.randf()*TAU, 0)).scaled(Vector3(s, s * rng.randf_range(0.85, 1.35), s)), Vector3(gx, 0.0, gz)))
		mm.instance_count = transforms.size()
		for i in range(transforms.size()): mm.set_instance_transform(i, transforms[i])
		mmi.multimesh = mm
		if g_pair[1] != null: mmi.material_override = g_pair[1]
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mmi)
	return mmi
