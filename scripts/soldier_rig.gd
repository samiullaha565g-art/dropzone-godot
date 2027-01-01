class_name SoldierRig
extends Node3D

signal foot_stepped(is_left: bool)

var anim_player: AnimationPlayer = null
var anim_tree: AnimationTree = null
var state_machine: AnimationNodeStateMachinePlayback = null
var skeleton: Skeleton3D = null
var model_root: Node3D = null
var weapon_pivot: Node3D = null
var gun_node: Node3D = null
var _modifier: _ALSModifier = null
var _mesh_nodes: Array[MeshInstance3D] = []
var current_state := ""
var fallback_mode := false

# Cached bone indices
var b_pelvis := -1
var b_spine := -1
var b_spine1 := -1
var b_spine2 := -1
var b_neck := -1
var b_head := -1
var b_l_uarm := -1; var b_r_uarm := -1
var b_l_farm := -1; var b_r_farm := -1
var b_l_hand := -1; var b_r_hand := -1
var b_l_thigh := -1; var b_r_thigh := -1
var b_l_calf := -1; var b_r_calf := -1
var b_l_foot := -1; var b_r_foot := -1

# Overlay state updated every physics tick
var lean_amt := 0.0
var aim_pitch := 0.0
var aim_blend := 0.0
var ads_blend := 0.0
var reload_prog := -1.0
var bolt_prog := -1.0
var crouch_blend := 0.0
var prone_blend := 0.0
var airborne_blend := 0.0
var sprint_blend := 0.0
var run_blend := 0.0
var vault_blend := 0.0
var strafe_lean := 0.0
var crawl_phase := 0.0
var walk_phase := 0.0
var move_speed := 0.0
var recoil_kick := 0.0
var has_weapon := false
var jump_mode := 0 # 0=stand, 1=walk, 2=run
var air_vel_y := 0.0
var is_grounded := true
var fpp_shadows_only := false

# Physical foot contact tracking
var _prev_l_foot_y := 0.25
var _prev_r_foot_y := 0.25
var _l_step_cd := 0.0
var _r_step_cd := 0.0

# Computed weapon grip & foregrip targets in SoldierRig-local space
var grip_r_local := Vector3(0.18, 1.24, -0.26)
var grip_l_local := Vector3(0.16, 1.26, -0.54)
var muzzle_local := Vector3(0.18, 1.31, -0.96)
var current_gun_id := ""

static var _avatar_cache: Dictionary = {}
static var _shared_lib: AnimationLibrary = null
static var _anims_loaded := false

const AVATAR_PATHS := [
	"res://assets/models/humans/Military_Male_01.glb",
	"res://assets/models/humans/Military_Male_02.glb",
	"res://assets/models/humans/Military_Male_03.glb",
	"res://assets/models/humans/Military_Male_04.glb",
]
const SHARED_ANIMS_PATH := "res://assets/models/humans/anims_male.glb"
const LOOPING_CLIPS := ["idle", "idle_breathe", "idle_look_around", "walk", "stroll"]
const WANTED_CLIPS := ["idle", "idle_breathe", "idle_look_around", "walk", "stroll", "walk_start", "walk_stop", "turn_left_90", "turn_right_90"]

# Lower-body bone filter: locomotion clips ONLY drive Pelvis/legs, NEVER overwrite rifle arms!
static func _is_lower_body_bone(bn: String) -> bool:
	return bn in [
		"Bip01 Pelvis",
		"Bip01 L Thigh", "Bip01 L Calf", "Bip01 L Foot", "Bip01 L Toe0",
		"Bip01 R Thigh", "Bip01 R Calf", "Bip01 R Foot", "Bip01 R Toe0"
	]

static func _get_avatar(idx: int) -> PackedScene:
	var path: String = AVATAR_PATHS[idx % AVATAR_PATHS.size()]
	if not _avatar_cache.has(path) and ResourceLoader.exists(path):
		_avatar_cache[path] = load(path)
	return _avatar_cache.get(path)

