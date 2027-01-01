class_name PlayerController
extends CharacterBody3D

signal hud_dirty
signal feed_msg(text: String, kind: String)

# Settings
var speed_scale := 1.05
var accel_scale := 1.40
var recoil_scale := 0.65
var look_sens := 1.0
var ads_sens := 0.65
var auto_loot := true
var peek_open_scope := false
var camera_mode := "TPP"

# Camera & Rig nodes
var rig: SoldierRig
var spring_arm: SpringArm3D
var camera: Camera3D
var fpp_weapon_root: Node3D
var fpp_gun_node: Node3D = null
var fpp_gun_key := ""
var tpp_gun_key := ""
var muzzle_flash: MeshInstance3D
var hitbox_area: Area3D
var body_col: CollisionShape3D

# State
var yaw := 0.0
var pitch := -0.04
var body_yaw := 0.0
var free_look_yaw := 0.0
var free_look_pitch := 0.0
var free_looking := false

var stance := "STAND" # STAND, CROUCH, PRONE
var eye_h := 1.66
var lean := 0.0
var lean_target := 0.0
var auto_run := false
var sprinting := false
var coyote := 0.0
var jump_buf := 0.0
var was_grounded := true
var land_dip := 0.0
var walk_phase := 0.0
var step_accum := 0.0

var ads_held := false
var ads_blend := 0.0
var fov_cur := 64.0
var fire_held := false
var semi_released := true
var fire_cd := 0.0
var fire_aim_timer := 0.0
var reload_timer := 0.0
var reload_dur := 1.0
var reload_stage := 0
var bolt_timer := 0.0
var bolt_dur := 0.7
var bolt_sounded := false
var swap_timer := 0.0
var recoil_pitch := 0.0
var recoil_yaw := 0.0
var spread_cur := 0.0
var gun_kick := 0.0
var cam_shake := 0.0
var muzzle_timer := 0.0
var hurt_flash := 0.0
var vault_timer := 0.0
var strafe_lean := 0.0
var _turn_dir := 0
var _turn_cd := 0.0
var jump_mode := 0
var current_surface := "grass"

var hp := 100.0
var boost := 0.0
var alive := true
var helmet := 1
var vest := 1
var kills := 0
var slots: Array = [null, null]
var active_slot := 0
var ammo := {"556": 120, "762": 60, "9mm": 90, "12g": 20}
var owned_scopes: Array[int] = [1, 2, 4]
var scope_idx := 0
var heals := 2
var drinks := 2
var frags := 3
var anim_label := "IDLE"

# External input state (populated by HUD multitouch + desktop keys)
var joy_vec := Vector2.ZERO
var joy_active := false
var game_started := false
var settings_open := false
var ballistics: Ballistics = null
var _mouse_drag := false

func _ready() -> void:
	set_meta("is_player", true)
	collision_layer = 4
	collision_mask = 1 | 8
	body_col = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.36
	cap.height = 1.78
	body_col.shape = cap
	body_col.position.y = 0.89
	add_child(body_col)

	# Player hit Area3D on layer 4 (targeted strictly by enemy bot bullets!)
	hitbox_area = Area3D.new()
	hitbox_area.collision_layer = 4
	hitbox_area.collision_mask = 0
	hitbox_area.set_meta("is_player", true)
	var hcs := CollisionShape3D.new()
	var hcap := CapsuleShape3D.new()
	hcap.radius = 0.38; hcap.height = 1.76
	hcs.shape = hcap; hcs.position.y = 0.88
	hitbox_area.add_child(hcs)
	add_child(hitbox_area)

	rig = SoldierRig.new()
	rig.setup(0, Color(1, 1, 1), true)
	rig.foot_stepped.connect(_on_foot_stepped)
	add_child(rig)

	spring_arm = SpringArm3D.new()
	spring_arm.spring_length = 3.55
	spring_arm.margin = 0.25
	spring_arm.collision_mask = 1
	spring_arm.add_excluded_object(get_rid())
	add_child(spring_arm)

	camera = Camera3D.new()
	camera.fov = 64.0
	camera.near = 0.08
	camera.far = 280.0
	get_parent().call_deferred("add_child", camera)

	fpp_weapon_root = Node3D.new()
	camera.add_child(fpp_weapon_root)

	muzzle_flash = MeshInstance3D.new()
	var sm := SphereMesh.new(); sm.radius = 0.14; sm.height = 0.28
	muzzle_flash.mesh = sm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(1.0, 0.88, 0.48); fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	muzzle_flash.material_override = fm
	muzzle_flash.visible = false
	get_parent().call_deferred("add_child", muzzle_flash)

	reset_player()

