class_name SoldierRig
extends Node3D

var anim_player: AnimationPlayer = null
var anim_tree: AnimationTree = null
var state_machine: AnimationNodeStateMachinePlayback = null
var skeleton: Skeleton3D = null
var model_root: Node3D = null
var weapon_pivot: Node3D = null
var gun_node: Node3D = null
var _modifier: _ALSModifier = null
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
var crouch_blend := 0.0
var prone_blend := 0.0
var airborne_blend := 0.0
var sprint_blend := 0.0
var vault_blend := 0.0
var strafe_lean := 0.0
var crawl_phase := 0.0
var walk_phase := 0.0
var recoil_kick := 0.0
var has_weapon := false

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
			# Only copy Pelvis position (and strip horizontal root motion X/Z so model stays INSIDE capsule!)
			if ttype == Animation.TYPE_POSITION_3D and bone_name != "Bip01 Pelvis":
				continue
			# Walk/stroll/start/stop ONLY drive lower body so arms NEVER flail out of rifle hold!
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
					# Lock X=0, Z=0 (kills root-motion drift/loop teleport!) — keep Y vertical bob only!
					val = Vector3(0.0, v.y, 0.0)
				na.track_insert_key(nti, t, val)
		if na.get_track_count() > 0:
			lib.add_animation(cname, na)
	ainst.free()
	_shared_lib = lib
	return _shared_lib

func setup(avatar_idx: int = 0, tint: Color = Color(1, 1, 1), is_player: bool = false) -> void:
	# Always build weapon_pivot first in SoldierRig local space (forward = -Z, right = +X, up = +Y)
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

	# Crisp shadows + optional tint
	var meshes: Array[Node] = []
	_collect_meshes(model_root, meshes)
	for n in meshes:
		var mi := n as MeshInstance3D
		if mi:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			if not is_player and tint != Color(1, 1, 1):
				for s in range(mi.get_surface_override_material_count()):
					var base := mi.get_active_material(s)
					if base is StandardMaterial3D:
						var dup := (base as StandardMaterial3D).duplicate() as StandardMaterial3D
						dup.albedo_color = dup.albedo_color.lerp(tint, 0.30)
						mi.set_surface_override_material(s, dup)

	_cache_bones()

	# Build AnimationPlayer with root-motion-stripped & lower-body-filtered library
	anim_player = AnimationPlayer.new()
	anim_player.name = "AnimPlayer"
	model_root.add_child(anim_player)
	var sk_rel := str(model_root.get_path_to(skeleton))
	var lib := _get_shared_lib(skeleton, sk_rel)
	if lib != null:
		anim_player.add_animation_library("", lib)

	_build_als_animation_tree()

	# Native Godot 4.3+ SkeletonModifier3D runs cleanly AFTER AnimationTree pose & BEFORE skinning!
	_modifier = _ALSModifier.new()
	_modifier.rig = self
	skeleton.add_child(_modifier)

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
	var t_im := AnimationNodeStateMachineTransition.new(); t_im.xfade_time = 0.16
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

func update_locomotion(spd_xz: float, want_sprint: bool, turn_dir: int = 0) -> void:
	_update_weapon_pivot()
	if anim_tree == null or state_machine == null:
		return
	var next_state := "Idle"
	if spd_xz > 0.32:
		next_state = "Move"
		anim_tree.set("parameters/SM/Move/blend_position", clampf(spd_xz, 0.0, 7.5))
		var tscale := clampf(spd_xz / (4.4 if want_sprint else 3.2), 0.72, 1.80)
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

func _update_weapon_pivot() -> void:
	if weapon_pivot == null:
		return
	# Compute crisp world-aligned weapon pocket in SoldierRig local space (forward = -Z, right = +X, up = +Y)
	var crouch_drop := crouch_blend * 0.32 + prone_blend * 0.85
	var base_pos := Vector3(0.16 + lean_amt * 0.14, 1.30 - crouch_drop, -0.18)
	var sprint_off := Vector3(-0.07, -0.10, 0.04) * sprint_blend
	var ads_off := Vector3(-0.05, 0.11, 0.02) * ads_blend
	var rel_off := Vector3(0.0, 0.0, 0.0)
	var rel_tilt := 0.0
	if reload_prog >= 0.0:
		var rp := sin(clampf(reload_prog, 0.0, 1.0) * PI)
		rel_off = Vector3(-0.04 * rp, -0.07 * rp, 0.04 * rp)
		rel_tilt = rp * 0.42

	var recoil_z := recoil_kick * 0.06
	var sway_y := sin(walk_phase * 2.0) * 0.012 * (1.0 - ads_blend)
	weapon_pivot.position = base_pos + sprint_off + ads_off + rel_off + Vector3(0, sway_y, recoil_z)

	# Forward barrel points strictly down -Z, pitches with camera aim, rolls with lean/peek
	var pitch_x := clampf(aim_pitch, -0.9, 0.9) * (1.0 - sprint_blend * 0.8) - sprint_blend * 0.28 + recoil_kick * 0.09
	var yaw_y := sprint_blend * 0.58 - rel_tilt * 0.35
	var roll_z := -lean_amt * 0.18 + rel_tilt * 0.55
	weapon_pivot.rotation = Vector3(pitch_x, yaw_y, roll_z)

	# Cache exact world-space->rig-local grip & foregrip points for 2-bone arm IK!
	var xf := weapon_pivot.transform
	grip_r_local = xf * Vector3(0.0, -0.075, 0.09)
	grip_l_local = xf * Vector3(-0.015, -0.035, -0.22 - (0.04 if reload_prog >= 0.0 else 0.0))
	if reload_prog >= 0.0:
		var drop := sin(clampf(reload_prog, 0.0, 1.0) * PI) * 0.20
		grip_l_local.y -= drop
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
	var f_dir := target_sk - elbow_pos
	_aim_bone_global(b_upper, u_dir, Vector3.UP)
	var real_elbow := _get_fk_pose(b_fore).origin
	_aim_bone_global(b_fore, target_sk - real_elbow, Vector3.UP)
	_aim_bone_global(b_hand, target_sk - real_elbow, Vector3.UP)

