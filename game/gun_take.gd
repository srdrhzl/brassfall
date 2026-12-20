extends Node

const Mix32 := preload("res://game/mix32.gd")
## One gun's recorded burst, played as the gun fires (heavy MG, each of the two Uzis).
## The first round of a pull plays the take's last round with its echo, so a lone pull sounds
## like one shot. From the second round on, the burst runs as a seamless loop (the Ogg file
## loops from loop_offset to its end, the end crossfaded into the loop start). When the rounds
## stop, the burst fades out in a few hundredths of a second under that last round's echo.
## The heavy MG fires at the recording's own pace, so its rounds and the take stay in step.

## Seconds over the gun's interval before the burst counts as stopped (one physics frame).
const LATE := 1.0 / 60.0

var auto_voice: AudioStreamPlayer
var last_voice: AudioStreamPlayer
## No round for this long ends the burst.
var burst_gap := 0.15
var burst := 0
var quiet := 0.0
var volume_db := 0.0
var fade: Tween
## How long the loop takes to fade when the rounds stop.
var fade_time := 0.05
## Where the echo begins in the last-round file: just past the round's crack.
var echo_at := 0.09


func setup(auto_stream: AudioStream, loop_offset: float, last_stream: AudioStream, interval: float, level_db: float, pitch := 1.0,
		echo := 0.09, fade_out := 0.05) -> void:
	echo_at = echo
	fade_time = fade_out
	if auto_stream is AudioStreamOggVorbis:
		(auto_stream as AudioStreamOggVorbis).loop = true
		(auto_stream as AudioStreamOggVorbis).loop_offset = loop_offset
	volume_db = level_db
	burst_gap = interval * 1.25 + LATE
	auto_voice = AudioStreamPlayer.new()
	auto_voice.bus = Mix32.GUNS
	auto_voice.stream = auto_stream
	auto_voice.volume_db = level_db
	auto_voice.pitch_scale = pitch
	add_child(auto_voice)
	last_voice = AudioStreamPlayer.new()
	last_voice.bus = Mix32.GUNS
	last_voice.stream = last_stream
	last_voice.volume_db = level_db
	last_voice.pitch_scale = pitch
	last_voice.max_polyphony = 3
	add_child(last_voice)


## A round left this gun's barrel.
func fire(start_at := 0.0) -> void:
	burst += 1
	quiet = 0.0
	if burst == 1:
		last_voice.play()
		return
	if burst == 2 or not auto_voice.playing or fade != null:
		_stop_fade()
		auto_voice.volume_db = volume_db
		auto_voice.play(start_at)


func tend(delta: float) -> void:
	if burst == 0:
		return
	quiet += delta
	if quiet <= burst_gap:
		return
	# The rounds stopped: let the loop go and leave the echo.
	burst = 0
	if not auto_voice.playing:
		return
	_stop_fade()
	fade = create_tween()
	fade.tween_property(auto_voice, "volume_db", volume_db - 40.0, fade_time)
	fade.tween_callback(_faded)
	last_voice.play(echo_at)


func silence() -> void:
	burst = 0
	_stop_fade()
	if is_instance_valid(auto_voice):
		auto_voice.stop()
		auto_voice.volume_db = volume_db
	if is_instance_valid(last_voice):
		last_voice.stop()


func is_running() -> bool:
	return burst > 0 and auto_voice.playing


func _faded() -> void:
	auto_voice.stop()
	auto_voice.volume_db = volume_db
	fade = null


func _stop_fade() -> void:
	if fade != null:
		fade.kill()
		fade = null