static func _get_shared_lib(target_sk: Skeleton3D, sk_path: String) -> AnimationLibrary:
	if _anims_loaded:
		return _shared_lib
	_anims_loaded = true
	if not ResourceLoader.exists(SHARED_ANIMS_PATH):
		return null
	var ascn := load(SHARED_ANIMS_PATH) as PackedScene
	if ascn == null:
		return null
	var ainst := ascn.instantiate()
	var src_ap := _find_node_of_type_s(ainst, "AnimationPlayer") as AnimationPlayer
	if src_ap == null:
		ainst.free()
		return null

	var lib := AnimationLibrary.new()
	for cname in WANTED_CLIPS:
		if not src_ap.has_animation(cname):
			continue
		var src := src_ap.get_animation(cname)
		if src == null:
			continue
		var na := Animation.new()
		na.length = src.length
		na.loop_mode = Animation.LOOP_LINEAR if cname in LOOPING_CLIPS else Animation.LOOP_NONE
		var is_move: bool = cname in ["stroll", "walk", "walk_start", "walk_stop"]
		for ti in range(src.get_track_count()):
			var ttype := src.track_get_type(ti)
			if ttype != Animation.TYPE_POSITION_3D and ttype != Animation.TYPE_ROTATION_3D:
				continue
			var raw_path := str(src.track_get_path(ti))
			var parts := raw_path.split("/")
			var bone_name := parts[parts.size() - 1]
			if ":" in bone_name:
				bone_name = bone_name.split(":")[-1]
			if target_sk.find_bone(bone_name) < 0:
				continue
			if ttype == Animation.TYPE_POSITION_3D and bone_name != "Bip01 Pelvis":
				continue
			if is_move and not _is_lower_body_bone(bone_name):
				continue
			var nti := na.add_track(ttype)
			na.track_set_path(nti, NodePath("%s:%s" % [sk_path, bone_name]))
			na.track_set_interpolation_type(nti, Animation.INTERPOLATION_LINEAR)
			var kcount := src.track_get_key_count(ti)
			for ki in range(kcount):
				var t := src.track_get_key_time(ti, ki)
				var val = src.track_get_key_value(ti, ki)
				if ttype == Animation.TYPE_POSITION_3D and bone_name == "Bip01 Pelvis":
					var v: Vector3 = val
					val = Vector3(0.0, v.y, 0.0)
				na.track_insert_key(nti, t, val)
		if na.get_track_count() > 0:
			lib.add_animation(cname, na)
	ainst.free()
	_shared_lib = lib
	return _shared_lib

func setup(avatar_idx: int = 0, tint: Color = Color(1, 1, 1), is_player: bool = false) -> void:
	weapon_pivot = Node3D.new()
	weapon_pivot.name = "WeaponPivot"
	add_child(weapon_pivot)

	var scn := _get_avatar(avatar_idx)
	if scn == null:
		_build_fallback(tint)
		return

	model_root = scn.instantiate()
	# Rocketbox faces +Z -> rotate PI so character faces Godot -Z
	model_root.rotation.y = PI
	add_child(model_root)

	skeleton = _find_node_of_type_s(model_root, "Skeleton3D") as Skeleton3D
	if skeleton == null:
		_build_fallback(tint)
		return

	var meshes: Array[Node] = []
	_collect_meshes(model_root, meshes)
	_mesh_nodes.clear()
	for n in meshes:
		var mi := n as MeshInstance3D
		if mi:
			_mesh_nodes.append(mi)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			if not is_player and tint != Color(1, 1, 1):
				for s in range(mi.get_surface_override_material_count()):
					var base := mi.get_active_material(s)
					if base is StandardMaterial3D:
						var dup := (base as StandardMaterial3D).duplicate() as StandardMaterial3D
						dup.albedo_color = dup.albedo_color.lerp(tint, 0.30)
						mi.set_surface_override_material(s, dup)

	_cache_bones()

	anim_player = AnimationPlayer.new()
	anim_player.name = "AnimPlayer"
	model_root.add_child(anim_player)
	var sk_rel := str(model_root.get_path_to(skeleton))
	var lib := _get_shared_lib(skeleton, sk_rel)
	if lib != null:
		anim_player.add_animation_library("", lib)

	_build_als_animation_tree()

	_modifier = _ALSModifier.new()
	_modifier.rig = self
	skeleton.add_child(_modifier)

func set_fpp_hidden(hide_mesh: bool) -> void:
	if fpp_shadows_only == hide_mesh:
		return
	fpp_shadows_only = hide_mesh
	for mi in _mesh_nodes:
		if is_instance_valid(mi):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if hide_mesh else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if weapon_pivot:
		weapon_pivot.visible = not hide_mesh

