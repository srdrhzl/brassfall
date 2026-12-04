extends RefCounted

const RATE := 32000
static var wet_contact: AudioStreamRandomizer
static var layers: Array[AudioStreamRandomizer] = []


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
	if wet_contact != null:
		return wet_contact
	wet_contact = AudioStreamRandomizer.new()
	wet_contact.random_pitch = 1.1
	var noise := RandomNumberGenerator.new()
	noise.seed = 2051
	for take in 3:
		var frames := int(RATE * 0.14)
		var bytes := PackedByteArray()
		bytes.resize(frames * 2)
		var filtered := 0.0
		var phase := 0.0
		var second := 0.021 + take * 0.004
		for i in frames:
			var t := float(i) / RATE
			var pulse := exp(-t * 137.0)
			if t >= second:
				pulse += 0.5 * exp(-(t - second) * 102.0)
			phase += TAU * (175.0 + pulse * 800.0) / RATE
			filtered = lerpf(filtered, noise.randf_range(-1.0, 1.0), 0.18)
			var sample := pulse * (0.39 * sin(phase) + 0.88 * filtered) * minf(1.0, i / 11.0)
			bytes.encode_s16(i * 2, roundi(sample * 25000.0))
		var stream := AudioStreamWAV.new()
		stream.format = AudioStreamWAV.FORMAT_16_BITS
		stream.mix_rate = RATE
		stream.data = bytes
		wet_contact.add_stream(take, stream)
	return wet_contact
