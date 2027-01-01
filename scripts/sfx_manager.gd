extends Node

var enabled := true
var _streams: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _next_idx := 0

const POOL_SIZE := 14
const NAMES := [
	"m416", "akm", "ump", "k98", "s1897",
	"bolt", "pump", "rel_out", "rel_in", "rel_rack",
	"hit_body", "hit_head", "shell_ping", "pickup",
	"step", "land", "boom", "impact_metal", "impact_dirt"
]

func _ready() -> void:
	for n in NAMES:
		var p := "res://assets/sfx/%s.wav" % n
		if ResourceLoader.exists(p):
			_streams[n] = load(p)
	for i in range(POOL_SIZE):
		var ap := AudioStreamPlayer.new()
		ap.bus = "Master"
		add_child(ap)
		_pool.append(ap)

func play(sfx_name: String, vol_db: float = -4.0, pitch_var: float = 0.04) -> void:
	if not enabled:
		return
	var st = _streams.get(sfx_name)
	if st == null:
		return
	var ap: AudioStreamPlayer = _pool[_next_idx]
	_next_idx = (_next_idx + 1) % POOL_SIZE
	ap.stream = st
	ap.volume_db = vol_db
	ap.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	ap.play()

func play_3d(sfx_name: String, pos: Vector3, vol_db: float = -2.0, max_dist: float = 85.0) -> void:
	if not enabled:
		return
	var st = _streams.get(sfx_name)
	if st == null:
		return
	var ap := AudioStreamPlayer3D.new()
	ap.stream = st
	ap.volume_db = vol_db
	ap.max_distance = max_dist
	ap.unit_size = 10.0
	ap.position = pos
	get_tree().current_scene.add_child(ap)
	ap.play()
	ap.finished.connect(ap.queue_free)