func _cache_bones() -> void:
	b_pelvis = skeleton.find_bone("Bip01 Pelvis")
	b_spine = skeleton.find_bone("Bip01 Spine")
	b_spine1 = skeleton.find_bone("Bip01 Spine1")
	b_spine2 = skeleton.find_bone("Bip01 Spine2")
	b_neck = skeleton.find_bone("Bip01 Neck")
	b_head = skeleton.find_bone("Bip01 Head")
	b_l_uarm = skeleton.find_bone("Bip01 L UpperArm")
	b_r_uarm = skeleton.find_bone("Bip01 R UpperArm")
	b_l_farm = skeleton.find_bone("Bip01 L Forearm")
	b_r_farm = skeleton.find_bone("Bip01 R Forearm")
	b_l_hand = skeleton.find_bone("Bip01 L Hand")
	b_r_hand = skeleton.find_bone("Bip01 R Hand")
	b_l_thigh = skeleton.find_bone("Bip01 L Thigh")
	b_r_thigh = skeleton.find_bone("Bip01 R Thigh")
	b_l_calf = skeleton.find_bone("Bip01 L Calf")
	b_r_calf = skeleton.find_bone("Bip01 R Calf")
	b_l_foot = skeleton.find_bone("Bip01 L Foot")
	b_r_foot = skeleton.find_bone("Bip01 R Foot")

func _build_als_animation_tree() -> void:
	if anim_player == null or anim_player.get_animation_list().is_empty():
		return
	var sm := AnimationNodeStateMachine.new()

	var idle_node := AnimationNodeAnimation.new()
	idle_node.animation = "idle_breathe" if anim_player.has_animation("idle_breathe") else "idle"
	sm.add_node("Idle", idle_node)

	var bs := AnimationNodeBlendSpace1D.new()
	bs.min_space = 0.0
	bs.max_space = 7.5
	var n_stroll := AnimationNodeAnimation.new()
	n_stroll.animation = "stroll" if anim_player.has_animation("stroll") else "walk"
	var n_walk := AnimationNodeAnimation.new()
	n_walk.animation = "walk"
	bs.add_blend_point(idle_node.duplicate(), 0.0, -1, &"idle")
	bs.add_blend_point(n_stroll, 2.2, -1, &"stroll")
	bs.add_blend_point(n_walk, 5.2, -1, &"walk")
	bs.add_blend_point(n_walk.duplicate(), 7.5, -1, &"run")
	sm.add_node("Move", bs)

	if anim_player.has_animation("turn_left_90"):
		var tl := AnimationNodeAnimation.new(); tl.animation = "turn_left_90"
		sm.add_node("TurnLeft", tl)
		var t_tl := AnimationNodeStateMachineTransition.new(); t_tl.xfade_time = 0.14; t_tl.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END
		sm.add_transition("TurnLeft", "Idle", t_tl)
	if anim_player.has_animation("turn_right_90"):
		var tr := AnimationNodeAnimation.new(); tr.animation = "turn_right_90"
		sm.add_node("TurnRight", tr)
		var t_tr := AnimationNodeStateMachineTransition.new(); t_tr.xfade_time = 0.14; t_tr.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END
		sm.add_transition("TurnRight", "Idle", t_tr)

	var t_start := AnimationNodeStateMachineTransition.new(); t_start.xfade_time = 0.0
	sm.add_transition("Start", "Idle", t_start)
	var t_im := AnimationNodeStateMachineTransition.new(); t_im.xfade_time = 0.14
	sm.add_transition("Idle", "Move", t_im)
	var t_mi := AnimationNodeStateMachineTransition.new(); t_mi.xfade_time = 0.16
	sm.add_transition("Move", "Idle", t_mi)

	var root_bt := AnimationNodeBlendTree.new()
	root_bt.add_node("SM", sm)
	var ts := AnimationNodeTimeScale.new()
	root_bt.add_node("Speed", ts)
	root_bt.connect_node("Speed", 0, "SM")
	root_bt.connect_node("output", 0, "Speed")

	anim_tree = AnimationTree.new()
	anim_tree.name = "ALSAnimTree"
	anim_tree.tree_root = root_bt
	model_root.add_child(anim_tree)
	anim_tree.anim_player = anim_tree.get_path_to(anim_player)
	anim_tree.active = true
	state_machine = anim_tree.get("parameters/SM/playback") as AnimationNodeStateMachinePlayback
	if state_machine:
		state_machine.travel("Idle")
	anim_tree.advance(randf_range(0.02, 0.25))
	current_state = "Idle"