func reset_player() -> void:
	global_position = Vector3(0, 0.05, 3.5)
	velocity = Vector3.ZERO
	yaw = 0.0; body_yaw = 0.0; pitch = -0.04
	free_look_yaw = 0.0; free_look_pitch = 0.0; free_looking = false
	stance = "STAND"; eye_h = 1.66
	lean = 0.0; lean_target = 0.0
	auto_run = false; ads_held = false; ads_blend = 0.0
	fire_held = false; semi_released = true
	reload_timer = 0.0; bolt_timer = 0.0; swap_timer = 0.0
	recoil_pitch = 0.0; recoil_yaw = 0.0; spread_cur = 0.0; land_dip = 0.0
	hp = 100.0; boost = 0.0; alive = true; hurt_flash = 0.0
	helmet = 1; vest = 1; kills = 0
	slots = [WeaponData.make_instance("m416"), WeaponData.make_instance("k98")]
	active_slot = 0
	ammo = {"556": 120, "762": 60, "9mm": 90, "12g": 20}
	owned_scopes = [1, 2, 4]; scope_idx = 0
	heals = 2; drinks = 2; frags = 3
	tpp_gun_key = ""; fpp_gun_key = ""
	emit_signal("hud_dirty")

func apply_look(dx: float, dy: float, base: float = 0.0044) -> void:
	var af := 1.0 + (ads_sens - 1.0) * ads_blend
	var sf: float = (float(WeaponData.SCOPES[scope_idx]["fov"]) / 56.0) if ads_blend > 0.4 else 1.0
	var s := base * look_sens * af * maxf(0.28, sf)
	if free_looking and camera_mode == "TPP" and ads_blend < 0.3:
		free_look_yaw -= dx * s * 1.3
		free_look_pitch = clampf(free_look_pitch - dy * s, -0.8, 0.8)
	else:
		yaw -= dx * s
		pitch = clampf(pitch - dy * s, -1.22, 1.22)

func toggle_stance(target: String) -> void:
	if not is_on_floor():
		return # guard against mid-air crouch/prone
	stance = "STAND" if stance == target else target
	if stance != "STAND":
		auto_run = false

func toggle_lean(dir: int) -> void:
	lean_target = 0.0 if lean_target == float(dir) else float(dir)
	if peek_open_scope:
		ads_held = (lean_target != 0.0)
	emit_signal("hud_dirty")

func toggle_cam() -> void:
	camera_mode = "FPP" if camera_mode == "TPP" else "TPP"
	emit_signal("hud_dirty")

func select_slot(i: int) -> void:
	if active_slot == i:
		if slots[i] != null:
			cycle_fire_mode()
		return
	active_slot = i
	reload_timer = 0.0; bolt_timer = 0.0; swap_timer = 0.28
	emit_signal("hud_dirty")

func cycle_fire_mode() -> void:
	var w = slots[active_slot]
	if w == null: return
	var modes: Array = WeaponData.WEAPONS[w["id"]]["modes"]
	if modes.size() > 1:
		w["mode_idx"] = (int(w["mode_idx"]) + 1) % modes.size()
		emit_signal("feed_msg", "%s → %s" % [WeaponData.WEAPONS[w["id"]]["name"], modes[w["mode_idx"]]], "")
		emit_signal("hud_dirty")

func cycle_scope(d: int = 1) -> void:
	if owned_scopes.size() <= 1: return
	scope_idx = (scope_idx + d + owned_scopes.size()) % owned_scopes.size()
	emit_signal("hud_dirty")

func start_reload() -> void:
	var w = slots[active_slot]
	if w == null or reload_timer > 0.0: return
	var def: Dictionary = WeaponData.WEAPONS[w["id"]]
	var cap := WeaponData.mag_cap(w)
	if int(w["ammo"]) >= cap or int(ammo.get(def["ammo_type"], 0)) <= 0:
		return
	reload_dur = float(def["reload"])
	reload_timer = reload_dur
	reload_stage = 0
	bolt_timer = 0.0
	SFX.play("rel_out", -5.0)

func use_heal() -> void:
	if heals <= 0 or hp >= 99.0: return
	heals -= 1; hp = minf(100.0, hp + 55.0)
	SFX.play("pickup", -4.0)
	emit_signal("feed_msg", "First Aid (+55 HP)", "loot")
	emit_signal("hud_dirty")

