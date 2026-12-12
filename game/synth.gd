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


## An RPG-7 launch: the booster's thump and crack, then the roar of the motor rushing away.
static func rocket_launch() -> AudioStreamWAV:
	if _cache.has("rocket"):
		return _cache.rocket
	var length := 1.3
	var samples := PackedFloat32Array()
	samples.resize(int(length * RATE))
	var noise := RandomNumberGenerator.new()
	noise.seed = 77
	var low := 0.0
	var band := 0.0
	for i in samples.size():
		var t := float(i) / RATE
		var n := noise.randf_range(-1.0, 1.0)
		low = lerpf(low, n, 0.05)
		band = lerpf(band, n, 0.4)
		var thump := sin(TAU * (52.0 + 130.0 * exp(-t * 24.0)) * t) * exp(-t * 8.0)
		var crack := n * exp(-t * 38.0)
		var roar := (band - low) * smoothstep(0.0, 0.06, t) * exp(-t * 2.4)
		samples[i] = thump * 1.1 + crack * 0.7 + roar * 1.7 + low * 1.6 * exp(-t * 5.0)
	_cache.rocket = _stream(samples, 0.92)
	return _cache.rocket


## A grenade leaving the hand: the pin's ping, the spoon's flick and a short swish.
static func grenade_throw() -> AudioStreamWAV:
	if _cache.has("grenade_throw"):
		return _cache.grenade_throw
	var length := 0.42
	var samples := PackedFloat32Array()
	samples.resize(int(length * RATE))
	var noise := RandomNumberGenerator.new()
	noise.seed = 31
	var low := 0.0
	for i in samples.size():
		var t := float(i) / RATE
		var n := noise.randf_range(-1.0, 1.0)
		low = lerpf(low, n, 0.18)
		var ping := sin(TAU * 2650.0 * t) * exp(-t * 55.0) + sin(TAU * 4120.0 * t) * exp(-t * 70.0) * 0.5
		var flick := sin(TAU * 1800.0 * (t - 0.06)) * exp(-maxf(0.0, t - 0.06) * 90.0) * (1.0 if t > 0.06 else 0.0)
		var swish := (n - low) * sin(PI * clampf((t - 0.12) / 0.28, 0.0, 1.0)) * 0.8
		samples[i] = ping * 0.6 + flick * 0.45 + swish
	_cache.grenade_throw = _stream(samples, 0.8)
	return _cache.grenade_throw


## A grenade's metal body striking the ground.
static func grenade_bounce() -> AudioStreamWAV:
	if _cache.has("grenade_bounce"):
		return _cache.grenade_bounce
	var length := 0.3
	var samples := PackedFloat32Array()
	samples.resize(int(length * RATE))
	var noise := RandomNumberGenerator.new()
	noise.seed = 53
	for i in samples.size():
		var t := float(i) / RATE
		var n := noise.randf_range(-1.0, 1.0)
		var clank := sin(TAU * 1340.0 * t) * exp(-t * 34.0) + sin(TAU * 2210.0 * t) * exp(-t * 46.0) * 0.6 + sin(TAU * 3570.0 * t) * exp(-t * 60.0) * 0.35
		var thud := sin(TAU * 140.0 * t) * exp(-t * 30.0)
		samples[i] = clank * 0.7 + thud * 0.6 + n * exp(-t * 80.0) * 0.4
	_cache.grenade_bounce = _stream(samples, 0.75)
	return _cache.grenade_bounce


## A shimmering upward chime: a power-up materializes.
static func power_up_appear() -> AudioStreamWAV:
	if _cache.has("pu_appear"):
		return _cache.pu_appear
	var length := 0.6
	var samples := PackedFloat32Array()
	samples.resize(int(length * RATE))
	for i in samples.size():
		var t := float(i) / RATE
		var pitch := 700.0 + 900.0 * t / length
		var env := minf(1.0, t / 0.03) * exp(-t * 4.5)
		samples[i] = (sin(TAU * pitch * t) + 0.4 * sin(TAU * pitch * 2.01 * t) * sin(TAU * 18.0 * t)) * env
	_cache.pu_appear = _stream(samples, 0.6)
	return _cache.pu_appear


## A bright two-note pickup with a bass thump.
static func power_up_take() -> AudioStreamWAV:
	if _cache.has("pu_take"):
		return _cache.pu_take
	var length := 0.7
	var samples := PackedFloat32Array()
	samples.resize(int(length * RATE))
	for i in samples.size():
		var t := float(i) / RATE
		var note := 880.0 if t < 0.09 else 1318.5
		var env := exp(-maxf(0.0, t - (0.0 if t < 0.09 else 0.09)) * 6.0)
		samples[i] = (sin(TAU * note * t) * 0.7 + sin(TAU * note * 1.5 * t) * 0.25) * env + sin(TAU * (70.0 + 60.0 * exp(-t * 20.0)) * t) * exp(-t * 9.0)
	_cache.pu_take = _stream(samples, 0.8)
	return _cache.pu_take


## A sinking tape-stop whoosh for bullet time.
static func slow_down() -> AudioStreamWAV:
	if _cache.has("slow"):
		return _cache.slow
	var length := 1.1
	var samples := PackedFloat32Array()
	samples.resize(int(length * RATE))
	var noise := RandomNumberGenerator.new()
	noise.seed = 21
	var air := 0.0
	var phase := 0.0
	for i in samples.size():
		var t := float(i) / RATE
		phase += TAU * (220.0 * exp(-t * 2.2) + 40.0) / RATE
		air = lerpf(air, noise.randf_range(-1.0, 1.0), 0.05)
		samples[i] = (sin(phase) * 0.6 + air * 0.8) * minf(1.0, t / 0.05) * exp(-t * 2.0)
	_cache.slow = _stream(samples, 0.7)
	return _cache.slow


## The falling whistle of an incoming shell.
static func shell_whistle() -> AudioStreamWAV:
	if _cache.has("whistle"):
		return _cache.whistle
	var length := 0.6
	var samples := PackedFloat32Array()
	samples.resize(int(length * RATE))
	var phase := 0.0
	for i in samples.size():
		var t := float(i) / RATE
		phase += TAU * lerpf(1500.0, 650.0, t / length) / RATE
		samples[i] = sin(phase) * minf(1.0, t / 0.1) * (0.4 + 0.6 * t / length)
	_cache.whistle = _stream(samples, 0.45)
	return _cache.whistle