func update_locomotion(spd_xz: float, want_sprint: bool, turn_dir: int = 0, delta: float = 0.016) -> void:
	move_speed = spd_xz
	_l_step_cd = maxf(0.0, _l_step_cd - delta)
	_r_step_cd = maxf(0.0, _r_step_cd - delta)
	# Smooth run blend for athletic sprint stride vs walk
	var target_run := clampf((spd_xz - 4.9) / 2.1, 0.0, 1.0) if (is_grounded and crouch_blend < 0.25 and prone_blend < 0.25) else 0.0
	run_blend = lerpf(run_blend, target_run, 1.0 - exp(-12.0 * delta))

	_update_weapon_pivot()
	if anim_tree == null or state_machine == null:
		return
	var next_state := "Idle"
	if spd_xz > 0.32:
		next_state = "Move"
		anim_tree.set("parameters/SM/Move/blend_position", clampf(spd_xz, 0.0, 7.5))
		var tscale := clampf(spd_xz / (4.4 if want_sprint else 3.2), 0.72, 1.65)
		anim_tree.set("parameters/Speed/scale", tscale)
	else:
		anim_tree.set("parameters/Speed/scale", 1.0)
		if turn_dir < 0 and anim_player.has_animation("turn_left_90") and current_state == "Idle":
			next_state = "TurnLeft"
		elif turn_dir > 0 and anim_player.has_animation("turn_right_90") and current_state == "Idle":
			next_state = "TurnRight"
	if next_state != current_state:
		current_state = next_state
		state_machine.travel(next_state)

func _weapon_pose_profile() -> Dictionary:
	match current_gun_id:
		"akm":
			return {
				"base": Vector3(0.17, 1.29, -0.19),
				"grip_r": Vector3(0.0, -0.078, 0.09),
				"grip_l": Vector3(-0.015, -0.035, -0.24),
				"kick_z": 0.075, "climb_x": 0.14
			}
		"ump":
			return {
				"base": Vector3(0.15, 1.31, -0.13),
				"grip_r": Vector3(0.0, -0.072, 0.07),
				"grip_l": Vector3(-0.012, -0.032, -0.16),
				"kick_z": 0.042, "climb_x": 0.06
			}
		"k98":
			return {
				"base": Vector3(0.17, 1.30, -0.20),
				"grip_r": Vector3(0.0, -0.055, 0.12),
				"grip_l": Vector3(-0.015, -0.030, -0.29),
				"kick_z": 0.11, "climb_x": 0.20
			}
		"s1897":
			return {
				"base": Vector3(0.17, 1.28, -0.19),
				"grip_r": Vector3(0.0, -0.065, 0.11),
				"grip_l": Vector3(-0.015, -0.035, -0.25),
				"kick_z": 0.12, "climb_x": 0.22
			}
		_:
			return {
				"base": Vector3(0.16, 1.30, -0.18),
				"grip_r": Vector3(0.0, -0.075, 0.09),
				"grip_l": Vector3(-0.015, -0.035, -0.22),
				"kick_z": 0.058, "climb_x": 0.09
			}

