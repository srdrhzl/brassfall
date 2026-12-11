extends RefCounted
## Small synthesized sounds for interface and blast feedback, generated once and cached.

const RATE := 22050
static var _cache := {}


static func _stream(samples: PackedFloat32Array, gain: float) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	var peak := 0.0001
	for value in samples:
		peak = maxf(peak, absf(value))
	for i in samples.size():
		data.encode_s16(i * 2, roundi(clampf(samples[i] / peak * gain, -1.0, 1.0) * 32000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = data
	return stream


## A bright rising arpeggio with a soft shimmer: the level-up sting.
static func level_up() -> AudioStreamWAV:
	if _cache.has("level"):
		return _cache.level
	var notes := [523.25, 659.25, 783.99, 1046.5]
	var length := 1.25
	var samples := PackedFloat32Array()
	samples.resize(int(length * RATE))
	for n in notes.size():
		var start := int(n * 0.075 * RATE)
		var frequency: float = notes[n]
		for i in range(start, samples.size()):
			var t := float(i - start) / RATE
			var envelope := minf(1.0, t * 90.0) * exp(-t * (3.2 - n * 0.4))
			var tone := sin(TAU * frequency * t) + 0.35 * sin(TAU * frequency * 2.0 * t) + 0.12 * sin(TAU * frequency * 3.01 * t)
			samples[i] += tone * envelope * 0.32
	# Shimmer: a fast high tremolo fading in under the last note.
	for i in samples.size():
		var t := float(i) / RATE
		samples[i] += sin(TAU * 2093.0 * t) * sin(TAU * 7.0 * t) * smoothstep(0.2, 0.4, t) * exp(-t * 3.0) * 0.08
	_cache.level = _stream(samples, 0.8)
	return _cache.level


## Two quick notes and a low thud: a card was chosen.
static func pick() -> AudioStreamWAV:
	if _cache.has("pick"):
		return _cache.pick
	var length := 0.7
	var samples := PackedFloat32Array()
	samples.resize(int(length * RATE))
	for i in samples.size():
		var t := float(i) / RATE
		var thud := sin(TAU * 70.0 * t * (1.0 + exp(-t * 30.0))) * exp(-t * 14.0)
		var first := sin(TAU * 880.0 * t) * minf(1.0, t * 200.0) * exp(-t * 9.0)
		var second := 0.0
		if t > 0.07:
			var u := t - 0.07
			second = (sin(TAU * 1318.5 * u) + 0.3 * sin(TAU * 2637.0 * u)) * minf(1.0, u * 200.0) * exp(-u * 5.0)
		samples[i] = thud * 0.9 + first * 0.35 + second * 0.4
	_cache.pick = _stream(samples, 0.75)
	return _cache.pick


## A short dry tick for moving between cards.
static func tick() -> AudioStreamWAV:
	if _cache.has("tick"):
		return _cache.tick
	var samples := PackedFloat32Array()
	samples.resize(int(0.05 * RATE))
	for i in samples.size():
		var t := float(i) / RATE
		samples[i] = sin(TAU * 1650.0 * t) * exp(-t * 120.0)
	_cache.tick = _stream(samples, 0.35)
	return _cache.tick


## A low rising swell when the cards open.
static func swell() -> AudioStreamWAV:
	if _cache.has("swell"):
		return _cache.swell
	var length := 0.6
	var samples := PackedFloat32Array()
	samples.resize(int(length * RATE))
	var noise := RandomNumberGenerator.new()
	noise.seed = 77
	var filtered := 0.0
	for i in samples.size():
		var t := float(i) / RATE
		filtered = lerpf(filtered, noise.randf_range(-1.0, 1.0), 0.06 + t * 0.25)
		var envelope := sin(PI * minf(1.0, t / length)) * (0.4 + t)
		samples[i] = (filtered * 0.8 + sin(TAU * (180.0 + t * 260.0) * t) * 0.25) * envelope
	_cache.swell = _stream(samples, 0.45)
	return _cache.swell


## A blast: a pitched-down thump under crackling noise. Variants avoid a machine-gun echo.
static func boom(variant: int) -> AudioStreamWAV:
	var key := "boom%d" % (variant % 3)
	if _cache.has(key):
		return _cache[key]
	var length := 1.1
	var samples := PackedFloat32Array()
	samples.resize(int(length * RATE))
	var noise := RandomNumberGenerator.new()
	noise.seed = 4100 + variant % 3
	var low := 0.0
	var crackle := 0.0
	for i in samples.size():
		var t := float(i) / RATE
		low = lerpf(low, noise.randf_range(-1.0, 1.0), 0.035)
		crackle = noise.randf_range(-1.0, 1.0) if noise.randf() < 0.012 * exp(-t * 3.0) else crackle * 0.6
		var thump := sin(TAU * (48.0 + 90.0 * exp(-t * 18.0)) * t) * exp(-t * 6.0)
		samples[i] = thump * 1.0 + low * 3.2 * exp(-t * 4.2) + crackle * 0.35
	_cache[key] = _stream(samples, 0.95)
	return _cache[key]


## A deep pressure wave for the shock perks.
static func whomp() -> AudioStreamWAV:
	if _cache.has("whomp"):
		return _cache.whomp
	var length := 0.55
	var samples := PackedFloat32Array()
	samples.resize(int(length * RATE))
	var noise := RandomNumberGenerator.new()
	noise.seed = 9
	var air := 0.0
	for i in samples.size():
		var t := float(i) / RATE
		air = lerpf(air, noise.randf_range(-1.0, 1.0), 0.12)
		samples[i] = sin(TAU * (60.0 + 40.0 * exp(-t * 10.0)) * t) * exp(-t * 7.0) + air * 0.6 * exp(-t * 9.0)
	_cache.whomp = _stream(samples, 0.85)
	return _cache.whomp
