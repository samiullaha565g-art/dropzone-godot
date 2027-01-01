class_name Ballistics
extends Node3D

var drop_scale := 1.0
var bullets: Array[Dictionary] = []
var tracers: Array[Dictionary] = []
var particles: Array[Dictionary] = []
var casings: Array[Dictionary] = []
var grenades: Array[Dictionary] = []

var _p_mesh := BoxMesh.new()
var _c_mesh := CylinderMesh.new()
var _g_mesh := SphereMesh.new()
var _t_mat_player := StandardMaterial3D.new()
var _t_mat_bot := StandardMaterial3D.new()
var _g_mat := StandardMaterial3D.new()

var main_ref: Node = null

func _ready() -> void:
	_p_mesh.size = Vector3(0.07, 0.07, 0.07)
	_c_mesh.top_radius = 0.013; _c_mesh.bottom_radius = 0.013; _c_mesh.height = 0.05; _c_mesh.radial_segments = 6
	_g_mesh.radius = 0.09; _g_mesh.height = 0.18
	_t_mat_player.albedo_color = Color(1.0, 0.92, 0.48); _t_mat_player.emission_enabled = true; _t_mat_player.emission = Color(1.0, 0.85, 0.38); _t_mat_player.emission_energy_multiplier = 2.6; _t_mat_player.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; _t_mat_player.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_t_mat_bot.albedo_color = Color(1.0, 0.42, 0.22); _t_mat_bot.emission_enabled = true; _t_mat_bot.emission = Color(1.0, 0.38, 0.18); _t_mat_bot.emission_energy_multiplier = 2.2; _t_mat_bot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; _t_mat_bot.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_g_mat.albedo_color = Color(0.28, 0.36, 0.23); _g_mat.roughness = 0.72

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
		"life": 1.9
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
		"vel": right_vec * randf_range(2.6, 4.0) + Vector3(randf_range(-0.5, 0.5), randf_range(2.2, 3.4), randf_range(-0.5, 0.5)),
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
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col; mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for i in range(count):
		var mi := MeshInstance3D.new()
		mi.mesh = _p_mesh
		mi.material_override = mat
		mi.position = pos
		mi.scale = Vector3.ONE * randf_range(0.6, 1.45)
		add_child(mi)
		particles.append({
			"node": mi,
			"vel": Vector3(randf_range(-3.5, 3.5), randf_range(1.4, 4.8), randf_range(-3.5, 3.5)),
			"life": randf_range(0.22, 0.44)
		})

func _spawn_tracer(a: Vector3, b: Vector3, is_player: bool) -> void:
	var dist := a.distance_to(b)
	if dist < 0.08: return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.028, 0.028, dist)
	mi.mesh = bm
	mi.material_override = _t_mat_player if is_player else _t_mat_bot
	mi.position = (a + b) * 0.5
	mi.look_at(b, Vector3.UP)
	add_child(mi)
	tracers.append({"node": mi, "life": 0.085, "max_life": 0.085})

func clear_all() -> void:
	bullets.clear()
	for arr in [tracers, particles, casings, grenades]:
		for item in arr:
			if is_instance_valid(item["node"]):
				item["node"].queue_free()
		arr.clear()

func _physics_process(delta: float) -> void:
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

		var q := PhysicsRayQueryParameters3D.create(b["prev"], next_pos)
		q.collide_with_areas = true
		q.collide_with_bodies = true
		var hit := space.intersect_ray(q)
		if hit:
			var hp: Vector3 = hit["position"]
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
					spawn_burst(hp, Color(0.95, 0.20, 0.18) if is_head else Color(0.92, 0.72, 0.28), 6)
					handled = true
			elif b["owner"] == "bot" and col_obj and col_obj.has_meta("is_player"):
				if main_ref and main_ref.has_method("damage_player"):
					main_ref.damage_player(int(b["dmg"]))
				handled = true
			if not handled:
				var mtag: String = str(col_obj.get_meta("mat", "concrete")) if col_obj else "concrete"
				var is_metal := mtag == "metal" or mtag.begins_with("container")
				SFX.play_3d("impact_metal" if is_metal else "impact_dirt", hp, -8.0)
				spawn_burst(hp, Color(1.0, 0.76, 0.24) if is_metal else Color(0.76, 0.72, 0.66), 5)
			bullets.remove_at(i)
			continue

		_spawn_tracer(b["prev"], next_pos, b["owner"] == "player")
		if float(b["life"]) <= 0.0 or next_pos.y < -2.0:
			bullets.remove_at(i)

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
		var t: Dictionary = tracers[i]
		t["life"] = float(t["life"]) - delta
		var n: MeshInstance3D = t["node"]
		if float(t["life"]) <= 0.0:
			n.queue_free()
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
			spawn_burst(n.position + Vector3(0, 0.3, 0), Color(1.0, 0.62, 0.16), 20)
			spawn_burst(n.position + Vector3(0, 0.5, 0), Color(0.28, 0.28, 0.28), 12)
			if main_ref and main_ref.has_method("on_explosion"):
				main_ref.on_explosion(n.position)
			n.queue_free()
			grenades.remove_at(i)