func _update_weapon_pivot() -> void:
	if weapon_pivot == null:
		return
	var prof := _weapon_pose_profile()
	var crouch_drop := crouch_blend * 0.32 + prone_blend * 0.85
	var base_pos: Vector3 = prof["base"] + Vector3(lean_amt * 0.14, -crouch_drop, 0.0)
	# When firing while running (aim_blend=1), keep rifle raised to hip-fire instead of chest carry!
	var carry_sprint := sprint_blend * (1.0 - aim_blend * 0.82)
	var sprint_off := Vector3(-0.04, -0.06, 0.06) * carry_sprint
	var ads_off := Vector3(-0.05, 0.11, 0.02) * ads_blend
	var rel_off := Vector3.ZERO
	var rel_tilt := 0.0
	if reload_prog >= 0.0:
		var rp := clampf(reload_prog, 0.0, 1.0)
		var arc := sin(rp * PI)
		var seat_bump := exp(-pow((rp - 0.56) * 14.0, 2.0)) * 0.035
		rel_off = Vector3(-0.04 * arc, -0.07 * arc + seat_bump, 0.04 * arc)
		rel_tilt = arc * 0.44

	var recoil_z := recoil_kick * float(prof["kick_z"])
	var bob_amp := (0.020 if run_blend > 0.3 else 0.011) * (1.0 - ads_blend * 0.8)
	var sway_y := sin(walk_phase * 2.0) * bob_amp
	var sway_x := cos(walk_phase) * bob_amp * 0.45
	weapon_pivot.position = base_pos + sprint_off + ads_off + rel_off + Vector3(sway_x, sway_y, recoil_z)

	var pitch_x := clampf(aim_pitch, -0.9, 0.9) * (1.0 - carry_sprint * 0.8) - carry_sprint * 0.22 + recoil_kick * float(prof["climb_x"])
	var yaw_y := carry_sprint * 0.46 - rel_tilt * 0.32
	var roll_z := -lean_amt * 0.18 + rel_tilt * 0.55
	weapon_pivot.rotation = Vector3(pitch_x, yaw_y, roll_z)

	var xf := weapon_pivot.transform
	var gr_local: Vector3 = prof["grip_r"]
	var gl_local: Vector3 = prof["grip_l"]

	# 3-stage tactile reload hand paths
	if reload_prog >= 0.0:
		var rp := clampf(reload_prog, 0.0, 1.0)
		if rp < 0.36:
			# Stage 1: Mag out -> reach down to waist pouch
			var u := sin((rp / 0.36) * PI * 0.5)
			gl_local = gl_local.lerp(Vector3(-0.06, -0.28, 0.10), u)
		elif rp < 0.70:
			# Stage 2: Mag in -> insert into magwell
			var u := clampf((rp - 0.36) / 0.34, 0.0, 1.0)
			gl_local = Vector3(-0.06, -0.28, 0.10).lerp(Vector3(0.0, -0.10, -0.05), smoothstep(0.0, 1.0, u))
		else:
			# Stage 3: Charging handle rack -> pull back & return to foregrip
			var u := clampf((rp - 0.70) / 0.30, 0.0, 1.0)
			if u < 0.5:
				var pull := sin((u / 0.5) * PI)
				if current_gun_id in ["akm", "k98"]:
					gr_local = gr_local.lerp(Vector3(0.05, 0.04, 0.06 + pull * 0.07), 0.9)
				else:
					gl_local = Vector3(0.0, -0.10, -0.05).lerp(Vector3(-0.05, 0.03, -0.10 + pull * 0.08), 0.95)
			else:
				var back := (u - 0.5) / 0.5
				gl_local = Vector3(-0.05, 0.03, -0.10).lerp(prof["grip_l"], smoothstep(0.0, 1.0, back))
	elif bolt_prog >= 0.0:
		# K98k bolt-action or S1897 pump-action cycle
		var bp := sin(clampf(bolt_prog, 0.0, 1.0) * PI)
		if current_gun_id == "k98":
			gr_local += Vector3(0.05 * bp, 0.07 * bp, 0.09 * bp)
		elif current_gun_id == "s1897":
			gl_local += Vector3(0.0, 0.0, 0.12 * bp)

	grip_r_local = xf * gr_local
	grip_l_local = xf * gl_local
	var bl := 0.78
	if current_gun_id != "" and WeaponData.WEAPONS.has(current_gun_id):
		bl = float(WeaponData.WEAPONS[current_gun_id]["length"])
	muzzle_local = xf * Vector3(0.0, 0.015, -(bl * 0.68))

func get_muzzle_world_pos() -> Vector3:
	return global_transform * muzzle_local

func attach_weapon(gun: Node3D, w_id: String = "m416") -> void:
	has_weapon = (gun != null)
	current_gun_id = w_id if gun != null else ""
	for c in weapon_pivot.get_children():
		c.queue_free()
	gun_node = gun
	if gun_node:
		gun_node.position = Vector3.ZERO
		gun_node.rotation = Vector3.ZERO
		weapon_pivot.add_child(gun_node)
	_update_weapon_pivot()

# Analytical 2-bone IK + Spine/Leg ALS modifiers in Skeleton3D space (where avatar faces +Z, bone axis = +X!)
static func _basis_along_x(dir_x: Vector3, hint_up: Vector3) -> Basis:
	var x := dir_x.normalized()
	var z := x.cross(hint_up)
	if z.length_squared() < 1e-5:
		z = x.cross(Vector3.FORWARD)
	z = z.normalized()
	var y := z.cross(x).normalized()
	return Basis(x, y, z)

func _get_fk_pose(bi: int) -> Transform3D:
	var chain: Array[int] = []
	var cur := bi
	while cur >= 0:
		chain.push_front(cur)
		cur = skeleton.get_bone_parent(cur)
	var xf := Transform3D.IDENTITY
	for id in chain:
		xf = xf * skeleton.get_bone_pose(id)
	return xf

func _aim_bone_global(bi: int, target_dir_sk: Vector3, hint_up: Vector3) -> void:
	if bi < 0: return
	var p := skeleton.get_bone_parent(bi)
	var parent_b := _get_fk_pose(p).basis if p >= 0 else Basis.IDENTITY
	var desired_b := _basis_along_x(target_dir_sk, hint_up)
	skeleton.set_bone_pose_rotation(bi, (parent_b.inverse() * desired_b).get_rotation_quaternion())

