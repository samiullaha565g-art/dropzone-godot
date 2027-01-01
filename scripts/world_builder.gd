class_name WorldBuilder
extends RefCounted

const WORLD_HALF := 84.0
static var minimap_rects: Array[Dictionary] = []
static var _model_cache: Dictionary = {}

static func _load_cc0_pbr(name: String, uv_scale: Vector3, tint: Color = Color(1, 1, 1), metal: float = 0.0, rough_mult: float = 1.0, norm_scale: float = 1.35, use_vcol: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.vertex_color_use_as_albedo = use_vcol
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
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
		m.ao_light_affect = 0.65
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

static func _add_floor_pad(root: Node3D, mat: Material, cx: float, y_top: float, cz: float, sx: float, sz: float, mat_tag: String, map_col: Color = Color(0, 0, 0, 0)) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(sx, 0.08, sz)
	mi.mesh = bm
	mi.material_override = mat
	mi.position = Vector3(cx, y_top - 0.035, cz)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	var sb := StaticBody3D.new()
	sb.position = mi.position
	sb.set_meta("mat", mat_tag)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = bm.size
	cs.shape = bs
	sb.add_child(cs)
	root.add_child(sb)
	if map_col.a > 0.01:
		minimap_rects.append({"x": cx - sx * 0.5, "z": cz - sz * 0.5, "w": sx, "h": sz, "c": map_col})

static func _add_ramp(root: Node3D, mat: Material, x0: float, z0: float, x1: float, z1: float, y0: float, y1: float, mat_tag: String = "concrete") -> void:
	var dz := z1 - z0
	var dy := y1 - y0
	var length := sqrt(dz * dz + dy * dy)
	var width := absf(x1 - x0)
	var ang := atan2(dy, -dz)
	var sb := StaticBody3D.new()
	sb.position = Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5 - 0.1, (z0 + z1) * 0.5)
	sb.rotation.x = ang
	sb.set_meta("mat", mat_tag)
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

static func _pad_factor(x: float, z: float, cx: float, cz: float, hx: float, hz: float, margin: float = 5.5) -> float:
	var dx := maxf(0.0, absf(x - cx) - hx)
	var dz := maxf(0.0, absf(z - cz) - hz)
	var d := sqrt(dx * dx + dz * dz)
	return clampf(d / margin, 0.0, 1.0)

static func _is_road_or_pad(x: float, z: float) -> bool:
	if absf(x) < 6.4 or absf(z) < 6.4:
		return true
	if z > -39.5 and z < -30.5 and x > -56.0 and x < 40.0:
		return true
	if x > 9.0 and x < 31.5 and z > -29.5 and z < -11.0: return true
	if x > -32.5 and x < -10.0 and z > -29.5 and z < -11.0: return true
	if x > 10.0 and x < 28.5 and z > 10.0 and z < 26.5: return true
	if x > -64.5 and x < -39.5 and z > -27.5 and z < -9.0: return true
	if x > 32.5 and x < 47.5 and z > 42.5 and z < 57.5: return true
	if x > -38.0 and x < -10.0 and z > 10.0 and z < 54.0: return true
	return false

static func terrain_height(x: float, z: float) -> float:
	# Dynamic undulating landscape EVERYWHERE outside flat road corridors & building footprints!
	var hills := sin(x * 0.052) * cos(z * 0.044) * 3.6 + sin((x - z) * 0.030) * 2.4 + cos(x * 0.095 + z * 0.082) * 0.85
	var f := 1.0
	# Flatten smoothly along roads, spawn plaza, firing range, and 5 enterable building pads
	f = minf(f, clampf((absf(x) - 5.2) / 5.5, 0.0, 1.0))
	f = minf(f, clampf((absf(z) - 5.2) / 5.5, 0.0, 1.0))
	if x > -56.0 and x < 40.0:
		f = minf(f, clampf((absf(z + 35.0) - 3.6) / 4.8, 0.0, 1.0))
	f = minf(f, _pad_factor(x, z, 0.0, 0.0, 9.0, 9.0, 5.0)) # Spawn plaza
	f = minf(f, _pad_factor(x, z, 19.0, -20.0, 10.5, 8.5, 5.5)) # Townhouse
	f = minf(f, _pad_factor(x, z, -21.0, -20.0, 10.5, 8.5, 5.5)) # Police Station
	f = minf(f, _pad_factor(x, z, 19.0, 18.0, 8.5, 7.5, 5.5)) # General Store
	f = minf(f, _pad_factor(x, z, -52.0, -18.0, 12.0, 9.0, 5.5)) # Metal Warehouse
	f = minf(f, _pad_factor(x, z, 40.0, 50.0, 7.5, 7.0, 5.5)) # Ranger Cabin
	f = minf(f, _pad_factor(x, z, -24.0, 32.0, 13.0, 21.0, 5.5)) # Firing Range
	f = minf(f, _pad_factor(x, z, 28.0, 30.0, 5.5, 6.5, 5.0)) # Watchtower
	var h := hills * f * f * (3.0 - 2.0 * f)

	var d := maxf(absf(x), absf(z))
	if d > WORLD_HALF + 2.0:
		var t := clampf((d - (WORLD_HALF + 2.0)) / 46.0, 0.0, 1.0)
		var sm := t * t * (3.0 - 2.0 * t)
		var ridge := sin(x * 0.042) * cos(z * 0.036) * 16.0 + sin((x + z) * 0.022) * 11.0 + 14.5
		h += maxf(0.0, ridge * sm)
	return h

