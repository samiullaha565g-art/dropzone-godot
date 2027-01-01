class_name SoldierRig
extends Node3D

var anim_player: AnimationPlayer = null
var skeleton: Skeleton3D = null
var spine_idx := -1
var hand_attach: BoneAttachment3D = null
var current_anim := ""
var model_root: Node3D = null
var fallback_mode := false

static var _soldier_scene: PackedScene = null

static func _get_scene() -> PackedScene:
	if _soldier_scene == null and ResourceLoader.exists("res://assets/models/Soldier.glb"):
		_soldier_scene = load("res://assets/models/Soldier.glb")
	return _soldier_scene

func setup(tint: Color = Color(1, 1, 1), is_player: bool = false) -> void:
	var scn := _get_scene()
	if scn == null:
		_build_fallback(tint)
		return
	model_root = scn.instantiate()
	# In glTF/Three.js Soldier.glb faces -Z; ensure forward aligns with Godot's -Z
	add_child(model_root)

	skeleton = _find_node_of_type(model_root, "Skeleton3D") as Skeleton3D
	anim_player = _find_node_of_type(model_root, "AnimationPlayer") as AnimationPlayer

	# Ensure meshes receive/cast crisp shadows & tint bots uniquely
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
						var dup := (base as StandardMaterial3D).duplicate()
						dup.albedo_color = tint
						mi.set_surface_override_material(s, dup)

	# Ensure Idle / Walk / Run loop seamlessly
	if anim_player:
		for anim_name in anim_player.get_animation_list():
			var anim := anim_player.get_animation(anim_name)
			if anim and anim_name in ["Idle", "Walk", "Run"]:
				anim.loop_mode = Animation.LOOP_LINEAR
		play_anim("Idle", 0.0)
		anim_player.advance(randf_range(0.02, 0.35))

	# Bind Spine1 lean bone + RightHand weapon mount
	if skeleton:
		for i in range(skeleton.get_bone_count()):
			var bn := skeleton.get_bone_name(i)
			if spine_idx == -1 and bn.ends_with("Spine1"):
				spine_idx = i
			if hand_attach == null and bn.ends_with("RightHand") and not ("Thumb" in bn or "Index" in bn):
				hand_attach = BoneAttachment3D.new()
				hand_attach.bone_name = bn
				skeleton.add_child(hand_attach)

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

func play_anim(next_name: String, fade: float = 0.16, speed: float = 1.0) -> void:
	if anim_player == null or not anim_player.has_animation(next_name):
		return
	anim_player.speed_scale = speed
	if current_anim == next_name:
		return
	current_anim = next_name
	anim_player.play(next_name, fade)

func set_spine_lean(lean: float) -> void:
	if skeleton == null or spine_idx < 0:
		return
	var q := Quaternion.from_euler(Vector3(0.0, 0.0, -lean * 0.34))
	skeleton.set_bone_pose_rotation(spine_idx, q)

func attach_weapon(gun: Node3D) -> void:
	if hand_attach:
		for c in hand_attach.get_children():
			c.queue_free()
		if gun:
			# Offset gun slightly forward from right palm so grip sits in hand
			gun.position = Vector3(0.02, 0.08, -0.14)
			gun.rotation = Vector3(-PI * 0.48, 0.0, 0.0)
			hand_attach.add_child(gun)

func _find_node_of_type(node: Node, type_name: String) -> Node:
	if node.get_class() == type_name:
		return node
	for c in node.get_children():
		var r := _find_node_of_type(c, type_name)
		if r != null:
			return r
	return null

func _collect_meshes(node: Node, out: Array[Node]) -> void:
	if node is MeshInstance3D:
		out.append(node)
	for c in node.get_children():
		_collect_meshes(c, out)
