extends Node

const Mix32 := preload("res://game/mix32.gd")

const Assets = preload("res://game/asset_io.gd")

const STEP_PATH := "res://game/art/pump_trial/footstep_grass.wav"
const INFECTED_HEARING_RANGE := 7.0
# CC0 recordings in game/sfx (see game/sfx/CREDITS.md). The original clips stay as a fallback.
const RECORDED := {&"earth": 5, &"stone": 5, &"gravel": 5, &"blood": 8, &"body": 8}
const LEGACY := {&"squish": &"blood"}
var textures := {}
var stomps: Array[AudioStream] = []
var recorded_step: AudioStream
var hero_voice := AudioStreamPlayer.new()
var hero_layer := AudioStreamPlayer.new()
var infected_voices: Array[AudioStreamPlayer2D] = []
var rng := RandomNumberGenerator.new()
var infected_rng := RandomNumberGenerator.new()
var _last := {}
var _trim := {}


func _ready() -> void:
	rng.seed = 4163
	recorded_step = Assets.sound(STEP_PATH)
	if recorded_step != null: _trim[recorded_step] = 1.5
	for surface: StringName in RECORDED:
		var clips: Array[AudioStream] = []
		for index in RECORDED[surface]:
			var clip := Assets.sound("res://game/sfx/step_%s_%d.ogg" % [surface, index])
			if clip != null:
				clips.append(clip)
				_trim[clip] = Mix32.STEPS[surface][index]
		if not clips.is_empty():
			textures[surface] = clips
	for surface in [&"squish", &"stone", &"gravel"]:
		if textures.has(surface):
			continue
		var clips: Array[AudioStream] = []
		for index in 3:
			var clip := Assets.sound("res://game/art/pump_trial/%s_%d.wav" % [surface, index])
			if clip != null:
				clips.append(clip)
				_trim[clip] = Mix32.BACKUP_STEPS[surface][index]
		if not clips.is_empty():
			textures[surface] = clips
	for index in 4:
		var stomp := Assets.sound("res://game/sfx/stomp_body_%d.ogg" % index)
		if stomp != null:
			stomps.append(stomp)
			_trim[stomp] = Mix32.STEPS[&"stomp"][index]
	hero_voice.bus = Mix32.FOLEY
	hero_layer.bus = Mix32.FOLEY
	add_child(hero_voice)
	add_child(hero_layer)
	for i in 6:
		var voice := AudioStreamPlayer2D.new()
		voice.bus = Mix32.FOLEY
		voice.max_distance = 8192.0
		voice.attenuation = 0.0
		add_child(voice)
		infected_voices.append(voice)


func _exit_tree() -> void:
	hero_voice.stop()
	hero_layer.stop()
	for voice in infected_voices:
		voice.stop()


# Stepping onto a body is a wet squelch with the blood soaked ground underneath; a hard
# landing adds a heavier splat.
func play_hero_step(effort: float, surface: StringName = &"earth") -> void:
	surface = _resolve(surface)
	hero_voice.stream = _sample(surface, rng)
	hero_voice.pitch_scale = rng.randf_range(0.9, 1.1) * lerpf(0.92, 1.05, effort)
	hero_voice.volume_db = lerpf(-4.5, 0.0, effort) + _gain(hero_voice.stream)
	hero_voice.play()
	if surface == &"body":
		var heavy := effort > 0.7 and not stomps.is_empty() and rng.randf() < 0.45
		hero_layer.stream = stomps[rng.randi_range(0, stomps.size() - 1)] if heavy else _sample(&"blood", rng)
		hero_layer.pitch_scale = rng.randf_range(0.82, 1.0)
		hero_layer.volume_db = lerpf(-10.0, -5.5, effort) + _gain(hero_layer.stream)
		hero_layer.play()


func play_infected_step(offset: Vector3, screen_right: Vector3, surface: StringName = &"earth") -> void:
	offset.y = 0.0
	var distance := offset.length()
	if distance > INFECTED_HEARING_RANGE:
		return
	surface = _resolve(surface)
	for voice in infected_voices:
		if voice.playing:
			continue
		var pan := clampf(offset.dot(screen_right) / 3.0, -1.0, 1.0)
		voice.position = get_viewport().get_visible_rect().size * Vector2(0.5 + 0.36 * pan, 0.5)
		voice.stream = _sample(surface, infected_rng)
		voice.pitch_scale = infected_rng.randf_range(0.9, 1.08) * 0.84
		voice.volume_db = -1.5 - distance * 1.7 + _gain(voice.stream)
		voice.play()
		return


# A mutated giant's footfall: a deep thud heard further away than a walker's step.
func play_heavy_step(offset: Vector3, screen_right: Vector3) -> void:
	offset.y = 0.0
	if stomps.is_empty() or offset.length() > 16.0:
		return
	for voice in infected_voices:
		if voice.playing:
			continue
		var pan := clampf(offset.dot(screen_right) / 4.0, -1.0, 1.0)
		voice.position = get_viewport().get_visible_rect().size * Vector2(0.5 + 0.36 * pan, 0.5)
		voice.stream = stomps[infected_rng.randi_range(0, stomps.size() - 1)]
		voice.pitch_scale = infected_rng.randf_range(0.48, 0.58)
		voice.volume_db = _gain(voice.stream) + 3.5 - offset.length() * 0.9
		voice.play()
		return


func _resolve(surface: StringName) -> StringName:
	if not textures.has(surface) and LEGACY.has(surface):
		surface = LEGACY[surface]
	if surface == &"blood" and not textures.has(&"blood") and textures.has(&"squish"):
		surface = &"squish"
	if surface == &"body" and not textures.has(&"body"):
		surface = &"blood"
	return surface


# Look up by actual stream so missing takes never shift a later trim.
func _gain(clip: AudioStream) -> float:
	return float(_trim.get(clip,-5.0))


func _sample(surface: StringName, generator: RandomNumberGenerator) -> AudioStream:
	if not textures.has(surface):
		return recorded_step
	var clips: Array = textures[surface]
	var index := generator.randi_range(0, clips.size() - 1)
	# Never the same recording twice in a row on one surface.
	if clips.size() > 1 and index == _last.get(surface, -1):
		index = (index + 1 + generator.randi_range(0, clips.size() - 2)) % clips.size()
	_last[surface] = index
	return clips[index]
