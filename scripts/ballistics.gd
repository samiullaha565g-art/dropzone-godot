class_name Ballistics
extends Node3D

var drop_scale := 1.0
var bullets: Array[Dictionary] = []
var tracers: Array[Dictionary] = []
var particles: Array[Dictionary] = []
var smokes: Array[Dictionary] = []
var flashes: Array[Dictionary] = []
var casings: Array[Dictionary] = []
var grenades: Array[Dictionary] = []

var _c_mesh := CylinderMesh.new()
var _g_mesh := SphereMesh.new()
var _q_mesh := QuadMesh.new()
var _t_mat_player := StandardMaterial3D.new()
var _t_mat_bot := StandardMaterial3D.new()
var _g_mat := StandardMaterial3D.new()
var _flash_tex: Texture2D = null
var _smoke_tex: Texture2D = null
var _spark_tex: Texture2D = null
var _flash_light: OmniLight3D = null
var _flash_light_timer := 0.0

var main_ref: Node = null

func _ready() -> void:
	_c_mesh.top_radius = 0.013; _c_mesh.bottom_radius = 0.013; _c_mesh.height = 0.05; _c_mesh.radial_segments = 6
	_g_mesh.radius = 0.09; _g_mesh.height = 0.18
	_q_mesh.size = Vector2(1.0, 1.0)
	_t_mat_player.albedo_color = Color(1.0, 0.90, 0.45, 0.92); _t_mat_player.emission_enabled = true; _t_mat_player.emission = Color(1.0, 0.80, 0.30); _t_mat_player.emission_energy_multiplier = 3.2; _t_mat_player.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; _t_mat_player.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_t_mat_bot.albedo_color = Color(1.0, 0.40, 0.18, 0.90); _t_mat_bot.emission_enabled = true; _t_mat_bot.emission = Color(1.0, 0.35, 0.15); _t_mat_bot.emission_energy_multiplier = 2.6; _t_mat_bot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; _t_mat_bot.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_g_mat.albedo_color = Color(0.28, 0.36, 0.23); _g_mat.roughness = 0.72

	if ResourceLoader.exists("res://assets/vfx/muzzle_flash.png"): _flash_tex = load("res://assets/vfx/muzzle_flash.png")
	if ResourceLoader.exists("res://assets/vfx/smoke_puff.png"): _smoke_tex = load("res://assets/vfx/smoke_puff.png")
	if ResourceLoader.exists("res://assets/vfx/spark.png"): _spark_tex = load("res://assets/vfx/spark.png")

	_flash_light = OmniLight3D.new()
	_flash_light.light_color = Color(1.0, 0.72, 0.32)
	_flash_light.light_energy = 3.2
	_flash_light.omni_range = 6.5
	_flash_light.visible = false
	add_child(_flash_light)

