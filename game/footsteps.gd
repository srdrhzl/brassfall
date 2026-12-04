extends Node

const RATE := 22050
var samples: Array[AudioStreamWAV] = []
var voices: Array[AudioStreamPlayer] = []
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.seed = 4163
	for i in 4:
		samples.append(_boot_sample())
	for i in 5:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		voices.append(voice)


func play_step(distance: float, hero: bool) -> void:
	if distance > 7.0:
		return
	# Reserve the first voice so a nearby horde cannot mask the player's steps.
	for i in range(0 if hero else 1, 1 if hero else voices.size()):
		var voice := voices[i]
		if voice.playing and not hero:
			continue
		voice.stream = samples[rng.randi_range(0, samples.size() - 1)]
		voice.pitch_scale = rng.randf_range(0.92, 1.08) * (1.0 if hero else 0.84)
		voice.volume_db = -13.0 if hero else -19.0 - distance * 1.7
		voice.play()
		break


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
