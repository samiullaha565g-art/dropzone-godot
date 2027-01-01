class_name WeaponData
extends RefCounted

const WEAPONS := {
	"m416": {
		"id": "m416", "name": "M416", "ammo_type": "556",
		"dmg": 41, "rpm": 700.0, "mag": 30, "ext_mag": 40, "reload": 1.95,
		"vel": 165.0, "grav": 14.5, "drag": 0.16,
		"rec_v": 0.0135, "rec_h": 0.0048,
		"spread_hip": 0.019, "spread_ads": 0.0014,
		"modes": ["AUTO", "SEMI"], "ads_time": 0.15,
		"color": Color(0.18, 0.20, 0.22), "accent": Color(0.61, 0.53, 0.40),
		"length": 0.78, "pellets": 1, "head_mult": 2.0, "bolt_dur": 0.0,
		"shell": Color(0.88, 0.72, 0.30), "sfx": "m416"
	},
	"akm": {
		"id": "akm", "name": "AKM", "ammo_type": "762",
		"dmg": 48, "rpm": 600.0, "mag": 30, "ext_mag": 40, "reload": 2.25,
		"vel": 140.0, "grav": 17.0, "drag": 0.20,
		"rec_v": 0.021, "rec_h": 0.0085,
		"spread_hip": 0.024, "spread_ads": 0.0022,
		"modes": ["AUTO", "SEMI"], "ads_time": 0.18,
		"color": Color(0.15, 0.16, 0.18), "accent": Color(0.51, 0.28, 0.13),
		"length": 0.82, "pellets": 1, "head_mult": 2.0, "bolt_dur": 0.0,
		"shell": Color(0.72, 0.58, 0.28), "sfx": "akm"
	},
	"ump": {
		"id": "ump", "name": "UMP45", "ammo_type": "9mm",
		"dmg": 35, "rpm": 670.0, "mag": 25, "ext_mag": 35, "reload": 1.60,
		"vel": 108.0, "grav": 18.0, "drag": 0.26,
		"rec_v": 0.0105, "rec_h": 0.0042,
		"spread_hip": 0.014, "spread_ads": 0.0020,
		"modes": ["AUTO", "SEMI"], "ads_time": 0.12,
		"color": Color(0.21, 0.23, 0.25), "accent": Color(0.36, 0.38, 0.40),
		"length": 0.56, "pellets": 1, "head_mult": 1.85, "bolt_dur": 0.0,
		"shell": Color(0.88, 0.72, 0.32), "sfx": "ump"
	},
	"k98": {
		"id": "k98", "name": "K98k", "ammo_type": "762",
		"dmg": 79, "rpm": 44.0, "mag": 5, "ext_mag": 8, "reload": 2.60,
		"vel": 215.0, "grav": 12.5, "drag": 0.09,
		"rec_v": 0.044, "rec_h": 0.004,
		"spread_hip": 0.040, "spread_ads": 0.0004,
		"modes": ["BOLT"], "ads_time": 0.20,
		"color": Color(0.17, 0.18, 0.20), "accent": Color(0.42, 0.24, 0.11),
		"length": 0.98, "pellets": 1, "head_mult": 2.45, "bolt_dur": 0.78,
		"shell": Color(0.90, 0.70, 0.26), "sfx": "k98"
	},
	"s1897": {
		"id": "s1897", "name": "S1897", "ammo_type": "12g",
		"dmg": 21, "rpm": 92.0, "mag": 5, "ext_mag": 7, "reload": 2.35,
		"vel": 92.0, "grav": 19.5, "drag": 0.40,
		"rec_v": 0.052, "rec_h": 0.015,
		"spread_hip": 0.062, "spread_ads": 0.038,
		"modes": ["PUMP"], "ads_time": 0.15,
		"color": Color(0.17, 0.19, 0.20), "accent": Color(0.46, 0.26, 0.12),
		"length": 0.86, "pellets": 8, "head_mult": 1.5, "bolt_dur": 0.48,
		"shell": Color(0.78, 0.18, 0.16), "sfx": "s1897"
	}
}

const AMMO_META := {
	"556": {"name": "5.56", "color": Color(0.29, 0.62, 0.35)},
	"762": {"name": "7.62", "color": Color(0.76, 0.52, 0.20)},
	"9mm": {"name": "9mm", "color": Color(0.78, 0.70, 0.27)},
	"12g": {"name": "12G", "color": Color(0.72, 0.24, 0.20)}
}

const SCOPES := [
	{"id": 1, "name": "1×", "fov": 56.0},
	{"id": 2, "name": "2×", "fov": 34.0},
	{"id": 4, "name": "4×", "fov": 19.0},
	{"id": 6, "name": "6×", "fov": 12.5}
]

static func make_instance(w_id: String) -> Dictionary:
	var d: Dictionary = WEAPONS[w_id]
	return {
		"id": w_id,
		"ammo": int(d["mag"]),
		"mode_idx": 0,
		"comp": false,
		"ext_mag": false,
		"grip": false
	}

static func mag_cap(inst: Dictionary) -> int:
	var d: Dictionary = WEAPONS[inst["id"]]
	return int(d["ext_mag"]) if inst["ext_mag"] else int(d["mag"])

static func loot_label(it: Dictionary) -> String:
	var t: String = it["type"]
	var data: Dictionary = it["data"]
	match t:
		"weapon":
			return WEAPONS[data["w_id"]]["name"]
		"ammo":
			return "%s ×%d" % [AMMO_META[data["ammo_type"]]["name"], int(data["qty"])]
		"scope":
			return "%d× Scope" % int(data["scope"])
		"helmet":
			return "Lv.%d Helmet" % int(data["level"])
		"vest":
			return "Lv.%d Vest" % int(data["level"])
		"heal":
			return "First Aid"
		"drink":
			return "Energy Drink"
		"frag":
			return "Frag Grenade"
		"attach":
			match data["kind"]:
				"comp": return "Compensator"
				"ext_mag": return "Ext. Mag"
				_: return "Vert. Grip"
	return "Loot"

static func loot_color(t: String) -> Color:
	match t:
		"weapon": return Color(0.96, 0.69, 0.15)
		"scope", "helmet", "vest": return Color(0.34, 0.78, 1.0)
		"heal", "drink": return Color(0.27, 0.84, 0.39)
		"frag": return Color(1.0, 0.42, 0.42)
		_: return Color(1.0, 0.88, 0.40)