func _blend_bone_dir(bi: int, target_dir_sk: Vector3, hint_up: Vector3, weight: float) -> void:
	if bi < 0 or weight <= 0.005: return
	if weight >= 0.995:
		_aim_bone_global(bi, target_dir_sk, hint_up)
		return
	var cur_q := skeleton.get_bone_pose_rotation(bi)
	var p := skeleton.get_bone_parent(bi)
	var parent_b := _get_fk_pose(p).basis if p >= 0 else Basis.IDENTITY
	var desired_b := _basis_along_x(target_dir_sk, hint_up)
	var target_q := (parent_b.inverse() * desired_b).get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(bi, cur_q.slerp(target_q, weight))

func _solve_arm_ik(b_upper: int, b_fore: int, b_hand: int, target_sk: Vector3, elbow_pole_sk: Vector3) -> void:
	if b_upper < 0 or b_fore < 0 or b_hand < 0:
		return
	var sh_pos := _get_fk_pose(b_upper).origin
	var rest_u := skeleton.get_bone_global_rest(b_upper).origin
	var rest_f := skeleton.get_bone_global_rest(b_fore).origin
	var rest_h := skeleton.get_bone_global_rest(b_hand).origin
	var l1 := rest_u.distance_to(rest_f)
	var l2 := rest_f.distance_to(rest_h)
	var to_t := target_sk - sh_pos
	var d := clampf(to_t.length(), 0.08, (l1 + l2) * 0.992)
	var dir := to_t.normalized()
	var cos_a := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var sin_a := sqrt(maxf(0.0, 1.0 - cos_a * cos_a))
	var pole_proj := (elbow_pole_sk - sh_pos)
	pole_proj -= dir * pole_proj.dot(dir)
	if pole_proj.length_squared() < 1e-5:
		pole_proj = Vector3(0, -1, 0)
	else:
		pole_proj = pole_proj.normalized()
	var elbow_pos := sh_pos + dir * (l1 * cos_a) + pole_proj * (l1 * sin_a)
	var u_dir := elbow_pos - sh_pos
	_aim_bone_global(b_upper, u_dir, Vector3.UP)
	var real_elbow := _get_fk_pose(b_fore).origin
	_aim_bone_global(b_fore, target_sk - real_elbow, Vector3.UP)
	_aim_bone_global(b_hand, target_sk - real_elbow, Vector3.UP)

func _apply_run_legs(w: float) -> void:
	# Natural grounded tactical sprint biomechanics in Skeleton3D space (+Z fwd, -Y down, +X left)
	var ph := walk_phase
	for side in [0, 1]:
		var p := ph if side == 0 else (ph + PI)
		var s := sin(p)
		var c := cos(p)
		var lat := 0.05 if side == 0 else -0.05
		var th_z := 0.48 * s if s >= 0.0 else 0.36 * s
		var th_y := -0.86 + 0.08 * maxf(0.0, s)
		var swing_bend := clampf(0.35 - 0.50 * s + 0.28 * c, 0.0, 1.0)
		var cf_z := lerpf(0.16, -0.62, swing_bend)
		var cf_y := lerpf(-0.98, -0.76, swing_bend)
		var ft_dir := Vector3(lat * 0.2, -0.22 + 0.16 * s, 0.96)
		var b_th := b_l_thigh if side == 0 else b_r_thigh
		var b_cf := b_l_calf if side == 0 else b_r_calf
		var b_ft := b_l_foot if side == 0 else b_r_foot
		_blend_bone_dir(b_th, Vector3(lat, th_y, th_z), Vector3.FORWARD, w)
		_blend_bone_dir(b_cf, Vector3(lat * 0.4, cf_y, cf_z), Vector3.FORWARD, w)
		_blend_bone_dir(b_ft, ft_dir, Vector3.UP, w * 0.75)

func _apply_crouch_legs(cr: float) -> void:
	# Grounded tactical crouch idle + crouch-walk stride (feet stay at y ~ 0.05m, never sink!)
	var cm := clampf(move_speed / 2.6, 0.0, 1.0)
	var ph := walk_phase
	var l_sw := sin(ph) * cm
	var r_sw := sin(ph + PI) * cm
	var l_th := Vector3(0.10, -0.58 + 0.07 * maxf(0.0, l_sw), 0.70 + 0.24 * l_sw)
	var r_th := Vector3(-0.10, -0.60 + 0.07 * maxf(0.0, r_sw), 0.56 + 0.24 * r_sw)
	var l_cf := Vector3(0.03, -0.84, -0.44 - 0.20 * maxf(0.0, -cos(ph)) * cm)
	var r_cf := Vector3(-0.03, -0.84, -0.48 - 0.20 * maxf(0.0, -cos(ph + PI)) * cm)
	_blend_bone_dir(b_l_thigh, l_th, Vector3.FORWARD, cr)
	_blend_bone_dir(b_r_thigh, r_th, Vector3.FORWARD, cr)
	_blend_bone_dir(b_l_calf, l_cf, Vector3.FORWARD, cr)
	_blend_bone_dir(b_r_calf, r_cf, Vector3.FORWARD, cr)
	_blend_bone_dir(b_l_foot, Vector3(0.03, -0.14, 0.98), Vector3.UP, cr * 0.85)
	_blend_bone_dir(b_r_foot, Vector3(-0.03, -0.14, 0.98), Vector3.UP, cr * 0.85)

