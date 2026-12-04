extends RefCounted

const RATE := 32000
const RELOAD_TIMES := [1.12, 1.38]
static var wet_contact: AudioStreamRandomizer
static var hit_contact: AudioStreamRandomizer
static var layers: Array[AudioStreamRandomizer] = []
static var reloads: Array[AudioStreamWAV] = []


static func voice(rifle: bool) -> AudioStreamRandomizer:
	if layers.is_empty():
		for automatic: bool in [false, true]:
			var layer := AudioStreamRandomizer.new()
			layer.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
			layer.random_pitch = 1.035
			for take in 3:
				layer.add_stream(take, _make_report(automatic, take))
			layers.append(layer)
	return layers[1 if rifle else 0]


static func _make_report(rifle: bool, take: int) -> AudioStreamWAV:
	var random := RandomNumberGenerator.new()
	random.seed = 91937 + take + (100 if rifle else 0)
	var frames := int(RATE * (0.33 if rifle else 0.53))
	var dry := PackedFloat32Array()
	var bytes := PackedByteArray()
	dry.resize(frames)
	bytes.resize(frames * 2)
	var low_noise := 0.0
	var mid_noise := 0.0
	var phase := 0.0
	var delay := int(RATE * (0.048 + 0.003 * take))
	for i in frames:
		var t := float(i) / RATE
		var noise := random.randf_range(-1.0, 1.0)
		low_noise = lerpf(low_noise, noise, 0.055)
		mid_noise = lerpf(mid_noise, noise, 0.31)
		phase += TAU / RATE * ((79.0 if rifle else 51.0) + 94.0 * exp(-45.0 * t))
		var crack := (noise - mid_noise) * exp(-t * (118.0 if rifle else 73.0))
		var body := (sin(phase) * 0.39 + low_noise * 2.5) * exp(-t * (32.0 if rifle else 20.0))
		var air := mid_noise * 0.53 * exp(-t * (28.0 if rifle else 17.0))
		dry[i] = (crack + body + air) * minf(1.0, i / 6.0)
		var sample := dry[i]
		if i >= delay:
			sample += dry[i - delay] * 0.22
		if i >= delay * 3:
			sample += dry[i - delay * 3] * 0.08
		if not rifle:
			# A short rack and latch sit behind the low report.
			var rack := t - 0.285
			if rack > 0.0:
				sample += mid_noise * 0.42 * exp(-rack * 34.0) * minf(1.0, rack * 220.0)
			var latch := t - 0.391
			if latch > 0.0:
				sample += (noise - low_noise) * 0.30 * exp(-latch * 105.0)
		bytes.encode_s16(i * 2, roundi(tanh(sample * 1.60) * 30000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = bytes
	return stream


static func splash() -> AudioStreamRandomizer:
	if wet_contact == null:
		wet_contact = _contact(false)
	return wet_contact


static func impact() -> AudioStreamRandomizer:
	if hit_contact == null:
		hit_contact = _contact(true)
	return hit_contact


static func _contact(hit: bool) -> AudioStreamRandomizer:
	var layer := AudioStreamRandomizer.new()
	layer.random_pitch = 1.1
	var noise := RandomNumberGenerator.new()
	noise.seed = 64629 if hit else 2051
	for take in 3:
		var frames := int(RATE * 0.14)
		var bytes := PackedByteArray()
		bytes.resize(frames * 2)
		var filtered := 0.0
		var phase := 0.0
		var second := (0.012 if hit else 0.021) + take * 0.004
		for i in frames:
			var t := float(i) / RATE
			var pulse := exp(-t * (76.0 if hit else 137.0))
			if t >= second:
				pulse += (0.24 if hit else 0.50) * exp(-(t - second) * 102.0)
			phase += TAU * ((75.0 + pulse * 270.0) if hit else (175.0 + pulse * 800.0)) / RATE
			filtered = lerpf(filtered, noise.randf_range(-1.0, 1.0), 0.25 if hit else 0.18)
			var sample := pulse * (0.39 * sin(phase) + 0.88 * filtered) * minf(1.0, i / 11.0)
			bytes.encode_s16(i * 2, roundi(sample * 25000.0))
		var stream := AudioStreamWAV.new()
		stream.format = AudioStreamWAV.FORMAT_16_BITS
		stream.mix_rate = RATE
		stream.data = bytes
		layer.add_stream(take, stream)
	return layer


static func reload_clip(rifle: bool) -> AudioStreamWAV:
	if reloads.is_empty():
		reloads.append(_make_reload(false, RELOAD_TIMES[0]))
		reloads.append(_make_reload(true, RELOAD_TIMES[1]))
	return reloads[1 if rifle else 0]


static func _make_reload(rifle: bool, duration: float) -> AudioStreamWAV:
	var random := RandomNumberGenerator.new()
	random.seed = 52901 if rifle else 84061
	var frames := roundi(duration * RATE)
	var bytes := PackedByteArray()
	bytes.resize(frames * 2)
	var moments := [0.015, 0.56, duration - 0.125] if rifle else [0.021, 0.32, 0.63, duration - 0.125]
	for beat in moments.size():
		var start := roundi(moments[beat] * RATE)
		var close := beat == moments.size() - 1
		var frequency := (365.0 if rifle else 285.0) + beat * 47.0 + (140.0 if close else 0.0)
		var filtered := 0.0
		for i in mini(roundi(0.102 * RATE), frames - start):
			var t := float(i) / RATE
			var noise := random.randf_range(-1.0, 1.0)
			filtered = lerpf(filtered, noise, 0.23)
			var rattle := sin(TAU * frequency * t) * 0.18 + sin(TAU * frequency * 2.63 * t) * 0.10
			var click := (noise - filtered) * exp(-t * 130.0) * 0.48
			var envelope := minf(1.0, i / 10.0) * exp(-t * (54.0 if close else 70.0))
			var sample := (rattle + filtered * 0.49 + click) * envelope
			bytes.encode_s16((start + i) * 2, roundi(sample * 27400.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = bytes
	return stream
