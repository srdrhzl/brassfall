extends RefCounted
## Combinations reuse the current run's perk ranks, power-up durations, status
## cleanup and echo charge. No extra cards, hidden rolls, or global timers.
const PowerUps := preload("res://game/power_ups.gd")
const ICE := Color("#89e9ff")
const VOLT := Color("#b79bff")
const VENOM := Color("#b0ec59")
const CLOUD_RADIUS := 2.65
const SHIELD_RANGE := 3.7
const FROST_HOP := 2.6
const HINTS := {
	"coldblood": "Şok Dalgası ile  ·  Donma en fazla üç düşmana sıçrar.",
	"shock": "Soğukkanlı ile zincirleme donma  ·  Kalkan ile elektrik darbesi",
	"poison": "Kor Patlaması veya Ejder Nefesi ile  ·  Zehirli alev bulutu",
	"embers": "Zehirli Mermi ile  ·  Ölen düşman zehirli alev bulutu bırakır.",
	"runner": "Ağır Çekim sırasında  ·  Hareket hızına ek %25",
	"secondwind": "Hayalet ayarı açıksa  ·  Son Nefes bir hayalet çağırır.",
}

var _frost_wait := 0.0
var _pulse_wait := 0.0
var _cloud_wait := 0.0
var _cloud_at := Vector3.ZERO
var _cloud_left := 0.0
var _cloud_tick := 0.0
var _cloud_hits := 0
var _sprinting := false


func setup(_run: Node) -> void:
	reset()


func reset() -> void:
	_frost_wait = 0.0
	_pulse_wait = 0.0
	_cloud_wait = 0.0
	_cloud_left = 0.0
	_cloud_tick = 0.0
	_cloud_hits = 0
	_sprinting = false


func _live(run: Node) -> bool:
	return run.mode == "survival" and not run.ended and run.perks != null and run.power_ups != null


func speed_scale(run: Node) -> float:
	if _live(run) and run.perks.rank("runner") > 0 and run.power_ups.active(PowerUps.Kind.BULLET_TIME):
		return 1.25
	return 1.0


func advance(run: Node, delta: float) -> void:
	if not _live(run) or delta <= 0.0 or run.get_tree().paused:
		return
	_frost_wait = maxf(0.0, _frost_wait - delta)
	_pulse_wait = maxf(0.0, _pulse_wait - delta)
	_cloud_wait = maxf(0.0, _cloud_wait - delta)
	var fast := speed_scale(run) > 1.0
	if fast and not _sprinting:
		_popup(run, run.player.global_position, "ZAMAN KOŞUSU", ICE)
	_sprinting = fast
	if _cloud_left > 0.0:
		_cloud_left = maxf(0.0, _cloud_left - delta)
		_cloud_tick -= delta
		if _cloud_tick <= 0.0 and _cloud_left > 0.0:
			_cloud_tick = 0.2
			_tend_cloud(run)
	# The normal shield pushes most walkers back BEFORE they deal damage.
	# React to first contact with its rim as well as intercepted damage.
	if _pulse_wait <= 0.0 and run.perks.rank("shock") > 0 and run.power_ups.active(PowerUps.Kind.SHIELD):
		for enemy in run.enemies:
			var edge: float = PowerUps.SHIELD_RADIUS + 0.35 * enemy.bulk + 0.08
			if enemy.position.distance_squared_to(run.player.position) <= edge * edge:
				on_block(run)
				break


func on_block(run: Node) -> void:
	if _pulse_wait > 0.0 or not _live(run) or run.perks.rank("shock") < 1 or not run.power_ups.active(PowerUps.Kind.SHIELD):
		return
	var origin: Vector3 = run.player.global_position
	var sparks := 0
	for enemy in run.enemies:
		var offset: Vector3 = enemy.global_position - origin
		if offset.length_squared() > SHIELD_RANGE * SHIELD_RANGE or enemy.leap_timer > 0.0:
			continue
		enemy.swing_time = -1.0
		enemy.attack_cooldown = maxf(enemy.attack_cooldown, 1.2)
		enemy.stagger = maxf(enemy.stagger, 1.2)
		enemy.knock = offset.normalized() * (11.0 / maxf(1.0, enemy.bulk))
		if sparks < 4:
			_arc(run, origin, enemy.global_position, VOLT)
		sparks += 1
	if sparks > 0:
		_pulse_wait = 1.65
		run._ring(origin, VOLT, SHIELD_RANGE, 0.38)
		_popup(run, origin, "ELEKTRİKLİ KALKAN", VOLT)


