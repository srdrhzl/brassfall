extends Node3D

# Each burst owns its origin until its longest particle has expired.
const ASSET_DIR := "res://addons/pd_gun_vfx/effects/"
const PRESETS := {
	"Muzzle_Flash_Rifle": 1.05, "Muzzle_Flash_Shotgun": 1.05,
	"Shell_Eject_Brass": 1.25, "Shell_Eject_Shotgun": 1.25,
	"Impact_Dirt": 6.2, "Impact_Concrete": 6.2, "Impact_Flesh": 0.85,
}
const MAX_PER_PRESET := 16
var scenes := {}
var slots := {}

class Burst:
	var effect: Node3D
	var remaining := 0.0

func _ready() -> void:
	for preset: String in PRESETS:
		var path := ASSET_DIR + preset + ".tscn"
		if ResourceLoader.exists(path, "PackedScene"):
			scenes[preset] = load(path)
			slots[preset] = []

func burst(preset: String, at: Vector3, orientation: Basis) -> bool:
	if not scenes.has(preset):
		return false
	var pool: Array = slots[preset]
	var chosen: Burst
	for slot: Burst in pool:
		if slot.remaining <= 0.0:
			chosen = slot
			break
		if chosen == null or slot.remaining < chosen.remaining:
			chosen = slot
	if chosen == null or (chosen.remaining > 0.0 and pool.size() < MAX_PER_PRESET):
		chosen = Burst.new()
		chosen.effect = scenes[preset].instantiate()
		chosen.effect.set("stack_shots", false)
		add_child(chosen.effect)
		pool.append(chosen)
	chosen.effect.global_transform = Transform3D(orientation, at)
	chosen.effect.show()
	chosen.effect.call("play")
	chosen.remaining = PRESETS[preset]
	return true

func _physics_process(delta: float) -> void:
	for pool: Array in slots.values():
		for slot: Burst in pool:
			if slot.remaining <= 0.0:
				continue
			slot.remaining -= delta
			if slot.remaining <= 0.0:
				slot.effect.hide()