func use_drink() -> void:
	if drinks <= 0: return
	drinks -= 1; boost = minf(100.0, boost + 45.0)
	SFX.play("pickup", -4.0)
	emit_signal("feed_msg", "Energy Drink (+45)", "loot")
	emit_signal("hud_dirty")

func throw_grenade() -> void:
	if frags <= 0 or ballistics == null: return
	frags -= 1
	var fwd := _cam_forward(false)
	var eye := _eye_pos()
	ballistics.spawn_grenade(eye + fwd * 0.7 - Vector3(0, 0.12, 0), fwd)
	emit_signal("feed_msg", "Frag out!", "")
	emit_signal("hud_dirty")

func request_jump() -> void:
	jump_buf = 0.14

func _do_jump() -> void:
	if stance != "STAND":
		stance = "STAND"
		return
	var spd_xz := Vector2(velocity.x, velocity.z).length()
	jump_mode = 2 if (sprinting or spd_xz > 5.3) else (1 if spd_xz > 0.45 else 0)
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var space := get_world_3d().direct_space_state
	var q_low := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 0.55, 0), global_position + Vector3(0, 0.55, 0) + fwd * 1.15)
	q_low.collision_mask = 1
	q_low.exclude = [get_rid()]
	var q_high := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.55, 0), global_position + Vector3(0, 1.55, 0) + fwd * 1.25)
	q_high.collision_mask = 1
	q_high.exclude = [get_rid()]
	if space.intersect_ray(q_low) and not space.intersect_ray(q_high):
		# ALS-style low-cover Vault / Mantle!
		velocity.y = 6.9
		velocity += fwd * 4.2
		vault_timer = 0.42
		SFX.play_step(_detect_ground_material(), -7.0)
	else:
		velocity.y = 7.6
	coyote = 0.0
	jump_buf = 0.0

func _detect_ground_material() -> String:
	var space := get_world_3d().direct_space_state
	if space == null:
		return "grass"
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 0.35, 0), global_position + Vector3(0, -0.55, 0))
	q.collision_mask = 1
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if hit and hit.has("collider") and hit["collider"] != null:
		var m := str(hit["collider"].get_meta("mat", "grass"))
		current_surface = m
		return m
	return current_surface

func _on_foot_stepped(_is_left: bool) -> void:
	if not is_on_floor() or not game_started:
		return
	var mat := _detect_ground_material()
	var vol := -14.0 if stance == "CROUCH" else (-5.5 if sprinting else -9.5)
	SFX.play_step(mat, vol)
	if sprinting and ballistics:
		var dust_col := Color(0.32, 0.34, 0.36) if mat == "road" else (Color(0.56, 0.54, 0.48) if mat == "concrete" else (Color(0.48, 0.36, 0.22) if mat == "wood" else Color(0.44, 0.48, 0.28)))
		ballistics.spawn_burst(global_position + Vector3(0, 0.05, 0), dust_col, 2)

func _cam_forward(use_fl: bool) -> Vector3:
	var p := pitch + recoil_pitch + (free_look_pitch if use_fl else 0.0)
	var y := yaw + recoil_yaw + (free_look_yaw if use_fl else 0.0)
	var cp := cos(p)
	return Vector3(-sin(y) * cp, sin(p), -cos(y) * cp)

func _eye_pos() -> Vector3:
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	return global_position + right * (lean * 0.58) + Vector3(0, eye_h - land_dip * 0.30, 0)

func current_range() -> int:
	if camera == null: return 0
	var fwd := _cam_forward(false)
	var q := PhysicsRayQueryParameters3D.create(camera.global_position, camera.global_position + fwd * 140.0)
	q.collision_mask = 1 | 2
	q.collide_with_areas = true
	q.collide_with_bodies = true
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		return int(round(camera.global_position.distance_to(hit["position"])))
	return 140

func take_damage(dmg: int) -> void:
	if not alive: return
	var red: float = 0.42 if vest == 3 else (0.28 if vest == 2 else (0.14 if vest == 1 else 0.0))
	hp = maxf(0.0, hp - round(float(dmg) * (1.0 - red)))
	hurt_flash = 0.38
	cam_shake = 0.45
	if hp <= 0.0:
		alive = false
		emit_signal("feed_msg", "Knocked — respawning!", "kill")
		get_tree().create_timer(1.1).timeout.connect(reset_player)
	emit_signal("hud_dirty")

