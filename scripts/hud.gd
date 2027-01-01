class_name GameHUD
extends CanvasLayer

signal play_pressed
signal refill_pressed
signal reset_pressed
signal pickup_requested(item: Dictionary)

var player: PlayerController = null
var main_ref: Node = null

var touch_ui := true
var bots_fire_back := false
var hit_timer := 0.0
var hit_head := false
var hit_kill := false
var feed: Array[Dictionary] = []
var dmg_popups: Array[Dictionary] = []
var near_loot: Array[Dictionary] = []

# Native multitouch state (tracked by finger index!)
var _joy_id := -1
var _joy_origin := Vector2.ZERO
var _joy_pos := Vector2.ZERO
var _aim_id := -1
var _aim_last := Vector2.ZERO
var _fire_ids: Dictionary = {} # finger_idx -> {pos, is_right}
var _eye_id := -1
var _eye_last := Vector2.ZERO

# UI geometry in viewport coords (recomputed every frame)
var _vw := 1280.0
var _vh := 720.0
var _btn_rects: Dictionary = {}
var _start_panel: Control
var _settings_panel: PanelContainer
var _hud_draw: _HUDCanvas
var _top_right_hbox: HBoxContainer
var _bottom_hbox: HBoxContainer
var _loot_vbox: VBoxContainer
var _cam_btn: Button
var _pad_btn: Button
var _slot0_btn: Button
var _slot1_btn: Button
var _heal_btn: Button
var _drink_btn: Button
var _frag_btn: Button
var _scope_btn: Button

const GOLD := Color(0.96, 0.69, 0.15)
const RED := Color(1.0, 0.29, 0.29)
const GREEN := Color(0.27, 0.84, 0.39)
const CYAN := Color(0.34, 0.78, 1.0)
const GLASS := Color(0.06, 0.08, 0.10, 0.64)

func _ready() -> void:
	layer = 10
	_hud_draw = _HUDCanvas.new()
	_hud_draw.hud = self
	_hud_draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud_draw)

	_build_interactive_buttons()
	_build_start_overlay()
	_build_settings_modal()

func _style_btn(b: Button, bg: Color = GLASS, border: Color = Color(1, 1, 1, 0.25), fg: Color = Color.WHITE) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 8; sb.content_margin_right = 8
	sb.content_margin_top = 4; sb.content_margin_bottom = 4
	b.add_theme_stylebox_override("normal", sb)
	var sb_p := sb.duplicate() as StyleBoxFlat
	sb_p.bg_color = Color(0.96, 0.69, 0.15, 0.35); sb_p.border_color = GOLD
	b.add_theme_stylebox_override("pressed", sb_p)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_color_override("font_color", fg)
	b.add_theme_font_size_override("font_size", 13)
	b.focus_mode = Control.FOCUS_NONE

func _build_interactive_buttons() -> void:
	# Top-right buttons (positioned to the left of minimap)
	_top_right_hbox = HBoxContainer.new()
	_top_right_hbox.anchor_left = 1.0; _top_right_hbox.anchor_right = 1.0
	_top_right_hbox.offset_left = -335; _top_right_hbox.offset_right = -132
	_top_right_hbox.offset_top = 12; _top_right_hbox.offset_bottom = 48
	_top_right_hbox.add_theme_constant_override("separation", 6)
	add_child(_top_right_hbox)

	_cam_btn = Button.new(); _cam_btn.text = "TPP"; _style_btn(_cam_btn)
	_cam_btn.pressed.connect(func(): if player: player.toggle_cam())
	_top_right_hbox.add_child(_cam_btn)

	_pad_btn = Button.new(); _pad_btn.text = "PAD"; _style_btn(_pad_btn, Color(0.1, 0.12, 0.14, 0.85), GOLD, GOLD)
	_pad_btn.pressed.connect(func(): touch_ui = not touch_ui; _sync_pad_btn())
	_top_right_hbox.add_child(_pad_btn)

	var set_btn := Button.new(); set_btn.text = "⚙"; _style_btn(set_btn)
	set_btn.pressed.connect(func(): toggle_settings(true))
	_top_right_hbox.add_child(set_btn)

	# Bottom weapon bar + quick actions
	_bottom_hbox = HBoxContainer.new()
	_bottom_hbox.anchor_left = 0.5; _bottom_hbox.anchor_right = 0.5
	_bottom_hbox.anchor_top = 1.0; _bottom_hbox.anchor_bottom = 1.0
	_bottom_hbox.offset_left = -265; _bottom_hbox.offset_right = 265
	_bottom_hbox.offset_top = -66; _bottom_hbox.offset_bottom = -10
	_bottom_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_bottom_hbox.add_theme_constant_override("separation", 6)
	add_child(_bottom_hbox)

	var q_left := VBoxContainer.new(); q_left.add_theme_constant_override("separation", 3)
	_heal_btn = Button.new(); _heal_btn.text = "+ 2"; _style_btn(_heal_btn, GLASS, Color(0.3, 0.85, 0.4, 0.55), GREEN)
	_heal_btn.pressed.connect(func(): if player: player.use_heal())
	_drink_btn = Button.new(); _drink_btn.text = "⚡ 2"; _style_btn(_drink_btn, GLASS, Color(0.35, 0.78, 1.0, 0.55), CYAN)
	_drink_btn.pressed.connect(func(): if player: player.use_drink())
	q_left.add_child(_heal_btn); q_left.add_child(_drink_btn)
	_bottom_hbox.add_child(q_left)

	_slot0_btn = Button.new(); _slot0_btn.custom_minimum_size = Vector2(180, 52); _slot0_btn.text = "M416  30/120"
	_style_btn(_slot0_btn, Color(1, 1, 1, 0.14), GOLD, Color.WHITE)
	_slot0_btn.pressed.connect(func(): if player: player.select_slot(0))
	_bottom_hbox.add_child(_slot0_btn)

	_slot1_btn = Button.new(); _slot1_btn.custom_minimum_size = Vector2(180, 52); _slot1_btn.text = "K98k  5/60"
	_style_btn(_slot1_btn)
	_slot1_btn.pressed.connect(func(): if player: player.select_slot(1))
	_bottom_hbox.add_child(_slot1_btn)

	var q_right := VBoxContainer.new(); q_right.add_theme_constant_override("separation", 3)
	_frag_btn = Button.new(); _frag_btn.text = "● 3"; _style_btn(_frag_btn, GLASS, Color(1.0, 0.45, 0.45, 0.55), Color(1, 0.55, 0.55))
	_frag_btn.pressed.connect(func(): if player: player.throw_grenade())
	_scope_btn = Button.new(); _scope_btn.text = "◎ 1×"; _style_btn(_scope_btn)
	_scope_btn.pressed.connect(func(): if player: player.cycle_scope(1))
	q_right.add_child(_frag_btn); q_right.add_child(_scope_btn)
	_bottom_hbox.add_child(q_right)

	# Nearby loot tray
	_loot_vbox = VBoxContainer.new()
	_loot_vbox.anchor_left = 1.0; _loot_vbox.anchor_right = 1.0
	_loot_vbox.offset_left = -360; _loot_vbox.offset_right = -196
	_loot_vbox.offset_top = 60; _loot_vbox.offset_bottom = 260
	_loot_vbox.add_theme_constant_override("separation", 4)
	add_child(_loot_vbox)

