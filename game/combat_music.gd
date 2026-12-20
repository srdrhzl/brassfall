extends Node

const Mix32 := preload("res://game/mix32.gd")

const Assets = preload("res://game/asset_io.gd")

const CLIPS := ["intro", "pulse", "drive", "surge"]
const BEAT := 0.462
const BLEND := 0.20
var streams: Array[AudioStreamMP3] = []
var voices: Array[AudioStreamPlayer] = []
var current := 0
var active := 0
var pressure := 0.0
var target := 1
var gain := 0.0
var blend_left := 0.0
var sample_left := 0.0
var next_cue := -1.0
var percussion := preload("res://game/percussion.gd").new()
var percussion_enabled := true:
	set(value):
		percussion_enabled = value
		if not value:
			percussion.stop()
		elif is_node_ready() and percussion.low == null:
			percussion.setup(self, voices, BEAT)

func _ready() -> void:
	for clip in CLIPS:
		var track := Assets.sound("res://game/art/music/" + clip + ".mp3") as AudioStreamMP3
		streams.append(track)
	for i in 2:
		var voice := AudioStreamPlayer.new()
		voice.bus = Mix32.SCORE
		add_child(voice)
		voices.append(voice)
		voice.volume_db = -80.0
	voices[0].stream = streams[0]
	voices[0].play()
	if percussion_enabled:
		percussion.setup(self, voices, BEAT)

func end_fill() -> void:
	if percussion_enabled and active > 0 and not voices.is_empty():
		percussion.queue_fill(voices[current].get_playback_position())

func advance(delta: float, wave: int, player_at: Vector3, enemies: Array) -> void:
	sample_left -= delta
	if sample_left <= 0.0:
		sample_left = 0.35
		var nearby := 0.0
		for enemy in enemies:
			var distance: float = player_at.distance_squared_to(enemy.position)
			nearby += 1.0 if distance <= 25 else (0.5 if distance <= 81 else 0.0)
		pressure = clampf(minf((wave-1)/14.0, 1.0)*0.48 + nearby/13.0, 0.0, 1.0)
		if pressure >= 0.72: target = 3
		elif pressure >= 0.32 and (target != 3 or pressure < 0.58): target = 2
		elif pressure < 0.21: target = 1

	var voice := voices[current]
	var at := voice.get_playback_position()
	var end := streams[active].get_length()
	# Let the introduction finish. Change riffs on a beat when crowd pressure shifts.
	if active > 0 and target != active:
		if next_cue < 0.0:
			next_cue = (floorf(at/BEAT)+1.0)*BEAT
	else:
		next_cue = -1.0
	var switched := at >= end-BLEND or not voice.playing or (next_cue >= 0.0 and at >= next_cue)
	if switched:
		active = target
		current = 1-current
		voices[current].stream = streams[active]
		voices[current].volume_db = -80.0
		voices[current].play()
		blend_left = BLEND
		next_cue = -1.0
	var desired := db_to_linear(lerpf(-8.2,-7.1,pressure))
	gain = move_toward(gain, desired, delta*(0.27 if gain < desired else 0.18))
	blend_left = maxf(0.0,blend_left-delta)
	var phase := (1.0-blend_left/BLEND)*PI*0.5
	voices[current].volume_db = linear_to_db(maxf(0.0001,gain*sin(phase)))
	var previous := voices[1-current]
	if previous.playing:
		previous.volume_db = linear_to_db(maxf(0.0001,gain*cos(phase)))
		if blend_left <= 0.0: previous.stop()
	if percussion_enabled and active > 0:
		percussion.advance(delta, wave, pressure if not enemies.is_empty() else 0.0, gain, 0.0 if switched else at, switched)