static func _terrain_vcol(x: float, z: float, h: float) -> Color:
	var h_dx := terrain_height(x + 1.5, z) - terrain_height(x - 1.5, z)
	var h_dz := terrain_height(x, z + 1.5) - terrain_height(x, z - 1.5)
	var slope := clampf(sqrt(h_dx * h_dx + h_dz * h_dz) / 2.2, 0.0, 1.0)
	var meadow := Color(0.84, 0.94, 0.74)
	var forest_moss := Color(0.56, 0.72, 0.44)
	var rocky_soil := Color(0.68, 0.58, 0.44)
	var n := clampf(0.5 + 0.5 * sin(x * 0.08 + z * 0.06), 0.0, 1.0)
	var base := meadow.lerp(forest_moss, n * 0.75 + clampf(h / 12.0, 0.0, 0.4))
	return base.lerp(rocky_soil, slope * 0.78)

static func _build_sculpted_terrain(parent: Node3D, grass_mat: Material) -> void:
	# High-res 112x112 dynamic undulating terrain mesh with vertex biome shading + ConcavePolygonShape3D collider!
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const GRID := 112
	const EXT := 210.0
	var step := (EXT * 2.0) / float(GRID)
	for gz in range(GRID):
		for gx in range(GRID):
			var x0 := -EXT + float(gx) * step
			var z0 := -EXT + float(gz) * step
			var x1 := x0 + step
			var z1 := z0 + step
			var h00 := terrain_height(x0, z0); var h10 := terrain_height(x1, z0)
			var h01 := terrain_height(x0, z1); var h11 := terrain_height(x1, z1)
			var p00 := Vector3(x0, h00, z0); var p10 := Vector3(x1, h10, z0)
			var p01 := Vector3(x0, h01, z1); var p11 := Vector3(x1, h11, z1)
			var c00 := _terrain_vcol(x0, z0, h00); var c10 := _terrain_vcol(x1, z0, h10)
			var c01 := _terrain_vcol(x0, z1, h01); var c11 := _terrain_vcol(x1, z1, h11)
			var uv00 := Vector2(x0, z0) * 0.28; var uv10 := Vector2(x1, z0) * 0.28
			var uv01 := Vector2(x0, z1) * 0.28; var uv11 := Vector2(x1, z1) * 0.28
			st.set_color(c00); st.set_uv(uv00); st.add_vertex(p00)
			st.set_color(c10); st.set_uv(uv10); st.add_vertex(p10)
			st.set_color(c11); st.set_uv(uv11); st.add_vertex(p11)
			st.set_color(c00); st.set_uv(uv00); st.add_vertex(p00)
			st.set_color(c11); st.set_uv(uv11); st.add_vertex(p11)
			st.set_color(c01); st.set_uv(uv01); st.add_vertex(p01)
	st.generate_normals()
	var tmesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = tmesh
	mi.material_override = grass_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

	var sb := StaticBody3D.new()
	sb.set_meta("mat", "grass")
	var cs := CollisionShape3D.new()
	cs.shape = tmesh.create_trimesh_shape()
	sb.add_child(cs)
	parent.add_child(sb)