func _build_start_overlay() -> void:
	_start_panel = Control.new()
	_start_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_start_panel)

	var bg := ColorRect.new()
	bg.color = Color(0.04, 0.06, 0.08, 0.46)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_start_panel.add_child(bg)

	var vb := VBoxContainer.new()
	vb.anchor_left = 0.5; vb.anchor_right = 0.5; vb.anchor_top = 0.5; vb.anchor_bottom = 0.5
	vb.offset_left = -290; vb.offset_right = 290; vb.offset_top = -130; vb.offset_bottom = 130
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 12)
	_start_panel.add_child(vb)

	var kicker := Label.new()
	kicker.text = "GODOT 4.8 · HDR PBR · REAL HUMAN RIG · v0.2"
	kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	kicker.add_theme_color_override("font_color", GOLD)
	kicker.add_theme_font_size_override("font_size", 14)
	vb.add_child(kicker)

	var title := Label.new()
	title.text = "DROP ZONE HD"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", Color.WHITE)
	title.add_theme_font_size_override("font_size", 52)
	vb.add_child(title)

	var sub := Label.new()
	sub.text = "Photorealistic human soldiers with ALS-style AnimationTree (stroll/walk/run/turn/crouch/prone/crawl/vault/lean/aim/reload), Poly Haven HDRI skies, 1K PBR normal+roughness+AO maps, sculpted terrain, real 3D fir trees, ferns & grass."
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_color_override("font_color", Color(0.92, 0.94, 0.96, 0.92))
	sub.add_theme_font_size_override("font_size", 15)
	vb.add_child(sub)

	var play_btn := Button.new()
	play_btn.text = "   DROP IN   "
	play_btn.custom_minimum_size = Vector2(220, 56)
	play_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var sb := StyleBoxFlat.new()
	sb.bg_color = GOLD; sb.border_color = Color(1.0, 0.92, 0.62)
	sb.set_border_width_all(2); sb.set_corner_radius_all(6)
	play_btn.add_theme_stylebox_override("normal", sb)
	play_btn.add_theme_stylebox_override("hover", sb)
	play_btn.add_theme_stylebox_override("pressed", sb)
	play_btn.add_theme_color_override("font_color", Color(0.08, 0.06, 0.02))
	play_btn.add_theme_font_size_override("font_size", 20)
	play_btn.pressed.connect(func():
		_start_panel.visible = false
		emit_signal("play_pressed")
	)
	vb.add_child(play_btn)

	var cred := Label.new()
	cred.text = "Characters & mocap: Microsoft Rocketbox (MIT). HDRIs, PBR textures & 3D nature/props: Poly Haven (CC0)."
	cred.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cred.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92, 0.68))
	cred.add_theme_font_size_override("font_size", 11)
	vb.add_child(cred)

