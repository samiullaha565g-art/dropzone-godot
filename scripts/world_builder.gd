class_name WorldBuilder
extends RefCounted

const WORLD_HALF := 54.0
static var minimap_rects: Array[Dictionary] = []

static func _load_pbr(tex_name: String, uv_scale: Vector3, rough: float = 0.88, metal: float = 0.0, alpha_cut: bool = false, double_side: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var ap := "res://assets/textures/%s.png" % tex_name
	if ResourceLoader.exists(ap):
		m.albedo_texture = load(ap)
	var np := "res://assets/textures/%s_n.png" % tex_name
	if ResourceLoader.exists(np):
		m.normal_enabled = true
		m.normal_texture = load(np)
		m.normal_scale = 0.9
	m.roughness = rough
	m.metallic = metal
	m.uv1_scale = uv_scale
	if alpha_cut:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.42
	if double_side:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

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

static func _add_tree(root: Node3D, bark_mat: Material, leaf_mat: Material, x: float, z: float, s: float) -> void:
	var g := Node3D.new()
	g.position = Vector3(x, 0, z)
	var trunk := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.18 * s
	cyl.bottom_radius = 0.30 * s
	cyl.height = 2.7 * s
	cyl.radial_segments = 8
	trunk.mesh = cyl
	trunk.material_override = bark_mat
	trunk.position.y = 1.35 * s
	g.add_child(trunk)

	var sb := StaticBody3D.new()
	sb.position = Vector3(0, 1.35 * s, 0)
	sb.set_meta("mat", "wood")
	var cs := CollisionShape3D.new()
	var cy := CylinderShape3D.new()
	cy.radius = 0.32 * s
	cy.height = 2.7 * s
	cs.shape = cy
	sb.add_child(cs)
	g.add_child(sb)

	var card := QuadMesh.new()
	card.size = Vector2(2.6 * s, 2.3 * s)
	var clusters := [
		Vector3(0, 3.25, 0), Vector3(1.0, 3.35, 0.45), Vector3(-0.95, 3.25, -0.5),
		Vector3(0.25, 3.55, -1.0), Vector3(-0.4, 3.45, 0.95), Vector3(0, 4.25, 0)
	]
	for i in range(clusters.size()):
		for k in range(3):
			var lf := MeshInstance3D.new()
			lf.mesh = card
			lf.material_override = leaf_mat
			lf.position = clusters[i] * s
			lf.rotation.y = (float(k) / 3.0) * PI + float(i) * 0.6
			lf.rotation.z = (float(k) - 1.0) * 0.22
			lf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			g.add_child(lf)
	root.add_child(g)
	minimap_rects.append({"x": x - 1.5 * s, "z": z - 1.5 * s, "w": 3.0 * s, "h": 3.0 * s, "c": Color(0.16, 0.30, 0.12, 0.9)})

static func _add_bush(root: Node3D, leaf_mat: Material, x: float, z: float, s: float) -> void:
	var g := Node3D.new()
	g.position = Vector3(x, 0.62 * s, z)
	var card := QuadMesh.new()
	card.size = Vector2(1.55 * s, 1.25 * s)
	for k in range(4):
		var m := MeshInstance3D.new()
		m.mesh = card
		m.material_override = leaf_mat
		m.rotation.y = float(k) * 0.785
		g.add_child(m)
	root.add_child(g)

static func _add_suv(root: Node3D, body_mat: Material, win_mat: Material, tire_mat: Material, cx: float, cz: float) -> void:
	_add_box(root, body_mat, cx, 0.34, cz, 2.05, 0.78, 4.4, true, "metal", Color(0.29, 0.35, 0.24))
	_add_box(root, body_mat, cx, 1.12, cz - 0.35, 1.88, 0.68, 2.55, true, "metal")
	_add_box(root, win_mat, cx, 1.18, cz + 0.92, 1.72, 0.52, 0.08, false)
	_add_box(root, win_mat, cx, 1.18, cz - 1.64, 1.66, 0.46, 0.08, false)
	_add_box(root, win_mat, cx - 0.95, 1.18, cz - 0.35, 0.08, 0.44, 2.1, false)
	_add_box(root, win_mat, cx + 0.95, 1.18, cz - 0.35, 0.08, 0.44, 2.1, false)
	for wp in [Vector2(-0.95, 1.35), Vector2(0.95, 1.35), Vector2(-0.95, -1.35), Vector2(0.95, -1.35)]:
		var w := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.36
		c.bottom_radius = 0.36
		c.height = 0.28
		c.radial_segments = 14
		w.mesh = c
		w.material_override = tire_mat
		w.rotation.z = PI * 0.5
		w.position = Vector3(cx + wp.x, 0.36, cz + wp.y)
		root.add_child(w)

static func build(parent: Node3D) -> MultiMeshInstance3D:
	minimap_rects.clear()
	var mats := {
		"grass": _load_pbr("grass", Vector3(28, 28, 1), 0.92),
		"hill": _load_pbr("grass", Vector3(6, 6, 1), 0.94),
		"dirt": _load_pbr("dirt", Vector3(6, 6, 1), 0.95),
		"asphalt_v": _load_pbr("asphalt", Vector3(2, 20, 1), 0.84),
		"asphalt_h": _load_pbr("asphalt", Vector3(20, 2, 1), 0.84),
		"concrete": _load_pbr("concrete", Vector3(2, 2, 1), 0.88),
		"plaster": _load_pbr("plaster", Vector3(3, 1.2, 1), 0.90),
		"metal": _load_pbr("metal", Vector3(4, 1, 1), 0.46, 0.45),
		"container_r": _load_pbr("container_r", Vector3(1, 1, 1), 0.52, 0.35),
		"container_b": _load_pbr("container_b", Vector3(1, 1, 1), 0.52, 0.35),
		"container_g": _load_pbr("container_g", Vector3(1, 1, 1), 0.58, 0.28),
		"wood": _load_pbr("wood", Vector3(1, 1, 1), 0.85),
		"sandbag": _load_pbr("sandbag", Vector3(2, 1, 1), 0.96),
		"roof_tile": _load_pbr("roof_tile", Vector3(4, 4, 1), 0.84),
		"bark": _load_pbr("bark", Vector3(1, 2, 1), 0.94),
		"window": _load_pbr("window", Vector3(1, 1, 1), 0.14, 0.72),
		"leaf": _load_pbr("leaf_card", Vector3(1, 1, 1), 0.82, 0.0, true, true),
		"grass_card": _load_pbr("grass_card", Vector3(1, 1, 1), 0.88, 0.0, true, true),
	}
	var tire_mat := StandardMaterial3D.new(); tire_mat.albedo_color = Color(0.11, 0.12, 0.13); tire_mat.roughness = 0.92
	var paint_mat := StandardMaterial3D.new(); paint_mat.albedo_color = Color(0.86, 0.82, 0.66); paint_mat.roughness = 0.84

	# Ground collider + mesh
	var g_sb := StaticBody3D.new(); g_sb.set_meta("mat", "grass")
	var g_cs := CollisionShape3D.new(); var g_bs := BoxShape3D.new(); g_bs.size = Vector3(290, 1.0, 290)
	g_cs.shape = g_bs; g_cs.position.y = -0.5; g_sb.add_child(g_cs)
	var g_mi := MeshInstance3D.new(); var g_pm := PlaneMesh.new(); g_pm.size = Vector2(290, 290)
	g_mi.mesh = g_pm; g_mi.material_override = mats["grass"]; g_sb.add_child(g_mi)
	parent.add_child(g_sb)

	# Dirt yards & asphalt crossroads
	for info in [
		[Vector2(30, 29), Vector3(-21, 0.015, -20.5), mats["dirt"]],
		[Vector2(26, 36), Vector3(-23, 0.015, 26), mats["dirt"]],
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

	# Rolling horizon hills
	var hill_sphere := SphereMesh.new(); hill_sphere.radius = 1.0; hill_sphere.height = 2.0; hill_sphere.radial_segments = 16; hill_sphere.rings = 8
	for i in range(16):
		var a := float(i) / 16.0 * TAU
		var d := 96.0 + float(i % 3) * 12.0
		var h := MeshInstance3D.new()
		h.mesh = hill_sphere; h.material_override = mats["hill"]
		h.position = Vector3(cos(a) * d, -1.5, sin(a) * d)
		h.scale = Vector3(28.0 + (i % 4) * 6.0, 10.0 + (i % 4) * 3.5, 24.0 + (i % 3) * 5.0)
		parent.add_child(h)

	# NW Warehouse
	_add_box(parent, mats["metal"], -21, 0, -31, 20.6, 5.4, 0.55, true, "metal", Color(0.42, 0.46, 0.49))
	_add_box(parent, mats["metal"], -31, 0, -24, 0.55, 5.4, 14, true, "metal", Color(0.42, 0.46, 0.49))
	_add_box(parent, mats["metal"], -11, 0, -28, 0.55, 5.4, 6.2, true, "metal", Color(0.42, 0.46, 0.49))
	_add_box(parent, mats["metal"], -11, 0, -19.2, 0.55, 5.4, 4.4, true, "metal", Color(0.42, 0.46, 0.49))
	_add_box(parent, mats["metal"], -11, 3.0, -23.1, 0.55, 2.4, 3.8, true, "metal")
	_add_box(parent, mats["metal"], -27.5, 0, -17, 7.2, 5.4, 0.55, true, "metal", Color(0.42, 0.46, 0.49))
	_add_box(parent, mats["metal"], -14.5, 0, -17, 7.2, 5.4, 0.55, true, "metal", Color(0.42, 0.46, 0.49))
	_add_box(parent, mats["metal"], -21, 3.5, -17, 6.2, 1.9, 0.55, true, "metal")
	_add_box(parent, mats["metal"], -21, 5.4, -24, 21.8, 0.45, 15.2, true, "metal")
	_add_box(parent, mats["wood"], -26.5, 0, -27.5, 2.2, 1.55, 2.0, true, "wood", Color(0.55, 0.40, 0.23))
	_add_box(parent, mats["wood"], -15.5, 0, -27, 2.4, 1.45, 1.8, true, "wood", Color(0.55, 0.40, 0.23))
	_add_box(parent, mats["sandbag"], -21, 0, -23.5, 3.2, 1.12, 1.0, true, "sandbag")

	# NE Two-story House
	_add_box(parent, mats["plaster"], 19, 0, -27, 16.4, 3.4, 0.55, true, "concrete", Color(0.77, 0.70, 0.58))
	_add_box(parent, mats["plaster"], 11, 0, -23.6, 0.55, 3.4, 6.8, true, "concrete", Color(0.77, 0.70, 0.58))
	_add_box(parent, mats["plaster"], 11, 0, -14.8, 0.55, 3.4, 3.6, true, "concrete", Color(0.77, 0.70, 0.58))
	_add_box(parent, mats["plaster"], 11, 2.6, -18.4, 0.55, 0.8, 3.8, true, "concrete")
	_add_box(parent, mats["plaster"], 27, 0, -20, 0.55, 3.4, 14, true, "concrete", Color(0.77, 0.70, 0.58))
	_add_box(parent, mats["plaster"], 14, 0, -13, 6.0, 3.4, 0.55, true, "concrete", Color(0.77, 0.70, 0.58))
	_add_box(parent, mats["plaster"], 20.6, 0, -13, 2.8, 1.0, 0.55, true, "concrete")
	_add_box(parent, mats["plaster"], 20.6, 2.5, -13, 2.8, 0.9, 0.55, true, "concrete")
	_add_box(parent, mats["plaster"], 24.5, 0, -13, 5.2, 3.4, 0.55, true, "concrete", Color(0.77, 0.70, 0.58))
	_add_box(parent, mats["window"], 14.5, 1.1, -12.7, 1.5, 1.3, 0.08, false)
	_add_box(parent, mats["window"], 24.5, 1.1, -12.7, 1.5, 1.3, 0.08, false)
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

	# Containers, SUV, poles, barrel, cover
	_add_box(parent, mats["container_r"], -10.5, 0, -9.5, 2.6, 2.5, 6.0, true, "metal", Color(0.56, 0.17, 0.13))
	_add_box(parent, mats["container_b"], -15.5, 0, -9.5, 2.6, 2.5, 5.4, true, "metal", Color(0.16, 0.29, 0.42))
	_add_box(parent, mats["container_g"], -10.5, 2.5, -9.5, 2.6, 2.4, 5.6, true, "metal")
	_add_box(parent, mats["container_b"], 10.5, 0, -8.5, 5.8, 2.4, 2.5, true, "metal", Color(0.16, 0.29, 0.42))
	_add_box(parent, mats["container_r"], 9.2, 0, 10.5, 2.5, 2.4, 6.2, true, "metal", Color(0.56, 0.17, 0.13))
	_add_box(parent, mats["container_g"], 13.8, 0, 12, 2.4, 2.3, 5.6, true, "metal", Color(0.27, 0.34, 0.21))
	_add_suv(parent, mats["container_g"], mats["window"], tire_mat, -2.3, -15.5)

	for pp in [Vector2(-6, -28), Vector2(6, -16), Vector2(-6, 16), Vector2(6, 28)]:
		_add_box(parent, mats["bark"], pp.x, 0, pp.y, 0.24, 7.2, 0.24, false)
		_add_box(parent, mats["bark"], pp.x, 6.6, pp.y, 2.0, 0.16, 0.16, false)

	_add_box(parent, mats["concrete"], 0, 0, -9.5, 4.2, 1.05, 0.65, true, "concrete", Color(0.59, 0.58, 0.53))
	_add_box(parent, mats["sandbag"], -5.8, 0, 6.8, 3.6, 1.02, 0.72, true, "sandbag")
	_add_box(parent, mats["sandbag"], 5.6, 0, 6.2, 3.2, 1.02, 0.72, true, "sandbag")
	_add_box(parent, mats["concrete"], -5.5, 0, -13.5, 2.8, 1.1, 0.65, true, "concrete")
	_add_box(parent, mats["concrete"], 0, 0, 12, 4.6, 1.1, 0.7, true, "concrete", Color(0.59, 0.58, 0.53))
	_add_box(parent, mats["wood"], -3.4, 0, 2.8, 1.25, 1.05, 1.25, true, "wood")
	_add_box(parent, mats["wood"], 3.8, 0, -2.5, 1.4, 1.1, 1.4, true, "wood")

	var brl_sb := StaticBody3D.new(); brl_sb.position = Vector3(5.2, 0.46, -1.6); brl_sb.set_meta("mat", "metal")
	var brl_mi := MeshInstance3D.new(); var brl_m := CylinderMesh.new(); brl_m.top_radius = 0.32; brl_m.bottom_radius = 0.32; brl_m.height = 0.92
	brl_mi.mesh = brl_m; brl_mi.material_override = mats["container_b"]; brl_sb.add_child(brl_mi)
	var brl_cs := CollisionShape3D.new(); var brl_cy := CylinderShape3D.new(); brl_cy.radius = 0.32; brl_cy.height = 0.92
	brl_cs.shape = brl_cy; brl_sb.add_child(brl_cs); parent.add_child(brl_sb)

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

	# Trees (all kept cleanly OFF the asphalt roads!)
	for tr in [
		[-40,-38,1.15],[-44,-14,1.3],[-42,10,1.05],[-43,32,1.25],
		[-12,-42,1.2],[6,-40,1.1],[24,-40,1.32],[42,-34,1.2],
		[40,-8,1.05],[42,14,1.25],[40,36,1.15],[12,38,1.28],
		[-4,38,1.05],[-6.8,-26,0.95],[18,6.8,0.9],[-22,6.8,1.0],
		[34,34,1.35],[-34,-7.0,0.95]
	]:
		_add_tree(parent, mats["bark"], mats["leaf"], tr[0], tr[1], tr[2])

	for b in [
		[-6.8,-4.8,1],[7,-5.2,1.1],[-8.5,14,1.2],[7.5,19,1.05],
		[-33,-12,1.3],[33,12,1.2],[-18,-36,1.4],[14,-35,1.3],
		[18,16,1],[-10,22,1.15],[29,-6,1]
	]:
		_add_bush(parent, mats["leaf"], b[0], b[1], b[2])

	# Single-draw-call MultiMeshInstance3D lush meadow grass tufts
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var q := QuadMesh.new()
	q.size = Vector2(0.92, 0.72)
	mm.mesh = q
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	var transforms: Array[Transform3D] = []
	for i in range(1800):
		if transforms.size() >= 900:
			break
		var gx := rng.randf_range(-(WORLD_HALF - 2.5), WORLD_HALF - 2.5)
		var gz := rng.randf_range(-(WORLD_HALF - 2.5), WORLD_HALF - 2.5)
		if absf(gx) < 5.5 or absf(gz) < 5.5: continue
		if gx > -37 and gx < -5 and gz > -36 and gz < -5: continue
		if gx > -37 and gx < -9 and gz > 7 and gz < 44: continue
		if gx > 9.5 and gx < 31 and gz > -28.5 and gz < -11.5: continue
		var h := rng.randf_range(0.75, 1.45)
		var a := rng.randf_range(0.0, PI)
		for k in range(2):
			var basis := Basis.from_euler(Vector3(0, a + k * 1.57, 0)).scaled(Vector3(rng.randf_range(0.85, 1.25), h, 1.0))
			transforms.append(Transform3D(basis, Vector3(gx, h * 0.32, gz)))
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mats["grass_card"]
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)
	return mmi
