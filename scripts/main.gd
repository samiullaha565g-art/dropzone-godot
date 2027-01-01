extends Node3D

var ballistics: Ballistics
var player: PlayerController
var hud: GameHUD
var sun: DirectionalLight3D
var grass_mmi: MultiMeshInstance3D
var bots: Array[BotController] = []
var loot_items: Array[Dictionary] = []
var loot_root: Node3D
var _next_id := 1
var _demo_ang := 0.0
var _loot_timer := 0.0

func _ready() -> void:
	_setup_environment()
	grass_mmi = WorldBuilder.build(self)

	ballistics = Ballistics.new()
	ballistics.main_ref = self
	add_child(ballistics)

	loot_root = Node3D.new()
	add_child(loot_root)

	player = PlayerController.new()
	player.ballistics = ballistics
	add_child(player)

	hud = GameHUD.new()
	hud.player = player
	hud.main_ref = self
	add_child(hud)

	player.hud_dirty.connect(hud.sync_weapon_hud)
	player.feed_msg.connect(func(t, k): hud.push_feed(t, k))
	hud.play_pressed.connect(_on_play)
	hud.refill_pressed.connect(_on_refill)
	hud.reset_pressed.connect(_reset_match)
	hud.pickup_requested.connect(func(it): _pickup_item(it, true))

	_reset_match()

var _env: Environment