func _fire_weapon() -> void:
	var w = slots[active_slot]
	if w == null or reload_timer > 0.0 or bolt_timer > 0.0 or swap_timer > 0.0 or ballistics == null:
		return
	var def: Dictionary = WeaponData.WEAPONS[w["id"]]
	var mode: String = def["modes"][int(w["mode_idx"])]
	if mode != "AUTO" and not semi_released:
		return
	if int(w["ammo"]) <= 0:
		start_reload()
		return
	if mode != "AUTO":
		semi_released = false

	w["ammo"] = int(w["ammo"]) - 1
	fire_cd = 60.0 / float(def["rpm"])
	fire_aim_timer = 0.95
	muzzle_timer = 0.055
	gun_kick = 1.0
	cam_shake = 0.58 if w["id"] == "k98" else (0.68 if w["id"] == "s1897" else (0.24 if w["id"] == "akm" else 0.14))
	SFX.play(def["sfx"], -3.0 if not w["comp"] else -4.5)

	var eye := _eye_pos()
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var bdur := float(def["bolt_dur"])
	if bdur > 0.0:
		bolt_dur = bdur; bolt_timer = bdur; bolt_sounded = false
	else:
		ballistics.spawn_casing(eye + right * 0.14 - Vector3(0, 0.10, 0), right, def["shell"])

	var r_mult := recoil_scale * (0.70 if w["comp"] else 1.0) * (0.76 if w["grip"] else 1.0) * (0.52 if stance == "PRONE" else (0.78 if stance == "CROUCH" else 1.0))
	recoil_pitch = minf(0.24, recoil_pitch + float(def["rec_v"]) * r_mult)
	recoil_yaw += randf_range(-1.0, 1.0) * float(def["rec_h"]) * r_mult
	spread_cur = minf(0.075, spread_cur + 0.011)

	var fwd := _cam_forward(false)
	var is_fpp_aim := camera_mode == "FPP" or ads_blend > 0.65
	var muzzle_pos := (eye + fwd * 0.72 + right * 0.10 - Vector3(0, 0.08, 0)) if is_fpp_aim else rig.get_muzzle_world_pos()
	var cp := camera.global_position
	var q := PhysicsRayQueryParameters3D.create(cp, cp + fwd * 140.0)
	q.collision_mask = 1 | 2 # World + Bots ONLY (physically impossible to hit self!)
	q.collide_with_areas = true
	q.collide_with_bodies = true
	var aim_hit := get_world_3d().direct_space_state.intersect_ray(q)
	var aim_pt: Vector3 = aim_hit["position"] if aim_hit else (cp + fwd * 140.0)
	var bdir := (aim_pt - muzzle_pos).normalized()
	# Slight 50m ballistic zeroing lift so scopes shoot dead-true at mid-range and drop realistically beyond 50m
	var zero_dist := minf(50.0, muzzle_pos.distance_to(aim_pt))
	if zero_dist > 10.0 and ballistics.drop_scale > 0.01:
		var t_zero := zero_dist / float(def["vel"])
		var drop_comp := 0.5 * float(def["grav"]) * ballistics.drop_scale * t_zero * t_zero
		var zero_pt := aim_pt + Vector3(0, drop_comp, 0)
		bdir = (zero_pt - muzzle_pos).normalized()

	var fx_scale := 1.45 if (w["id"] == "k98" or w["id"] == "s1897") else (1.15 if w["id"] == "akm" else 0.95)
	ballistics.spawn_muzzle_vfx(muzzle_pos, bdir, fx_scale)
	if muzzle_flash:
		muzzle_flash.visible = false

	var sp := (lerpf(float(def["spread_hip"]), float(def["spread_ads"]), ads_blend) + spread_cur * (1.0 - ads_blend * 0.72)) * (0.55 if stance == "PRONE" else (0.78 if stance == "CROUCH" else 1.0))
	for p in range(int(def["pellets"])):
		var d := (bdir + Vector3(randf_range(-sp, sp), randf_range(-sp, sp), randf_range(-sp, sp))).normalized()
		ballistics.spawn_bullet(muzzle_pos, d, def, "player")
	emit_signal("hud_dirty")

