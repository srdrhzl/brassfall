extends Node

const Mix32 := preload("res://game/mix32.gd")
# Each material has three brass takes followed by three shotgun hull takes.
# The transients, debris and diminishing bounces are baked into a single tap.
const BANK := "res://game/casing_set42.wav"
const SURFACES := {
	&"concrete":0, &"grass":1, &"sand":2, &"snow":3, &"ice":4,
	&"stone":5, &"earth":6, &"gravel":7, &"metal":8, &"water":9
}
const TRIM_DB := [-1., -5., -7.5, -9., -3., -1., -5.5, -4., -3.5, -6.]
const TAKE_BYTES := 11200 * 2
const VARIANTS := 3
static var taps: Array[AudioStreamWAV] = []
var voices: Array[AudioStreamPlayer2D] = []
var rng := RandomNumberGenerator.new()
var _last_take := {}
var _next_tick := 0


static func _load_bank() -> void:
	if not taps.is_empty():
		return
	var bank := AudioStreamWAV.load_from_buffer(FileAccess.get_file_as_bytes(BANK))
	if bank == null:
		push_error("Cannot open casing bank " + BANK)
		return
	var bytes := bank.data
	var total := SURFACES.size() * 2 * VARIANTS
	if bytes.size() != total * TAKE_BYTES or bank.stereo or bank.format != AudioStreamWAV.FORMAT_16_BITS:
		push_error("Invalid casing bank " + BANK)
		return
	for i in total:
		var take := AudioStreamWAV.new()
		take.format = bank.format
		take.mix_rate = bank.mix_rate
		take.data = bytes.slice(i * TAKE_BYTES, (i + 1) * TAKE_BYTES)
		taps.append(take)


func _ready() -> void:
	rng.randomize()
	_load_bank()
	for i in 8:
		var voice := AudioStreamPlayer2D.new()
		voice.bus = Mix32.FOLEY
		voice.max_distance = 8192.0
		voice.attenuation = 0.0
		add_child(voice)
		voices.append(voice)


func play_contact(screen_position: Vector2, distance: float, rifle: bool, material: StringName, strength: float) -> void:
	if distance > 9.0 or strength < 0.10 or taps.is_empty():
		return
	# Coalesce simultaneous drops. Use simulation ticks so pausing and slow
	# motion do not unexpectedly turn a cluster of impacts into a loud click.
	var tick := Engine.get_physics_frames()
	if tick < _next_tick:
		return
	var voice: AudioStreamPlayer2D
	var busy := 0
	for candidate in voices:
		if candidate.playing:
			busy += 1
		elif voice == null:
			voice = candidate
	if voice == null:
		return
	_next_tick = tick + maxi(1, roundi(0.033 * Engine.physics_ticks_per_second))
	var surface: int = SURFACES.get(material, SURFACES[&"earth"])
	var key := surface * 2 + int(not rifle)
	var pick := rng.randi_range(0, VARIANTS - 1)
	if _last_take.has(key) and pick == _last_take[key]:
		pick = (pick + rng.randi_range(1, VARIANTS - 1)) % VARIANTS
	_last_take[key] = pick
	voice.position = screen_position
	voice.stream = taps[key * VARIANTS + pick]
	voice.pitch_scale = rng.randf_range(0.94, 1.065) if rifle else rng.randf_range(0.92, 1.08)
	var trim: float = TRIM_DB[surface] - 1.5 * maxi(0, busy - 1)
	voice.volume_db = trim + linear_to_db(clampf(strength, 0.1, 1.0)) - distance * 1.15
	voice.play()


func _exit_tree() -> void:
	for voice in voices:
		voice.stop()
