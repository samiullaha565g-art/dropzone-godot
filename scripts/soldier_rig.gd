class_name SoldierRig
extends Node3D

var anim_player: AnimationPlayer = null
var anim_tree: AnimationTree = null
var state_machine: AnimationNodeStateMachinePlayback = null
var skeleton: Skeleton3D = null
var hand_attach: BoneAttachment3D = null
var model_root: Node3D = null
var current_state := ""
var fallback_mode := false

# Cached bone indices for ALS-style procedural overlays
var b_pelvis := -1
var b_spine := -1
var b_spine1 := -1
var b_spine2 := -1
var b_neck := -1
var b_head := -1
var b_l_clav := -1; var b_r_clav := -1
var b_l_uarm := -1; var b_r_uarm := -1
var b_l_farm := -1; var b_r_farm := -1
var b_l_hand := -1; var b_r_hand := -1
var b_l_thigh := -1; var b_r_thigh := -1
var b_l_calf := -1; var b_r_calf := -1
var b_l_foot := -1; var b_r_foot := -1

# Overlay state updated by PlayerController / BotController each frame
var lean_amt := 0.0
var aim_pitch := 0.0
var aim_blend := 0.0        # 0 = relaxed/carry, 1 = hip/ADS aim
var ads_blend := 0.0
var reload_prog := -1.0     # -1 = not reloading, 0..1 = reload cycle
var crouch_blend := 0.0
var prone_blend := 0.0
var airborne_blend := 0.0
var sprint_blend := 0.0
var vault_blend := 0.0      # 0..1 vault/mantle arm-reach arc
var strafe_lean := 0.0      # lateral velocity banking
var crawl_phase := 0.0
var walk_phase := 0.0
var recoil_kick := 0.0
var has_weapon := false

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
const WANTED_CLIPS := ["idle", "idle_breathe", "idle_look_around", "walk", "stroll", "walk_start", "walk_stop", "turn_left_90", "turn_right_90", "drink"]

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
		for ti in range(src.get_track_count()):
			var ttype := src.track_get_type(ti)
			if ttype != Animation.TYPE_POSITION_3D and ttype != Animation.TYPE_ROTATION_3D:
				continue
			var raw_path := str(src.track_get_path(ti))
			var parts := raw_path.split("/")
			var bone_name := parts[parts.size() - 1]
			if ":" in bone_name:
				bone_name = bone_name.split(":")[-1]
			var bi := target_sk.find_bone(bone_name)
			if bi < 0:
				continue
			# Only copy root Pelvis translation so limbs never stretch across proportions
			if ttype == Animation.TYPE_POSITION_3D and bone_name != "Bip01 Pelvis":
				continue
			var nti := na.add_track(ttype)
			na.track_set_path(nti, NodePath("%s:%s" % [sk_path, bone_name]))
			na.track_set_interpolation_type(nti, Animation.INTERPOLATION_LINEAR)
			var kcount := src.track_get_key_count(ti)
			for ki in range(kcount):
				na.track_insert_key(nti, src.track_get_key_time(ti, ki), src.track_get_key_value(ti, ki))
		if na.get_track_count() > 0:
			lib.add_animation(cname, na)
	ainst.free()
	_shared_lib = lib
	return _shared_lib

func setup(avatar_idx: int = 0, tint: Color = Color(1, 1, 1), is_player: bool = false) -> void:
	var scn := _get_avatar(avatar_idx)
	if scn == null:
		_build_fallback(tint)
		return

	model_root = scn.instantiate()
	# Microsoft Rocketbox avatars face +Z; rotate PI so forward matches Godot -Z
	model_root.rotation.y = PI
	add_child(model_root)

	skeleton = _find_node_of_type_s(model_root, "Skeleton3D") as Skeleton3D
	if skeleton == null:
		_build_fallback(tint)
		return

	# Ensure crisp shadows + PBR roughness tuning on human skin & gear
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
						dup.albedo_color = dup.albedo_color.lerp(tint, 0.35)
						mi.set_surface_override_material(s, dup)

	_cache_bones()

	# Attach weapon natively to Right Hand bone
	if b_r_hand >= 0:
		hand_attach = BoneAttachment3D.new()
		hand_attach.bone_name = skeleton.get_bone_name(b_r_hand)
		skeleton.add_child(hand_attach)

	# Build AnimationPlayer + retargeted Rocketbox human mocap library
	anim_player = AnimationPlayer.new()
	anim_player.name = "AnimPlayer"
	model_root.add_child(anim_player)
	var sk_rel := str(model_root.get_path_to(skeleton))
	var lib := _get_shared_lib(skeleton, sk_rel)
	if lib != null:
		anim_player.add_animation_library("", lib)

	# Build ALS-style Godot 4 AnimationTree StateMachine + BlendSpace1D
	_build_als_animation_tree()

	# Connect bone-pose modification signal so procedural overlays stack cleanly over mocap!
	if skeleton.has_signal("skeleton_updated"):
		skeleton.skeleton_updated.connect(_apply_als_procedural_layer)

