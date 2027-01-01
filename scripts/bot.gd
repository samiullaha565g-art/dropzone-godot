class_name BotController
extends Node3D

signal bot_hit(bot, dmg: int, is_head: bool, killed: bool, pos: Vector3)

var kind := "bot" # "bot" or "dummy"
var home_pos := Vector3.ZERO
var patrol_rx := 4.0
var patrol_rz := 3.0
var patrol_phase := 0.0
var hp := 100
var max_hp := 100
var alive := true
var helmet := 1
var vest := 1
var fire_cd := 1.8
var death_anim := 0.0
var respawn_timer := 0.0
var tint := Color(0.65, 0.31, 0.27)

var rig: SoldierRig
var body_area: Area3D
var head_area: Area3D
var solid_body: StaticBody3D

var player_ref: Node3D = null
var ballistics_ref: Ballistics = null
var bots_fire_back := false

func setup(p_kind: String, pos: Vector3, rx: float, rz: float, p_helmet: int, p_vest: int, p_tint: Color, avatar_idx: int = 1) -> void:
	kind = p_kind
	home_pos = pos
	position = pos
	patrol_rx = rx
	patrol_rz = rz
	patrol_phase = randf() * TAU
	helmet = p_helmet
	vest = p_vest
	tint = p_tint
	fire_cd = randf_range(1.4, 2.8)

	rig = SoldierRig.new()
	rig.setup(avatar_idx, tint, false)
	add_child(rig)
	if kind == "bot":
		rig.attach_weapon(GunBuilder.build("akm"), "akm")

	# Solid body collider on layer 8 so player physically collides with bots (bullets ignore layer 8!)
	solid_body = StaticBody3D.new()
	solid_body.collision_layer = 8
	solid_body.collision_mask = 0
	var scs := CollisionShape3D.new()
	var scap := CapsuleShape3D.new()
	scap.radius = 0.34; scap.height = 1.72
	scs.shape = scap; scs.position = Vector3(0, 0.86, 0)
	solid_body.add_child(scs)
	add_child(solid_body)

	# Body hitbox Area3D on layer 2 (targeted strictly by player bullets)
	body_area = Area3D.new()
	body_area.collision_layer = 2
	body_area.collision_mask = 0
	body_area.set_meta("bot", self)
	body_area.set_meta("is_head", false)
	var bcs := CollisionShape3D.new()
	var bbs := BoxShape3D.new()
	bbs.size = Vector3(0.62, 1.38, 0.62)
	bcs.shape = bbs
	bcs.position = Vector3(0, 0.72, 0)
	body_area.add_child(bcs)
	add_child(body_area)

	# Head hitbox Area3D on layer 2
	head_area = Area3D.new()
	head_area.collision_layer = 2
	head_area.collision_mask = 0
	head_area.set_meta("bot", self)
	head_area.set_meta("is_head", true)
	var hcs := CollisionShape3D.new()
	var hbs := BoxShape3D.new()
	hbs.size = Vector3(0.42, 0.42, 0.42)
	hcs.shape = hbs
	hcs.position = Vector3(0, 1.62, 0)
	head_area.add_child(hcs)
	add_child(head_area)

	if kind == "dummy":
		rotation.y = PI

func take_damage(dmg: int, is_head: bool, hit_pos: Vector3) -> void:
	if not alive:
		return
	hp -= dmg
	var killed := hp <= 0
	if killed:
		alive = false
		death_anim = 0.01
		respawn_timer = 3.2 if kind == "dummy" else 6.2
		body_area.monitoring = false; body_area.monitorable = false
		head_area.monitoring = false; head_area.monitorable = false
		if solid_body: solid_body.collision_layer = 0
	emit_signal("bot_hit", self, dmg, is_head, killed, hit_pos)

func _physics_process(delta: float) -> void:
	if not alive:
		if death_anim < 1.0:
			death_anim = minf(1.0, death_anim + delta * 2.5)
			rig.rotation.x = -death_anim * 1.48
			rig.position.y = death_anim * 0.14
		respawn_timer -= delta
		if respawn_timer <= 0.0:
			alive = true
			death_anim = 0.0
			hp = max_hp
			position = home_pos
			rig.rotation.x = 0.0
			rig.position.y = 0.0
			body_area.monitoring = true; body_area.monitorable = true
			head_area.monitoring = true; head_area.monitorable = true
			if solid_body: solid_body.collision_layer = 8
		return

	var moving := false
	if kind == "bot":
		patrol_phase += delta * 0.62
		var target := Vector3(
			home_pos.x + sin(patrol_phase) * patrol_rx,
			home_pos.y,
			home_pos.z + cos(patrol_phase * 0.7) * patrol_rz
		)
		var diff := target - position
		diff.y = 0.0
		var d := diff.length()
		if d > 0.18:
			position += diff.normalized() * minf(d, 2.25 * delta)
			moving = true
		position.y = WorldBuilder.terrain_height(position.x, position.z)
		if player_ref:
			var to_p := player_ref.global_position - global_position
			to_p.y = 0.0
			if to_p.length() > 0.2:
				rotation.y = atan2(-to_p.x, -to_p.z)
			if bots_fire_back and ballistics_ref and to_p.length() < 36.0:
				fire_cd -= delta
				if fire_cd <= 0.0:
					var ox := global_position + Vector3(0, 1.45, 0)
					var dir := (player_ref.global_position + Vector3(0, 1.25, 0) - ox).normalized()
					dir += Vector3(randf_range(-0.04, 0.04), randf_range(-0.02, 0.04), randf_range(-0.04, 0.04))
					SFX.play_3d("ump", ox, -10.0, 55.0)
					ballistics_ref.spawn_bullet(ox, dir, {"vel": 85.0, "grav": 12.0, "drag": 0.15, "dmg": 10.0, "head_mult": 1.3}, "bot")
					fire_cd = randf_range(0.95, 1.8)
	rig.update_locomotion(2.25 if moving else 0.0, false, 0, delta)
