extends RefCounted
## Calibration is in dB, ahead of the listener's master slider. Playback pitch,
## direction, room tails and distance still belong to the individual sources.
const GUNS := &"BF Weapons"
const BLAST := &"BF Explosions"
const FOLEY := &"BF Movement"
const ENEMY := &"BF Threats"
const CUES := &"BF Signals"
const SCORE := &"BF Music"
const WORLD := &"BF Weather"
const AK_SINGLE := -8.25
const AK_AUTO := -14.7
const SPAS := -1.7
const HMG_AUTO := -11.8
const HMG_LAST := -.55
const UZI_AUTO := -15.8
const UZI_LAST := -4.6
const M4_SINGLE := -.10
const M4_AUTO := -8.45
const MENU := -8.0
const CEILING := -2.4
# Per-take trims derived from the loudest 400 ms including the decay.
# At full effort a single step lands near -25 LUFS-M. Body and wet
# layers are combined with a quieter second source.
const BACKUP_STEPS := {
	&"squish":[-13.0,-12.0,-12.2],
	&"stone":[-1.0,-2.5,-2.0],
	&"gravel":[-6.8,-5.1,-5.9]
}
const STEPS := {
	&"earth":[1.6,.8,1.3,2.0,1.4],
	&"stone":[1.8,3.3,3.2,2.3,1.7],
	&"gravel":[-6.4,-9.7,-9.3,-5.2,-5.7],
	&"blood":[-10.7,-12.3,-9.0,-8.2,-7.2,-13.9,-5.2,-9.0],
	&"body":[-12.2,-9.9,-10.4,-12.1,-14.5,-12.1,-10.8,-10.9],
	&"stomp":[-10.5,-12.1,-9.7,-8.8]
}

static func _compress(bus:int, threshold:float, ratio:float, attack:float, release:float) -> void:
	var compressor := AudioEffectCompressor.new()
	compressor.threshold = threshold
	compressor.ratio = ratio
	compressor.attack_us = attack
	compressor.release_ms = release
	compressor.gain = 0.
	AudioServer.add_bus_effect(bus,compressor)

static func _group(label:StringName, threshold:float, ratio:float) -> void:
	var index := AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(index,label)
	AudioServer.set_bus_send(index,&"Master")
	_compress(index,threshold,ratio,3100.,126.)

static func install() -> void:
	# The audio server lives across runs. Install exactly once, including
	# when a developer launches an arena without passing through the menu.
	if AudioServer.get_bus_index(GUNS)>=0:
		return
	_group(GUNS,-9.0,1.65)
	_group(BLAST,-10.5,1.75)
	_group(FOLEY,-12.5,1.7)
	_group(ENEMY,-15.0,2.2)
	_group(CUES,-14.0,1.8)
	_group(SCORE,-17.0,1.5)
	_group(WORLD,-16.0,1.7)
	_compress(0,-10.0,2.0,1850.,145.)
	var ceiling := AudioEffectHardLimiter.new()
	ceiling.ceiling_db = CEILING
	ceiling.release = .095
	AudioServer.add_bus_effect(0,ceiling)


