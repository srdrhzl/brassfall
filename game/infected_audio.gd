extends Node

const Mix32 := preload("res://game/mix32.gd")

const RATE := 16000
static var growls: Array[AudioStreamWAV] = []
var voices: Array[AudioStreamPlayer2D] = []
var random := RandomNumberGenerator.new()


func _ready() -> void:
	if growls.is_empty():
		var generator := RandomNumberGenerator.new()
		generator.seed = 8213
		for i in 3:
			growls.append(_growl(generator, i))
	for i in 3:
		var voice := AudioStreamPlayer2D.new()
		voice.bus = Mix32.ENEMY
		voice.attenuation = 0.0
		voice.max_distance = 8192.0
		add_child(voice)
		voices.append(voice)


func windup(at: Vector3, listener: Vector3, right: Vector3, hunger: float, crawling: bool) -> void:
	var offset := at - listener
	for voice in voices:
		if voice.playing:
			continue
		var screen := get_viewport().get_visible_rect().size
		var pan := clampf(offset.dot(right) / 3.0, -1.0, 1.0)
		voice.position = screen * Vector2(0.5 + 0.3 * pan, 0.5)
		voice.volume_db = -3.6 - minf(7.0, offset.length()) * 0.65
		voice.pitch_scale = random.randf_range(0.90, 1.08) * (0.83 if crawling else 1.0) + hunger * 0.16
		voice.stream = growls[random.randi_range(0, growls.size() - 1)]
		voice.play()
		return


func _growl(generator: RandomNumberGenerator, variant: int) -> AudioStreamWAV:
	var duration := 0.47 + variant * 0.06
	var data := PackedByteArray()
	var count := int(RATE * duration)
	data.resize(count * 2)
	var phase := 0.0
	var breath := 0.0
	for i in count:
		var t := float(i) / RATE
		var u := t / duration
		var pitch := 54.0 + 6.0 * variant + 37.0 * sin(PI * u) + 3.0 * sin(27.0 * t)
		phase += TAU * pitch / RATE
		breath = lerpf(breath, generator.randf_range(-1.0, 1.0), 0.33)
		var throat := sin(phase) * 0.20 + sin(phase * 2.0) * 0.14 + sin(phase * 5.0) * 0.09
		var rasp := breath * (0.32 + 0.19 * sin(phase * 0.5))
		var envelope := smoothstep(0.0, 0.14, u) * (1.0 - smoothstep(0.42, 1.0, u))
		data.encode_s16(i * 2, roundi((throat + rasp) * envelope * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = data
	return stream