static func _add_varied_tree(root: Node3D, species: int, x: float, z: float, s: float, rot_y: float) -> void:
	var y := terrain_height(x, z)
	var path := "res://assets/models/cc0/fir_sapling_mobile.glb"
	var sc := s * 2.9
	var rad := 0.30 * s
	var col_map := Color(0.14, 0.30, 0.11, 0.9)
	if species == 1:
		path = "res://assets/models/cc0/tree_small_02_mobile.glb"
		sc = s * 1.35
		rad = 0.34 * s
		col_map = Color(0.18, 0.34, 0.14, 0.9)
	elif species == 2:
		path = "res://assets/models/cc0/island_tree_02_mobile.glb"
		sc = s * 1.15
		rad = 0.32 * s
		col_map = Color(0.16, 0.32, 0.16, 0.9)
	var node := _place_model(root, "tree_%d" % species, Vector3(x, y - 0.08, z), rot_y, sc, path)
	if node != null:
		var sb := StaticBody3D.new()
		sb.position = Vector3(x, y + 1.6 * s, z)
		sb.set_meta("mat", "wood")
		var cs := CollisionShape3D.new()
		var cy := CylinderShape3D.new()
		cy.radius = rad
		cy.height = 3.2 * s
		cs.shape = cy
		sb.add_child(cs)
		root.add_child(sb)
		minimap_rects.append({"x": x - 1.5 * s, "z": z - 1.5 * s, "w": 3.0 * s, "h": 3.0 * s, "c": col_map})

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
	var mats := {
		"grass": _load_cc0_pbr("grass", Vector3(1, 1, 1), Color(1.0, 1.0, 1.0), 0.0, 0.98, 1.45, true),
		"dirt": _load_cc0_pbr("dirt", Vector3(5, 5, 1), Color(0.95, 0.90, 0.82), 0.0, 0.96, 1.40),
		"gravel": _load_cc0_pbr("gravel", Vector3(6, 6, 1), Color(0.92, 0.90, 0.86), 0.0, 0.95, 1.45),
		"asphalt_v": _load_cc0_pbr("asphalt", Vector3(2.4, 38, 1), Color(0.76, 0.78, 0.80), 0.0, 0.86, 1.35),
		"asphalt_h": _load_cc0_pbr("asphalt", Vector3(38, 2.4, 1), Color(0.76, 0.78, 0.80), 0.0, 0.86, 1.35),
		"concrete": _load_cc0_pbr("concrete", Vector3(2, 1.4, 1), Color(0.94, 0.93, 0.90), 0.0, 0.90, 1.35),
		"plaster": _load_cc0_pbr("plaster", Vector3(3, 1.2, 1), Color(0.95, 0.89, 0.78), 0.0, 0.92, 1.25),
		"plaster_sage": _load_cc0_pbr("plaster", Vector3(3, 1.2, 1), Color(0.78, 0.84, 0.76), 0.0, 0.92, 1.25),
		"metal": _load_cc0_pbr("metal", Vector3(3, 1, 1), Color(0.84, 0.87, 0.90), 0.58, 0.62, 1.45),
		"container_r": _load_cc0_pbr("metal", Vector3(1.4, 1, 1), Color(0.68, 0.22, 0.18), 0.45, 0.70, 1.45),
		"container_b": _load_cc0_pbr("metal", Vector3(1.4, 1, 1), Color(0.20, 0.36, 0.52), 0.45, 0.70, 1.45),
		"container_g": _load_cc0_pbr("metal", Vector3(1.4, 1, 1), Color(0.32, 0.40, 0.26), 0.38, 0.74, 1.45),
		"wood": _load_cc0_pbr("wood", Vector3(2.4, 2.4, 1), Color(0.92, 0.84, 0.72), 0.0, 0.86, 1.35),
		"sandbag": _load_cc0_pbr("sandbag", Vector3(3, 1.5, 1), Color(0.88, 0.80, 0.64), 0.0, 0.98, 1.45),
		"roof_tile": _load_cc0_pbr("roof_tile", Vector3(4, 3, 1), Color(0.95, 0.82, 0.76), 0.0, 0.84, 1.40),
		"bark": _load_cc0_pbr("bark", Vector3(1, 2.5, 1), Color(0.92, 0.88, 0.82), 0.0, 0.96, 1.45),
	}
	var win_mat := StandardMaterial3D.new(); win_mat.albedo_color = Color(0.08, 0.14, 0.20); win_mat.metallic = 0.85; win_mat.roughness = 0.12
	var tire_mat := StandardMaterial3D.new(); tire_mat.albedo_color = Color(0.09, 0.10, 0.11); tire_mat.roughness = 0.92
	var paint_mat := StandardMaterial3D.new(); paint_mat.albedo_color = Color(0.88, 0.82, 0.62); paint_mat.roughness = 0.84

	_build_sculpted_terrain(parent, mats["grass"])

	# === TOWN ROAD NETWORK (mat="road" StaticBody3D colliders!) ===
	_add_floor_pad(parent, mats["asphalt_v"], 0.0, 0.03, 0.0, 9.6, 166.0, "road", Color(0.22, 0.23, 0.25))
	_add_floor_pad(parent, mats["asphalt_h"], 0.0, 0.032, 0.0, 166.0, 9.6, "road", Color(0.22, 0.23, 0.25))
	_add_floor_pad(parent, mats["asphalt_h"], -8.0, 0.031, -35.0, 92.0, 6.4, "road", Color(0.22, 0.23, 0.25))
	_add_floor_pad(parent, mats["dirt"], -52.0, 0.015, -18.0, 26.0, 22.0, "dirt", Color(0.45, 0.39, 0.30))
	_add_floor_pad(parent, mats["gravel"], -24.0, 0.015, 32.0, 24.0, 40.0, "dirt", Color(0.48, 0.45, 0.40))

	for i in range(-76, 77, 7):
		if abs(i) < 7: continue
		for d in [0, 1]:
			var ln := MeshInstance3D.new(); var pm := PlaneMesh.new()
			pm.size = Vector2(0.24, 3.2) if d == 0 else Vector2(3.2, 0.24)
			ln.mesh = pm; ln.material_override = paint_mat
			ln.position = Vector3(0, 0.042, i) if d == 0 else Vector3(i, 0.042, 0)
			parent.add_child(ln)

	for lx in [-5.4, 5.4]:
		for lz in [-52, -24, 14, 42]:
			_place_model(parent, "street_lamp_01", Vector3(lx, 0, lz), 0.0 if lx < 0 else PI, 1.0, "", Vector3(0.4, 4.2, 0.4), "metal")

	# === BUILDING 1: NE 2-Story Townhouse (Enterable Wood-Floor Interior + 2nd Floor!) ===
	_add_floor_pad(parent, mats["wood"], 19.0, 0.06, -20.0, 16.0, 14.0, "wood", Color(0.77, 0.70, 0.58))
	_add_box(parent, mats["plaster"], 19, 0, -27, 16.4, 3.4, 0.55, true, "concrete", Color(0.77, 0.70, 0.58))
	_add_box(parent, mats["plaster"], 11, 0, -23.6, 0.55, 3.4, 6.8, true, "concrete")
	_add_box(parent, mats["plaster"], 11, 0, -14.8, 0.55, 3.4, 3.6, true, "concrete")
	_add_box(parent, mats["plaster"], 11, 2.6, -18.4, 0.55, 0.8, 3.8, true, "concrete")
	_add_box(parent, mats["plaster"], 27, 0, -20, 0.55, 3.4, 14, true, "concrete")
	_add_box(parent, mats["plaster"], 14, 0, -13, 6.0, 3.4, 0.55, true, "concrete")
	_add_box(parent, mats["plaster"], 20.6, 0, -13, 2.8, 1.0, 0.55, true, "concrete")
	_add_box(parent, mats["plaster"], 20.6, 2.5, -13, 2.8, 0.9, 0.55, true, "concrete")
	_add_box(parent, mats["plaster"], 24.5, 0, -13, 5.2, 3.4, 0.55, true, "concrete")
	_add_box(parent, mats["plaster"], 19.0, 0, -23.5, 0.35, 3.2, 6.5, true, "concrete")
	_add_box(parent, mats["plaster"], 19.0, 0, -15.0, 0.35, 3.2, 3.6, true, "concrete")
	_add_box(parent, mats["wood"], 18, 3.15, -20, 14, 0.35, 14.4, true, "wood")
	_add_box(parent, mats["plaster"], 18, 3.5, -13, 14, 0.95, 0.42, true, "concrete")
	_add_box(parent, mats["plaster"], 11, 3.5, -20, 0.42, 0.95, 14.4, true, "concrete")
	_add_box(parent, mats["plaster"], 19, 3.5, -27, 16, 3.0, 0.55, true, "concrete")
	_add_box(parent, mats["wood"], 11.2, 3.5, -13.2, 0.52, 3.0, 0.52, true, "wood")
	_add_box(parent, mats["wood"], 26.8, 3.5, -13.2, 0.52, 3.0, 0.52, true, "wood")
	_add_box(parent, mats["roof_tile"], 19, 6.45, -20, 16.8, 0.48, 14.8, true, "concrete")
	_add_ramp(parent, mats["concrete"], 27.2, -10, 30, -20.5, 0, 3.5, "concrete")
	_add_box(parent, mats["concrete"], 28.6, 3.15, -23, 3.0, 0.35, 5.2, true, "concrete")
	_add_box(parent, mats["concrete"], 27, 3.15, -23, 0.8, 0.35, 5.2, true, "concrete")
	_place_model(parent, "Sofa_01", Vector3(14.5, 0.06, -24.8), 0.0, 1.0, "", Vector3(2.1, 0.85, 0.95), "wood")
	_place_model(parent, "WoodenTable_01", Vector3(14.8, 0.06, -21.5), 0.2, 1.0, "", Vector3(1.4, 0.78, 0.85), "wood")
	_place_model(parent, "WoodenChair_01", Vector3(13.6, 0.06, -21.5), 1.4, 1.0, "", Vector3(0.55, 0.85, 0.55), "wood")
	_place_model(parent, "wooden_bookshelf_worn", Vector3(25.8, 0.06, -20.0), -PI * 0.5, 1.0, "", Vector3(0.6, 1.9, 1.3), "wood")
	_place_model(parent, "WoodenTable_01", Vector3(16.0, 3.50, -21.0), 0.0, 1.0, "", Vector3(1.4, 0.78, 0.85), "wood")

	# === BUILDING 2: NW Tactical / Police Station ===
	_add_floor_pad(parent, mats["concrete"], -21.0, 0.06, -20.0, 18.0, 14.0, "concrete", Color(0.58, 0.62, 0.60))
	_add_box(parent, mats["plaster_sage"], -21, 0, -27, 18.4, 3.8, 0.55, true, "concrete", Color(0.58, 0.62, 0.60))
	_add_box(parent, mats["plaster_sage"], -30, 0, -20, 0.55, 3.8, 14.0, true, "concrete")
	_add_box(parent, mats["plaster_sage"], -12, 0, -23.6, 0.55, 3.8, 6.8, true, "concrete")
	_add_box(parent, mats["plaster_sage"], -12, 0, -14.8, 0.55, 3.8, 3.6, true, "concrete")
	_add_box(parent, mats["plaster_sage"], -12, 2.7, -18.4, 0.55, 1.1, 3.8, true, "concrete")
	_add_box(parent, mats["plaster_sage"], -26.5, 0, -13, 7.2, 3.8, 0.55, true, "concrete")
	_add_box(parent, mats["plaster_sage"], -15.5, 0, -13, 7.2, 3.8, 0.55, true, "concrete")
	_add_box(parent, mats["plaster_sage"], -21, 2.8, -13, 4.2, 1.0, 0.55, true, "concrete")
	_add_box(parent, mats["concrete"], -21, 3.8, -20, 18.8, 0.40, 14.6, true, "concrete")
	_add_box(parent, mats["plaster_sage"], -22.0, 0, -21.0, 0.35, 3.4, 6.0, true, "concrete")
	_place_model(parent, "metal_office_desk", Vector3(-16.5, 0.06, -23.5), 0.0, 1.0, "", Vector3(1.5, 0.78, 0.8), "metal")
	_place_model(parent, "WoodenChair_01", Vector3(-16.5, 0.06, -24.5), 0.0, 1.0, "", Vector3(0.55, 0.85, 0.55), "wood")
	_place_model(parent, "Shelf_01", Vector3(-28.6, 0.06, -22.0), PI * 0.5, 1.0, "", Vector3(0.6, 1.9, 1.4), "metal")
	_place_model(parent, "old_military_crate", Vector3(-26.5, 0.06, -17.0), 0.1, 1.6, "", Vector3(1.4, 1.05, 0.95), "wood")

	# === BUILDING 3: SE Town General Store / Cafe ===
	_add_floor_pad(parent, mats["wood"], 19.0, 0.06, 18.0, 14.0, 12.0, "wood", Color(0.66, 0.54, 0.40))
	_add_box(parent, mats["plaster"], 19, 0, 12, 14.4, 3.5, 0.55, true, "concrete", Color(0.66, 0.54, 0.40))
	_add_box(parent, mats["plaster"], 12, 0, 14.5, 0.55, 3.5, 5.0, true, "concrete")
	_add_box(parent, mats["plaster"], 12, 0, 21.8, 0.55, 3.5, 4.4, true, "concrete")
	_add_box(parent, mats["plaster"], 12, 2.6, 18.0, 0.55, 0.9, 3.4, true, "concrete")
	_add_box(parent, mats["plaster"], 26, 0, 14.5, 0.55, 3.5, 5.0, true, "concrete")
	_add_box(parent, mats["plaster"], 26, 0, 21.8, 0.55, 3.5, 4.4, true, "concrete")
	_add_box(parent, mats["plaster"], 26, 2.6, 18.0, 0.55, 0.9, 3.4, true, "concrete")
	_add_box(parent, mats["plaster"], 15.0, 0, 24, 6.0, 3.5, 0.55, true, "concrete")
	_add_box(parent, mats["plaster"], 23.0, 0, 24, 6.0, 3.5, 0.55, true, "concrete")
	_add_box(parent, mats["roof_tile"], 19, 3.5, 18, 15.0, 0.45, 12.8, true, "concrete")
	_add_box(parent, mats["wood"], 20.5, 0.06, 15.0, 4.6, 1.05, 0.8, true, "wood")
	_place_model(parent, "Shelf_01", Vector3(15.5, 0.06, 13.4), 0.0, 1.0, "", Vector3(1.4, 1.9, 0.6), "metal")
	_place_model(parent, "WoodenTable_01", Vector3(16.0, 0.06, 20.5), 0.0, 1.0, "", Vector3(1.4, 0.78, 0.85), "wood")
	_place_model(parent, "WoodenChair_01", Vector3(17.3, 0.06, 20.5), -1.5, 1.0, "", Vector3(0.55, 0.85, 0.55), "wood")
	_place_model(parent, "painted_wooden_bench", Vector3(10.6, 0.0, 14.5), PI * 0.5, 1.0, "", Vector3(0.65, 0.85, 1.6), "wood")

	# === BUILDING 4: NW Industrial Metal Warehouse ===
	_add_floor_pad(parent, mats["concrete"], -52.0, 0.06, -18.0, 20.0, 14.0, "concrete", Color(0.42, 0.46, 0.49))
	_add_box(parent, mats["metal"], -52, 0, -25, 20.6, 5.4, 0.55, true, "metal", Color(0.42, 0.46, 0.49))
	_add_box(parent, mats["metal"], -62, 0, -18, 0.55, 5.4, 14, true, "metal")
	_add_box(parent, mats["metal"], -42, 0, -22, 0.55, 5.4, 6.2, true, "metal")
	_add_box(parent, mats["metal"], -42, 0, -13.2, 0.55, 5.4, 4.4, true, "metal")
	_add_box(parent, mats["metal"], -42, 3.2, -17.1, 0.55, 2.2, 3.8, true, "metal")
	_add_box(parent, mats["metal"], -58.5, 0, -11, 7.2, 5.4, 0.55, true, "metal")
	_add_box(parent, mats["metal"], -45.5, 0, -11, 7.2, 5.4, 0.55, true, "metal")
	_add_box(parent, mats["metal"], -52, 3.5, -11, 6.2, 1.9, 0.55, true, "metal")
	_add_box(parent, mats["metal"], -52, 5.4, -18, 21.8, 0.45, 15.2, true, "metal")
	_add_box(parent, mats["sandbag"], -52, 0.06, -17.5, 3.2, 1.12, 1.0, true, "sandbag")
	_place_model(parent, "old_military_crate", Vector3(-57.5, 0.06, -21.5), 0.1, 2.0, "", Vector3(1.8, 1.3, 1.2), "wood")
	_place_model(parent, "old_military_crate", Vector3(-46.5, 0.06, -21.0), 1.4, 1.9, "", Vector3(1.7, 1.2, 1.15), "wood")

	# === BUILDING 5: SE Forest Ranger Cabin ===
	_add_floor_pad(parent, mats["wood"], 40.0, 0.14, 50.0, 11.0, 10.0, "wood", Color(0.52, 0.36, 0.22))
	_add_ramp(parent, mats["wood"], 38.0, 42.5, 42.0, 45.0, 0.0, 0.14, "wood")
	_add_box(parent, mats["wood"], 40, 0, 55, 11.4, 3.2, 0.45, true, "wood", Color(0.52, 0.36, 0.22))
	_add_box(parent, mats["wood"], 34.5, 0, 50, 0.45, 3.2, 10.0, true, "wood")
	_add_box(parent, mats["wood"], 45.5, 0, 50, 0.45, 3.2, 10.0, true, "wood")
	_add_box(parent, mats["wood"], 36.8, 0, 45, 4.4, 3.2, 0.45, true, "wood")
	_add_box(parent, mats["wood"], 43.2, 0, 45, 4.4, 3.2, 0.45, true, "wood")
	_add_box(parent, mats["wood"], 40.0, 2.5, 45, 2.4, 0.7, 0.45, true, "wood")
	_add_box(parent, mats["roof_tile"], 40, 3.2, 50, 12.2, 0.42, 11.0, true, "wood")
	_place_model(parent, "WoodenTable_01", Vector3(41.5, 0.14, 51.5), 0.3, 1.0, "", Vector3(1.4, 0.78, 0.85), "wood")
	_place_model(parent, "WoodenChair_01", Vector3(42.8, 0.14, 51.5), -1.4, 1.0, "", Vector3(0.55, 0.85, 0.55), "wood")
	_place_model(parent, "wooden_bookshelf_worn", Vector3(36.0, 0.14, 52.8), PI * 0.5, 1.0, "", Vector3(0.6, 1.9, 1.3), "wood")

	# === Town Street Cover, Containers & Vehicles ===
	_add_box(parent, mats["container_r"], -10.5, 0, -9.5, 2.6, 2.5, 6.0, true, "metal", Color(0.56, 0.17, 0.13))
	_add_box(parent, mats["container_b"], -15.5, 0, -9.5, 2.6, 2.5, 5.4, true, "metal", Color(0.16, 0.29, 0.42))
	_add_box(parent, mats["container_g"], -10.5, 2.5, -9.5, 2.6, 2.4, 5.6, true, "metal")
	_add_box(parent, mats["container_b"], 10.5, 0, -8.5, 5.8, 2.4, 2.5, true, "metal", Color(0.16, 0.29, 0.42))
	_add_box(parent, mats["container_r"], 32.0, 0, -10.5, 2.5, 2.4, 6.2, true, "metal", Color(0.56, 0.17, 0.13))
	_add_suv(parent, mats["container_g"], win_mat, tire_mat, -2.3, -15.5)
	_place_model(parent, "covered_car", Vector3(2.8, 0, -28.0), 0.15, 1.0, "", Vector3(1.9, 1.4, 4.3), "metal", Color(0.35, 0.38, 0.42))

	_place_model(parent, "old_military_crate", Vector3(-3.4, 0, 2.8), 0.25, 1.5, "", Vector3(1.25, 0.95, 0.85), "wood", Color(0.50, 0.42, 0.28))
	_place_model(parent, "old_military_crate", Vector3(3.8, 0, -2.5), -0.35, 1.6, "", Vector3(1.3, 1.0, 0.9), "wood", Color(0.50, 0.42, 0.28))
	_place_model(parent, "concrete_road_barrier", Vector3(0.0, 0, -9.5), 0.0, 1.3, "", Vector3(3.2, 1.05, 0.65), "concrete", Color(0.60, 0.59, 0.54))
	_place_model(parent, "concrete_road_barrier", Vector3(0.0, 0, 12.0), 0.0, 1.4, "", Vector3(3.5, 1.1, 0.7), "concrete", Color(0.60, 0.59, 0.54))
	_place_model(parent, "concrete_road_barrier", Vector3(-5.5, 0, -35.0), 0.2, 1.2, "", Vector3(2.8, 1.0, 0.65), "concrete")
	_place_model(parent, "Barrel_01", Vector3(5.2, 0, -1.6), 0.0, 1.15, "", Vector3(0.68, 0.95, 0.68), "metal")
	_place_model(parent, "Barrel_01", Vector3(5.9, 0, -2.1), 1.2, 1.15, "", Vector3(0.68, 0.95, 0.68), "metal")
	_add_box(parent, mats["sandbag"], -5.8, 0, 6.8, 3.6, 1.02, 0.72, true, "sandbag")
	_add_box(parent, mats["sandbag"], 5.6, 0, 6.2, 3.2, 1.02, 0.72, true, "sandbag")

	# === Firing Range + Watchtower ===
	_add_box(parent, mats["concrete"], -24, 0, 13, 14, 0.95, 0.85, true, "concrete", Color(0.56, 0.54, 0.50))
	_add_box(parent, mats["dirt"], -24, 0, 50, 24, 4.2, 3.2, true, "dirt", Color(0.48, 0.41, 0.29))
	var tx := 28.0; var tz := 30.0
	for p in [Vector2(tx - 2.1, tz - 2.1), Vector2(tx + 2.1, tz - 2.1), Vector2(tx - 2.1, tz + 2.1), Vector2(tx + 2.1, tz + 2.1)]:
		_add_box(parent, mats["wood"], p.x, 0, p.y, 0.45, 4.2, 0.45, true, "wood")
	_add_box(parent, mats["wood"], tx, 3.85, tz, 5.2, 0.35, 5.2, true, "wood", Color(0.55, 0.40, 0.23))
	_add_box(parent, mats["sandbag"], tx, 4.2, tz - 2.4, 5.0, 0.95, 0.35, true, "sandbag")
	_add_box(parent, mats["sandbag"], tx - 2.4, 4.2, tz, 0.35, 0.95, 4.8, true, "sandbag")
	_add_box(parent, mats["metal"], tx, 6.2, tz, 5.8, 0.32, 5.8, true, "metal")
	_add_ramp(parent, mats["wood"], tx + 2.6, tz + 10.5, tx + 5.0, tz + 1.2, 0.0, 4.2, "wood")
	_add_box(parent, mats["wood"], tx + 3.8, 3.85, tz, 2.5, 0.35, 2.8, true, "wood")

	# === DENSE VARIED FOREST (3 CC0 Tree Species + Mossy Rocks + Stumps + Shrubs + Ferns + 4000 Grass!) ===
	var rng := RandomNumberGenerator.new(); rng.seed = 2027
	var placed_trees: Array[Vector2] = []
	for attempt in range(900):
		if placed_trees.size() >= 145:
			break
		var rx := rng.randf_range(-(WORLD_HALF - 4.0), WORLD_HALF - 4.0)
		var rz := rng.randf_range(-(WORLD_HALF - 4.0), WORLD_HALF - 4.0)
		if _is_road_or_pad(rx, rz):
			continue
		# Concentrate denser forest in South, East, West, and North woods
		var in_town := (rx > -36.0 and rx < 34.0 and rz > -34.0 and rz < 26.0)
		if in_town and rng.randf() < 0.78:
			continue
		var too_close := false
		for pt in placed_trees:
			if pt.distance_squared_to(Vector2(rx, rz)) < 26.0:
				too_close = true
				break
		if too_close:
			continue
		placed_trees.append(Vector2(rx, rz))
		var species := rng.randi() % 3
		var sc := rng.randf_range(0.95, 1.55)
		_add_varied_tree(parent, species, rx, rz, sc, rng.randf() * TAU)

	# Mossy Rocks, Boulders, Stumps & Fallen Logs seated on dynamic terrain
	for i in range(28):
		var rx := rng.randf_range(-(WORLD_HALF - 5.0), WORLD_HALF - 5.0)
		var rz := rng.randf_range(-(WORLD_HALF - 5.0), WORLD_HALF - 5.0)
		if _is_road_or_pad(rx, rz): continue
		var ry := terrain_height(rx, rz)
		if i % 2 == 0:
			_place_model(parent, "rock_moss_set_01", Vector3(rx, ry - 0.12, rz), rng.randf() * TAU, rng.randf_range(1.2, 2.1), "", Vector3(2.1, 1.3, 1.9), "concrete")
		else:
			_place_model(parent, "boulder_01", Vector3(rx, ry - 0.18, rz), rng.randf() * TAU, rng.randf_range(1.4, 2.2), "", Vector3(2.2, 1.5, 2.0), "concrete")

	for i in range(20):
		var sx := rng.randf_range(-(WORLD_HALF - 6.0), WORLD_HALF - 6.0)
		var sz := rng.randf_range(-(WORLD_HALF - 6.0), WORLD_HALF - 6.0)
		if _is_road_or_pad(sx, sz): continue
		var sy := terrain_height(sx, sz)
		if i % 3 == 0:
			_place_model(parent, "dead_tree_trunk", Vector3(sx, sy - 0.05, sz), rng.randf() * TAU, rng.randf_range(1.0, 1.35), "", Vector3(2.8, 0.7, 0.7), "wood")
		else:
			_place_model(parent, "tree_stump_01", Vector3(sx, sy - 0.05, sz), rng.randf() * TAU, rng.randf_range(1.0, 1.45), "", Vector3(0.9, 0.8, 0.9), "wood")

	# Real CC0 Shrubs (130 instances) seated on dynamic terrain
	var shrub_scn := _get_cc0_model("shrub_01")
	var shrub_pair := _extract_first_mesh(shrub_scn)
	if shrub_pair[0] != null:
		var smm := MultiMesh.new(); smm.transform_format = MultiMesh.TRANSFORM_3D; smm.mesh = shrub_pair[0]
		var sts: Array[Transform3D] = []
		for i in range(400):
			if sts.size() >= 130: break
			var sx := rng.randf_range(-(WORLD_HALF - 3.0), WORLD_HALF - 3.0)
			var sz := rng.randf_range(-(WORLD_HALF - 3.0), WORLD_HALF - 3.0)
			if _is_road_or_pad(sx, sz): continue
			var sc := rng.randf_range(0.85, 1.65)
			sts.append(Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)).scaled(Vector3.ONE * sc), Vector3(sx, terrain_height(sx, sz) - 0.05, sz)))
		smm.instance_count = sts.size()
		for i in range(sts.size()): smm.set_instance_transform(i, sts[i])
		var smmi := MultiMeshInstance3D.new(); smmi.multimesh = smm; smmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if shrub_pair[1] != null: smmi.material_override = shrub_pair[1]
		parent.add_child(smmi)

	# Real CC0 Ferns (180 instances)
	var fern_scn := _get_cc0_model("fern_02")
	var fern_pair := _extract_first_mesh(fern_scn)
	if fern_pair[0] != null:
		var fmm := MultiMesh.new(); fmm.transform_format = MultiMesh.TRANSFORM_3D; fmm.mesh = fern_pair[0]
		var fts: Array[Transform3D] = []
		for pt in placed_trees:
			if fts.size() >= 180: break
			for k in range(2):
				var ox: float = pt.x + rng.randf_range(-2.6, 2.6)
				var oz: float = pt.y + rng.randf_range(-2.6, 2.6)
				if _is_road_or_pad(ox, oz): continue
				var sc := rng.randf_range(1.2, 2.2)
				fts.append(Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)).scaled(Vector3.ONE * sc), Vector3(ox, terrain_height(ox, oz) - 0.03, oz)))
		fmm.instance_count = fts.size()
		for i in range(fts.size()): fmm.set_instance_transform(i, fts[i])
		var fmmi := MultiMeshInstance3D.new(); fmmi.multimesh = fmm; fmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if fern_pair[1] != null: fmmi.material_override = fern_pair[1]
		parent.add_child(fmmi)

	# Dense CC0 3D Grass Clumps (4,000 instances) seated on dynamic terrain!
	var g_scn := _get_cc0_model("grass_medium_01")
	var g_pair := _extract_first_mesh(g_scn)
	var mmi := MultiMeshInstance3D.new()
	if g_pair[0] != null:
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = g_pair[0]
		var transforms: Array[Transform3D] = []
		for i in range(8500):
			if transforms.size() >= 4000: break
			var gx := rng.randf_range(-(WORLD_HALF - 2.5), WORLD_HALF - 2.5)
			var gz := rng.randf_range(-(WORLD_HALF - 2.5), WORLD_HALF - 2.5)
			if _is_road_or_pad(gx, gz): continue
			var s := rng.randf_range(1.3, 2.8)
			transforms.append(Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)).scaled(Vector3(s, s * rng.randf_range(0.85, 1.45), s)), Vector3(gx, terrain_height(gx, gz) - 0.04, gz)))
		mm.instance_count = transforms.size()
		for i in range(transforms.size()): mm.set_instance_transform(i, transforms[i])
		mmi.multimesh = mm
		if g_pair[1] != null: mmi.material_override = g_pair[1]
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mmi)
	return mmi
