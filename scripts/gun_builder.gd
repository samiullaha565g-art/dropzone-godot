class_name GunBuilder
extends RefCounted

static func _mat(col: Color, rough: float = 0.45, metal: float = 0.72) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m

static func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, node_name: String = "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if node_name != "":
		mi.name = node_name
	parent.add_child(mi)
	return mi

static func build(w_id: String, opts: Dictionary = {}) -> Node3D:
	var def: Dictionary = WeaponData.WEAPONS[w_id]
	var g := Node3D.new()
	g.name = "Gun_" + w_id

	var metal := _mat(def["color"], 0.42, 0.74)
	var steel := _mat(Color(0.11, 0.12, 0.13), 0.34, 0.86)
	var is_wood := w_id == "akm" or w_id == "k98" or w_id == "s1897"
	var wood := _mat(Color(0.42, 0.24, 0.12), 0.74, 0.0) if is_wood else _mat(def["accent"], 0.68, 0.08)

	# Forward is -Z
	_box(g, Vector3(0.056, 0.082, 0.34), Vector3(0, 0, 0), metal)
	_box(g, Vector3(0.040, 0.110, 0.058), Vector3(0, -0.075, 0.08), wood)
	_box(g, Vector3(0.048, 0.088, 0.25), Vector3(0, -0.015, 0.27), wood)

	var bl: float = float(def["length"]) - 0.34
	_box(g, Vector3(0.024, 0.024, bl), Vector3(0, 0.015, -(0.17 + bl * 0.5)), steel)
	_box(g, Vector3(0.014, 0.042, 0.022), Vector3(0, 0.042, -(0.16 + bl * 0.86)), steel)

	if opts.get("comp", false):
		_box(g, Vector3(0.040, 0.040, 0.095), Vector3(0, 0.015, -(0.17 + bl + 0.045)), steel)

	var ext: bool = opts.get("ext_mag", false)
	var grip: bool = opts.get("grip", false)
	if w_id == "m416":
		_box(g, Vector3(0.052, 0.062, 0.26), Vector3(0, 0.01, -0.22), metal)
		_box(g, Vector3(0.036, 0.038, 0.14), Vector3(0, 0.015, 0.19), steel)
		_box(g, Vector3(0.034, 0.21 if ext else 0.15, 0.066), Vector3(0, -0.095, -0.07), steel, "Mag")
		if grip:
			_box(g, Vector3(0.030, 0.095, 0.032), Vector3(0, -0.068, -0.22), steel)
	elif w_id == "akm":
		_box(g, Vector3(0.050, 0.052, 0.22), Vector3(0, -0.004, -0.22), wood)
		_box(g, Vector3(0.026, 0.024, 0.22), Vector3(0, 0.032, -0.22), steel)
		var mag := _box(g, Vector3(0.034, 0.22 if ext else 0.16, 0.068), Vector3(0, -0.095, -0.09), wood, "Mag")
		mag.rotation.x = -0.25
	elif w_id == "ump":
		_box(g, Vector3(0.052, 0.064, 0.16), Vector3(0, 0.008, -0.18), metal)
		_box(g, Vector3(0.034, 0.22 if ext else 0.16, 0.052), Vector3(0, -0.10, -0.07), steel, "Mag")
	elif w_id == "k98":
		_box(g, Vector3(0.046, 0.052, 0.44), Vector3(0, -0.008, -0.22), wood)
		var bolt := Node3D.new()
		bolt.name = "Bolt"
		var chrome := _mat(Color(0.74, 0.77, 0.80), 0.25, 0.90)
		_box(bolt, Vector3(0.068, 0.018, 0.022), Vector3(0.035, 0.032, 0.02), chrome)
		var knob := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.016
		sm.height = 0.032
		knob.mesh = sm
		knob.material_override = chrome
		knob.position = Vector3(0.072, 0.032, 0.02)
		bolt.add_child(knob)
		g.add_child(bolt)
	elif w_id == "s1897":
		_box(g, Vector3(0.024, 0.024, 0.42), Vector3(0, -0.018, -0.24), steel)
		_box(g, Vector3(0.054, 0.048, 0.18), Vector3(0, -0.022, -0.24), wood, "Pump")

	var scope_id: int = int(opts.get("scope_id", 1))
	if scope_id >= 4 or w_id == "k98":
		_box(g, Vector3(0.046, 0.046, 0.24), Vector3(0, 0.066, -0.01), steel)
		_box(g, Vector3(0.058, 0.058, 0.04), Vector3(0, 0.066, -0.13), steel)
	else:
		_box(g, Vector3(0.038, 0.036, 0.095), Vector3(0, 0.056, -0.02), steel)
		# Red dot glow lens
		var lens := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.026, 0.022, 0.004)
		lens.mesh = bm
		var lm := StandardMaterial3D.new()
		lm.albedo_color = Color(1.0, 0.22, 0.18)
		lm.emission_enabled = true
		lm.emission = Color(1.0, 0.22, 0.18)
		lm.emission_energy_multiplier = 2.0
		lens.material_override = lm
		lens.position = Vector3(0, 0.060, -0.02)
		g.add_child(lens)
	return g
