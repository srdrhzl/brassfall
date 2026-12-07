extends Node

const STEP_PATH := "res://game/art/pump_trial/footstep_grass.wav"
const INFECTED_HEARING_RANGE := 7.0
var textures := {}
var recorded_step: AudioStreamWAV
var hero_voice := AudioStreamPlayer.new()
var infected_voices: Array[AudioStreamPlayer2D] = []
var rng := RandomNumberGenerator.new()
var infected_rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.seed = 4163
	recorded_step = AudioStreamWAV.load_from_buffer(FileAccess.get_file_as_bytes(STEP_PATH))
	for surface in [&"squish", &"stone", &"gravel"]:
		var clips: Array[AudioStreamWAV] = []
		for index in 3:
			var path := "res://game/art/pump_trial/%s_%d.wav" % [surface, index]
			clips.append(AudioStreamWAV.load_from_buffer(FileAccess.get_file_as_bytes(path)))
		textures[surface] = clips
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


func play_hero_step(effort: float, surface: StringName = &"earth") -> void:
	hero_voice.stream = _sample(surface, rng)
	hero_voice.pitch_scale = rng.randf_range(0.92, 1.08) * lerpf(0.92, 1.05, effort)
	hero_voice.volume_db = lerpf(-21.0, -12.0, effort)
	hero_voice.play()


func play_infected_step(offset: Vector3, screen_right: Vector3, surface: StringName = &"earth") -> void:
	offset.y = 0.0
	var distance := offset.length()
	if distance > INFECTED_HEARING_RANGE:
		return
	for voice in infected_voices:
		if voice.playing:
			continue
		var pan := clampf(offset.dot(screen_right) / 3.0, -1.0, 1.0)
		voice.position = get_viewport().get_visible_rect().size * Vector2(0.5 + 0.36 * pan, 0.5)
		voice.stream = _sample(surface, infected_rng)
		voice.pitch_scale = infected_rng.randf_range(0.92, 1.08) * 0.84
		voice.volume_db = -19.0 - distance * 1.7
		voice.play()
		return



func _sample(surface: StringName, generator: RandomNumberGenerator) -> AudioStreamWAV:
	if textures.has(surface):
		return textures[surface][generator.randi_range(0, 2)]
	return recorded_step