func _cache_bones() -> void:
	b_pelvis = skeleton.find_bone("Bip01 Pelvis")
	b_spine = skeleton.find_bone("Bip01 Spine")
	b_spine1 = skeleton.find_bone("Bip01 Spine1")
	b_spine2 = skeleton.find_bone("Bip01 Spine2")
	b_neck = skeleton.find_bone("Bip01 Neck")
	b_head = skeleton.find_bone("Bip01 Head")
	b_l_clav = skeleton.find_bone("Bip01 L Clavicle")
	b_r_clav = skeleton.find_bone("Bip01 R Clavicle")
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

	# Idle node (blended breathing idle)
	var idle_node := AnimationNodeAnimation.new()
	idle_node.animation = "idle_breathe" if anim_player.has_animation("idle_breathe") else "idle"
	sm.add_node("Idle", idle_node)

	# Locomotion BlendSpace1D (stroll -> walk -> brisk jog/sprint speed scale)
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

	# Start/Stop & Turn-in-place transition states (ALS signature!)
	if anim_player.has_animation("walk_start"):
		var ws := AnimationNodeAnimation.new(); ws.animation = "walk_start"
		sm.add_node("StartMove", ws)
		var t_ms := AnimationNodeStateMachineTransition.new(); t_ms.xfade_time = 0.14; t_ms.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END
		sm.add_transition("StartMove", "Move", t_ms)
	if anim_player.has_animation("walk_stop"):
		var wst := AnimationNodeAnimation.new(); wst.animation = "walk_stop"
		sm.add_node("StopMove", wst)
		var t_si := AnimationNodeStateMachineTransition.new(); t_si.xfade_time = 0.16; t_si.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END
		sm.add_transition("StopMove", "Idle", t_si)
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

	# Crossfade transitions
	var t_start := AnimationNodeStateMachineTransition.new(); t_start.xfade_time = 0.0
	sm.add_transition("Start", "Idle", t_start)
	var t_im := AnimationNodeStateMachineTransition.new(); t_im.xfade_time = 0.18
	sm.add_transition("Idle", "Move", t_im)
	var t_mi := AnimationNodeStateMachineTransition.new(); t_mi.xfade_time = 0.18
	sm.add_transition("Move", "Idle", t_mi)

	# Wrap StateMachine + TimeScale so sprint/crouch play back speed-matched with zero foot sliding
	var root_bt := AnimationNodeBlendTree.new()
	root_bt.add_node("SM", sm)
	var ts := AnimationNodeTimeScale.new()
	root_bt.add_node("Speed", ts)
	root_bt.connect_node("Speed", 0, "SM")
	root_bt.connect_node("output", 0, "Speed")

	anim_tree = AnimationTree.new()
	anim_tree.name = "ALSAnimTree"
	anim_tree.tree_root = root_bt
	anim_tree.anim_player = anim_tree.get_path_to(anim_player) if false else NodePath("../AnimPlayer")
	model_root.add_child(anim_tree)
	anim_tree.anim_player = anim_tree.get_path_to(anim_player)
	anim_tree.active = true
	state_machine = anim_tree.get("parameters/SM/playback") as AnimationNodeStateMachinePlayback
	if state_machine:
		state_machine.travel("Idle")
	anim_tree.advance(randf_range(0.02, 0.3))
	current_state = "Idle"

func update_locomotion(spd_xz: float, want_sprint: bool, turn_dir: int = 0) -> void:
	if anim_tree == null or state_machine == null:
		return
	var next_state := "Idle"
	if spd_xz > 0.32:
		next_state = "Move"
		anim_tree.set("parameters/SM/Move/blend_position", clampf(spd_xz, 0.0, 7.5))
		var tscale := clampf(spd_xz / (4.8 if want_sprint else 3.4), 0.72, 1.85)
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

func _add_bone_rot(bi: int, euler: Vector3, weight: float = 1.0) -> void:
	if bi < 0 or weight <= 0.005:
		return
	var cur := skeleton.get_bone_pose_rotation(bi)
	var delta_q := Quaternion.from_euler(euler * weight)
	skeleton.set_bone_pose_rotation(bi, cur * delta_q)

