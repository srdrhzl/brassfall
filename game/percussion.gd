extends RefCounted

const Mix32 := preload("res://game/mix32.gd")
## Original dry percussion. Bake a two-bar low groove, a one-bar top groove and
## a short descending fill once, then let the audio mixer advance all samples.
const Synth := preload("res://game/synth.gd")
const RATE := Synth.RATE
const SUB_LEVEL := 0.31
const TOP_LEVEL := 0.21
const FILL_LEVEL := 0.39

static var _cache: Dictionary = {}
var low: AudioStreamPlayer
var top: AudioStreamPlayer
var fill: AudioStreamPlayer
var _beat := 0.0
var _strength := 0.0
var _cue := -1.0
var _wave := 0


# A pitched membrane and its inharmonic rim. A rapid downward sweep gives
# the low drum its attack. No game RNG is consumed.
static func _drum(hz: float, seconds: float, bend: float) -> PackedFloat32Array:
	var samples := PackedFloat32Array()
	samples.resize(roundi(RATE * seconds))
	for i in samples.size():
		var t := float(i) / RATE
		var phase := TAU * (hz * t + bend * (1.0 - exp(-40.0 * t)))
		var membrane := sin(phase) + 0.25 * sin(phase * 1.57) * exp(-19.0 * t)
		samples[i] = membrane * minf(1.0, t * 640.0) * exp(-7.0 * t / seconds)
	return samples


static func _wire(seconds: float, salt: int) -> PackedFloat32Array:
	var samples := PackedFloat32Array()
	samples.resize(roundi(RATE * seconds))
	var rng := RandomNumberGenerator.new()
	rng.seed = salt
	var last := 0.0
	for i in samples.size():
		var t := float(i) / RATE
		var sample := rng.randf_range(-1.0, 1.0)
		samples[i] = (sample - last) * minf(1.0, t * 2000.0) * exp(-6.0 * t / seconds)
		last = sample
	return samples


static func _hit(dst: PackedFloat32Array, sample: PackedFloat32Array, at: float, strength: float) -> void:
	# Wrap residual tails into the beginning for click-free bar boundaries.
	var offset := roundi(at * RATE)
	for i in sample.size():
		dst[(offset + i) % dst.size()] += sample[i] * strength


static func _bake(beat: float) -> Array:
	if _cache.has(beat):
		return _cache[beat]
	var kick := _drum(52.0, 0.31, 1.75)
	var floor_tom := _drum(93.0, 0.33, 0.65)
	var high_tom := _drum(137.0, 0.24, 0.48)
	var snare := _drum(184.0, 0.16, 0.54)
	_hit(snare, _wire(0.15, 603), 0.004, 0.76)
	var hat := _wire(0.072, 119)
	var bass := PackedFloat32Array()
	var treble := PackedFloat32Array()
	var ending := PackedFloat32Array()
	bass.resize(roundi(8.0 * beat * RATE))
	treble.resize(roundi(4.0 * beat * RATE))
	ending.resize(roundi(3.0 * beat * RATE))
	for pos: float in [0.0, 1.5, 2.0, 4.0, 4.75, 6.0, 6.25]:
		_hit(bass, kick, pos * beat, 0.96 if is_zero_approx(fmod(pos, 2.0)) else 0.64)
	for pos: float in [2.75, 3.5, 5.5, 7.5]:
		_hit(bass, floor_tom, pos * beat, 0.48)
	for i in 8:
		_hit(treble, hat, beat * i * 0.5, 0.30 if i % 2 else 0.16)
	for pos: float in [1.0, 3.0]:
		_hit(treble, snare, pos * beat + 0.006, 0.84)
	_hit(treble, snare, 2.75 * beat, 0.18)
	_hit(ending, snare, 0.0, 0.72)
	_hit(ending, snare, beat * 0.25, 0.42)
	_hit(ending, high_tom, beat * 0.50, 0.71)
	_hit(ending, floor_tom, beat * 0.75, 0.85)
	_hit(ending, kick, beat, 0.99)
	_hit(ending, _wire(0.86, 31), beat, 0.33)
	var streams := [Synth._stream(bass, 0.80), Synth._stream(treble, 0.78), Synth._stream(ending, 0.85)]
	for i in 2:
		streams[i].loop_mode = AudioStreamWAV.LOOP_FORWARD
		streams[i].loop_end = bass.size() if i == 0 else treble.size()
	_cache[beat] = streams
	return streams


func setup(parent: Node, mix: Array[AudioStreamPlayer], beat: float) -> void:
	_beat = beat
	var layers := _bake(beat)
	var players: Array[AudioStreamPlayer] = []
	for i in layers.size():
		var voice := AudioStreamPlayer.new()
		voice.name = ["Floor", "Wire", "Fill"][i]
		voice.bus = Mix32.SCORE
		voice.stream = layers[i]
		voice.volume_db = -80.0
		parent.add_child(voice)
		players.append(voice)
		# The existing second heartbeat ducks this same local mix.
		mix.append(voice)
	low = players[0]
	top = players[1]
	fill = players[2]


func stop() -> void:
	_cue = -1.0
	_strength = 0.0
	_wave = 0
	if is_instance_valid(low):
		low.stop()
		top.stop()
		fill.stop()


func queue_fill(at: float) -> void:
	if _cue < 0.0 and not fill.playing:
		_cue = ceilf(at / _beat) * _beat


func advance(delta: float, wave: int, pressure: float, gain: float, at: float, switched: bool) -> void:
	if switched and _cue >= 0.0:
		_cue = 0.0
	if wave > _wave and _wave > 0:
		queue_fill(at)
	_wave = wave
	if _cue >= 0.0 and at >= _cue:
		# A long frame skips into the fill rather than displacing its beat.
		if at - _cue < _beat:
			fill.play(at - _cue)
		_cue = -1.0
	_strength = move_toward(_strength, pressure, delta * (1.6 if pressure > _strength else 0.98))
	var bass := smoothstep(0.20, 0.78, _strength)
	var wire := smoothstep(0.54, 0.98, _strength)
	# Positions all come from the current music voice, not a frame timer.
	# Both layers and the music share the same output latency and pitch.
	var bed := gain * (0.25 if fill.playing else 1.0)
	_mix(low, bed * SUB_LEVEL * bass, at, switched)
	_mix(top, bed * TOP_LEVEL * wire, at, switched)
	fill.volume_linear = maxf(0.0001, gain * FILL_LEVEL)


func _mix(voice: AudioStreamPlayer, level: float, at: float, switched: bool) -> void:
	if level < 0.0001:
		if voice.playing:
			voice.stop()
		return
	voice.volume_linear = level
	if switched or not voice.playing:
		voice.play(fmod(at, voice.stream.get_length()))