func _build_settings_modal() -> void:
	_settings_panel = PanelContainer.new()
	_settings_panel.visible = false
	_settings_panel.anchor_left = 0.5; _settings_panel.anchor_right = 0.5
	_settings_panel.anchor_top = 0.5; _settings_panel.anchor_bottom = 0.5
	_settings_panel.offset_left = -240; _settings_panel.offset_right = 240
	_settings_panel.offset_top = -235; _settings_panel.offset_bottom = 235
	var bg := StyleBoxFlat.new(); bg.bg_color = Color(0.08, 0.11, 0.14, 0.96)
	bg.border_color = Color(1, 1, 1, 0.22); bg.set_border_width_all(1); bg.set_corner_radius_all(8)
	bg.content_margin_left = 18; bg.content_margin_right = 18; bg.content_margin_top = 14; bg.content_margin_bottom = 14
	_settings_panel.add_theme_stylebox_override("panel", bg)
	add_child(_settings_panel)

	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 8)
	_settings_panel.add_child(vb)

	var hdr := HBoxContainer.new()
	var hl := Label.new(); hl.text = "SETTINGS · LOCOMOTION & BALLISTICS"
	hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hl.add_theme_color_override("font_color", GOLD); hl.add_theme_font_size_override("font_size", 15)
	hdr.add_child(hl)
	var xb := Button.new(); xb.text = "✕"; _style_btn(xb)
	xb.pressed.connect(func(): toggle_settings(false))
	hdr.add_child(xb)
	vb.add_child(hdr)

	_add_slider(vb, "Bullet Drop", 0.0, 2.0, 0.1, 1.0, func(v): if main_ref and main_ref.ballistics: main_ref.ballistics.drop_scale = v)
	_add_slider(vb, "Move Speed", 0.75, 1.45, 0.05, 1.05, func(v): if player: player.speed_scale = v)
	_add_slider(vb, "Lightness (Accel)", 0.5, 1.9, 0.1, 1.4, func(v): if player: player.accel_scale = v)
	_add_slider(vb, "Recoil Scale", 0.0, 1.6, 0.05, 0.65, func(v): if player: player.recoil_scale = v)
	_add_slider(vb, "Look Sensitivity", 0.4, 2.4, 0.1, 1.0, func(v): if player: player.look_sens = v)

	_add_toggle(vb, "Smart Auto-Loot", true, func(on): if player: player.auto_loot = on)
	_add_toggle(vb, "Peek & Open Scope", false, func(on): if player: player.peek_open_scope = on)
	_add_toggle(vb, "Bots Fire Back", false, func(on):
		bots_fire_back = on
		if main_ref: main_ref.set_bots_fire_back(on)
	)
	_add_toggle(vb, "Golden-Hour Meadow HDRI", false, func(on):
		if main_ref: main_ref.set_hdri_sky("meadow" if on else "day")
	)
	_add_toggle(vb, "Sound FX", true, func(on): SFX.enabled = on)

	var acts := HBoxContainer.new(); acts.add_theme_constant_override("separation", 8)
	var r1 := Button.new(); r1.text = "Refill Ammo"; r1.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _style_btn(r1)
	r1.pressed.connect(func(): emit_signal("refill_pressed"); toggle_settings(false))
	var r2 := Button.new(); r2.text = "Reset"; r2.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _style_btn(r2, GLASS, RED, RED)
	r2.pressed.connect(func(): emit_signal("reset_pressed"); toggle_settings(false))
	var r3 := Button.new(); r3.text = "Resume"; r3.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _style_btn(r3, GOLD, GOLD, Color(0.08, 0.06, 0.02))
	r3.pressed.connect(func(): toggle_settings(false))
	acts.add_child(r1); acts.add_child(r2); acts.add_child(r3)
	vb.add_child(acts)

func _add_slider(parent: Control, label: String, lo: float, hi: float, st: float, val: float, cb: Callable) -> void:
	var row := HBoxContainer.new()
	var lb := Label.new(); lb.text = label; lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL; lb.add_theme_font_size_override("font_size", 13)
	var sl := HSlider.new(); sl.min_value = lo; sl.max_value = hi; sl.step = st; sl.value = val; sl.custom_minimum_size = Vector2(160, 20)
	var vl := Label.new(); vl.text = "%.2f×" % val; vl.custom_minimum_size = Vector2(54, 0); vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; vl.add_theme_color_override("font_color", GOLD)
	sl.value_changed.connect(func(v): vl.text = "%.2f×" % v; cb.call(v))
	row.add_child(lb); row.add_child(sl); row.add_child(vl)
	parent.add_child(row)

func _add_toggle(parent: Control, label: String, init_on: bool, cb: Callable) -> void:
	var row := HBoxContainer.new()
	var lb := Label.new(); lb.text = label; lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL; lb.add_theme_font_size_override("font_size", 13)
	var bt := Button.new(); bt.custom_minimum_size = Vector2(72, 28)
	var state := [init_on]
	var refresh := func():
		bt.text = "ON" if state[0] else "OFF"
		_style_btn(bt, GOLD if state[0] else GLASS, GOLD if state[0] else Color(1, 1, 1, 0.25), Color(0.08, 0.06, 0.02) if state[0] else Color.WHITE)
	refresh.call()
	bt.pressed.connect(func(): state[0] = not state[0]; refresh.call(); cb.call(state[0]))
	row.add_child(lb); row.add_child(bt)
	parent.add_child(row)

func _sync_pad_btn() -> void:
	_style_btn(_pad_btn, Color(0.1, 0.12, 0.14, 0.85) if touch_ui else GLASS, GOLD if touch_ui else Color(1, 1, 1, 0.25), GOLD if touch_ui else Color.WHITE)