func _apply_als_procedural_layer() -> void:
	if skeleton == null:
		return
	# 1. Pelvis crouch / crawl / jump drop
	if b_pelvis >= 0:
		var pp := skeleton.get_bone_pose_position(b_pelvis)
		pp.y -= crouch_blend * 0.28 + prone_blend * 0.62
		skeleton.set_bone_pose_position(b_pelvis, pp)

	# 2. ALS Spine: lean/peek + sprint lean + velocity banking + crouch hunch + aim pitch
	var pitch_sp := aim_pitch * 0.45 * (0.4 + 0.6 * aim_blend)
	_add_bone_rot(b_spine, Vector3(0.0, 0.0, -sprint_blend * 0.16 - crouch_blend * 0.26 - vault_blend * 0.35), 1.0)
	_add_bone_rot(b_spine1, Vector3(lean_amt * 0.22 + strafe_lean * 0.08, 0.0, -pitch_sp * 0.5), 1.0)
	_add_bone_rot(b_spine2, Vector3(lean_amt * 0.18, 0.0, -pitch_sp * 0.5), 1.0)
	_add_bone_rot(b_head, Vector3(0.0, 0.0, -pitch_sp * 0.4 + crouch_blend * 0.22 + prone_blend * 0.65), 1.0)

	# 3. Crouch knee/thigh tuck (authentic tactical squat!)
	if crouch_blend > 0.01:
		var cr := crouch_blend * (1.0 - prone_blend)
		_add_bone_rot(b_l_thigh, Vector3(0.0, 0.0, 0.72), cr)
		_add_bone_rot(b_r_thigh, Vector3(0.0, 0.0, 0.72), cr)
		_add_bone_rot(b_l_calf, Vector3(0.0, 0.0, -1.18), cr)
		_add_bone_rot(b_r_calf, Vector3(0.0, 0.0, -1.18), cr)
		_add_bone_rot(b_l_foot, Vector3(0.0, 0.0, 0.46), cr)
		_add_bone_rot(b_r_foot, Vector3(0.0, 0.0, 0.46), cr)

	# 4. Airborne leg tuck
	if airborne_blend > 0.01:
		_add_bone_rot(b_l_thigh, Vector3(0.0, 0.0, 0.42), airborne_blend)
		_add_bone_rot(b_r_thigh, Vector3(0.0, 0.0, 0.18), airborne_blend)
		_add_bone_rot(b_l_calf, Vector3(0.0, 0.0, -0.78), airborne_blend)
		_add_bone_rot(b_r_calf, Vector3(0.0, 0.0, -0.52), airborne_blend)

	# 5. Prone crawl limb cycle
	if prone_blend > 0.01:
		var sw := sin(crawl_phase) * 0.35
		_add_bone_rot(b_l_thigh, Vector3(0.0, sw, 0.12), prone_blend)
		_add_bone_rot(b_r_thigh, Vector3(0.0, -sw, 0.12), prone_blend)
		_add_bone_rot(b_l_calf, Vector3(0.0, 0.0, -0.35 - absf(sw) * 0.4), prone_blend)
		_add_bone_rot(b_r_calf, Vector3(0.0, 0.0, -0.35 - absf(sw) * 0.4), prone_blend)

	# 6. Rifle carry / ADS / Reload / Vault upper-body pose!
	if has_weapon or vault_blend > 0.01:
		var arm_w := clampf(0.85 - sprint_blend * 0.35 + ads_blend * 0.25, 0.0, 1.0)
		var rel_dip := 0.0
		var rel_l_move := 0.0
		if reload_prog >= 0.0:
			rel_dip = sin(clampf(reload_prog, 0.0, 1.0) * PI) * 0.42
			rel_l_move = sin(clampf(reload_prog * 1.4, 0.0, 1.0) * PI) * 0.35
		var v_reach := vault_blend * 0.85
		# Right arm holding pistol grip / raising to shoulder on ADS
		_add_bone_rot(b_r_uarm, Vector3(-0.35, -0.55 - ads_blend * 0.2, 0.95 - sprint_blend * 0.45 + recoil_kick * 0.18 - rel_dip * 0.3 + v_reach), arm_w)
		_add_bone_rot(b_r_farm, Vector3(0.0, -0.65, 0.55 + ads_blend * 0.25), arm_w)
		# Left arm supporting handguard / dipping during mag-swap reload
		_add_bone_rot(b_l_uarm, Vector3(0.42, 0.82, 1.05 - sprint_blend * 0.35 - rel_l_move + v_reach), arm_w)
		_add_bone_rot(b_l_farm, Vector3(0.0, 0.55, 0.72 + rel_l_move * 0.8), arm_w)

func attach_weapon(gun: Node3D) -> void:
	has_weapon = (gun != null)
	if hand_attach:
		for c in hand_attach.get_children():
			c.queue_free()
		if gun:
			gun.position = Vector3(0.04, 0.02, -0.10)
			gun.rotation = Vector3(-0.1, -PI * 0.5, 0.0)
			hand_attach.add_child(gun)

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