func _apply_als_modifier() -> void:
	if skeleton == null:
		return
	# 1. Strip horizontal Pelvis drift unconditionally + apply crouch/prone vertical drop
	if b_pelvis >= 0:
		var pp := skeleton.get_bone_pose_position(b_pelvis)
		pp.x = 0.0
		pp.z = 0.0
		pp.y = clampf(pp.y, 0.80, 0.95) - crouch_blend * 0.28 - prone_blend * 0.58
		skeleton.set_bone_pose_position(b_pelvis, pp)

	# 2. Spine lean, sprint pitch, aim pitch, crouch hunch (Bip01 Spine X=up, Y=fwd(+Z), Z=left(+X))
	var pitch_sp := aim_pitch * 0.42
	if b_spine >= 0:
		var q := skeleton.get_bone_pose_rotation(b_spine)
		q = q * Quaternion.from_euler(Vector3(0.0, 0.0, sprint_blend * 0.14 + crouch_blend * 0.20 + vault_blend * 0.28))
		skeleton.set_bone_pose_rotation(b_spine, q)
	if b_spine1 >= 0:
		var q1 := skeleton.get_bone_pose_rotation(b_spine1)
		q1 = q1 * Quaternion.from_euler(Vector3(-lean_amt * 0.22 - strafe_lean * 0.08, 0.0, pitch_sp * 0.45))
		skeleton.set_bone_pose_rotation(b_spine1, q1)
	if b_spine2 >= 0:
		var q2 := skeleton.get_bone_pose_rotation(b_spine2)
		q2 = q2 * Quaternion.from_euler(Vector3(-lean_amt * 0.16, 0.0, pitch_sp * 0.45))
		skeleton.set_bone_pose_rotation(b_spine2, q2)

	# 3. Crouch knee/thigh tuck (in skeleton space avatar faces +Z, right=-X, left=+X)
	if crouch_blend > 0.02:
		var cr := crouch_blend * (1.0 - prone_blend)
		_aim_bone_global(b_l_thigh, Vector3(0.10, -0.58, 0.81).lerp(Vector3(0.08, -1.0, 0.04), 1.0 - cr), Vector3.FORWARD)
		_aim_bone_global(b_r_thigh, Vector3(-0.10, -0.62, 0.78).lerp(Vector3(-0.08, -1.0, 0.04), 1.0 - cr), Vector3.FORWARD)
		_aim_bone_global(b_l_calf, Vector3(0.04, -0.92, -0.38).lerp(Vector3(0.0, -1.0, -0.05), 1.0 - cr), Vector3.FORWARD)
		_aim_bone_global(b_r_calf, Vector3(-0.04, -0.90, -0.44).lerp(Vector3(0.0, -1.0, -0.05), 1.0 - cr), Vector3.FORWARD)

	# 4. Airborne tuck
	if airborne_blend > 0.05:
		var ab := airborne_blend
		_aim_bone_global(b_l_thigh, Vector3(0.08, -0.78, 0.62), Vector3.FORWARD)
		_aim_bone_global(b_r_thigh, Vector3(-0.08, -0.92, 0.36), Vector3.FORWARD)
		_aim_bone_global(b_l_calf, Vector3(0.0, -0.72, -0.69 * ab), Vector3.FORWARD)
		_aim_bone_global(b_r_calf, Vector3(0.0, -0.84, -0.52 * ab), Vector3.FORWARD)

	# 5. Analytical 2-Bone IK locking BOTH hands cleanly to rifle pistol grip & foregrip!
	if has_weapon or vault_blend > 0.05:
		# Convert SoldierRig-local grip targets (fwd=-Z, right=+X) into Skeleton3D space (rotated PI -> fwd=+Z, right=-X!)
		var t_r := Vector3(-grip_r_local.x, grip_r_local.y, -grip_r_local.z)
		var t_l := Vector3(-grip_l_local.x, grip_l_local.y, -grip_l_local.z)
		if vault_blend > 0.05:
			t_r = t_r.lerp(Vector3(-0.28, 1.55, 0.45), vault_blend)
			t_l = t_l.lerp(Vector3(0.28, 1.55, 0.45), vault_blend)
		# Natural downward/outward elbow poles in Skeleton3D space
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