func _apply_jump_legs(ab: float) -> void:
	# Differentiate Stand Jump (0), Walk Jump (1), and Running Jump (2)
	var fall_t := clampf((-air_vel_y - 1.5) / 5.5, 0.0, 1.0)
	var l_th: Vector3; var r_th: Vector3; var l_cf: Vector3; var r_cf: Vector3
	if jump_mode == 2:
		l_th = Vector3(0.08, -0.58, 0.78).lerp(Vector3(0.08, -0.80, 0.52), fall_t)
		r_th = Vector3(-0.08, -0.84, -0.48).lerp(Vector3(-0.08, -0.94, 0.12), fall_t)
		l_cf = Vector3(0.0, -0.62, -0.78).lerp(Vector3(0.0, -0.88, -0.42), fall_t)
		r_cf = Vector3(0.0, -0.80, -0.58).lerp(Vector3(0.0, -0.92, -0.32), fall_t)
	elif jump_mode == 1:
		l_th = Vector3(0.08, -0.76, 0.58).lerp(Vector3(0.08, -0.88, 0.34), fall_t)
		r_th = Vector3(-0.08, -0.90, -0.24).lerp(Vector3(-0.08, -0.95, 0.08), fall_t)
		l_cf = Vector3(0.0, -0.80, -0.52).lerp(Vector3(0.0, -0.92, -0.30), fall_t)
		r_cf = Vector3(0.0, -0.88, -0.40).lerp(Vector3(0.0, -0.94, -0.24), fall_t)
	else:
		l_th = Vector3(0.08, -0.82, 0.45)
		r_th = Vector3(-0.08, -0.88, 0.30)
		l_cf = Vector3(0.0, -0.82, -0.54)
		r_cf = Vector3(0.0, -0.86, -0.44)
	_blend_bone_dir(b_l_thigh, l_th, Vector3.FORWARD, ab)
	_blend_bone_dir(b_r_thigh, r_th, Vector3.FORWARD, ab)
	_blend_bone_dir(b_l_calf, l_cf, Vector3.FORWARD, ab)
	_blend_bone_dir(b_r_calf, r_cf, Vector3.FORWARD, ab)