func toggle_settings(open: bool) -> void:
	_settings_panel.visible = open
	if player:
		player.settings_open = open
		if open:
			player.fire_held = false; player.joy_active = false; player.joy_vec = Vector2.ZERO
			_joy_id = -1; _aim_id = -1; _fire_ids.clear(); _eye_id = -1

func push_feed(text: String, kind: String = "") -> void:
	feed.append({"text": text, "kind": kind, "life": 2.4})
	while feed.size() > 3:
		feed.pop_front()

func show_hitmarker(is_head: bool, killed: bool) -> void:
	hit_head = is_head; hit_kill = killed
	hit_timer = 0.24 if killed else 0.13

func spawn_dmg_popup(world_pos: Vector3, dmg: int, is_head: bool) -> void:
	dmg_popups.append({"pos": world_pos + Vector3(0, 0.2, 0), "dmg": dmg, "head": is_head, "life": 0.72, "max_life": 0.72})

func set_near_loot(items: Array[Dictionary]) -> void:
	if items.size() == near_loot.size():
		var same := true
		for i in range(items.size()):
			if items[i].get("id") != near_loot[i].get("id"):
				same = false; break
		if same: return
	near_loot = items
	for c in _loot_vbox.get_children():
		c.queue_free()
	for it in items.slice(0, 4):
		var bt := Button.new()
		bt.text = "%s  [TAP]" % WeaponData.loot_label(it)
		_style_btn(bt, Color(0.06, 0.08, 0.10, 0.80), WeaponData.loot_color(it["type"]), Color.WHITE)
		var captured: Dictionary = it
		bt.pressed.connect(func(): emit_signal("pickup_requested", captured))
		_loot_vbox.add_child(bt)

func sync_weapon_hud() -> void:
	if player == null: return
	_cam_btn.text = player.camera_mode
	for i in range(2):
		var bt := _slot0_btn if i == 0 else _slot1_btn
		var w = player.slots[i]
		var act := (player.active_slot == i)
		if w == null:
			bt.text = "EMPTY"
		else:
			var d: Dictionary = WeaponData.WEAPONS[w["id"]]
			var tags: PackedStringArray = []
			if w["comp"]: tags.append("C")
			if w["grip"]: tags.append("G")
			if w["ext_mag"]: tags.append("E")
			var ts := ("  [" + "·".join(tags) + "]") if tags.size() > 0 else ""
			bt.text = "%s  %d/%d  %s%s" % [d["name"], int(w["ammo"]), int(player.ammo.get(d["ammo_type"], 0)), d["modes"][int(w["mode_idx"])], ts]
		_style_btn(bt, Color(0.08, 0.10, 0.12, 0.86) if act else GLASS, GOLD if act else Color(1, 1, 1, 0.24), Color.WHITE)
	_heal_btn.text = "+ %d" % player.heals
	_drink_btn.text = "⚡ %d" % player.drinks
	_frag_btn.text = "● %d" % player.frags
	_scope_btn.text = "◎ %s" % WeaponData.SCOPES[player.scope_idx]["name"]

func _update_button_layout() -> void:
	var vs := get_viewport().get_visible_rect().size
	_vw = vs.x; _vh = vs.y
	# Compute circular multitouch button centers & radii
	_btn_rects = {
		"fire_l":  {"c": Vector2(72, 232), "r": 46.0, "lbl": "FIRE"},
		"lean_l":  {"c": Vector2(182, 214), "r": 32.0, "lbl": "⤺"},
		"lean_r":  {"c": Vector2(256, 214), "r": 32.0, "lbl": "⤻"},
		"eye":     {"c": Vector2(_vw - 166, 108), "r": 30.0, "lbl": "◉"},
		"fire_r":  {"c": Vector2(_vw - 164, _vh - 178), "r": 54.0, "lbl": "FIRE"},
		"optic":   {"c": Vector2(_vw - 56, _vh - 344), "r": 30.0, "lbl": WeaponData.SCOPES[player.scope_idx]["name"] if player else "1×"},
		"ads":     {"c": Vector2(_vw - 56, _vh - 266), "r": 36.0, "lbl": "ADS"},
		"jump":    {"c": Vector2(_vw - 56, _vh - 180), "r": 36.0, "lbl": "JMP"},
		"crouch":  {"c": Vector2(_vw - 56, _vh - 96), "r": 34.0, "lbl": "CRH"},
		"prone":   {"c": Vector2(_vw - 144, _vh - 64), "r": 32.0, "lbl": "PRN"},
		"reload":  {"c": Vector2(_vw - 260, _vh - 102), "r": 34.0, "lbl": "RLD"},
	}

func _hit_circle(pos: Vector2, key: String) -> bool:
	var b: Dictionary = _btn_rects[key]
	return pos.distance_to(b["c"]) <= float(b["r"]) * 1.18

