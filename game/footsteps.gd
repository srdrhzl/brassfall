extends Node

const RATE := 22050
const INFECTED_HEARING_RANGE := 7.0
var samples: Array[AudioStreamWAV] = []
var hero_voice := AudioStreamPlayer.new()
var infected_voices: Array[AudioStreamPlayer2D] = []
var rng := RandomNumberGenerator.new()
var infected_rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.seed = 4163
	for i in 4:
		samples.append(_boot_sample())
	add_child(hero_voice)
	for i in 4:
		var voice := AudioStreamPlayer2D.new()
		voice.max_distance = 2000.0
		voice.attenuation = 0.0
		add_child(voice)
		infected_voices.append(voice)


func _exit_tree() -> void:
	hero_voice.stop()
	for voice in infected_voices:
		voice.stop()


func play_hero_step(effort: float) -> void:
	hero_voice.stream = samples[rng.randi_range(0, samples.size() - 1)]
	hero_voice.pitch_scale = rng.randf_range(0.92, 1.08) * lerpf(0.92, 1.05, effort)
	hero_voice.volume_db = lerpf(-21.0, -12.0, effort)
	hero_voice.play()


func play_infected_step(offset: Vector3, screen_right: Vector3) -> void:
	offset.y = 0.0
	var distance := offset.length()
	if distance > INFECTED_HEARING_RANGE:
		return
	for voice in infected_voices:
		if voice.playing:
			continue
		var pan := clampf(offset.dot(screen_right) / 3.0, -1.0, 1.0)
		voice.position = get_viewport().get_visible_rect().size * Vector2(0.5 + 0.36 * pan, 0.5)
		voice.stream = samples[infected_rng.randi_range(0, samples.size() - 1)]
		voice.pitch_scale = infected_rng.randf_range(0.92, 1.08) * 0.84
		voice.volume_db = -19.0 - distance * 1.7
		voice.play()
		return


func _boot_sample() -> AudioStreamWAV:
	var data := PackedByteArray()
	var count := int(RATE * 0.19)
	data.resize(count * 2)
	var phase := 0.0
	var filtered := 0.0
	var pitch := rng.randf_range(78.0, 97.0)
	for i in count:
		var t := float(i) / RATE
		phase += TAU * (pitch * exp(-11.0 * t) + 28.0) / RATE
		filtered = lerpf(filtered, rng.randf_range(-1.0, 1.0), 0.24)
		var impact := sin(phase) * exp(-37.0 * t) * 0.51
		var scuff := filtered * exp(-21.0 * t) * 0.9
		var envelope := minf(1.0, t * 540.0) * minf(1.0, (0.19 - t) * 90.0)
		data.encode_s16(i * 2, roundi(clampf((impact + scuff) * envelope, -1.0, 1.0) * 32767.0))
	var sample := AudioStreamWAV.new()
	sample.format = AudioStreamWAV.FORMAT_16_BITS
	sample.mix_rate = RATE
	sample.data = data
	return sample