func _unhandled_input(event: InputEvent) -> void:
	if not game_started or settings_open:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_C: toggle_stance("CROUCH")
			KEY_Z: toggle_stance("PRONE")
			KEY_SPACE: request_jump()
			KEY_R: start_reload()
			KEY_1: select_slot(0)
			KEY_2: select_slot(1)
			KEY_B: cycle_fire_mode()
			KEY_V: toggle_cam()
			KEY_G: throw_grenade()
			KEY_H: use_heal()
			KEY_J: use_drink()
			KEY_Q: toggle_lean(-1)
			KEY_E: toggle_lean(1)
			KEY_X: auto_run = not auto_run
	elif event is InputEventMouseButton:
		if OS.has_feature("mobile"):
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			fire_held = event.pressed
			if not event.pressed: semi_released = true
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			ads_held = event.pressed
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			cycle_scope(1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			cycle_scope(-1)
		_mouse_drag = event.pressed and event.button_index == MOUSE_BUTTON_MIDDLE
	elif event is InputEventMouseMotion and _mouse_drag:
		apply_look(event.relative.x, event.relative.y, 0.0032)

func _physics_process(delta: float) -> void:
	if not game_started or settings_open:
		return
	if not free_looking:
		free_look_yaw *= exp(-16.0 * delta)
		free_look_pitch *= exp(-16.0 * delta)

	# Gather movement vector (native joystick + WASD)
	var inp := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): inp.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): inp.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): inp.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): inp.x += 1.0
	if joy_active:
		inp += joy_vec
	if auto_run and inp.y >= 0.0 and not joy_active:
		inp.y = -1.0
	if inp.y > 0.3:
		auto_run = false
	if inp.length() > 1.0:
		inp = inp.normalized()

	var w_cur = slots[active_slot]
	var want_sprint := (Input.is_key_pressed(KEY_SHIFT) or auto_run or (joy_active and joy_vec.y < -0.72)) and inp.y < -0.25 and stance == "STAND" and ads_blend < 0.2 and lean_target == 0.0
	sprinting = want_sprint

	var base_max := 1.58 if stance == "PRONE" else (3.65 if stance == "CROUCH" else ((6.25 if (fire_held or fire_aim_timer > 0.0) else 7.35) if want_sprint else 5.1))
	var max_spd := base_max * speed_scale * (1.07 if boost > 20.0 else 1.0) * ((0.84 if w_cur and w_cur["id"] == "ump" else 0.70) if ads_blend > 0.2 else 1.0)

	var fwd_xz := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right_xz := Vector3(cos(yaw), 0.0, -sin(yaw))
	var wish := (right_xz * inp.x - fwd_xz * inp.y) * max_spd
	var blend := 1.0 - exp(-(36.0 if is_on_floor() else 11.0) * accel_scale * delta)
	velocity.x = lerpf(velocity.x, wish.x, blend)
	velocity.z = lerpf(velocity.z, wish.z, blend)

	coyote = 0.11 if is_on_floor() else maxf(0.0, coyote - delta)
	jump_buf = maxf(0.0, jump_buf - delta)
	if jump_buf > 0.0 and coyote > 0.0:
		_do_jump()

	var prev_vy := velocity.y
	was_grounded = is_on_floor()
	velocity.y -= 22.0 * delta
	move_and_slide()

	# Keep inside compound perimeter
	var bnd := WorldBuilder.WORLD_HALF - 1.1
	global_position.x = clampf(global_position.x, -bnd, bnd)
	global_position.z = clampf(global_position.z, -bnd, bnd)

	if is_on_floor() and not was_grounded and prev_vy < -4.5:
		land_dip = maxf(land_dip, minf(1.0, absf(prev_vy) / 14.0))
		var lmat := _detect_ground_material()
		SFX.play_land(lmat, -4.0)
		if ballistics:
			ballistics.spawn_burst(global_position + Vector3(0, 0.08, 0), Color(0.60, 0.56, 0.45), 6)

	var spd_xz := Vector2(velocity.x, velocity.z).length()
	strafe_lean = lerpf(strafe_lean, inp.x, 1.0 - exp(-12.0 * delta))
	fire_aim_timer = maxf(0.0, fire_aim_timer - delta)
	_turn_cd = maxf(0.0, _turn_cd - delta)
	var lock_aim := camera_mode == "FPP" or ads_blend > 0.12 or fire_held or fire_aim_timer > 0.0 or lean_target != 0.0
	_turn_dir = 0
	if lock_aim:
		body_yaw = lerp_angle(body_yaw, yaw, 1.0 - exp(-22.0 * delta))
	elif spd_xz > 0.35:
		body_yaw = lerp_angle(body_yaw, atan2(-velocity.x, -velocity.z), 1.0 - exp(-13.0 * delta))
	else:
		var yd := wrapf(yaw - body_yaw, -PI, PI)
		if absf(yd) > 0.92 and _turn_cd <= 0.0:
			_turn_dir = -1 if yd > 0.0 else 1
			_turn_cd = 0.55
			body_yaw = lerp_angle(body_yaw, yaw, 0.35)

	vault_timer = maxf(0.0, vault_timer - delta)

	# Drive ALS AnimationTree StateMachine + BlendSpace1D!
	rig.is_grounded = is_on_floor()
	rig.air_vel_y = velocity.y
	rig.jump_mode = jump_mode
	rig.walk_phase = walk_phase
	rig.update_locomotion(spd_xz, want_sprint, _turn_dir, delta)
	if vault_timer > 0.0: anim_label = "VAULT"
	elif not is_on_floor(): anim_label = "AIR"
	elif stance == "PRONE": anim_label = "CRAWL" if spd_xz > 0.2 else "PRONE"
	elif stance == "CROUCH": anim_label = "CRH-W" if spd_xz > 0.25 else "CROUCH"
	elif spd_xz < 0.32: anim_label = "TURN" if _turn_dir != 0 else "IDLE"
	elif spd_xz < 2.8: anim_label = "STROLL"
	elif spd_xz < 5.2: anim_label = "WALK"
	else: anim_label = "RUN"

	# Timers & smoothing
	land_dip *= exp(-10.0 * delta)
	var target_eye := 0.46 if stance == "PRONE" else (1.08 if stance == "CROUCH" else 1.66)
	eye_h = lerpf(eye_h, target_eye, 1.0 - exp(-16.0 * delta))
	lean = lerpf(lean, lean_target, 1.0 - exp(-18.0 * delta))
	var ads_want := 1.0 if (ads_held and w_cur != null and reload_timer <= 0.0 and swap_timer <= 0.0) else 0.0
	var ads_rate: float = (1.0 / float(WeaponData.WEAPONS[w_cur["id"]]["ads_time"])) * 1.45 if w_cur != null else 8.0
	ads_blend = move_toward(ads_blend, ads_want, delta * ads_rate)

	recoil_pitch *= exp(-10.0 * delta)
	recoil_yaw *= exp(-10.0 * delta)
	spread_cur *= exp(-9.0 * delta)
	gun_kick *= exp(-18.0 * delta)
	cam_shake *= exp(-14.0 * delta)
	swap_timer = maxf(0.0, swap_timer - delta)
	hurt_flash = maxf(0.0, hurt_flash - delta)
	muzzle_timer = maxf(0.0, muzzle_timer - delta)
	if muzzle_timer <= 0.0 and muzzle_flash:
		muzzle_flash.visible = false

	if is_on_floor() and spd_xz > 0.35:
		walk_phase += delta * spd_xz * (1.88 if want_sprint else 1.72)
		if stance == "PRONE":
			step_accum += delta * spd_xz
			if step_accum > 1.35:
				step_accum = 0.0
				SFX.play_step(_detect_ground_material(), -15.0)

	if boost > 0.0:
		boost = maxf(0.0, boost - delta * 1.6)
		if hp < 100.0 and alive:
			hp = minf(100.0, hp + delta * 2.2)

	if reload_timer > 0.0:
		reload_timer -= delta
		var p := clampf(1.0 - reload_timer / maxf(0.01, reload_dur), 0.0, 1.0)
		if p > 0.56 and reload_stage < 1: reload_stage = 1; SFX.play("rel_in", -5.0)
		if p > 0.82 and reload_stage < 2: reload_stage = 2; SFX.play("rel_rack", -4.0)
		if reload_timer <= 0.0 and w_cur != null:
			var def: Dictionary = WeaponData.WEAPONS[w_cur["id"]]
			var take := mini(WeaponData.mag_cap(w_cur) - int(w_cur["ammo"]), int(ammo.get(def["ammo_type"], 0)))
			w_cur["ammo"] = int(w_cur["ammo"]) + take
			ammo[def["ammo_type"]] = int(ammo.get(def["ammo_type"], 0)) - take
			emit_signal("hud_dirty")

	if bolt_timer > 0.0:
		bolt_timer -= delta
		var bp := 1.0 - maxf(0.0, bolt_timer / maxf(0.01, bolt_dur))
		if not bolt_sounded and bp > 0.18 and w_cur != null:
			bolt_sounded = true
			SFX.play("pump" if w_cur["id"] == "s1897" else "bolt", -5.0)
			var right := Vector3(cos(yaw), 0.0, -sin(yaw))
			ballistics.spawn_casing(_eye_pos() + right * 0.12 - Vector3(0, 0.12, 0), right, WeaponData.WEAPONS[w_cur["id"]]["shell"])

	fire_cd = maxf(0.0, fire_cd - delta)
	if fire_held and fire_cd <= 0.0 and alive:
		_fire_weapon()

	_update_visuals_and_camera(w_cur)