func _make_billboard_mat(tex: Texture2D, col: Color, additive: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.albedo_color = col
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.no_depth_test = false
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return m

func spawn_muzzle_vfx(pos: Vector3, dir: Vector3, scale_mult: float = 1.0) -> void:
	var d := dir.normalized()
	# 1. Fiery multi-spike additive muzzle flash billboards
	if _flash_tex:
		for k in range(2):
			var mi := MeshInstance3D.new()
			mi.mesh = _q_mesh
			mi.material_override = _make_billboard_mat(_flash_tex, Color(1.0, 0.88, 0.62, 0.96), true)
			mi.position = pos + d * (0.06 + float(k) * 0.14)
			mi.scale = Vector3.ONE * (randf_range(0.38, 0.56) * scale_mult * (1.0 - float(k) * 0.25))
			mi.rotation.z = randf() * TAU
			add_child(mi)
			flashes.append({"node": mi, "life": 0.052, "max_life": 0.052})
	# Brief warm OmniLight3D illuminating shooter & nearby cover
	if _flash_light:
		_flash_light.position = pos + d * 0.18
		_flash_light.visible = true
		_flash_light_timer = 0.042
	# 2. Realistic billowing muzzle gun-smoke puffs rising & drifting outward
	if _smoke_tex:
		for i in range(3):
			var sm := MeshInstance3D.new()
			sm.mesh = _q_mesh
			var col := Color(0.86, 0.84, 0.80, randf_range(0.36, 0.52))
			sm.material_override = _make_billboard_mat(_smoke_tex, col, false)
			sm.position = pos + d * (0.08 + float(i) * 0.14)
			var s0 := randf_range(0.18, 0.28) * scale_mult
			sm.scale = Vector3.ONE * s0
			sm.rotation.z = randf() * TAU
			add_child(sm)
			smokes.append({
				"node": sm,
				"vel": d * randf_range(1.2, 2.8) + Vector3(randf_range(-0.35, 0.35), randf_range(0.45, 1.15), randf_range(-0.35, 0.35)),
				"s0": s0, "s1": s0 * randf_range(3.2, 4.6),
				"alpha0": col.a,
				"life": randf_range(0.38, 0.68), "max_life": 0.68
			})

func spawn_smoke_plume(pos: Vector3, count: int, col: Color, size_base: float, speed: float, dur: float) -> void:
	if _smoke_tex == null: return
	for i in range(count):
		var sm := MeshInstance3D.new()
		sm.mesh = _q_mesh
		var c := Color(col.r, col.g, col.b, col.a * randf_range(0.7, 1.0))
		sm.material_override = _make_billboard_mat(_smoke_tex, c, false)
		sm.position = pos + Vector3(randf_range(-0.2, 0.2), randf_range(0.0, 0.2), randf_range(-0.2, 0.2))
		sm.scale = Vector3.ONE * size_base
		sm.rotation.z = randf() * TAU
		add_child(sm)
		smokes.append({
			"node": sm,
			"vel": Vector3(randf_range(-speed, speed), randf_range(0.7, speed * 1.4), randf_range(-speed, speed)),
			"s0": size_base, "s1": size_base * randf_range(2.8, 4.2),
			"alpha0": c.a,
			"life": dur * randf_range(0.75, 1.1), "max_life": dur * 1.1
		})

func spawn_bullet(origin: Vector3, dir: Vector3, def: Dictionary, owner_tag: String) -> void:
	var d := dir.normalized()
	bullets.append({
		"pos": origin,
		"prev": origin,
		"vel": d * float(def["vel"]),
		"grav": float(def["grav"]) * drop_scale,
		"drag": float(def["drag"]),
		"dmg": float(def["dmg"]),
		"head_mult": float(def["head_mult"]),
		"owner": owner_tag,
		"life": 2.2
	})

func spawn_casing(origin: Vector3, right_vec: Vector3, shell_col: Color) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _c_mesh
	var m := StandardMaterial3D.new()
	m.albedo_color = shell_col; m.metallic = 0.88; m.roughness = 0.24
	mi.material_override = m
	mi.position = origin
	add_child(mi)
	casings.append({
		"node": mi,
		"vel": right_vec * randf_range(2.4, 3.8) + Vector3(randf_range(-0.4, 0.4), randf_range(2.1, 3.2), randf_range(-0.4, 0.4)),
		"vr": randf_range(12.0, 22.0),
		"bounced": false,
		"life": 2.2
	})

func spawn_grenade(origin: Vector3, fwd: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _g_mesh
	mi.material_override = _g_mat
	mi.position = origin
	add_child(mi)
	grenades.append({
		"node": mi,
		"vel": fwd.normalized() * 18.5 + Vector3(0, 5.8, 0),
		"fuse": 2.2
	})

func spawn_burst(pos: Vector3, col: Color, count: int) -> void:
	var mat := _make_billboard_mat(_spark_tex, col, true) if _spark_tex else StandardMaterial3D.new()
	if not _spark_tex:
		mat.albedo_color = col; mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for i in range(count):
		var mi := MeshInstance3D.new()
		mi.mesh = _q_mesh
		mi.material_override = mat
		mi.position = pos
		mi.scale = Vector3.ONE * randf_range(0.08, 0.20)
		add_child(mi)
		particles.append({
			"node": mi,
			"vel": Vector3(randf_range(-4.0, 4.0), randf_range(1.6, 5.2), randf_range(-4.0, 4.0)),
			"life": randf_range(0.18, 0.36)
		})

func _spawn_tracer(a: Vector3, b: Vector3, is_player: bool) -> void:
	var dist := a.distance_to(b)
	if dist < 0.10: return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.022, 0.022, minf(dist, 5.5))
	mi.mesh = bm
	mi.material_override = _t_mat_player if is_player else _t_mat_bot
	mi.position = (a + b) * 0.5
	mi.look_at(b, Vector3.UP)
	add_child(mi)
	tracers.append({"node": mi, "life": 0.075, "max_life": 0.075})

func clear_all() -> void:
	bullets.clear()
	for arr in [tracers, particles, smokes, flashes, casings, grenades]:
		for item in arr:
			if is_instance_valid(item["node"]):
				item["node"].queue_free()
		arr.clear()

func _physics_process(delta: float) -> void:
	if _flash_light_timer > 0.0:
		_flash_light_timer -= delta
		if _flash_light_timer <= 0.0 and _flash_light:
			_flash_light.visible = false

	var space := get_world_3d().direct_space_state
	for i in range(bullets.size() - 1, -1, -1):
		var b: Dictionary = bullets[i]
		b["prev"] = b["pos"]
		var v: Vector3 = b["vel"]
		v.y -= float(b["grav"]) * delta
		v *= exp(-float(b["drag"]) * delta)
		b["vel"] = v
		var next_pos: Vector3 = b["pos"] + v * delta
		b["pos"] = next_pos
		b["life"] = float(b["life"]) - delta

		# Strict collision masks: World=1, Bots=2, Player=4 (shooter can NEVER hit self!)
		var q := PhysicsRayQueryParameters3D.create(b["prev"], next_pos)
		q.collide_with_areas = true
		q.collide_with_bodies = true
		q.collision_mask = (1 | 2) if b["owner"] == "player" else (1 | 4)
		var hit := space.intersect_ray(q)
		if hit:
			var hp: Vector3 = hit["position"]
			var hn: Vector3 = hit["normal"]
			var col_obj: Object = hit["collider"]
			_spawn_tracer(b["prev"], hp, b["owner"] == "player")
			var handled := false
			if b["owner"] == "player" and col_obj and col_obj.has_meta("bot"):
				var bot = col_obj.get_meta("bot")
				var is_head: bool = bool(col_obj.get_meta("is_head", false))
				if bot and bot.alive:
					var mult: float = float(b["head_mult"]) if is_head else 1.0
					var armor: int = bot.helmet if is_head else bot.vest
					var red: float = 0.45 if armor == 3 else (0.30 if armor == 2 else (0.16 if armor == 1 else 0.0))
					var dmg := maxi(5, int(round(float(b["dmg"]) * mult * (1.0 - red))))
					bot.take_damage(dmg, is_head, hp)
					spawn_burst(hp, Color(1.0, 0.24, 0.18) if is_head else Color(1.0, 0.78, 0.28), 7)
					spawn_smoke_plume(hp, 2, Color(0.75, 0.20, 0.16, 0.45) if is_head else Color(0.78, 0.74, 0.68, 0.35), 0.18, 0.7, 0.38)
					handled = true
			elif b["owner"] == "bot" and col_obj and col_obj.has_meta("is_player"):
				if main_ref and main_ref.has_method("damage_player"):
					main_ref.damage_player(int(b["dmg"]))
				handled = true
			if not handled:
				var mtag: String = str(col_obj.get_meta("mat", "concrete")) if col_obj else "concrete"
				var is_metal := mtag == "metal" or mtag.begins_with("container")
				SFX.play_3d("impact_metal" if is_metal else "impact_dirt", hp, -8.0)
				spawn_burst(hp + hn * 0.04, Color(1.0, 0.80, 0.32) if is_metal else Color(0.95, 0.88, 0.74), 7 if is_metal else 4)
				spawn_smoke_plume(hp + hn * 0.06, 2, Color(0.72, 0.68, 0.60, 0.42), 0.22, 0.85, 0.55)
			bullets.remove_at(i)
			continue

		_spawn_tracer(b["prev"], next_pos, b["owner"] == "player")
		if float(b["life"]) <= 0.0 or next_pos.y < -2.0:
			bullets.remove_at(i)

	for i in range(flashes.size() - 1, -1, -1):
		var fl: Dictionary = flashes[i]
		fl["life"] = float(fl["life"]) - delta
		if float(fl["life"]) <= 0.0:
			fl["node"].queue_free()
			flashes.remove_at(i)

	for i in range(smokes.size() - 1, -1, -1):
		var sm: Dictionary = smokes[i]
		sm["life"] = float(sm["life"]) - delta
		var t := 1.0 - maxf(0.0, float(sm["life"]) / maxf(0.01, float(sm["max_life"])))
		var n: MeshInstance3D = sm["node"]
		n.position += (sm["vel"] as Vector3) * delta
		sm["vel"] = (sm["vel"] as Vector3) * exp(-2.8 * delta) + Vector3(0, 0.35 * delta, 0)
		var sc := lerpf(float(sm["s0"]), float(sm["s1"]), t)
		n.scale = Vector3.ONE * sc
		var mat := n.material_override as StandardMaterial3D
		if mat:
			mat.albedo_color.a = float(sm["alpha0"]) * (1.0 - t)
		if float(sm["life"]) <= 0.0:
			n.queue_free()
			smokes.remove_at(i)

	for i in range(casings.size() - 1, -1, -1):
		var c: Dictionary = casings[i]
		c["life"] = float(c["life"]) - delta
		var v: Vector3 = c["vel"]
		v.y -= 18.0 * delta
		var n: MeshInstance3D = c["node"]
		n.position += v * delta
		n.rotate_x(float(c["vr"]) * delta)
		n.rotate_z(float(c["vr"]) * 0.6 * delta)
		if n.position.y < 0.03:
			n.position.y = 0.03
			v.y = -v.y * 0.42
			v.x *= 0.62; v.z *= 0.62
			c["vr"] = float(c["vr"]) * 0.5
			if not c["bounced"]:
				c["bounced"] = true
				SFX.play("shell_ping", -14.0)
		c["vel"] = v
		if float(c["life"]) <= 0.0:
			n.queue_free()
			casings.remove_at(i)

	for i in range(tracers.size() - 1, -1, -1):
		var tr: Dictionary = tracers[i]
		tr["life"] = float(tr["life"]) - delta
		if float(tr["life"]) <= 0.0:
			tr["node"].queue_free()
			tracers.remove_at(i)

	for i in range(particles.size() - 1, -1, -1):
		var p: Dictionary = particles[i]
		p["life"] = float(p["life"]) - delta
		var v: Vector3 = p["vel"]
		v.y -= 12.0 * delta
		var n: MeshInstance3D = p["node"]
		n.position += v * delta
		if n.position.y < 0.05:
			n.position.y = 0.05
			v.y *= -0.3
		p["vel"] = v
		if float(p["life"]) <= 0.0:
			n.queue_free()
			particles.remove_at(i)

	for i in range(grenades.size() - 1, -1, -1):
		var g: Dictionary = grenades[i]
		g["fuse"] = float(g["fuse"]) - delta
		var v: Vector3 = g["vel"]
		v.y -= 21.0 * delta
		var n: MeshInstance3D = g["node"]
		n.position += v * delta
		if n.position.y < 0.14:
			n.position.y = 0.14
			v.y = -v.y * 0.42
			v.x *= 0.68; v.z *= 0.68
		g["vel"] = v
		if float(g["fuse"]) <= 0.0:
			SFX.play_3d("boom", n.position, 2.0, 120.0)
			spawn_muzzle_vfx(n.position + Vector3(0, 0.5, 0), Vector3.UP, 3.8)
			spawn_burst(n.position + Vector3(0, 0.35, 0), Color(1.0, 0.62, 0.18), 22)
			spawn_smoke_plume(n.position + Vector3(0, 0.45, 0), 10, Color(0.22, 0.20, 0.18, 0.72), 0.75, 2.4, 1.45)
			if main_ref and main_ref.has_method("on_explosion"):
				main_ref.on_explosion(n.position)
			n.queue_free()
			grenades.remove_at(i)