func on_frost(run: Node, source: Node3D) -> void:
	if _frost_wait > 0.0 or not _live(run) or run.perks.rank("coldblood") < 1 or run.perks.rank("shock") < 1:
		return
	var last := source.global_position
	for hop in 3:
		var nearest: Node3D = null
		var best := FROST_HOP * FROST_HOP
		for enemy in run.enemies:
			if enemy == source or run.paralysed.has(enemy):
				continue
			var distance: float = enemy.global_position.distance_squared_to(last)
			if distance < best:
				best = distance
				nearest = enemy
		if nearest == null:
			break
		# Set this before using the normal effect; its callback must not branch.
		_frost_wait = 2.0
		run._paralyse(nearest)
		_arc(run, last, nearest.global_position, ICE)
		last = nearest.global_position
		if hop == 0:
			_popup(run, source.global_position, "ZİNCİRLEME DONMA", ICE)


func on_kill(run: Node, enemy: Node3D) -> void:
	if _cloud_wait > 0.0 or not _live(run) or run.perks.rank("poison") < 1:
		return
	if run.perks.rank("embers") < 1 and not run.power_ups.active(PowerUps.Kind.DRAGON):
		return
	_cloud_at = enemy.global_position
	_cloud_left = 2.4
	_cloud_hits = 0
	_cloud_tick = 0.0
	# Longer than the cloud and the poison combined, so it cannot seed itself.
	_cloud_wait = _cloud_left + run.POISON_TIME + 0.3
	run._ring(_cloud_at, VENOM, CLOUD_RADIUS, 0.7)
	_popup(run, _cloud_at, "ZEHİRLİ ALEV", VENOM)


func _tend_cloud(run: Node) -> void:
	for i in 3:
		var drift := Vector3.RIGHT.rotated(Vector3.UP, _cloud_left * 3.0 + i * TAU / 3.0)
		var spot := _cloud_at + drift * (0.4 + i * 0.72) + Vector3.UP * 0.25
		run.rocket_fx.tinted_wisp(spot, VENOM, 3.3)
		run.rocket_fx.flame_lick(spot, drift)
	# Defer until the victim is out of the live list. Effects are owned and
	# retired by the usual poison/fire routines even if a walker despawns.
	for enemy in run.enemies:
		if _cloud_hits >= 3:
			_cloud_left = 0.0
			return
		if enemy.giant or enemy.officer or run.poisoned.has(enemy) or enemy.global_position.distance_squared_to(_cloud_at) > CLOUD_RADIUS * CLOUD_RADIUS:
			continue
		run.poisoned[enemy] = [run.POISON_TIME, 0.0, 0.0]
		run.power_ups.sicken(enemy, VENOM)
		if not run.burning.has(enemy):
			run.burning[enemy] = [1.25, 0.0, 12.0]
			run.fire_fx.burn_body(enemy, 1.25)
		_cloud_hits += 1


func on_revive(run: Node) -> void:
	if not _live(run) or run.perks.rank("secondwind") < 1 or run.second_wind_used:
		return
	var echo = run.echo_trail
	if not echo.enabled or echo.active:
		return
	# Play just the last three seconds. A very early rescue leaves a brief
	# stationary double instead of inventing a path through nearby obstacles.
	if echo.path.size() > 31:
		echo.path = echo.path.slice(-31)
	var start: Vector3 = run.player.position if echo.path.is_empty() else echo.path[0]
	while echo.path.size() < 31:
		echo.path.insert(0, start)
	echo.offer(run)
	if echo.activate(run):
		run._show_feedback("Son Nefes  ·  Hayalet 3 saniye boyunca sürüyü oyalıyor")


func _popup(run: Node, point: Vector3, message: String, color: Color) -> void:
	if run.hud_fx != null:
		run.hud_fx.popup(point + Vector3.UP * 2.3, message, color)


func _arc(run: Node3D, a: Vector3, b: Vector3, color: Color) -> void:
	var mesh := ImmediateMesh.new()
	var side := (b - a).cross(Vector3.UP).normalized()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in 7:
		var point := run.to_local(a.lerp(b, i / 6.0) + Vector3.UP)
		if i > 0 and i < 6:
			point += side * (0.16 if i % 2 else -0.16)
		mesh.surface_add_vertex(point + side * 0.04)
		mesh.surface_add_vertex(point - side * 0.04)
	mesh.surface_end()
	var spark := MeshInstance3D.new()
	spark.mesh = mesh
	spark.material_override = run._glow_material(color, 0.95)
	spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	run.add_child(spark)
	var fade := spark.create_tween()
	fade.tween_property(spark.material_override, "albedo_color:a", 0.0, 0.32)
	fade.tween_callback(spark.queue_free)