func _setup_environment() -> void:
	_env = Environment.new()
	set_hdri_sky("day")
	_env.background_mode = Environment.BG_SKY
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.tonemap_exposure = 0.88
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_energy = 0.56
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_env.fog_enabled = true
	_env.fog_light_color = Color(0.70, 0.79, 0.88)
	_env.fog_density = 0.0014
	_env.fog_aerial_perspective = 0.65
	_env.glow_enabled = true
	_env.glow_intensity = 0.42
	_env.glow_bloom = 0.10

	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.94, 0.84)
	sun.light_energy = 1.45
	sun.rotation_degrees = Vector3(-46, 36, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 135.0
	sun.shadow_blur = 1.35
	add_child(sun)

func set_hdri_sky(mode: String) -> void:
	if _env == null:
		return
	var p := "res://assets/hdri/sky_meadow_1k.hdr" if mode == "meadow" else "res://assets/hdri/sky_day_1k.hdr"
	var sky := Sky.new()
	if ResourceLoader.exists(p):
		var pm := PanoramaSkyMaterial.new()
		pm.panorama = load(p)
		sky.sky_material = pm
		if sun:
			sun.light_color = Color(1.0, 0.88, 0.72) if mode == "meadow" else Color(1.0, 0.95, 0.86)
			sun.rotation_degrees = Vector3(-26, 62, 0) if mode == "meadow" else Vector3(-44, 38, 0)
	else:
		var sm := ProceduralSkyMaterial.new()
		sm.sky_top_color = Color(0.18, 0.42, 0.74)
		sm.sky_horizon_color = Color(0.76, 0.82, 0.86)
		sky.sky_material = sm
	_env.sky = sky

func _on_play() -> void:
	player.game_started = true
	hud.sync_weapon_hud()
	hud.push_feed("Godot 4.8 Ultra HD · Dynamic Forest & Town!", "loot")

func _on_refill() -> void:
	player.ammo = {"556": 180, "762": 120, "9mm": 180, "12g": 32}
	player.heals = 3; player.drinks = 3; player.frags = 4; player.hp = 100.0
	hud.sync_weapon_hud()

func _reset_match() -> void:
	ballistics.clear_all()
	_spawn_loot()
	_spawn_bots()
	player.reset_player()
	hud.sync_weapon_hud()

func _clear_loot() -> void:
	for c in loot_root.get_children():
		c.queue_free()
	loot_items.clear()

func _add_loot(x: float, z: float, ltype: String, data: Dictionary, y: float = 0.0) -> void:
	if y == 0.0:
		y = WorldBuilder.terrain_height(x, z)
	var g := Node3D.new()
	g.position = Vector3(x, y, z)
	var mesh: Node3D = null
	if ltype == "weapon":
		mesh = GunBuilder.build(data["w_id"])
		mesh.rotation.z = PI * 0.5
		mesh.scale = Vector3.ONE * 1.15
		mesh.position.y = 0.14
	elif ltype == "ammo":
		var scn := WorldBuilder._get_cc0_model("ammo_box")
		if scn:
			mesh = scn.instantiate() as Node3D
			mesh.scale = Vector3.ONE * 0.9
	elif ltype == "heal":
		var scn := WorldBuilder._get_cc0_model("medical_box")
		if scn:
			mesh = scn.instantiate() as Node3D
			mesh.scale = Vector3.ONE * 0.9
	if mesh == null:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var mat := StandardMaterial3D.new()
		mat.albedo_color = WeaponData.loot_color(ltype)
		mat.roughness = 0.5
		if ltype == "ammo": bm.size = Vector3(0.34, 0.18, 0.24)
		elif ltype == "scope": bm.size = Vector3(0.28, 0.14, 0.14); mat.albedo_color = Color(0.14, 0.16, 0.18); mat.metallic = 0.8
		elif ltype == "helmet": bm.size = Vector3(0.32, 0.26, 0.32); mat.albedo_color = Color(0.33, 0.40, 0.34)
		elif ltype == "vest": bm.size = Vector3(0.40, 0.14, 0.36); mat.albedo_color = Color(0.33, 0.39, 0.32)
		elif ltype == "heal": bm.size = Vector3(0.30, 0.14, 0.24); mat.albedo_color = Color(0.88, 0.90, 0.89)
		elif ltype == "drink": bm.size = Vector3(0.12, 0.24, 0.12); mat.albedo_color = Color(0.21, 0.62, 0.88); mat.metallic = 0.5
		elif ltype == "frag": bm.size = Vector3(0.16, 0.16, 0.16); mat.albedo_color = Color(0.32, 0.38, 0.26)
		else: bm.size = Vector3(0.24, 0.10, 0.24); mat.albedo_color = Color(0.24, 0.26, 0.28); mat.metallic = 0.7
		mi.mesh = bm; mi.material_override = mat; mi.position.y = 0.12
		mesh = mi
	g.add_child(mesh)

	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new(); tm.inner_radius = 0.34; tm.outer_radius = 0.42; tm.rings = 20; tm.ring_segments = 6
	ring.mesh = tm
	var rm := StandardMaterial3D.new()
	rm.albedo_color = WeaponData.loot_color(ltype)
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material_override = rm
	ring.position.y = 0.045
	ring.scale.y = 0.18
	g.add_child(ring)

	loot_root.add_child(g)
	loot_items.append({"id": _next_id, "pos": Vector3(x, y, z), "type": ltype, "data": data, "node": g})
	_next_id += 1

func _spawn_loot() -> void:
	_clear_loot()
	# Spawn plaza loot
	_add_loot(-1.5, -0.3, "weapon", {"w_id": "m416"})
	_add_loot(1.6, -0.5, "weapon", {"w_id": "akm"})
	_add_loot(0.0, -2.6, "ammo", {"ammo_type": "556", "qty": 90})
	_add_loot(2.4, -2.0, "scope", {"scope": 4})
	_add_loot(-2.5, -2.1, "scope", {"scope": 6})
	_add_loot(-0.2, -5.2, "vest", {"level": 2})
	_add_loot(1.2, -5.4, "helmet", {"level": 2})
	_add_loot(-3.5, -4.5, "attach", {"kind": "comp"})
	_add_loot(3.5, -4.4, "attach", {"kind": "ext_mag"})
	_add_loot(-8.2, -9.0, "weapon", {"w_id": "ump"})
	_add_loot(8.2, -9.5, "weapon", {"w_id": "s1897"})
	_add_loot(6.0, 9.2, "drink", {"qty": 2})
	_add_loot(-5.5, 9.0, "heal", {"qty": 1})
	_add_loot(0.8, 10.6, "frag", {"qty": 2})
	# Police Station Interior (NW Town)
	_add_loot(-19.5, -18.5, "weapon", {"w_id": "m416"}, 0.06)
	_add_loot(-25.0, -21.5, "helmet", {"level": 3}, 0.06)
	_add_loot(-16.0, -19.5, "vest", {"level": 3}, 0.06)
	# Townhouse Interior (NE Town, 1st & 2nd floor)
	_add_loot(15.5, -17.5, "weapon", {"w_id": "akm"}, 0.06)
	_add_loot(22.5, -21.0, "heal", {"qty": 2}, 0.06)
	_add_loot(17.0, -16.0, "weapon", {"w_id": "k98"}, 3.5)
	_add_loot(21.0, -17.0, "scope", {"scope": 6}, 3.5)
	# General Store Interior (SE Town)
	_add_loot(16.5, 16.5, "weapon", {"w_id": "ump"}, 0.06)
	_add_loot(22.5, 20.0, "drink", {"qty": 3}, 0.06)
	# Metal Warehouse Interior (Far NW)
	_add_loot(-51.5, -20.5, "weapon", {"w_id": "s1897"}, 0.06)
	_add_loot(-54.0, -14.5, "vest", {"level": 3}, 0.06)
	# Forest Ranger Cabin Interior (SE Forest)
	_add_loot(39.5, 49.0, "weapon", {"w_id": "k98"}, 0.14)
	_add_loot(41.5, 48.0, "heal", {"qty": 2}, 0.14)
	# Firing Range & Watchtower
	_add_loot(-21, 11.2, "weapon", {"w_id": "k98"})
	_add_loot(28, 30, "weapon", {"w_id": "k98"}, 4.2)

func _spawn_bots() -> void:
	for b in bots:
		if is_instance_valid(b):
			b.queue_free()
	bots.clear()

	for d in [Vector3(-28, 0, 22), Vector3(-24, 0, 30), Vector3(-20, 0, 38), Vector3(-28, 0, 44)]:
		var b := BotController.new()
		b.setup("dummy", d, 0.0, 0.0, 1, 1, Color(0.82, 0.80, 0.75), 3)
		b.bot_hit.connect(_on_bot_hit)
		add_child(b)
		bots.append(b)

	var patrols := [
		[Vector3(-7, 0, -19), 4.0, 3.0, 2, 2, Color(1, 1, 1), 1],
		[Vector3(-22, 0, -20), 3.0, 2.0, 1, 1, Color(1, 1, 1), 2],
		[Vector3(18, 0, -20), 4.0, 2.0, 1, 2, Color(1, 1, 1), 3],
		[Vector3(16, 0, -4), 5.0, 2.0, 2, 1, Color(1, 1, 1), 1],
		[Vector3(18, 0, 28), 5.0, 4.0, 1, 2, Color(1, 1, 1), 2],
		[Vector3(-48, 0, -16), 4.0, 3.0, 2, 2, Color(1, 1, 1), 3],
		[Vector3(36, 0, 40), 5.0, 4.0, 1, 1, Color(1, 1, 1), 1],
		[Vector3(-10, 0, 48), 6.0, 4.0, 1, 2, Color(1, 1, 1), 2],
	]
	for p in patrols:
		var b := BotController.new()
		b.setup("bot", p[0], p[1], p[2], p[3], p[4], p[5], p[6])
		b.player_ref = player
		b.ballistics_ref = ballistics
		b.bots_fire_back = hud.bots_fire_back
		b.bot_hit.connect(_on_bot_hit)
		add_child(b)
		bots.append(b)

func set_bots_fire_back(on: bool) -> void:
	for b in bots:
		b.bots_fire_back = on

func count_alive_bots() -> int:
	var n := 0
	for b in bots:
		if b.kind == "bot" and b.alive:
			n += 1
	return n

func _on_bot_hit(bot: BotController, dmg: int, is_head: bool, killed: bool, pos: Vector3) -> void:
	hud.show_hitmarker(is_head, killed)
	SFX.play("hit_head" if is_head else "hit_body", -2.0 if killed else -5.0)
	hud.spawn_dmg_popup(pos, dmg, is_head)
	if killed:
		if bot.kind == "bot":
			player.kills += 1
			hud.push_feed("Eliminated Bot%s" % (" (HEADSHOT)" if is_head else ""), "kill")
			_add_loot(bot.global_position.x, bot.global_position.z, "heal", {"qty": 1}, bot.global_position.y)
			_add_loot(bot.global_position.x + 0.5, bot.global_position.z + 0.3, "ammo", {"ammo_type": ["556", "762", "9mm"][randi() % 3], "qty": 45}, bot.global_position.y)
		else:
			var dist := int(round(bot.global_position.distance_to(player.global_position)))
			hud.push_feed("Target Down (%dm)" % dist, "")
		ballistics.spawn_burst(bot.global_position + Vector3(0, 1.0, 0), Color(0.95, 0.45, 0.18), 10)
		hud.sync_weapon_hud()

func damage_player(dmg: int) -> void:
	player.take_damage(dmg)

func on_explosion(pos: Vector3) -> void:
	player.cam_shake = 0.85
	for b in bots:
		if b.alive:
			var d := b.global_position.distance_to(pos)
			if d < 8.5:
				b.take_damage(int(round(135.0 * (1.0 - d / 9.2))), false, b.global_position + Vector3(0, 1, 0))
	var pd := player.global_position.distance_to(pos)
	if pd < 6.5:
		player.take_damage(int(round(55.0 * (1.0 - pd / 7.0))))

func _should_auto_pickup(it: Dictionary) -> bool:
	if not player.auto_loot: return false
	var t: String = it["type"]
	var d: Dictionary = it["data"]
	if t in ["ammo", "heal", "drink", "frag"]: return true
	if t == "helmet": return int(d["level"]) > player.helmet
	if t == "vest": return int(d["level"]) > player.vest
	if t == "scope": return not player.owned_scopes.has(int(d["scope"]))
	if t == "weapon": return player.slots[0] == null or player.slots[1] == null
	if t == "attach":
		var w = player.slots[player.active_slot]
		return w != null and not bool(w[d["kind"]])
	return false

func _pickup_item(it: Dictionary, manual: bool) -> void:
	var idx := loot_items.find(it)
	if idx == -1: return
	var t: String = it["type"]; var d: Dictionary = it["data"]
	if t == "weapon":
		var slot := 0 if player.slots[0] == null else (1 if player.slots[1] == null else -1)
		if slot == -1:
			if not manual: return
			slot = player.active_slot
			_add_loot(player.global_position.x + 0.4, player.global_position.z + 0.4, "weapon", {"w_id": player.slots[slot]["id"]}, player.global_position.y)
		player.slots[slot] = WeaponData.make_instance(d["w_id"])
		if player.slots[player.active_slot] == null or manual:
			player.active_slot = slot; player.swap_timer = 0.28
		var at: String = WeaponData.WEAPONS[d["w_id"]]["ammo_type"]
		player.ammo[at] = int(player.ammo.get(at, 0)) + int(WeaponData.WEAPONS[d["w_id"]]["mag"])
		hud.push_feed("Equipped %s" % WeaponData.WEAPONS[d["w_id"]]["name"], "loot")
	elif t == "ammo":
		player.ammo[d["ammo_type"]] = int(player.ammo.get(d["ammo_type"], 0)) + int(d["qty"])
		hud.push_feed("+%d %s" % [int(d["qty"]), WeaponData.AMMO_META[d["ammo_type"]]["name"]], "loot")
	elif t == "scope":
		if not player.owned_scopes.has(int(d["scope"])):
			player.owned_scopes.append(int(d["scope"]))
			player.owned_scopes.sort()
		hud.push_feed("%d× Scope" % int(d["scope"]), "loot")
	elif t == "helmet":
		player.helmet = int(d["level"]); hud.push_feed("Lv.%d Helmet" % player.helmet, "loot")
	elif t == "vest":
		player.vest = int(d["level"]); hud.push_feed("Lv.%d Vest" % player.vest, "loot")
	elif t == "heal":
		player.heals += int(d.get("qty", 1)); hud.push_feed("+First Aid", "loot")
	elif t == "drink":
		player.drinks += int(d.get("qty", 1)); hud.push_feed("+Energy Drink", "loot")
	elif t == "frag":
		player.frags += int(d.get("qty", 1)); hud.push_feed("+Frag", "loot")
	elif t == "attach":
		var w = player.slots[player.active_slot]
		if w == null: return
		w[d["kind"]] = true
		if d["kind"] == "ext_mag":
			w["ammo"] = mini(WeaponData.mag_cap(w), int(w["ammo"]) + 5)
		hud.push_feed("%s fitted" % WeaponData.loot_label(it), "loot")
	if is_instance_valid(it["node"]):
		it["node"].queue_free()
	loot_items.remove_at(idx)
	SFX.play("pickup", -4.0)
	hud.sync_weapon_hud()

func _process(delta: float) -> void:
	if not player.game_started:
		_demo_ang += delta * 0.16
		if player.camera:
			player.camera.fov = 56.0
			player.camera.global_position = Vector3(cos(_demo_ang) * 24.0, 9.2, sin(_demo_ang) * 24.0 - 4.0)
			player.camera.look_at(Vector3(0, 1.8, -6.0), Vector3.UP)
			player.fpp_weapon_root.visible = false
		return

	if player.auto_loot:
		for i in range(loot_items.size() - 1, -1, -1):
			var it := loot_items[i]
			var dp: Vector3 = (it["pos"] as Vector3) - player.global_position
			if Vector2(dp.x, dp.z).length() < 2.1 and absf(dp.y) < 1.4 and _should_auto_pickup(it):
				_pickup_item(it, false)

	_loot_timer -= delta
	if _loot_timer <= 0.0:
		_loot_timer = 0.16
		var near: Array[Dictionary] = []
		for it in loot_items:
			var dp: Vector3 = (it["pos"] as Vector3) - player.global_position
			if Vector2(dp.x, dp.z).length() < 3.4 and absf(dp.y) < 1.8:
				near.append(it)
		hud.set_near_loot(near)