func _update_visuals_and_camera(w_cur) -> void:
	if camera == null or not camera.is_inside_tree():
		return
	var hide_body := game_started and (camera_mode == "FPP" or ads_blend > 0.65)
	rig.set_fpp_hidden(hide_body)
	rig.position = Vector3(0, -land_dip * 0.12, 0)
	rig.rotation = Vector3(-1.42 if stance == "PRONE" else 0.0, body_yaw, 0.0)
	# Feed all ALS procedural overlay parameters
	rig.lean_amt = lean
	rig.aim_pitch = pitch + recoil_pitch
	rig.aim_blend = 1.0 if (ads_blend > 0.12 or fire_held or fire_aim_timer > 0.0 or lean_target != 0.0) else 0.0
	rig.ads_blend = ads_blend
	rig.reload_prog = clampf(1.0 - reload_timer / maxf(0.01, reload_dur), 0.0, 1.0) if reload_timer > 0.0 else -1.0
	rig.bolt_prog = clampf(1.0 - bolt_timer / maxf(0.01, bolt_dur), 0.0, 1.0) if bolt_timer > 0.0 else -1.0
	rig.crouch_blend = lerpf(rig.crouch_blend, 1.0 if stance == "CROUCH" else 0.0, 0.22)
	rig.prone_blend = lerpf(rig.prone_blend, 1.0 if stance == "PRONE" else 0.0, 0.22)
	rig.airborne_blend = lerpf(rig.airborne_blend, 0.0 if is_on_floor() else 1.0, 0.24)
	rig.sprint_blend = lerpf(rig.sprint_blend, 1.0 if sprinting else 0.0, 0.22)
	rig.vault_blend = sin(clampf(1.0 - vault_timer / 0.42, 0.0, 1.0) * PI) if vault_timer > 0.0 else 0.0
	rig.strafe_lean = strafe_lean
	rig.crawl_phase = walk_phase * 1.15
	rig.recoil_kick = gun_kick
	# Animate TPP Mag/Bolt/Pump meshes on the weapon too!
	if rig.gun_node and w_cur != null:
		var t_mg := rig.gun_node.get_node_or_null("Mag") as Node3D
		if t_mg:
			var md := 0.0
			if rig.reload_prog >= 0.0:
				var rp := rig.reload_prog
				md = (rp / 0.40) * 0.22 if rp < 0.40 else (maxf(0.0, (0.68 - rp) / 0.28) * 0.22 if rp < 0.68 else 0.0)
			t_mg.position.y = -0.095 - md
		var t_bt := rig.gun_node.get_node_or_null("Bolt") as Node3D
		if t_bt:
			t_bt.position.z = (sin(rig.bolt_prog * PI) * 0.14) if (rig.bolt_prog >= 0.0 and w_cur["id"] == "k98") else 0.0
		var t_pm := rig.gun_node.get_node_or_null("Pump") as Node3D
		if t_pm:
			t_pm.position.z = -0.24 + ((sin(rig.bolt_prog * PI) * 0.14) if (rig.bolt_prog >= 0.0 and w_cur["id"] == "s1897") else 0.0)

	# Attach weapon mesh natively to WeaponPivot
	var cur_scope: int = int(WeaponData.SCOPES[scope_idx]["id"])
	var wk := "" if w_cur == null else "%s_%d_%d_%d_%d" % [w_cur["id"], 1 if w_cur["comp"] else 0, 1 if w_cur["ext_mag"] else 0, 1 if w_cur["grip"] else 0, cur_scope]
	if wk != tpp_gun_key:
		tpp_gun_key = wk
		var g: Node3D = GunBuilder.build(w_cur["id"], {"comp": w_cur["comp"], "ext_mag": w_cur["ext_mag"], "grip": w_cur["grip"], "scope_id": cur_scope}) if w_cur != null else null
		rig.attach_weapon(g, w_cur["id"] if w_cur != null else "")

	# Camera transform (SpringArm3D-assisted TPP wall avoidance + FPP/ADS)
	var eye := _eye_pos()
	var is_fpp := camera_mode == "FPP" or ads_blend > 0.65
	var use_fl := free_looking and not is_fpp
	var fwd := _cam_forward(use_fl)
	var t_fov: float = lerpf(72.0 if camera_mode == "FPP" else (64.0 + (4.5 if sprinting else 0.0)), float(WeaponData.SCOPES[scope_idx]["fov"]), ads_blend)
	fov_cur = lerpf(fov_cur, t_fov, 0.24)
	camera.fov = fov_cur
	var shk := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * cam_shake * 0.06

	if is_fpp:
		camera.global_position = eye + fwd * 0.08
		camera.look_at(eye + fwd * 40.0 + shk, Vector3.UP)
		camera.rotate_object_local(Vector3.FORWARD, -lean * 0.12)
	else:
		var ry := yaw + (free_look_yaw if use_fl else 0.0)
		var right := Vector3(cos(ry), 0.0, -sin(ry))
		var arm_len := (3.55 + (0.25 if sprinting else 0.0)) * (1.0 - ads_blend * 0.8)
		var sh := 0.58 * (1.0 - ads_blend * 0.58)
		var anchor := eye + right * sh + Vector3(0, 0.34, 0)
		var desired_pos := anchor - fwd * arm_len
		# Wall-avoidance raycast
		var q := PhysicsRayQueryParameters3D.create(anchor, desired_pos)
		q.collision_mask = 1
		q.exclude = [get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		var cam_pos := desired_pos
		if hit:
			cam_pos = anchor - fwd * maxf(0.45, anchor.distance_to(hit["position"]) - 0.25)
		cam_pos.y = maxf(WorldBuilder.terrain_height(cam_pos.x, cam_pos.z) + 0.35, cam_pos.y)
		camera.global_position = cam_pos
		camera.look_at(anchor + fwd * 40.0 + shk, Vector3.UP)
		camera.rotate_object_local(Vector3.FORWARD, -lean * 0.08)

	# FPP animated weapon viewmodel (visible in 1x ADS too!)
	fpp_weapon_root.visible = hide_body and w_cur != null and (cur_scope == 1 or ads_blend < 0.78)
	if fpp_weapon_root.visible:
		if wk != fpp_gun_key:
			fpp_gun_key = wk
			if fpp_gun_node != null:
				fpp_gun_node.queue_free()
			fpp_gun_node = GunBuilder.build(w_cur["id"], {"comp": w_cur["comp"], "ext_mag": w_cur["ext_mag"], "grip": w_cur["grip"], "scope_id": cur_scope})
			fpp_weapon_root.add_child(fpp_gun_node)
		var bob := sin(walk_phase) * 0.010 * (1.0 - ads_blend)
		var sc := 0.38 * (1.0 - ads_blend) if sprinting else 0.0
		var kick := gun_kick * 0.065
		var rel_tilt := 0.0; var mag_drop := 0.0; var rel_rise := 0.0
		if reload_timer > 0.0:
			var rp := clampf(1.0 - reload_timer / maxf(0.01, reload_dur), 0.0, 1.0)
			rel_tilt = sin(minf(1.0, rp * 1.15) * PI) * 0.48
			rel_rise = sin(rp * PI) * 0.05
			mag_drop = (rp / 0.45) * 0.22 if rp < 0.45 else (maxf(0.0, (0.68 - rp) / 0.23) * 0.22 if rp < 0.68 else 0.0)
		var bolt_pull := 0.0; var pump_pull := 0.0; var cycle_roll := 0.0
		if bolt_timer > 0.0:
			var tri := sin((1.0 - bolt_timer / maxf(0.01, bolt_dur)) * PI)
			if w_cur["id"] == "k98": bolt_pull = tri; cycle_roll = -tri * 0.26
			elif w_cur["id"] == "s1897": pump_pull = tri; cycle_roll = -tri * 0.14
		fpp_weapon_root.position = Vector3(0.20 * (1.0 - ads_blend) - sc * 0.08, -0.17 * (1.0 - ads_blend) - 0.10 * ads_blend + bob - sc * 0.08 - swap_timer * 0.85 + rel_rise, -0.46 + 0.08 * ads_blend + kick)
		fpp_weapon_root.rotation = Vector3(gun_kick * 0.08 + rel_tilt * 0.45, sc * 0.9 - rel_tilt * 0.35, rel_tilt + cycle_roll)
		if fpp_gun_node:
			var mg := fpp_gun_node.get_node_or_null("Mag") as Node3D
			if mg: mg.position.y = -0.095 - mag_drop
			var bt := fpp_gun_node.get_node_or_null("Bolt") as Node3D
			if bt: bt.position.z = bolt_pull * 0.14
			var pm := fpp_gun_node.get_node_or_null("Pump") as Node3D
			if pm: pm.position.z = -0.24 + pump_pull * 0.14