func _apply_als_modifier() -> void:
	if skeleton == null:
		return
	# 1. Strip horizontal Pelvis drift unconditionally + apply grounded run bounce / crouch / prone drop
	if b_pelvis >= 0:
		var pp := skeleton.get_bone_pose_position(b_pelvis)
		pp.x = 0.0
		pp.z = 0.0
		var run_bounce := absf(cos(walk_phase)) * 0.032 * run_blend
		var crouch_bob := absf(sin(walk_phase)) * 0.018 * crouch_blend * clampf(move_speed / 2.6, 0.0, 1.0)
		pp.y = clampf(pp.y, 0.82, 0.94) + run_bounce - crouch_blend * 0.22 + crouch_bob - prone_blend * 0.56
		skeleton.set_bone_pose_position(b_pelvis, pp)

	# 2. Spine lean, sprint pitch, jump pitch, aim pitch, crouch hunch
	var pitch_sp := aim_pitch * 0.42
	var jump_lean := 0.20 * airborne_blend if jump_mode == 2 else (0.08 * airborne_blend if jump_mode == 1 else 0.0)
	var eff_sprint := sprint_blend * (1.0 - aim_blend * 0.65)
	if b_spine >= 0:
		var q := skeleton.get_bone_pose_rotation(b_spine)
		q = q * Quaternion.from_euler(Vector3(0.0, 0.0, eff_sprint * 0.22 + crouch_blend * 0.20 + vault_blend * 0.28 + jump_lean))
		skeleton.set_bone_pose_rotation(b_spine, q)
	if b_spine1 >= 0:
		var q1 := skeleton.get_bone_pose_rotation(b_spine1)
		q1 = q1 * Quaternion.from_euler(Vector3(-lean_amt * 0.22 - strafe_lean * 0.08, 0.0, pitch_sp * 0.45))
		skeleton.set_bone_pose_rotation(b_spine1, q1)
	if b_spine2 >= 0:
		var q2 := skeleton.get_bone_pose_rotation(b_spine2)
		q2 = q2 * Quaternion.from_euler(Vector3(-lean_amt * 0.16, 0.0, pitch_sp * 0.45 - recoil_kick * 0.07))
		skeleton.set_bone_pose_rotation(b_spine2, q2)

	# 3. Athletic Run Stride / Crouch Walk / Jump-on-Walk vs Jump-on-Run
	if run_blend > 0.04 and airborne_blend < 0.25 and crouch_blend < 0.25:
		_apply_run_legs(run_blend * (1.0 - airborne_blend))
	if crouch_blend > 0.02 and prone_blend < 0.5:
		_apply_crouch_legs(crouch_blend * (1.0 - prone_blend) * (1.0 - airborne_blend * 0.6))
	if airborne_blend > 0.05:
		_apply_jump_legs(airborne_blend)

	# 4. Physical Foot-Bone Ground-Contact Detection (emit foot_stepped when boot hits floor!)
	if is_grounded and move_speed > 0.35 and prone_blend < 0.5:
		var thr := 0.145 if crouch_blend < 0.4 else 0.165
		if b_l_foot >= 0:
			var ly := _get_fk_pose(b_l_foot).origin.y
			if ly <= thr and _prev_l_foot_y > thr and _l_step_cd <= 0.0:
				_l_step_cd = 0.20
				emit_signal("foot_stepped", true)
			_prev_l_foot_y = ly
		if b_r_foot >= 0:
			var ry := _get_fk_pose(b_r_foot).origin.y
			if ry <= thr and _prev_r_foot_y > thr and _r_step_cd <= 0.0:
				_r_step_cd = 0.20
				emit_signal("foot_stepped", false)
			_prev_r_foot_y = ry

	# 5. Analytical 2-Bone IK locking BOTH hands cleanly to rifle pistol grip & foregrip!
	if has_weapon or vault_blend > 0.05:
		var t_r := Vector3(-grip_r_local.x, grip_r_local.y, -grip_r_local.z)
		var t_l := Vector3(-grip_l_local.x, grip_l_local.y, -grip_l_local.z)
		if vault_blend > 0.05:
			t_r = t_r.lerp(Vector3(-0.28, 1.55, 0.45), vault_blend)
			t_l = t_l.lerp(Vector3(0.28, 1.55, 0.45), vault_blend)
		var pole_r := Vector3(-0.55, 1.02, -0.18)
		var pole_l := Vector3(0.42, 0.96, 0.05)
		_solve_arm_ik(b_r_uarm, b_r_farm, b_r_hand, t_r, pole_r)
		_solve_arm_ik(b_l_uarm, b_l_farm, b_l_hand, t_l, pole_l)

func _build_fallback(tint: Color) -> void:
	fallback_mode = true
	var body := StandardMaterial3D.new(); body.albedo_color = tint; body.roughness = 0.78
	var dark := StandardMaterial3D.new(); dark.albedo_color = Color(0.14, 0.16, 0.18); dark.roughness = 0.72
	var skin := StandardMaterial3D.new(); skin.albedo_color = Color(0.78, 0.64, 0.51); skin.roughness = 0.8
	for info in [
		[Vector3(0.18, 0.72, 0.2), Vector3(-0.11, 0.36, 0), dark],
		[Vector3(0.18, 0.72, 0.2), Vector3(0.11, 0.36, 0), dark],
		[Vector3(0.46, 0.62, 0.26), Vector3(0, 1.03, 0), body],
		[Vector3(0.15, 0.56, 0.16), Vector3(-0.31, 1.04, 0), body],
		[Vector3(0.15, 0.56, 0.16), Vector3(0.31, 1.04, 0), body],
	]:
		var mi := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = info[0]
		mi.mesh = bm; mi.material_override = info[2]; mi.position = info[1]; add_child(mi)
	var head := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = 0.15; sm.height = 0.3
	head.mesh = sm; head.material_override = skin; head.position = Vector3(0, 1.54, 0); add_child(head)

static func _find_node_of_type_s(node: Node, type_name: String) -> Node:
	if node.get_class() == type_name:
		return node
	for c in node.get_children():
		var r := _find_node_of_type_s(c, type_name)
		if r != null:
			return r
	return null

func _collect_meshes(node: Node, out: Array[Node]) -> void:
	if node is MeshInstance3D:
		out.append(node)
	for c in node.get_children():
		_collect_meshes(c, out)


class _ALSModifier extends SkeletonModifier3D:
	var rig: SoldierRig
	func _process_modification() -> void:
		if rig:
			rig._apply_als_modifier()
