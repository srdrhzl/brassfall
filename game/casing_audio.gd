extends Node

const Mix32 := preload("res://game/mix32.gd")

const RATE := 24000
static var taps: Dictionary = {}
var voices: Array[AudioStreamPlayer2D] = []
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.randomize()
	for rifle in [false, true]:
		for hard in [false, true]:
			var key := Vector2i(int(rifle), int(hard))
			if not taps.has(key):
				taps[key] = _tap(rifle, hard)
	for i in 8:
		var voice := AudioStreamPlayer2D.new()
		voice.bus = Mix32.FOLEY
		voice.max_distance = 8192.0
		voice.attenuation = 0.0
		add_child(voice)
		voices.append(voice)


func play_contact(screen_position: Vector2, distance: float, rifle: bool, hard: bool, strength: float) -> void:
	if distance > 9.0 or strength < 0.10:
		return
	for voice in voices:
		if not voice.playing:
			voice.position = screen_position
			voice.stream = taps[Vector2i(int(rifle), int(hard))]
			voice.pitch_scale = rng.randf_range(0.88, 1.12)
			var trim := (-1.3 if hard else 4.0) if rifle else (4.5 if hard else 6.0)
			voice.volume_db = trim + linear_to_db(clampf(strength, 0.1, 1.0)) - distance * 1.15
			voice.play()
			return


func _exit_tree() -> void:
	for voice in voices:
		voice.stop()


func _tap(rifle: bool, hard: bool) -> AudioStreamWAV:
	var noise := RandomNumberGenerator.new()
	noise.seed = 7124 + int(rifle) + 10 * int(hard)
	var duration := (0.23 if hard else 0.13) if rifle else (0.105 if hard else 0.052)
	var count := ceili(duration * RATE)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var resonant := 2350.0 if rifle else 1020.0
	for i in count:
		var t := float(i) / RATE
		var transient := noise.randf_range(-0.46, 0.46) * exp(-t * 345.0)
		var metallic := sin(TAU * resonant * t) + 0.38 * sin(TAU * (resonant * 1.68) * t)
		var ring := 0.33 * metallic * exp(-t * (65.0 if rifle else 112.0))
		if rifle:
			ring = 0.34*sin(TAU*2186*t)*exp(-t*24) + 0.23*sin(TAU*3513*t)*exp(-t*39) + 0.14*sin(TAU*4871*t)*exp(-t*51)
			transient *= 0.48
		var level := transient + (ring if hard else (0.44 if rifle else 0.18) * ring)
		var envelope := minf(1.0, i / 7.0) * minf(1.0, (duration - t) * 270.0)
		bytes.encode_s16(i * 2, roundi(30000.0 * level * envelope))
	var result := AudioStreamWAV.new()
	result.format = AudioStreamWAV.FORMAT_16_BITS
	result.mix_rate = RATE
	result.data = bytes
	return result
