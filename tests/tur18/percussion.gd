extends Node
const Music := preload("res://game/combat_music.gd")
const Pulse := preload("res://game/second_pulse.gd")
var count := 0
var failures := 0


func _ready() -> void:
	call_deferred("_check_music")


func _check(condition: bool, label: String) -> void:
	count += 1
	print("PASS " if condition else "FAIL ", label)
	if not condition:
		failures += 1


func _check_music() -> void:
	var music := Music.new()
	music.percussion_enabled = false
	add_child(music)
	_check(music.voices.size() == 2, "opt out before setup leaves original music only")
	var started := Time.get_ticks_usec()
	music.percussion_enabled = true
	print("PERCUSSION_BAKE_US=", Time.get_ticks_usec() - started)
	var drums := music.percussion
	_check(music.voices.size() == 5, "three drum channels join the local mix")
	for channel in [drums.low, drums.top, drums.fill]:
		var pcm: PackedByteArray = channel.stream.data
		var peak := 0
		for i in range(0, pcm.size(), 2):
			peak = maxi(peak, absi(pcm.decode_s16(i)))
		_check(peak > 18000 and peak <= 27200, str(channel.name) + " has signal and headroom")
	_check(absf(drums.low.stream.get_length() - 8.0 * Music.BEAT) < 1.0 / drums.RATE, "two-bar floor loop")
	_check(absf(drums.top.stream.get_length() - 4.0 * Music.BEAT) < 1.0 / drums.RATE, "one-bar wire loop")
	var combined := drums.SUB_LEVEL + drums.TOP_LEVEL
	var overhead := maxf(combined, 0.25 * combined + drums.FILL_LEVEL)
	_check(db_to_linear(-6.5) * (sqrt(2.0) + overhead) < 0.93, "music bus headroom at maximum crossfade")
	var crowd := []
	for i in 12:
		crowd.append({"position": Vector3.ZERO})
	music.advance(0.5, 1, Vector3.ZERO, crowd)
	_check(not drums.low.playing and not drums.top.playing, "intro untouched")
	music.voices[music.current].stop()
	music.advance(1.0, 3, Vector3.ZERO, crowd)
	_check(music.active == 3 and drums.low.playing and drums.top.playing, "crowd lifts both layers")
	await get_tree().create_timer(0.15).timeout
	var at := music.voices[music.current].get_playback_position()
	_check(absf(drums.low.get_playback_position() - at) < 0.08 and absf(drums.top.get_playback_position() - at) < 0.08, "shared playback clock")
	drums.advance(0.1, 4, 1.0, 0.4, 0.30, false)
	_check(not drums.fill.playing, "wave end waits for beat")
	drums.advance(0.1, 4, 1.0, 0.4, 0.47, false)
	_check(drums.fill.playing, "descending fill on beat")
	Pulse.new().hush(music.voices)
	_check(drums.low.volume_db <= -35.0 and drums.top.volume_db <= -35.0 and drums.fill.volume_db <= -35.0, "second pulse ducks all drums")
	drums.advance(0.1, 4, 1.0, 0.4, 0.57, false)
	_check(drums.low.volume_db > -35.0 and drums.fill.volume_db > -35.0, "mix restored after hush")
	drums.fill.stop()
	drums.advance(1.0, 4, 0.42, 0.4, 1.57, false)
	_check(drums.low.playing and not drums.top.playing and not drums.fill.playing, "mid pressure leaves floor only, fill fires once")
	drums.advance(1.0, 4, 0.0, 0.4, 2.57, false)
	_check(not drums.low.playing and not drums.top.playing, "idle layers stop")
	music.end_fill()
	drums.advance(1.0, 4, 1.0, 0.4, 0.0, true)
	_check(drums.fill.playing and drums.low.playing, "pending manual fill follows new riff")
	music.percussion_enabled = false
	_check(not drums.low.playing and not drums.top.playing and not drums.fill.playing, "opt out mutes immediately")
	music.percussion_enabled = true
	_check(music.voices.size() == 5, "toggle never duplicates channels")
	var again := Music.new()
	add_child(again)
	_check(again.percussion.low.stream == drums.low.stream, "loop samples reused across runs")
	music.queue_free()
	again.queue_free()
	await get_tree().create_timer(0.35).timeout
	print("PERCUSSION_DONE checks=", count, " failures=", failures)
	get_tree().quit(1 if failures else 0)