func _input(event: InputEvent) -> void:
	if player == null or not player.game_started or player.settings_open or not touch_ui:
		return
	if event is InputEventScreenTouch:
		var et := event as InputEventScreenTouch
		var p := et.position
		if et.pressed:
			# Let UI Buttons handle their own hits (top-right, bottom bar, loot tray)
			if p.y < 60 and p.x > _vw - 360: return
			if p.y > _vh - 76 and p.x > _vw * 0.5 - 275 and p.x < _vw * 0.5 + 275: return
			if near_loot.size() > 0 and _loot_vbox.get_global_rect().has_point(p): return
			# Check action buttons
			for key in ["fire_l", "fire_r"]:
				if _hit_circle(p, key):
					_fire_ids[et.index] = {"pos": p, "is_right": key == "fire_r"}
					player.fire_held = true
					return
			if _hit_circle(p, "eye"):
				_eye_id = et.index; _eye_last = p; player.free_looking = true; return
			if _hit_circle(p, "ads"):
				player.ads_held = not player.ads_held; return
			if _hit_circle(p, "optic"):
				player.cycle_scope(1); return
			if _hit_circle(p, "jump"):
				player.request_jump(); return
			if _hit_circle(p, "crouch"):
				player.toggle_stance("CROUCH"); return
			if _hit_circle(p, "prone"):
				player.toggle_stance("PRONE"); return
			if _hit_circle(p, "reload"):
				player.start_reload(); return
			if _hit_circle(p, "lean_l"):
				player.toggle_lean(-1); return
			if _hit_circle(p, "lean_r"):
				player.toggle_lean(1); return
			# Floating left joystick zone
			if p.x < _vw * 0.42 and p.y > _vh * 0.34 and _joy_id == -1:
				_joy_id = et.index
				_joy_origin = p.clamp(Vector2(90, _vh * 0.40), Vector2(_vw * 0.34, _vh - 90))
				_joy_pos = p
				player.joy_active = true
				player.auto_run = false
				_update_joy(p)
				return
			# Right-side aim drag zone
			if p.x >= _vw * 0.42 and p.y > 110 and _aim_id == -1:
				_aim_id = et.index
				_aim_last = p
				return
		else:
			if et.index == _joy_id:
				if player.joy_vec.y < -0.88 and absf(player.joy_vec.x) < 0.5:
					player.auto_run = true
				_joy_id = -1
				player.joy_active = false
				player.joy_vec = Vector2.ZERO
			elif et.index == _aim_id:
				_aim_id = -1
			elif et.index == _eye_id:
				_eye_id = -1; player.free_looking = false
			elif _fire_ids.has(et.index):
				_fire_ids.erase(et.index)
				if _fire_ids.is_empty():
					player.fire_held = false
					player.semi_released = true
	elif event is InputEventScreenDrag:
		var ed := event as InputEventScreenDrag
		if ed.index == _joy_id:
			_update_joy(ed.position)
		elif ed.index == _aim_id:
			player.apply_look(ed.position.x - _aim_last.x, ed.position.y - _aim_last.y, 0.0044)
			_aim_last = ed.position
		elif ed.index == _eye_id:
			player.apply_look(ed.position.x - _eye_last.x, ed.position.y - _eye_last.y, 0.0062)
			_eye_last = ed.position
		elif _fire_ids.has(ed.index) and _fire_ids[ed.index]["is_right"]:
			var prev: Vector2 = _fire_ids[ed.index]["pos"]
			player.apply_look(ed.position.x - prev.x, ed.position.y - prev.y, 0.0044)
			_fire_ids[ed.index]["pos"] = ed.position

func _update_joy(p: Vector2) -> void:
	const R := 62.0
	var off := p - _joy_origin
	if off.length() > R:
		off = off.normalized() * R
	_joy_pos = _joy_origin + off
	player.joy_vec = off / R

func _process(delta: float) -> void:
	_update_button_layout()
	if hit_timer > 0.0:
		hit_timer = maxf(0.0, hit_timer - delta)
	for i in range(feed.size() - 1, -1, -1):
		feed[i]["life"] = float(feed[i]["life"]) - delta
		if float(feed[i]["life"]) <= 0.0:
			feed.remove_at(i)
	for i in range(dmg_popups.size() - 1, -1, -1):
		dmg_popups[i]["life"] = float(dmg_popups[i]["life"]) - delta
		dmg_popups[i]["pos"] = (dmg_popups[i]["pos"] as Vector3) + Vector3(0, delta * 1.15, 0)
		if float(dmg_popups[i]["life"]) <= 0.0:
			dmg_popups.remove_at(i)
	_hud_draw.queue_redraw()


