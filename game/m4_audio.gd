extends Node

const Mix32 := preload("res://game/mix32.gd")
## Each game event starts one recorded attack. Only the latest decay survives.
const Assets := preload("res://game/asset_io.gd")
const TAP := "res://game/sfx/m4a1_tap.wav"
const BURST := "res://game/sfx/m4a1_burst_%d.wav"

var tap: AudioStream
var variants: Array[AudioStream] = []
var voices: Array[AudioStreamPlayer] = []
var current := 0
var next_variant := 0
var held := false
var fade: Tween
var recorded := false


func _ready() -> void:
	for i in 2:
		var voice := AudioStreamPlayer.new()
		voice.bus = Mix32.GUNS
		add_child(voice)
		voices.append(voice)
	tap = Assets.sound(TAP)
	if tap != null:
		for i in range(1, 5):
			var clip := Assets.sound(BURST % i)
			if clip == null:
				break
			variants.append(clip)
		if variants.size() == 4:
			recorded = true
			return
	# The public project omits the private recording. Never mix two sets.
	variants.clear()
	var backup := AudioStreamRandomizer.new()
	backup.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	backup.random_pitch = 1.04
	for i in range(1, 4):
		var clip := Assets.sound("res://game/sfx/m4a1_shot_%d.ogg" % i)
		if clip != null:
			backup.add_stream(backup.streams_count, clip)
	if backup.streams_count > 0:
		tap = backup
	else:
		tap = preload("res://game/combat_audio.gd").voice(true)
	variants.append(tap)


func fire() -> void:
	var previous := voices[current]
	current = 1 - current
	var voice := voices[current]
	if fade != null:
		fade.kill()
	voice.stop()
	if previous.playing:
		fade = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
		fade.tween_property(previous, "volume_db", -54.0, 0.018)
		fade.tween_callback(previous.stop)
	voice.stream = variants[next_variant] if held else tap
	voice.volume_db = (Mix32.M4_AUTO if held else Mix32.M4_SINGLE) if recorded else (-13.0 if held else -9.0)
	if held:
		next_variant = (next_variant + 1) % variants.size()
	held = true
	voice.play()


func release() -> void:
	# No stop sample. The last event already contains its own full tail.
	held = false


func silence() -> void:
	release()
	if fade != null:
		fade.kill()
		fade = null
	for voice in voices:
		voice.stop()
