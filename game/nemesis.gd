extends RefCounted
## Optional survival encounter. The lethal hit writes a small, local record.
## The next enabled run consumes it once and substitutes one scheduled spawn.

const Perks := preload("res://game/perks.gd")
const Survival := preload("res://game/survival.gd")
const Gear := preload("res://game/carrier_gear.gd")
const BONUS := 250
const ACCENT := Color("#ff6944")

var path := "user://brassfall_nemesis.json"
var target: Node3D
var _pending := {}
var _reward := ""


func prepare() -> void:
	if not FileAccess.file_exists(path):
		return
	var file := FileAccess.open(path, FileAccess.READ)
	if not file or file.get_length() > 2048:
		return
	var json := JSON.new()
	var result := json.parse(file.get_as_text())
	file.close()
	if result != OK or not json.data is Dictionary or not _valid(json.data):
		return
	if DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK:
		_pending = json.data


func _valid(record: Dictionary) -> bool:
	if record.get("version") != 1:
		return false
	for key in ["officer", "giant", "sprinter", "leaper"]:
		if not record.get(key) is bool:
			return false
	for key in ["body", "gait", "wave", "gear", "leg", "pace"]:
		var value: Variant = record.get(key)
		if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(value):
			return false
		if key != "pace" and floorf(value) != value:
			return false
	if record.body < 0 or record.body > 2 or record.gait < 0 or record.gait > 4:
		return false
	if record.wave < 1 or record.wave > Survival.MAX_WAVE or absf(record.leg) > 1:
		return false
	if record.pace < 0.6 or record.pace > 1.3:
		return false
	if record.gear != 0 and not Gear.ORDER.has(int(record.gear)):
		return false
	if record.leaper and not record.sprinter:
		return false
	if int(record.officer) + int(record.giant) + int(record.gear != 0) > 1:
		return false
	return record.get("perk") is String and (record.perk == "" or (
			record.perk != Perks.SUPPLY.id and not Perks.info(record.perk).is_empty()))


func remember(run, attacker) -> void:
	var perk := _reward if target == attacker else ""
	for index in range(run.perks.taken.size() - 1, -1, -1):
		if run.perks.taken[index] != Perks.SUPPLY.id:
			perk = run.perks.taken[index]
			break
	var rig = attacker.zombie_rig
	var record := {
		"version": 1, "wave": run.wave, "perk": perk,
		"body": rig.body_type if rig else 0, "gait": rig.gait_style if rig else 0,
		"officer": attacker.officer, "sprinter": attacker.sprinter, "pace": attacker.pace,
		"giant": attacker.giant, "leaper": attacker.leaper,
		"gear": attacker.bonus, "leg": attacker.missing_leg,
	}
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(record))
	file.flush()
	var written := file.get_error() == OK
	file.close()
	var destination := ProjectSettings.globalize_path(path)
	if written:
		DirAccess.rename_absolute(destination + ".tmp", destination)


func spawn_if_due(run) -> bool:
	if _pending.is_empty():
		return false
	# Keep the first officer and his guaranteed drop.
	if run.wave == 1 and run.wave_spawned == 0 and not _pending.officer:
		return false
	var enemy = run._create_fighter(bool(_pending.officer), false, int(_pending.body))
	enemy.position = run._offscreen_point()
	var offset: Vector3 = run.player.position - enemy.position
	if run.city:
		offset = run.Avenue.waypoint(enemy.position, run.player.position) - enemy.position
	enemy.rotation.y = atan2(-offset.x, -offset.z)
	enemy.pose_phase = run.wave_spawned % 12
	enemy.gait = run.random.randf_range(0.0, TAU)
	enemy.sprinter = _pending.sprinter
	if enemy.zombie_rig:
		enemy.zombie_rig.gait_style = int(_pending.gait)
		if _pending.leaper:
			enemy.leaper = true
			enemy.zombie_rig.make_leaper()
		elif _pending.giant:
			run._make_giant(enemy)
		elif _pending.gear != 0:
			run._arm_carrier(enemy, int(_pending.gear))
		if _pending.leg != 0:
			enemy.missing_leg = int(_pending.leg)
			enemy.crawling = true
			enemy.zombie_rig.set_limb_lost(run._leg_part(enemy.missing_leg))
	enemy.pace = float(_pending.pace)
	enemy.hp = ceili(enemy.hp * 1.25)
	if run.glacier or run.city: enemy.reset_physics_interpolation()
	run.enemies.append(enemy)
	run.wave_spawned += 1
	target = enemy
	_reward = _pending.perk
	var height := 3.24 if enemy.officer or enemy.bonus != 0 else 2.68
	var tag: Label3D = run._world_label(enemy, "NEMESIS  ·  %d" % int(_pending.wave), height, ACCENT)
	tag.name = "NemesisTag"
	run._show_feedback("%d. dalgada seni düşüren enfekte geri döndü" % int(_pending.wave))
	_pending.clear()
	return true


func recover(run) -> void:
	if not is_instance_valid(target):
		return
	var tag := target.get_node_or_null("NemesisTag") as Label3D
	if tag:
		tag.hide()
	target = null
	var id := _reward
	_reward = ""
	var info := Perks.info(id)
	# Never spend a banked choice, exceed the cap, or invalidate a dealt card.
	if not info.is_empty() and run.perks.rank(id) < int(info.max) and not run.perks._pending_offer.has(id):
		run.perks.ranks[id] = run.perks.rank(id) + 1
		run.perks.taken.append(id)
		run._apply_perk_effect(id)
		run._show_feedback("İntikam  ·  %s geri alındı" % str(info.name))
	else:
		run.score += BONUS
		run._show_feedback("İntikam  ·  +%d puan" % BONUS)