class _HUDCanvas extends Control:
	var hud: GameHUD

	func _draw() -> void:
		if hud == null or hud.player == null:
			return
		var p := hud.player
		var w := size.x; var h := size.y
		var font := ThemeDB.fallback_font
		var cx := w * 0.5; var cy := h * 0.5

		# Damage vignette
		if p.hurt_flash > 0.01:
			draw_rect(Rect2(0, 0, w, h), Color(0.85, 0.12, 0.12, minf(0.45, p.hurt_flash)))

		# Scope overlay (1x red dot, 2x green cross, 4x/6x chevron)
		var scope_on := p.ads_blend > 0.55 and p.game_started
		var sc_id: int = int(WeaponData.SCOPES[p.scope_idx]["id"])
		if scope_on:
			if sc_id == 1:
				draw_arc(Vector2(cx, cy), 68, 0, TAU, 48, Color(0.08, 0.10, 0.12, 0.72), 8.0)
				draw_arc(Vector2(cx, cy), 16, 0, TAU, 32, Color(1, 0.25, 0.22, 0.92), 2.2)
				draw_circle(Vector2(cx, cy), 3.2, Color(1, 0.22, 0.18))
			else:
				var rad := h * (0.40 if sc_id == 2 else 0.37)
				# Full dark mask via thick outer ring
				draw_arc(Vector2(cx, cy), rad + maxf(w, h) * 0.55, 0, TAU, 96, Color(0.02, 0.03, 0.04, 0.96), maxf(w, h) * 1.1)
				draw_arc(Vector2(cx, cy), rad, 0, TAU, 72, Color(0.06, 0.07, 0.08), 10.0)
				if sc_id == 2:
					var gc := Color(0.30, 0.85, 0.39)
					draw_line(Vector2(cx - 34, cy), Vector2(cx - 8, cy), gc, 2.4)
					draw_line(Vector2(cx + 8, cy), Vector2(cx + 34, cy), gc, 2.4)
					draw_line(Vector2(cx, cy - 34), Vector2(cx, cy - 8), gc, 2.4)
					draw_line(Vector2(cx, cy + 8), Vector2(cx, cy + 34), gc, 2.4)
					draw_circle(Vector2(cx, cy), 2.6, gc)
				else:
					var lc := Color(0.04, 0.05, 0.06, 0.88)
					draw_line(Vector2(cx - rad, cy), Vector2(cx + rad, cy), lc, 1.8)
					draw_line(Vector2(cx, cy - rad), Vector2(cx, cy + rad), lc, 1.8)
					draw_polyline(PackedVector2Array([Vector2(cx - 7, cy + 6), Vector2(cx, cy - 6), Vector2(cx + 7, cy + 6)]), Color(1, 0.22, 0.18), 2.2)
					draw_line(Vector2(cx - 12, cy + 28), Vector2(cx + 12, cy + 28), lc, 2.0)
					draw_line(Vector2(cx - 9, cy + 52), Vector2(cx + 9, cy + 52), lc, 2.0)
			# Rangefinder
			var rng_txt := "%dm" % p.current_range()
			draw_string(font, Vector2(cx - 16, cy + 86), rng_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 13, Color(1, 0.92, 0.65))
		elif p.game_started:
			# Dynamic hip-fire crosshair
			var spd := Vector2(p.velocity.x, p.velocity.z).length()
			var gap := maxf(5.0, (8.0 + spd * 1.4 + p.spread_cur * 180.0) * (1.0 - p.ads_blend * 0.7))
			var wc := Color(1, 1, 1, 0.92)
			draw_line(Vector2(cx, cy - gap - 9), Vector2(cx, cy - gap), wc, 2.2)
			draw_line(Vector2(cx, cy + gap), Vector2(cx, cy + gap + 9), wc, 2.2)
			draw_line(Vector2(cx - gap - 9, cy), Vector2(cx - gap, cy), wc, 2.2)
			draw_line(Vector2(cx + gap, cy), Vector2(cx + gap + 9, cy), wc, 2.2)
			draw_circle(Vector2(cx, cy), 1.8, wc)

		# Hitmarker
		if hud.hit_timer > 0.0:
			var hc := GameHUD.GOLD if hud.hit_kill else (GameHUD.RED if hud.hit_head else Color.WHITE)
			for d in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				draw_line(Vector2(cx, cy) + d * 6, Vector2(cx, cy) + d * 15, hc, 2.8)

		# Reload progress bar
		if p.reload_timer > 0.0:
			var rp := clampf(1.0 - p.reload_timer / maxf(0.01, p.reload_dur), 0.0, 1.0)
			var bw := 130.0
			draw_rect(Rect2(cx - bw * 0.5, cy + 48, bw, 5), Color(0, 0, 0, 0.68))
			draw_rect(Rect2(cx - bw * 0.5, cy + 48, bw * rp, 5), GameHUD.GOLD)
			var lbl := "MAG OUT" if rp < 0.4 else ("LOADING" if rp < 0.78 else "CHAMBERING")
			draw_string(font, Vector2(cx - 42, cy + 42), lbl, HORIZONTAL_ALIGNMENT_CENTER, -1, 11, Color.WHITE)

		# Compass bar
		var cw := minf(420.0, w * 0.46)
		draw_rect(Rect2(cx - cw * 0.5, 8, cw, 28), Color(0.04, 0.06, 0.08, 0.58))
		var deg := fposmod(-rad_to_deg(p.yaw + (p.free_look_yaw if p.free_looking else 0.0)), 360.0)
		var cards := {0: "N", 45: "NE", 90: "E", 135: "SE", 180: "S", 225: "SW", 270: "W", 315: "NW"}
		for d in range(0, 360, 15):
			var diff := float(d) - deg
			if diff > 180.0: diff -= 360.0
			if diff < -180.0: diff += 360.0
			if absf(diff) > 68.0: continue
			var tx := cx + (diff / 68.0) * (cw * 0.5)
			var is_c: bool = cards.has(d)
			var txt: String = cards[d] if is_c else str(d)
			draw_string(font, Vector2(tx - 10, 24), txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 12 if is_c else 10, GameHUD.GOLD if is_c else Color(1, 1, 1, 0.88))
			draw_line(Vector2(tx, 29), Vector2(tx, 34), Color(1, 1, 1, 0.55), 1.5)
		draw_colored_polygon(PackedVector2Array([Vector2(cx - 5, 6), Vector2(cx + 5, 6), Vector2(cx, 12)]), GameHUD.GOLD)

		# Top-left status chips
		var bots_alive: int = hud.main_ref.count_alive_bots() if hud.main_ref else 0
		var chips := [
			[str(bots_alive), "BOTS", Color.WHITE],
			[str(p.kills), "KILLED", GameHUD.GOLD],
			[p.anim_label, "ANIM", Color.WHITE],
			[str(Engine.get_frames_per_second()), "FPS", Color.WHITE],
		]
		var cy0 := 12.0
		for ch in chips:
			draw_rect(Rect2(14, cy0, 96, 22), Color(0.06, 0.08, 0.10, 0.72))
			draw_rect(Rect2(14, cy0, 44, 22), ch[2])
			draw_string(font, Vector2(18, cy0 + 16), ch[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.08, 0.08, 0.08))
			draw_string(font, Vector2(62, cy0 + 15), ch[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.95, 0.97, 0.99))
			cy0 += 26.0

		# Live Radar Minimap (top-right)
		var mm := Rect2(w - 120, 12, 106, 106)
		draw_rect(mm, Color(0.18, 0.25, 0.14, 0.92))
		draw_rect(mm, Color(1, 1, 1, 0.45), false, 1.8)
		var mr := 46.0
		var m_cx := mm.position.x + mm.size.x * 0.5
		var m_cz := mm.position.y + mm.size.y * 0.5
		var sc := (mm.size.x * 0.5) / mr
		# Roads (drawn from WorldBuilder.WORLD_HALF)
		var wh := WorldBuilder.WORLD_HALF
		var rx := m_cx + (-4.8 - p.global_position.x) * sc
		var rz := m_cz + (-wh - p.global_position.z) * sc
		_clipped_rect(mm, Rect2(rx, rz, 9.6 * sc, (wh * 2.0) * sc), Color(0.32, 0.34, 0.36))
		_clipped_rect(mm, Rect2(m_cx + (-wh - p.global_position.x) * sc, m_cz + (-4.8 - p.global_position.z) * sc, (wh * 2.0) * sc, 9.6 * sc), Color(0.32, 0.34, 0.36))
		for rc in WorldBuilder.minimap_rects:
			_clipped_rect(mm, Rect2(m_cx + (float(rc["x"]) - p.global_position.x) * sc, m_cz + (float(rc["z"]) - p.global_position.z) * sc, float(rc["w"]) * sc, float(rc["h"]) * sc), rc["c"])
		if hud.main_ref:
			for it in hud.main_ref.loot_items:
				var lx := m_cx + ((it["pos"] as Vector3).x - p.global_position.x) * sc
				var lz := m_cz + ((it["pos"] as Vector3).z - p.global_position.z) * sc
				if mm.has_point(Vector2(lx, lz)):
					draw_rect(Rect2(lx - 1.5, lz - 1.5, 3, 3), GameHUD.GOLD)
			for b in hud.main_ref.bots:
				if not b.alive: continue
				var bx: float = m_cx + (b.global_position.x - p.global_position.x) * sc
				var bz: float = m_cz + (b.global_position.z - p.global_position.z) * sc
				if mm.has_point(Vector2(bx, bz)):
					draw_circle(Vector2(bx, bz), 3.0 if b.kind == "bot" else 2.0, GameHUD.RED if b.kind == "bot" else Color.WHITE)
		# Player direction chevron
		var pyaw := -(p.yaw + (p.free_look_yaw if p.free_looking else 0.0))
		var fwd2 := Vector2(sin(pyaw), -cos(pyaw))
		var side2 := Vector2(-fwd2.y, fwd2.x)
		var mc := Vector2(m_cx, m_cz)
		draw_colored_polygon(PackedVector2Array([mc, mc + fwd2 * 22 - side2 * 12, mc + fwd2 * 22 + side2 * 12]), Color(1, 1, 1, 0.22))
		draw_colored_polygon(PackedVector2Array([mc + fwd2 * 6, mc - fwd2 * 4 - side2 * 4.5, mc - fwd2 * 4 + side2 * 4.5]), Color.WHITE)
		draw_string(font, Vector2(mm.position.x + 6, mm.end.y - 6), "GODOT 4 · v0.4", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(1, 1, 1, 0.85))

		# HP + Boost + Armor badges above bottom weapon bar
		var bar_w := 360.0
		var bx0 := cx - bar_w * 0.5
		var by0 := h - 92.0
		draw_rect(Rect2(bx0, by0 - 4, 34, 22), Color(0.06, 0.08, 0.10, 0.8))
		draw_string(font, Vector2(bx0 + 6, by0 + 12), "H%d" % p.helmet, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, GameHUD.CYAN if p.helmet >= 2 else Color.WHITE)
		draw_rect(Rect2(bx0 + 38, by0 - 4, 34, 22), Color(0.06, 0.08, 0.10, 0.8))
		draw_string(font, Vector2(bx0 + 44, by0 + 12), "V%d" % p.vest, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, GameHUD.CYAN if p.vest >= 2 else Color.WHITE)
		var hx := bx0 + 78; var hw := bar_w - 78
		draw_rect(Rect2(hx, by0 - 4, hw, 4), Color(0, 0, 0, 0.65))
		draw_rect(Rect2(hx, by0 - 4, hw * (p.boost / 100.0), 4), GameHUD.CYAN)
		draw_rect(Rect2(hx, by0 + 2, hw, 15), Color(0, 0, 0, 0.72))
		draw_rect(Rect2(hx + 1, by0 + 3, (hw - 2) * (p.hp / 100.0), 13), GameHUD.RED if p.hp < 35.0 else Color(0.92, 0.95, 0.97))
		draw_string(font, Vector2(hx + hw - 32, by0 + 14), "%d" % ceil(p.hp), HORIZONTAL_ALIGNMENT_RIGHT, -1, 11, Color(0.1, 0.1, 0.1))

		# Kill/Loot Feed
		var fy := 48.0
		for f in hud.feed:
			var a := clampf(float(f["life"]) * 1.6, 0.0, 1.0)
			var fc := GameHUD.RED if f["kind"] == "kill" else (GameHUD.GREEN if f["kind"] == "loot" else GameHUD.GOLD)
			var tw := 240.0
			draw_rect(Rect2(cx - tw * 0.5, fy, tw, 22), Color(0.05, 0.07, 0.09, 0.74 * a))
			draw_rect(Rect2(cx - tw * 0.5, fy, 4, 22), Color(fc.r, fc.g, fc.b, a))
			draw_string(font, Vector2(cx - tw * 0.5 + 10, fy + 15), f["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, a))
			fy += 26.0

		# Free-look pill
		if p.free_looking and p.camera_mode == "TPP":
			draw_rect(Rect2(cx - 50, 42, 100, 20), GameHUD.GOLD)
			draw_string(font, Vector2(cx - 34, 56), "FREE LOOK", HORIZONTAL_ALIGNMENT_CENTER, -1, 11, Color(0.08, 0.06, 0.02))

		# 3D-projected floating damage numbers
		if p.camera:
			for dp in hud.dmg_popups:
				var wp: Vector3 = dp["pos"]
				if not p.camera.is_position_behind(wp):
					var sp := p.camera.unproject_position(wp)
					var a := clampf(float(dp["life"]) / float(dp["max_life"]) * 1.4, 0.0, 1.0)
					var col := Color(1.0, 0.32, 0.28, a) if dp["head"] else Color(1, 1, 1, a)
					var txt := "%d!" % int(dp["dmg"]) if dp["head"] else str(int(dp["dmg"]))
					draw_string(font, sp, txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 20 if dp["head"] else 15, col)

		# Native Multitouch Controls Overlay
		if hud.touch_ui and p.game_started:
			# Floating Joystick
			var jc := hud._joy_origin if hud._joy_id != -1 else Vector2(118, h - 134)
			var jk := hud._joy_pos if hud._joy_id != -1 else jc
			draw_circle(jc, 66, Color(0.04, 0.06, 0.08, 0.24))
			draw_arc(jc, 66, 0, TAU, 40, Color(1, 1, 1, 0.36), 2.2)
			draw_circle(jk, 26, Color(0.92, 0.94, 0.96, 0.72))
			draw_arc(jk, 26, 0, TAU, 28, Color.WHITE, 2.0)
			# Auto-run lock indicator
			var lock_c := jc + Vector2(0, -96)
			draw_rect(Rect2(lock_c.x - 30, lock_c.y - 12, 60, 22), GameHUD.GOLD if p.auto_run else Color(0.06, 0.08, 0.10, 0.72))
			draw_string(font, Vector2(lock_c.x - 20, lock_c.y + 4), "LOCK", HORIZONTAL_ALIGNMENT_CENTER, -1, 11, Color(0.08, 0.06, 0.02) if p.auto_run else Color.WHITE)

			for key in hud._btn_rects:
				var b: Dictionary = hud._btn_rects[key]
				var bc: Vector2 = b["c"]; var br: float = float(b["r"])
				var active := false
				if key == "ads": active = p.ads_held
				elif key == "lean_l": active = p.lean_target < -0.5
				elif key == "lean_r": active = p.lean_target > 0.5
				elif key == "crouch": active = p.stance == "CROUCH"
				elif key == "prone": active = p.stance == "PRONE"
				elif key == "eye": active = p.free_looking
				elif key == "fire_l" or key == "fire_r": active = p.fire_held
				var bg := Color(0.96, 0.69, 0.15, 0.58) if active else Color(0.06, 0.08, 0.10, 0.48)
				var bd := Color.WHITE if active else (Color(1, 1, 1, 0.75) if key.begins_with("fire") else Color(1, 1, 1, 0.38))
				draw_circle(bc, br, bg)
				draw_arc(bc, br, 0, TAU, 36, bd, 2.5 if key.begins_with("fire") else 1.8)
				var lbl: String = b["lbl"]
				draw_string(font, bc + Vector2(-len(lbl) * 3.8, 5), lbl, HORIZONTAL_ALIGNMENT_CENTER, -1, 13 if br > 38 else 11, Color.WHITE)

	func _clipped_rect(bounds: Rect2, r: Rect2, col: Color) -> void:
		var inter := bounds.intersection(r)
		if inter.size.x > 0.5 and inter.size.y > 0.5:
			draw_rect(inter, col)
