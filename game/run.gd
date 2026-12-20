extends Node3D

const Mix32 := preload("res://game/mix32.gd")

const Assets = preload("res://game/asset_io.gd")

const ShotGeometry := preload("res://game/shot_geometry.gd")
const HudWidgets := preload("res://game/hud_widgets.gd")
const CrowdSteering := preload("res://game/crowd_steering.gd")

signal finished(victory: bool, score: int, wave: int)

const Story := preload("res://game/story.gd")
const Survival := preload("res://game/survival.gd")
const Scenery := preload("res://game/scenery.gd")
const ActorArt := preload("res://game/actor_art.gd")
const MocapHero := preload("res://game/mocap_hero.gd")
const MocapZombie := preload("res://game/mocap_zombie.gd")
const ProjectileFX := preload("res://game/projectile_fx.gd")
const ProjectileSurfaces := preload("res://game/projectile_surfaces.gd")
const CombatAudio := preload("res://game/combat_audio.gd")
const DeathVisual := preload("res://game/death_visual.gd")
const WaistSplit := preload("res://game/waist_split.gd")
const CorpseBake := preload("res://game/corpse_bake.gd")
const InfectedCreatures := preload("res://game/infected_creatures.gd")
const PhysicsProps := preload("res://game/physics_props.gd")
const EndlessWorld := preload("res://game/endless_world.gd")
const Merkez := preload("res://game/merkez37.gd")
const Avenue := preload("res://game/avenue37.gd")
const Mutant37 := preload("res://game/mutant37.gd")
const Glacier := preload("res://game/glacier29.gd")
const Tower := preload("res://game/tower28.gd")
const Court := preload("res://game/court27.gd")
const WorldMaps := preload("res://game/world_maps.gd")
const Frost := preload("res://game/frost_wall.gd")
const Grove := preload("res://game/grove.gd")
const FROST_X := 42.0
const FROST_Z := 2.25
const FROST_ENTRY := 65.0
const FROST_MAX_SIZE := 38.0
const HudFx := preload("res://game/hud_fx.gd")
const Perks := preload("res://game/perks.gd")
const PerkPicker := preload("res://game/perk_picker.gd")
const Synth := preload("res://game/synth.gd")
const FireFx := preload("res://game/fire_fx.gd")
const RPG7 := preload("res://game/rpg7.gd")
const RocketFx := preload("res://game/rocket_fx.gd")
const CarrierGear := preload("res://game/carrier_gear.gd")
const Grenade := preload("res://game/grenade.gd")
const HeavyWeapons := preload("res://game/heavy_weapons.gd")
const GunTake := preload("res://game/gun_take.gd")
const CORPSE_LIMIT := 16
enum HitRegion { LEFT_CALF = -1, TORSO = 0, RIGHT_CALF = 1, HEAD = 2, LEFT_FOREARM = 3, RIGHT_FOREARM = 4, LEFT_UPPER_ARM = 5, RIGHT_UPPER_ARM = 6, LEFT_THIGH = 7, RIGHT_THIGH = 8 }

const HEAD_DAMAGE_SCALE := 2.20
const ARM_DAMAGE_SCALE := 0.74
const ARM_BREAK_DAMAGE := 24
const LEG_DAMAGE_SCALE := 0.48
const LEG_BREAK_DAMAGE := 20
const ARENA := Vector2(52.0, 36.0)
const WALK_SPEED := 2.35
const JOG_SPEED := 5.2
const PLAYER_ACCELERATION := 28.0
const PLAYER_BRAKING := 35.0
const FIGHTER_MODEL_SCALE := 1.43
const FALLBACK_WALK_CYCLE := 0.42
const FALLBACK_CHASE_CYCLE := 0.70
const RELAY_LOCATIONS := [Vector3(-5.0, 0, -2.1), Vector3(0, 0, 1.3), Vector3(5.4, 0, -2.8), Vector3(-0.9, 0, -4.5)]
const EXTRACTION := Vector3(8.4, 0, 4.7)
enum Loadout { HEAVY_SHOTGUN, AR, MICRO_SMG, SMG, SCOPED_AR, MG, ROCKET, TURRET, G18, DESERT_EAGLE, DOUBLE_BARREL, PUMP, M4A1, DUAL_UZI, HEAVY_MG, FLAME, SCOUT, SWAT }
const LOADOUT_NAMES := ["SPAS-12", "AK-47", "MAC-10", "PP-19-01 Vityaz", "Dürbünlü AR", "Hafif makineli", "RPG-7", "Sabit taret", "G18", "Desert Eagle", "Çift namlulu", "Av tüfeği", "M4A1 · T40", "Çift Uzi", "Ağır makineli", "KOR", "Susturuculu AR", "SWAT · Kalkan"]
const CAPACITY := [8, 24, 32, 30, 24, 60, 1, 60, 17, 7, 2, 5, 24, 64, 100, 60, 20, 32]
## Points per hit out of 10 for a full walker. The M4A1 matches the AK-47; each Uzi does half of
## it and the heavy machine gun half again more.
const DAMAGE_POINTS := [10, 5, 2, 4, 6, 6, 10, 10, 5, 5, 10, 10, 5, 2.5, 8.65, 2.2, 8.4, 5.5]
## The AK-47 (AR) fires at the tempo of its recording, one round every 0.0936 s (about 640 a minute).
## The M4A1 and the heavy machine gun keep that tempo. Each Uzi fires at twice it and the two
## take turns, so the pair puts out four rounds for every AK-47 round.
## The heavy MG fires at its recording's pace (a round every 0.108 s); its rounds hit harder to
## keep 1.5x the AK-47's damage per second.
const RATE_FACTOR := [1.0, 1.175, 3.0, 2.0, 2.0, 1.0, 1.0, 2.0, 1.0, 1.0, 1.0, 1.0, 1.175, 4.7, 1.0185, 1.1, .82, 1.12]
## The guns that can sit in the rifle slot: the AK-47 and the three bonus weapons.
const RIFLE_LOADOUTS := [Loadout.AR, Loadout.M4A1, Loadout.DUAL_UZI, Loadout.HEAVY_MG, Loadout.FLAME, Loadout.SCOUT, Loadout.SWAT]
## Where the bore leaves each rifle-slot gun, from the right hand's weapon mount.
const RIFLE_MUZZLES := {Loadout.FLAME:Vector3(0,.075,-.68),Loadout.SCOUT:Vector3(0,.075,-.78),Loadout.SWAT:Vector3(0,.075,-.50),Loadout.AR: Vector3(0, 0.075, -0.68), Loadout.M4A1: Vector3(0, 0.075, -0.60), Loadout.HEAVY_MG: Vector3(0, 0.075, -0.68), Loadout.DUAL_UZI: Vector3(0, 0.06, -0.156)}
## The heavy machine gun slows its carrier, walking and running alike.
const HEAVY_MG_PACE := 0.72
const HEAVY_MG_RELOAD := 1.9
const UZI_RELOAD := 1.2
## T40: the M4A1's under-barrel launcher. T or middle click fires one 40 mm round, which bursts on
## contact like a hand grenade.
const T40_PICKUP := 6
const T40_INTERVAL := 1.0
const T40_SPEED := 30.0
const T40_GRAVITY := 12.0
const T40_RANGE := 26.0
const T40_SCALE := 2.4
const BLAST_RADIUS := 5.0
# RPG-7: the blast covers one circle of 20 honeycomb cells; the fireball is a fuel barrel's.
const ROCKET_RADIUS := 4.2
const ROCKET_LOOK := 3.4
const ROCKET_RANGE := 45.0
# Closer aim points are pushed out to this distance, so a round never lands at the gunner's feet.
const ROCKET_MIN_RANGE := 4.6
const ROCKET_LAUNCH_SPEED := 20.0
const ROCKET_TOP_SPEED := 46.0
const ROCKET_BOOST := 95.0
const ROCKET_INTERVAL := 0.6
const ROCKET_RELOAD := 2.3
## Shared loot schedule, independent of wave population.
const ROCKET_PICKUP := 3
const GRENADE_PICKUP := 3
const DROP_LIFE := 45.0
const PICKUP_REACH := 1.8
## A grenade bursts a notch below a rocket: a smaller cell field and fireball.
const GRENADE_RADIUS := 3.3
const GRENADE_LOOK := 2.7
const GRENADE_RANGE := 15.0
const GRENADE_FUSE := 1.75
const GRENADE_GRAVITY := 24.0
const GRENADE_SCALE := 3.4
const GRENADE_INTERVAL := 0.5
# The launcher in the weapon mount: grip in the right hand, heat guard on the shoulder.
const LAUNCHER_OFFSET := Vector3(0.0, 0.085, 0.09)
const WEAPON_LOADOUTS := [0, 1, 6]
const HIT_RADIUS := 0.47
const WALKER_RADIUS := 0.42
const SHOTGUN_FULL_RANGE := 15.0
const TRIAL_PELLETS := 8
const TRIAL_FLIGHT_SECONDS := 0.065
const TRIAL_SPREAD := 0.039
const PELLET_TRACE_LENGTH := 16.0
const PELLET_GAME_SPEED := 15.0 / 0.04
const RICOCHET_OFFSET := 0.028
const RICOCHET_SPEED := 0.61
const RICOCHET_REACH := 3.6
const RICOCHET_DAMAGE := 0.45
const SHOT_INTERVALS := [0.94, 0.11]
const SHOTGUN_EJECT_TIME := 0.56
const SHOTGUN_CYCLE_TIME := 0.78
const POINT_BLANK := 2.0
const DISTANT := 5.0
const BULLET_HEIGHT := 1.37
const TORSO_HALF_HEIGHT := 0.60
const MOUSE_AIM_GRACE := 1.2
# Contact phases by hand, left then right. The crawler's left hand supports the body.
const UPRIGHT_HAND_CONTACT := [Vector2(0.48, 0.70), Vector2(0.065, 0.21)]
const CRAWL_HAND_CONTACT := [Vector2.ZERO, Vector2(0.43, 0.72)]
const LEGACY_CRAWL_HAND_CONTACT := [Vector2(0.43, 0.72), Vector2(0.43, 0.72)]
const FALLBACK_HAND_CONTACT := [Vector2(0.35, 0.64), Vector2(0.35, 0.64)]
const ACCENT := Color("#efaa68")
const MINT := Color("#82d6ba")
const INK := Color("#172126")
const WHITE := Color("#f2ede1")

class Fighter extends Node3D:
	var sense: RefCounted
	var body: Node3D
	var visual_actor: Node3D
	var mocap: MocapHero
	var zombie_rig: MocapZombie
	var carried_rifle: Node3D
	var left_leg: Node3D
	var right_leg: Node3D
	var left_arm: Node3D
	var right_arm: Node3D
	var hp: int
	var damage_remainder := 0.0
	var officer := false
	var gait := 0.0
	var motion_velocity := Vector3.ZERO
	var stride := 0.0
	var pose_elapsed := 0.0
	var pose_phase := 0
	## The rendered frame this infected was last posed in (Engine.get_process_frames()).
	var posed_frame := -1
	var leap_timer := 0.0
	var leap_prep := 0.0
	var leap_heading := Vector3.ZERO
	var leap_speed := 0.0
	var leap_cooldown := 0.0
	var leaper := false
	var separation_heading := Vector3.ZERO
	var sprinter := false
	var still_time := 0.0
	# Mutated giants are scaled walkers; bulk scales their hit volumes and stride.
	var giant := false
	var bulk := 1.0
	var pace := 1.0
	var attack := 0.0
	## A carried bonus weapon (CarrierGear.Kind) and its model in the infected's hand.
	var bonus := 0
	var bonus_model: Node3D
	var cargo_rank:=1
	var cargo_label:Control
	var elite36:=false
	var guard36:=false
	var hunger := 0.0
	var chasing := false
	var crawling := false
	var missing_leg := 0
	var crawl_applied := false
	var swing_time := -1.0
	var swing_duration := 0.9
	var swing_connected := false
	var swing_hands := PackedVector3Array()
	var attack_cooldown := 0.0
	var stagger := 0.0
	var last_side_blast := -1
	var last_hit_salvo := -1
	var left_arm_damage := 0
	var right_arm_damage := 0
	var left_leg_damage := 0
	var right_leg_damage := 0
	# A shove from a shock wave, spent over a few ticks.
	var knock := Vector3.ZERO


class Projectile:
	var squad_slot := 0
	var fragment := false
	var position: Vector3
	# Dragon's breath: a burning round that sets walkers alight.
	var dragon := false
	var burst_distance := -1.0
	var segment_origin: Vector3
	# For its first moments a round's trace starts at the barrel tip as the gun recoils and moves,
	# like the muzzle flash, so pellets always leave from the middle of the flame.
	var anchor: Node3D
	var anchor_time := 0.0
	var shot_position: Vector3
	var direction: Vector3
	var traveled := 0.0
	var speed: float
	var reach: float
	var salvo: int
	var pellet: int
	var pellet_count: int
	var tracer: ProjectileFX.Tracer
	var ricocheted := false
	var loadout := Loadout.AR
	var spread_applied := false
	var hits := 0
	var trail_clock := 0.0
	# Share of full damage left after piercing bodies, and the bodies already pierced.
	var power := 1.0
	var grade:=1
	var leader_gun:=false
	var pierced: Array = []
	# An RPG round's flight in rocket_fx.
	var flight

var mode := "story"
var nemesis_enabled := false
var evacuation := false
var team_size := 1
var events_enabled := true
var scenery_enabled := true
var senses := preload("res://game/senses19.gd").new()
var encounters19 := preload("res://game/encounters19.gd").new()
var boss19 := preload("res://game/boss19.gd").new()
var damaged_scene := preload("res://game/damage_scene19.gd").new()
var evac := preload("res://game/evac19.gd").new()
var combos := preload("res://game/combos19.gd").new()
var squad := preload("res://game/squad19.gd").new()
var nemesis := preload("res://game/nemesis.gd").new()
var chapter_index := 0

const PowerUps := preload("res://game/power_ups.gd")
const GunVfx := preload("res://game/gun_vfx.gd")
const POISON_TIME := 5.0
const PLAGUE_REACH := 2.6
const PLAGUE_SPREAD := 1.5
const PLAGUE_DAMAGE := 9.0
const PARALYSIS := 3.0
const DRAGON_DAMAGE := 1.5
var power_ups: Node3D
var regen_store := 0.0
## Poisoned walkers: Fighter -> [seconds left, damage carried over, wisp clock].
var poisoned := {}
## Diseased walkers: Fighter -> [damage carried over, wisp clock].
var plagued := {}
var plague_clock := 0.0
## Walkers paralysed by the cold-blooded perk: Fighter -> seconds left.
var paralysed := {}
# Yedek Silah: how long the holstered gun has been loading, and which slot it is.
var holster_reload := 0.0
var holster_slot := -1

var chapter: Dictionary
var final_wave := 0
var wave := 1
var score := 0
var wave_kills := 0
var wave_clock := 0.0
var enemy_cells := {}
var crowd_tactics := false
# Refill the same small arrays instead of allocating up to 72 buckets per tick.
var _separation_buckets: Array[Array] = []
var wave_spawned := 0
var kill_count := 0
var wave_quota := 0
var reinforcements := Survival.Reinforcements.new()
var chapter_wave_size := 0
var wave_delay := 1.4
var spawn_delay := 0.1
var waiting_relay := false
var extracting := false
var ended := false
var fall_time42 := -1.
var fall_axis42 := Vector3.ZERO
var fall_view42 := Vector3.ZERO
var fall_zoom42 := 0.
var breath42 := AudioStreamPlayer.new()
var knee42 := AudioStreamPlayer.new()
var landing42 := AudioStreamPlayer.new()
var immunity := 0.0
var revival_left := 0.0
var fire_delay := 0.0
# Camera zoom as a size multiplier; the mouse wheel and +/- change it in small steps.
var zoom_level := 1.0
const ZOOM_RANGE := Vector2(0.55, 3.2)
const ZOOM_STEP := 1.07
var camera_offset := Vector3(11,16,13)
var recoil := 0.0
var reload_delay := 0.0
var moving_grip := Node3D.new()
var pump_voice := AudioStreamPlayer.new()
var shotgun_cycle := -1.0
var shotgun_exit := Transform3D.IDENTITY
var shotgun_carrier_velocity := Vector3.ZERO
var selected_weapon := 0
var loadout := Loadout.HEAVY_SHOTGUN
var ammo := CAPACITY.duplicate()
var trial_meshes: Dictionary = {}
var display_mesh: MeshInstance3D
const LIVE_LIMIT := 72
const ANIMAL_LIMIT := 16
var has_rifle := true
var aim := Vector3(0, 0, -1)
var player_velocity := Vector3.ZERO
var player_jogging := false
var using_pad := false
var aiming_at_empty_space := false
var aiming_at_cursor := false
var cursor_target := Vector3.ZERO
## The rendered frame cursor_target was last found in.
var aim_frame := -1
var aim_pixel := Vector2.INF
## Physics ticks per rendered frame, counted in _move_enemies (see there).
var crowd_tick_frame := -1
var crowd_ticks := 0
var crowd_ticks_last := 0
var weapon_target := Vector3.ZERO
var last_mouse_aim := -MOUSE_AIM_GRACE
var salvo := 0
var pattern_rotation := 0.0
var wagon: Node3D
var feedback := ""
var feedback_time := 0.0
var age := 0.0
var random := RandomNumberGenerator.new()
var materials: Dictionary = {}
var box_geometry := BoxMesh.new()
var sphere_geometry := SphereMesh.new()
var limb_geometry := CapsuleMesh.new()
var enemies: Array[Fighter] = []
var projectiles: Array[Projectile] = []
var fragments38 := preload("res://game/fragment38.gd").new()
var combat_glow := preload("res://game/combat_glow.gd").new()
var fire_fx := FireFx.new()
var rocket_fx := RocketFx.new()
# The RPG-7 on the hero; shown while it is the selected weapon.
var launcher: Node3D
var has_launcher := false
## The gun in the rifle slot (slot 1): the AK-47 until a bonus weapon replaces it.
var rifle_loadout := Loadout.AR
var rifle_models := {}
var left_uzi: Node3D
var uzi_left := false
var t40_rounds := 0
var t40_delay := 0.0
var t40_flying: Array[Dictionary] = []
var m4_audio := preload("res://game/m4_audio.gd").new()
var t40_voice: AudioStreamPlayer
## Rockets beyond the one in the tube, and grenades in hand.
var rocket_stock := 0
var grenades := 0
var grenade_delay := 0.0
var grenade_aiming := false
var grenade_hud: Label
var throw_voice: AudioStreamPlayer
var bounce_voice: AudioStreamPlayer
## Dropped bonus weapons {node, kind, ring, age} and grenades in flight
## {node, velocity, fuse, axis}.
var bonus_drops: Array[Dictionary] = []
var thrown: Array[Dictionary] = []
var carriers_spawned := 0
## One irreversible burn per living zombie, starting at its first contact.
class Burn38:
	var left := 2.0
var burning := {}
var fire_sting := 0.0
var gun_vfx := preload("res://game/gun_vfx.gd").new()
var music := preload("res://game/combat_music.gd").new()
var casings := preload("res://game/casings.gd").new()
var casing_audio := preload("res://game/casing_audio.gd").new()
var projectile_fx: ProjectileFX
var projectile_surfaces: ProjectileSurfaces
var effects: Array[Dictionary] = []
var remains := preload("res://game/static_remains.gd").new()
var corpse_meshes := {}
var corpse_bakes := {}
var creatures := InfectedCreatures.new()
var props := PhysicsProps.new()
var tracks26 := preload("res://game/terrain26_tracks.gd").new()
var camera_shake := 0.0
# Survival map; endless maps stream their world around the player.
var map_id := WorldMaps.DEFAULT
var map_info: Dictionary = {}
var frost := false
var grove := false
var city := false
var city_entry := 0
var glacier := false
var ice_material: ShaderMaterial
var ice_tracks := preload("res://game/ice_tracks31.gd").new()
var glacier_entry := 0
var glacier_pack := 0
var tower := false
var tower_camera := Vector3.INF
var court: Court
var grove_opening := 1.0
var frost_aspect := -1
var world: EndlessWorld
var flashlight: SpotLight3D
var leash_clock := 0.0
var prune_anchor := Vector3.ZERO
var hud_fx: HudFx
var health_fill: StyleBoxFlat
var shots_fired := 0
# Accuracy counts trigger pulls that hit something: a shotgun salvo or a round that
# pierces three bodies is one hit, matching shots_fired.
var hits_landed := 0
var counted_salvo := -1
var headshots := 0
var cleared_note := ""
var perks: Perks
var perk_picker: PerkPicker
var choosing := false
var echo_trail := preload("res://game/echo_trail.gd").new()
var fire_lock := false
const Knife41 := preload("res://game/knife41.gd")
var knife41 := Knife41.new()
var knife_time41 := -1.0
var knife_direction41 := Vector3.FORWARD
var sweep_voice41 := AudioStreamPlayer.new()
var strike_voice41 := AudioStreamPlayer.new()
var adrenaline := 0.0
var second_wind_used := false
var bursting := false
var level_voice: AudioStreamPlayer
var blast_voices: Array[AudioStreamPlayer] = []
var blast_count := 0
var packs_spawned := 0
var pack_kinds: Array[StringName] = []
var camera_rest := Vector3.INF
var camera_placed := Vector3.INF
# Ground cells (1/8 m) under settled bodies, for footstep sounds.
var body_cells := {}
var pending_bodies: Array = []
var corpses: Array[Node3D] = []
var retiring39: Array[Node3D] = []
var second_pulse := preload("res://game/second_pulse.gd").new()
var cinema := preload("res://game/cinema.gd").new()
var field_events := preload("res://game/field_events.gd").new()
var weather_enabled := true
var detached_limbs: Array[Node3D] = []
var relays: Array[Node3D] = []
var relay_lights: Array[MeshInstance3D] = []
var relay_tags: Array[Label3D] = []
var player: Fighter
var camera: Camera3D
var weapon: Node3D
var muzzle_marker: Node3D
var rifle_drop: Node3D
var landing_fx := preload("res://game/landing_dust.gd").new()
var infected_audio := preload("res://game/infected_audio.gd").new()
var footsteps := preload("res://game/footsteps.gd").new()
var rifle_drop_model: Node3D
var extraction_marker: Node3D
var shot_voices: Array[AudioStreamPlayer] = []
## AK-47: the player's own recordings, played as they are. A single pull plays the single shot;
## held fire runs the full-auto take, looping its steady middle between shots, and letting go
## jumps at the next gap between shots to the take's own last round and echo.
const AK_SINGLE := "res://game/sfx/ak47_single.mp3"
const AK_AUTO := "res://game/sfx/ak47_auto.mp3"
## Gaps between rounds in ak47_auto.mp3 (seconds), measured from the recording.
const AK_GAPS := [0.14, 0.23, 0.325, 0.42, 0.515, 0.61, 0.70, 0.795]
const AK_ENTRY := 0.14
const AK_LOOP_START := 0.23
const AK_LOOP_END := 0.795
const AK_TAIL := 0.89
## No round for this long ends the burst.
const AK_BURST_GAP := 0.16
var ak_auto_voice: AudioStreamPlayer
## Heavy MG and Micro Uzi: the player's recordings cut into takes (game/sfx/*_auto.ogg loops from
## the offset to its end; *_last.ogg is the take's last round and echo). See gun_take.gd.
const HMG_LOOP_OFFSET := 0.876
const UZI_LOOP_OFFSET := 0.0539
## The left Uzi's take starts further into the loop, so the pair never rattles in unison.
const LEFT_UZI_START := 1.7
var hmg_take: GunTake
var uzi_takes: Array[GunTake] = []
var ak_burst := 0
var ak_quiet := 0.0
var ak_end_at := -1.0
var impact_voice: AudioStreamPlayer2D
var splash_voice: AudioStreamPlayer2D
var reload_sound: AudioStreamPlayer
var relay_sound: AudioStreamPlayer
var stage_hud: Label
var wave_hud: Label
var weapon_hud: Label
# The goal line shows for a few seconds after it changes; the key help only at the start.
var help_until := 7.0
var help_pad := false
var counter_hud: Label
var goal_hud: Label
var help_hud: Label
var ammo_hud: Label
var health_hud: Label
var health_bar: ProgressBar
var hit_vignette: ColorRect
var hunt_arrow: Polygon2D
var hud_clock := 0.0
var crosshair: Label


func _ready() -> void:
	Mix32.install()
	random.randomize()
	sphere_geometry.radial_segments = 12
	sphere_geometry.rings = 6
	limb_geometry.radial_segments = 10
	limb_geometry.rings = 5
	var chapters: Array = Story.chapters()
	chapter = chapters[clampi(chapter_index, 0, chapters.size() - 1)]
	chapter_wave_size = _story_wave_size(chapters)
	var tint: Color = chapter.color if mode == "story" else Color("#537e7d")
	has_rifle = mode=="survival"
	_create_camera()
	var layout := int(chapter.layout) if mode == "story" else 0
	# Story uses chapter geometry and its original color grade, never a survival fallback.
	if mode == "survival":
		map_info = WorldMaps.find(map_id)
	else:
		map_info = {"id": "classic", "name": chapter.title, "accent": Color("#e3aa62")}
	map_id = map_info.id
	frost = map_info.id == "frost"
	grove = map_info.id == "grove"
	tower = map_id == "tower"
	glacier = map_id == "glacier"
	city = map_id == "city"
	projectile_surfaces = ProjectileSurfaces.new(layout,camera,Vector2.ZERO)
	if frost or grove:
		# Preserve the horizontal field of view on ultrawide displays.
		if get_window().size.aspect() > 16.0/9.0:
			frost_aspect = get_window().content_scale_aspect
			get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
		camera_offset = Grove.OFFSET if grove else Frost.OFFSET
		var focus := Grove.FOCUS if grove else Frost.FOCUS
		camera.position = focus + camera_offset
		camera.size = Grove.SIZE if grove else minf(Frost.SIZE, FROST_MAX_SIZE)
		camera.look_at(focus)
		if grove:
			Grove.build(self, cinema.quality)
		else:
			Frost.build(self)
	elif city:
		Merkez.build(self,cinema.quality)
		camera_offset=Merkez.OFFSET
		camera.size=Merkez.SIZE
		camera.global_position=camera_offset
		camera.look_at(Vector3.ZERO)
	elif glacier:
		ice_material = Glacier.build(self,cinema.quality)
		camera_offset = Glacier.OFFSET
		camera.size = Glacier.SIZE
		tower_camera = Vector3.ZERO
		Glacier.place(camera, tower_camera, 0., 0.)
	elif tower:
		Tower.build(self,cinema.quality)
		camera_offset = Tower.OFFSET
		tower_camera = Tower.START
		camera.size = Tower.SIZE
		Tower.place(camera, tower_camera, 0., 0.)
	elif map_id in ["citadel", "oasis"]:
		court = Court.new()
		court.build(self)
		camera_offset = Court.OFFSET
	else:
		projectile_surfaces.shore_z = -Scenery.shore_distance(layout, ARENA.y) if layout / 5 in [0,3] else -INF
		Scenery.build(self, layout, tint, ARENA)
		if layout==0: wagon = find_child("Abandoned station wagon",true,false)
	projectile_fx = ProjectileFX.new()
	projectile_fx.camera = camera
	if frost:
		projectile_fx.floor_clearance = Frost.floor_clearance
		casings.rampart(Frost.WALK_EDGE, Frost.HALF_SPAN, Frost.parapet_tops, Frost.snow_plane)
	elif tower:
		projectile_fx.floor_clearance = Tower.floor_clearance
		casings.ring(Tower.PAVING_MIN, Tower.PAVING_MAX)
	casings.floor_clearance = projectile_fx.floor_clearance
	add_child(projectile_fx)
	fragments38.setup(projectile_fx)
	combat_glow.camera = camera
	add_child(combat_glow)
	add_child(fire_fx)
	fire_fx.setup(camera, random)
	add_child(rocket_fx)
	rocket_fx.setup(fire_fx, random, ProjectileFX.FLOOR_Y)
	add_child(gun_vfx)
	add_child(casings)
	add_child(remains)
	add_child(casing_audio)
	add_child(music)
	casings.casing_contact.connect(_on_casing_contact)
	# Both arena layouts use a single dry floor. Keep the callback on mixed maps.
	if not (frost or grove or tower or glacier or city or court != null):
		projectile_fx.surface_at = projectile_surfaces.floor_at
	add_child(infected_audio)
	add_child(landing_fx)
	add_child(footsteps)
	add_child(creatures)
	creatures.bite_player = _creature_bite
	creatures.creature_killed = _creature_killed
	creatures.body_settled = _body_settled
	creatures.ground_splash = projectile_fx.ground_splash
	creatures.arena_step = _creature_step
	if city:
		creatures.arena_route=Avenue.waypoint
		creatures.arena_clear=Avenue.clear
		creatures.arena_inside=Avenue.inside
	elif glacier:
		creatures.arena_route = Glacier.waypoint
		creatures.arena_clear = Glacier.clear
		creatures.arena_inside = Glacier.inside
	elif tower:
		creatures.arena_route = Tower.waypoint
		creatures.arena_clear = Tower.clear
	add_child(props)
	props.exploded = _barrel_blast
	props.fuse_lit = fire_fx.fuse
	# Effects move between physics ticks, reuse pooled nodes or never move at all.
	# Physics interpolation would smear their jumps, so they show their latest place.
	for layer in [projectile_fx, combat_glow, gun_vfx, casings, remains, landing_fx]:
		layer.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_warm_infected()
	player = _create_fighter(false, true)
	add_child(knife41)
	knife41.setup(player)
	player.position = Vector3.ZERO if frost or glacier or city else Vector3(-1.2,0,4.2)
	if grove:
		player.position = Grove.START
	elif court != null:
		player.position = court.center
	elif tower:
		player.position = Tower.START
	if frost or tower or glacier or city or map_id == "citadel":
		player.rotation.y = -PI*.5
	damaged_scene.setup(self, scenery_enabled and mode == "survival")
	_set_weapon(0)
	_aim_weapon()
	if mode == "story":
		_create_objectives()
	if mode == "survival":
		perks = Perks.new()
		if nemesis_enabled:
			nemesis.prepare()
	_create_hud()
	power_ups = PowerUps.new()
	power_ups.name = "Power-ups"
	add_child(power_ups)
	power_ups.setup(self, random, hit_vignette.get_parent())
	_create_audio()
	_setup36()
	CarrierGear.prewarm()
	cinema.setup(self)
	field_events.setup(self, weather_enabled and cinema.quality > 0)
	combos.setup(self)
	squad.setup(self, team_size if mode == "survival" else 1)
	encounters19.setup(self, events_enabled and mode == "survival" and not evacuation)
	boss19.enabled = boss19.enabled and not evacuation
	boss19.setup(self)
	if evacuation:
		evac.setup(self)
	else:
		_prepare_wave()
	_update_hud()
	var prior_message := feedback
	var prior_time := feedback_time
	_warm_effects()
	feedback = prior_message
	feedback_time = prior_time


# Load every infected outfit and its split data while the run is being built.
# The first infected of each kind otherwise stalls the frame in which it appears.
func _warm_infected() -> void:
	var holder := Node3D.new()
	add_child(holder)
	for style in 3:
		var rig := MocapZombie.attach(holder, false, style)
		if rig != null and rig.outfit != null:
			WaistSplit.prepare(rig.outfit.mesh)
			WaistSplit.prepare(MocapZombie.Wardrobe.crowd_mesh(style))
			WaistSplit.prepare(MocapZombie.Wardrobe.crowd_mesh(style,true))
			CarrierGear.fit(rig)
			rig.make_leaper()
	holder.free()
	pack_kinds.clear()
	for kind in InfectedCreatures.KINDS:
		if InfectedCreatures.prepare(kind).has("scene"):
			pack_kinds.append(kind)


# Draw every combat effect once, far outside the arena and under a black cover, before
# play starts. The first shot, kill and split otherwise wait for shader compilation.
# Everything the warm-up changes is restored, so the run starts in the same state.
func _warm_effects() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var cover := CanvasLayer.new()
	cover.layer = 128
	var shade := ColorRect.new()
	shade.color = Color.BLACK
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.add_child(shade)
	add_child(cover)
	var muted := AudioServer.is_bus_mute(0)
	AudioServer.set_bus_mute(0, true)
	var home_player := player.position
	var home_camera := camera.position
	var kept_ammo: Array = ammo.duplicate()
	var kept_salvo := salvo
	var kept_shots := shots_fired
	var kept_hits := hits_landed
	var kept_weapon := selected_weapon
	var kept_wounds := projectile_fx.wounds.size()
	var kept_spray := projectile_fx.spray_slot
	var kept_dust := landing_fx.cursor
	var kept_heat: float = combat_glow.get("_pressure")
	var spot := Vector3(400.0, 0.0, 0.0)
	player.position = spot
	camera.position = spot + camera_offset
	var temporary: Array[Node] = []
	temporary.append_array(fire_fx.warm(spot))
	# The level-up glow and shock ring use their own additive material; compile it here.
	_ring(spot, Color("#f2b04e"), 2.0, 0.3)
	_light_pillar(spot)
	for index in [0, 1, 2]:
		_set_weapon(index)
		_aim_weapon()
		fire_delay = 0.0
		_fire()
	rocket_fx.honeycomb(spot, ROCKET_RADIUS)
	rocket_fx.honeycomb(spot, GRENADE_RADIUS)
	rocket_fx.show_preview(spot, ROCKET_RADIUS, true)
	var kept_rockets := rocket_stock
	var kept_grenades := grenades
	for kind in [CarrierGear.Kind.ROCKET, CarrierGear.Kind.GRENADE]:
		_spawn_bonus(kind, spot + Vector3(3.0, 0.0, 2.0 * kind), null)
		temporary.append(bonus_drops.pop_back().node)
	grenades = 1
	_throw_grenade(spot + Vector3(0.0, 0.0, -3.0))
	temporary.append(thrown.pop_back().node)
	rocket_stock = kept_rockets
	grenades = kept_grenades
	grenade_delay = 0.0
	if power_ups != null:
		temporary.append_array(power_ups.warm_nodes(spot))
	rocket_fx._process(1.0 / 60.0)
	casings.eject(_ejection_port(false), false, Vector3.ZERO)
	_process_projectiles(1.0 / 60.0)
	for kind in 3:
		var victim := _create_fighter(false,false,kind)
		victim.position = spot + Vector3(-2.0 + 2.0 * kind, 0.0, -2.5)
		if victim.zombie_rig == null:
			victim.free()
			continue
		victim.zombie_rig.locomote(&"walk", 0.4, 0.2)
		if kind < 2:
			victim.bonus_model = CarrierGear.equip(victim.zombie_rig, kind + 1)
		var torso := victim.zombie_rig.torso_segment()
		var point := torso[0].lerp(torso[1], 0.26)
		victim.zombie_rig.mark_entry(point, Vector3.RIGHT, HitRegion.TORSO)
		if kind == 2:
			temporary.append(WaistSplit.spawn(self, victim, point, Vector3.RIGHT))
		else:
			var head := _head_target(victim).origin if kind == 1 else Vector3.INF
			temporary.append(DeathVisual.spawn(self, victim, camera, false, Vector3.RIGHT, point, -1, random, 0, victim.zombie_rig, head))
	for kind in InfectedCreatures.KINDS:
		var animal := creatures.spawn(kind, spot + Vector3(2.0, 0.0, 1.5), Vector3.FORWARD)
		if animal != null:
			creatures.living.erase(animal)
			temporary.append(animal)
	projectile_fx._show_impact(spot + Vector3.UP, Vector3.RIGHT, 1.0)
	combat_glow.impact(spot, Vector3.UP, &"stone")
	landing_fx.impact(spot)
	# Blood batches draw nothing until their first drop; show one instance of each.
	for batch in projectile_fx.find_children("*", "MultiMeshInstance3D", false, false):
		var source := (batch as MultiMeshInstance3D).multimesh
		var twin := MultiMesh.new()
		twin.transform_format = source.transform_format
		twin.use_colors = source.use_colors
		twin.use_custom_data = source.use_custom_data
		twin.mesh = source.mesh
		twin.instance_count = 1
		twin.set_instance_transform(0, Transform3D(Basis.IDENTITY, spot + Vector3(0.0, 0.02, 1.0)))
		if twin.use_colors:
			twin.set_instance_color(0, Color.WHITE)
		var copy := MultiMeshInstance3D.new()
		copy.multimesh = twin
		copy.material_override = (batch as MultiMeshInstance3D).material_override
		copy.cast_shadow = (batch as MultiMeshInstance3D).cast_shadow
		add_child(copy)
		temporary.append(copy)
	if echo_trail.enabled and mode == "survival":
		echo_trail.warm(self, spot)
	for frame in 3:
		if frame==1: gun_vfx._process(.17)
		RenderingServer.force_draw(true, 1.0 / 60.0)
	echo_trail.reset()
	for node in temporary:
		if is_instance_valid(node):
			node.free()
	for projectile in projectiles:
		_finish_tracer(projectile)
	projectiles.clear()
	rocket_fx.clear()
	# Preloading must not trail a plume or flash into the first playable frame.
	gun_vfx._process(3.0)
	for flash in gun_vfx.spas_flash.shots:
		flash.sprite.queue_free()
	gun_vfx.spas_flash.shots.clear()
	rocket_fx.show_preview(spot, ROCKET_RADIUS, false)
	projectile_fx.wounds.resize(kept_wounds)
	projectile_fx.spray_slot = kept_spray
	landing_fx.cursor = kept_dust
	combat_glow.set("_pressure", kept_heat)
	for voice in shot_voices:
		voice.stop()
	_silence_bursts()
	ammo = kept_ammo
	salvo = kept_salvo
	shots_fired = kept_shots
	hits_landed = kept_hits
	counted_salvo = -1
	recoil = 0.0
	fire_delay = 0.0
	shotgun_cycle = -1.0
	_set_weapon(kept_weapon)
	player.position = home_player
	camera.position = home_camera
	_aim_weapon()
	player.reset_physics_interpolation()
	# A test throw or impact may still be queued on the audio thread.
	for cue in [throw_voice,bounce_voice,impact_voice,splash_voice,pump_voice,t40_voice]:
		if is_instance_valid(cue): cue.stop()
	for blast in blast_voices: blast.stop()
	AudioServer.set_bus_mute(0, muted)
	cover.queue_free()


func _max_zoom() -> float:
	if city: return 1.43
	if glacier: return 1.47
	if tower: return Tower.MAX_ZOOM
	if court != null: return Court.MAX_ZOOM
	if grove:
		return Grove.MAX_ZOOM
	return minf(ZOOM_RANGE.y, FROST_MAX_SIZE / Frost.SIZE) if frost else ZOOM_RANGE.y


func _zoom_by(notches: float) -> void:
	zoom_level = clampf(zoom_level * pow(ZOOM_STEP, notches), ZOOM_RANGE.x, _max_zoom())


func _exit_tree() -> void:
	if frost_aspect >= 0:
		get_window().content_scale_aspect = frost_aspect as Window.ContentScaleAspect
		frost_aspect = -1
	squad.close()
	encounters19.clear()
	cinema.release()
	Engine.time_scale = 1.0
	for job: Dictionary in corpse_bakes.values():
		WorkerThreadPool.wait_for_task_completion(job.task)
	corpse_bakes.clear()
	InfectedCreatures.release()
	CarrierGear.release()
	for voice in shot_voices:
		voice.stop()
	_silence_bursts()
	for voice in [reload_sound, relay_sound, impact_voice, splash_voice]:
		if is_instance_valid(voice):
			voice.stop()


func _input(event: InputEvent) -> void:
	if ended: return
	if squad.active and (event is InputEventJoypadMotion or event is InputEventJoypadButton):
		return
	if squad.leader_down:
		return
	if senses.enabled and flashlight != null and event.is_pressed() and not event.is_echo():
		if (event is InputEventKey and event.keycode == KEY_V) or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_LEFT_STICK):
			flashlight.visible = not flashlight.visible
			_show_feedback("Fener açık" if flashlight.visible else "Fener kapalı")
			get_viewport().set_input_as_handled()
			return
	cinema.skip(event)
	if event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_H or event.physical_keycode == KEY_H):
		if echo_trail.activate(self):
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		# Precise wheels and touchpads report fractional notches in factor.
		var notches: float = event.factor if event.factor > 0.0 else 1.0
		_zoom_by(notches if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -notches)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMagnifyGesture:
		zoom_level = clampf(zoom_level / maxf(0.01, event.factor), ZOOM_RANGE.x, _max_zoom())
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and event.keycode in [KEY_EQUAL, KEY_PLUS, KEY_KP_ADD, KEY_MINUS, KEY_KP_SUBTRACT]:
		_zoom_by(-1.0 if event.keycode in [KEY_EQUAL, KEY_PLUS, KEY_KP_ADD] else 1.0)
		get_viewport().set_input_as_handled()
		return
	if not ended and perks != null and InputMap.has_action("perk_menu") and event.is_action_pressed("perk_menu"):
		_open_perks()
		get_viewport().set_input_as_handled()
		return
	if not ended and event.is_action_pressed("switch_weapon"):
		var next := _next_weapon()
		if next != selected_weapon:
			_set_weapon(next)
		get_viewport().set_input_as_handled()
	elif not ended and event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_1, KEY_2, KEY_3]:
		var slot := [KEY_1, KEY_2, KEY_3].find(event.keycode)
		if slot != selected_weapon and _weapon_available(slot):
			_set_weapon(slot)
		get_viewport().set_input_as_handled()
	if event is InputEventJoypadMotion and absf(event.axis_value) > 0.32:
		using_pad = true
	elif event is InputEventJoypadButton and event.pressed:
		using_pad = true
	elif event is InputEventMouseMotion and event.relative.length_squared() > 0.25:
		using_pad = false
		last_mouse_aim = age
	elif event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT] and event.pressed:
		using_pad = false
		last_mouse_aim = age
	elif event is InputEventKey and event.pressed:
		using_pad = false

func _advance_terrain26(delta: float) -> void:
	if court != null:
		court.advance(player.position,delta)
	elif glacier:
		ice_tracks.advance(player,enemies,creatures.living,delta,ice_material)
	elif frost or grove:
		tracks26.advance(player.position, delta, Frost.surface if frost else null, null if frost else Grove.Meadow.blade_material, enemies)


func _physics_process(delta: float) -> void:
	if ended:
		if fall_time42 >= 0.: _advance_fall42(delta)
		return
	age += delta
	immunity = maxf(0.0, immunity - delta)
	revival_left = maxf(0.0, revival_left - delta)
	adrenaline = maxf(0.0, adrenaline - delta)
	if hud_fx != null:
		hud_fx.adrenaline = clampf(adrenaline / 1.2, 0.0, 1.0)
	recoil = move_toward(recoil, 0.0, delta * 5.8)
	feedback_time = maxf(0.0, feedback_time - delta)
	field_events.advance(self, delta)
	encounters19.advance(self, delta)
	if ended: return
	if not squad.leader_down:
		_move_player(delta)
	else:
		_stop_knife41()
		player_velocity = Vector3.ZERO
	squad.advance(self, delta)
	if ended: return
	damaged_scene.advance(self, delta)
	if echo_trail.enabled:
		echo_trail.advance(self, delta)
	if world != null:
		world.follow(player.position, _view_reach())
		_tend_endless(delta)
	if grove:
		Grove.Meadow.follow_walker(player.position)
	_advance_terrain26(delta)
	projectile_fx.follow_view(player.position)
	combat_glow.advance(delta)
	_process_effects(delta)
	_process_projectiles(delta)
	if not fragments38.bursts.is_empty():
		fragments38.advance(self, delta)
	_process_thrown(delta)
	_process_t40(delta)
	_advance36(delta)
	_tend_bonus_drops(delta)
	power_ups.advance(delta)
	combos.advance(self, delta)
	_tend_perk_effects(delta)
	if ended:
		return
	if not squad.leader_down:
		if Input.is_action_just_pressed("interact"):
			var used:bool=evac.interact(self) if evacuation else encounters19.interact(self)
			if not used:
				if _story_goal36():
					_interact()
				else:
					_interact36()
			if ended: return
		_process_weapon(delta)
	else:
		_jet36(delta,false)
	if senses.enabled:
		senses.advance(self)
	_tend_ak_sound(delta)
	if hmg_take != null:
		hmg_take.tend(delta)
		for take in uzi_takes:
			take.tend(delta)
	if ended:
		return
	_process_wave(delta)
	if ended: return
	# Bullet time slows the infected; the mass freeze stops them where they stand.
	var enemy_time: float = power_ups.enemy_time()
	MocapZombie.time_scale = enemy_time
	if enemy_time > 0.0:
		boss19.advance(self, delta * enemy_time)
		if ended: return
		_move_enemies(delta * enemy_time)
		if ended:
			return
		creatures.advance(delta * enemy_time, player.global_position)
		if ended: return
	_process_burning(delta)
	_bump_props()
	music.advance(delta, wave, player.position, enemies)
	if second_pulse.active:
		second_pulse.hush(music.voices)
	projectile_fx.advance(delta)
	_update_hud()


func _process(delta: float) -> void:
	# Gameplay has already resolved. Spread final-pose seeks, stain creation,
	# uploads and scene destruction over renders instead of one physics tick.
	if not retiring39.is_empty():
		var until := Time.get_ticks_usec() + 1400
		for i in mini(4,retiring39.size()):
			var previous: Node3D = retiring39.pop_front()
			if is_instance_valid(previous) and not previous.is_queued_for_deletion():
				if previous is DeathVisual and previous.burned_out and not previous.landed:
					# A large simultaneous burn must not skip its fall on the 17th body.
					retiring39.append(previous)
				else:
					previous.call("retire")
			if Time.get_ticks_usec() >= until: break
	if not pending_bodies.is_empty():
		_finish_corpse_bakes()
	if is_physics_processing() and not ended:
		cinema.advance(self, delta)
		_follow_camera(delta)
		if flashlight != null:
			_aim_flashlight()


# Follow where the player is drawn, so motion stays smooth at any frame rate.
func _follow_camera(delta: float) -> void:
	var blend := 1.0-exp(-delta*10.0)
	if cinema.time > 0.0:
		blend = 1.0 - exp(-delta * 30.0)
	var normal := minf(Frost.SIZE * zoom_level, FROST_MAX_SIZE) if frost else (Grove.SIZE if grove else 21.0) * zoom_level
	if city: normal = Merkez.SIZE * zoom_level
	elif glacier: normal = Glacier.SIZE * zoom_level
	elif tower: normal = Tower.SIZE * zoom_level
	elif court != null: normal = court.view_height(zoom_level)
	var close_size := minf(normal, maxf(9.5, normal * 0.52))
	camera.size = lerpf(camera.size, lerpf(normal, close_size, cinema.weight), blend)
	var anchor := player.get_global_transform_interpolated().origin
	anchor = anchor.lerp(cinema.focus, cinema.weight * 0.66)
	if tower or glacier:
		if tower_camera.distance_squared_to(anchor)>36.: tower_camera=anchor
		tower_camera = tower_camera.lerp(anchor, 1.0-exp(-delta*13.0))
		camera_shake = move_toward(camera_shake,0.,delta*1.6)
		if glacier:
			Glacier.place(camera,tower_camera,camera_shake,cinema.weight)
		else:
			Tower.place(camera,tower_camera,camera_shake,cinema.weight)
			camera_offset = camera.global_basis.z * Tower.OFFSET.length()
		camera_placed = camera.global_position
		return
	if frost:
		anchor += Frost.FOCUS * (1.0 - cinema.weight) * minf(1.0, zoom_level)
	elif grove:
		# Start with a view of the guardian. Relax the bias when moving into the field.
		var weight := (1.0 - cinema.weight) * minf(zoom_level, 1.0)
		if wave_clock > 0.0 or wave_spawned > 0:
			grove_opening = move_toward(grove_opening, 0.0, delta * 0.45)
		anchor += Grove.framing(anchor, smoothstep(0.0, 1.0, grove_opening)) * weight
	# Follow from where the camera was left if something else placed it since the last frame.
	if not camera_rest.is_finite() or not camera.global_position.is_equal_approx(camera_placed):
		camera_rest = camera.global_position
	var offset := camera_offset if city or frost or grove or court != null else camera_offset * (camera.size / 21.0)
	if court != null:
		anchor = court.frame(anchor, camera.size)
	camera_rest = camera_rest.lerp(anchor + offset, blend)
	if court != null:
		camera_rest = court.frame(camera_rest - offset, camera.size) + offset
	# Explosions shake the view: a decaying, smoothly wandering offset across the screen plane.
	camera_shake = move_toward(camera_shake, 0.0, delta * 1.6)
	var jolt := Vector3.ZERO
	if camera_shake > 0.0:
		var clock := Time.get_ticks_msec() * 0.001
		jolt = (camera.global_basis.x * sin(clock * 47.0) + camera.global_basis.y * sin(clock * 39.0 + 1.3)) * camera_shake * camera_shake * 0.35 * (camera.size / 21.0)
	if court != null:
		# Keep impact shake inside the projected facade, even at maximum zoom.
		var extent := Vector2(camera.size * get_viewport().get_visible_rect().size.aspect(),camera.size)
		var room := (Vector2(Court.WIDTH,Court.HEIGHT)-extent)*.5 - Vector2(.012,.012)
		var diff := camera_rest - offset
		var x := diff.x
		var y := diff.dot(camera.global_basis.y)
		jolt = camera.global_basis.x * (clampf(x+jolt.x,-room.x,room.x)-x) + camera.global_basis.y * (clampf(y+jolt.dot(camera.global_basis.y),-room.y,room.y)-y)
	camera.global_position = camera_rest + jolt
	camera_placed = camera.global_position


func _create_camera() -> void:
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 21.0
	camera.position = Vector3(11, 16, 13)
	camera.far = 320.0
	# The camera follows the drawn player every rendered frame (see _process), so it
	# is not interpolated itself and its screen rays always match the current view.
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(camera)
	camera.look_at(Vector3(0, 0.15, 0))
	camera.make_current()


func _screen_direction(direction: Vector2) -> Vector3:
	var right := camera.global_basis.x
	var down := Vector3(camera.global_basis.z.x, 0, camera.global_basis.z.z).normalized()
	return right * direction.x + down * direction.y


func _move_player(delta: float) -> void:
	# Input.get_vector filters stick drift before we choose the run direction.
	var movement := Input.get_vector("move_left", "move_right", "move_up", "move_down").normalized()
	var aim_stick := Input.get_vector("aim_left", "aim_right", "aim_up", "aim_down", 0.23)
	var max_speed := JOG_SPEED
	if loadout == Loadout.TURRET:
		movement = Vector2.ZERO
		player_velocity = Vector3.ZERO
	if Input.is_action_pressed("crouch"):
		max_speed = WALK_SPEED * 0.55
	max_speed *= _speed_scale() * _carry_pace()
	var target_velocity := _screen_direction(movement) * max_speed
	if tower:
		# Resolve left and right on the local tangent, including camera lag.
		var radial := player.position.slide(Vector3.UP).normalized()
		target_velocity = (Vector3.UP.cross(radial)*movement.x + radial*movement.y)*max_speed
	var rate := PLAYER_ACCELERATION
	if target_velocity.length_squared() < player_velocity.length_squared() or target_velocity.dot(player_velocity) < 0.0:
		rate = PLAYER_BRAKING
	player_velocity = player_velocity.move_toward(target_velocity, rate * delta)
	var previous_position := player.position
	_move_in_arena(player, player_velocity * delta, 0.5)
	var step := player.position - previous_position
	player_velocity = step / delta
	var speed := player_velocity.length()
	player_jogging = step.length_squared() > 0.00000001 and not Input.is_action_pressed("crouch")
	aiming_at_cursor = false
	# While the trigger is held with the mouse, stick drift must not take over.
	var mouse_fire := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	if mouse_fire:
		using_pad = false
	if not mouse_fire and aim_stick.length_squared() > 0.01:
		var pitch := maxf(0.1, absf(camera.global_basis.z.y))
		aim = _screen_direction(Vector2(aim_stick.x, aim_stick.y / pitch)).normalized()
	elif not using_pad:
		aiming_at_cursor = true
		# Input can be flushed between two physics steps of the same drawn frame.
		# Never reuse a previous pixel on a quick turn or a new trigger press.
		var drawn := Engine.get_process_frames()
		var pixel:=get_viewport().get_mouse_position()
		if aim_frame != drawn or pixel!=aim_pixel or Input.is_action_just_pressed("fire"):
			aim_frame = drawn
			aim_pixel = pixel
			var target_height := player.global_position.y + BULLET_HEIGHT
			cursor_target = _cursor_aim_point(pixel, target_height, true)
		var offset := cursor_target - player.global_position
		offset.y = 0.0
		if offset.length_squared() > 0.09:
			aim = offset.normalized()
	elif step.length_squared() > 0.00001:
		aim = step.normalized()
	var desired := atan2(-aim.x,-aim.z)
	var turn := angle_difference(player.rotation.y,desired)
	var turning := absf(turn)>deg_to_rad(13.0) or (player.mocap!=null and player.mocap.turn_step and absf(turn)>0.025)
	var yaw_step := clampf(turn,-delta*3.5,delta*3.5) if turning or speed>0.03 else 0.0
	if aiming_at_cursor and Input.is_action_pressed("fire") and not fire_lock and reload_delay <= 0.0:
		# Keep the target within the shoulders' range even on a sudden reversal.
		# Leave some of the 32 degree swing for the offset grip and vertical aim.
		var shoulder_room := deg_to_rad(16.0)
		yaw_step = turn - clampf(turn - yaw_step, -shoulder_room, shoulder_room)
	player.rotation.y += yaw_step
	if is_instance_valid(player.mocap):
		player.mocap.move(global_basis * step, player_jogging, delta, yaw_step/delta)
		return
	_animate_fighter(player, clampf(speed / max_speed, 0.0, 1.0), delta)
	player.body.rotation.x = recoil * 0.12
	weapon.position.z = (-0.28 + recoil * 0.23) * FIGHTER_MODEL_SCALE
	weapon.rotation = Vector3(sin(maxf(0.0, reload_delay) * 4.2) * 0.31 + recoil * 0.16, 0.0, 0.0)


func _cursor_aim_point(point: Vector2, muzzle_height: float, aim_along_path := false) -> Vector3:
	aiming_at_empty_space = false
	var ray := camera.project_ray_normal(point)
	var origin := camera.project_ray_origin(point)
	var nearest := INF
	var midpoint := 0.0
	for enemy in enemies:
		var interval := _shot_interval(origin, ray, enemy)
		if interval.x < nearest:
			nearest = interval.x
			midpoint = (interval.x + interval.y) * 0.5
	# Animals are low to the ground; aim into the one under the cursor.
	var beast := creatures.ray_hit(origin, ray, nearest) if creatures.alive_count() > 0 else {}
	if not beast.is_empty():
		nearest = beast.t
		midpoint = (float(beast.t) + float(beast.exit)) * 0.5
	# The deck is a mathematical plane. Picking past it would select the
	# buried tower cylinder, even for an unobstructed shot along the walkway.
	var limit_y := camera.far
	if ray.y < -0.0001:
		limit_y = clampf((ProjectileFX.FLOOR_Y - origin.y) / ray.y, 0.0, camera.far)
	if tower and aim_along_path:
		# The keep still stops bullets in _surface_contact. Its visible base
		# can also be behind a clear, tangential shot at shoulder height.
		# Resolve direct hits now and defer path assistance until the shot.
		if nearest < limit_y:
			var direct := origin + ray * minf(midpoint, limit_y)
			if Tower.clear(player.global_position, direct):
				return direct
		aiming_at_empty_space = true
		return origin + ray * ((muzzle_height - origin.y) / ray.y)
	var pick := PhysicsRayQueryParameters3D.create(origin, origin + ray * limit_y, ProjectileSurfaces.LAYER)
	var surface := get_world_3d().direct_space_state.intersect_ray(pick)
	if not surface.is_empty() and origin.distance_to(surface.position) < nearest:
		return Vector3(surface.position) - Vector3(surface.normal) * 0.06
	if nearest < limit_y:
		return origin + ray * minf(midpoint, limit_y)
	if aim_along_path:
		var muzzle := _weapon_muzzle()
		var level := origin + ray * ((muzzle.y-origin.y) / ray.y)
		var intercept := _path_intercept(muzzle, point, ray)
		if intercept.is_finite():
				return intercept
		aiming_at_empty_space = true
		return level
	var intersection: Variant = Plane(Vector3.UP, muzzle_height).intersects_ray(origin, ray)
	if intersection is Vector3:
		return intersection
	return player.global_position + aim * 3.5 + Vector3.UP * BULLET_HEIGHT


# Pick a depth on the screen line between the firing hand and the pointer.
func _path_intercept(muzzle: Vector3, point: Vector2, ray: Vector3) -> Vector3:
	var pixel_start := camera.unproject_position(muzzle)
	var screen_axis := pixel_start.direction_to(point)
	# The orthographic cursor and the muzzle define a vertical plane in camera
	# space. Keep the depth sample on that plane even at point blank range.
	var sideways := camera.global_basis.x*screen_axis.y + camera.global_basis.y*screen_axis.x
	var nearest_hit := INF
	var intercept := Vector3.INF
	var reach := ARENA.length() * 2.1
	# Orthographic projection keeps these pixel lengths identical for every actor.
	var pixel_unit := pixel_start.distance_to(camera.unproject_position(muzzle+camera.global_basis.x.normalized()))
	var screen_margin := pixel_unit*2.5
	var foot_margin := pixel_unit*0.52
	var reach_squared := (reach + 2.0) * (reach + 2.0)
	if not screen_axis.is_zero_approx():
		for enemy in enemies:
			if (city and not Avenue.clear(player.position,enemy.position)) or (glacier and not Glacier.clear(player.position,enemy.position)) or (tower and not Tower.clear(player.position,enemy.position)): continue
			if muzzle.distance_squared_to(enemy.global_position) > reach_squared:
				continue
			if is_finite(nearest_hit):
				var limit:=nearest_hit+3.5*enemy.bulk
				if muzzle.distance_squared_to(enemy.global_position+Vector3.UP)>limit*limit:continue
			var rough := camera.unproject_position(enemy.position+Vector3.UP)
			var projected := rough-pixel_start

			if projected.dot(screen_axis)<-screen_margin or absf(projected.cross(screen_axis))>screen_margin: continue
			var center := _hit_center(enemy)

			var feet_pixel := camera.unproject_position(enemy.global_position)

			# A dot immediately in front of the feet belongs to this silhouette.
			# Aim inside its torso without snapping to distant off-axis actors.
			if not tower and point.distance_to(feet_pixel) <= foot_margin and (feet_pixel-pixel_start).dot(screen_axis) > 0.0:
				var toward_body := muzzle.direction_to(center)
				var body_hit := _shot_interval(muzzle, toward_body, enemy)
				if body_hit.x < minf(nearest_hit, reach):
					nearest_hit = body_hit.x
					intercept = center
			var center_pixel := camera.unproject_position(center)
			var relative := center_pixel - pixel_start
			var radius := foot_margin + center_pixel.distance_to(feet_pixel)
			if relative.dot(screen_axis) < -radius or absf(relative.cross(screen_axis)) > radius:
				continue
			if enemy.zombie_rig!=null:enemy.zombie_rig.begin_probe()
			for anchor in [center, _head_target(enemy).origin, enemy.global_position + Vector3.UP * 0.24]:
				var along := (camera.unproject_position(anchor)-pixel_start).dot(screen_axis)
				if along <= 0.0:
					continue
				var pixel := pixel_start + screen_axis * along
				var sample_origin := camera.project_ray_origin(pixel)
				var sample_ray := ray if camera.projection == Camera3D.PROJECTION_ORTHOGONAL else camera.project_ray_normal(pixel)
				var interval := _shot_interval(sample_origin, sample_ray, enemy)
				if not is_finite(interval.x):
					continue
				var hit := sample_origin + sample_ray * (interval.x + interval.y) * 0.5
				if tower:
					hit -= sideways * sideways.dot(hit-muzzle)
				if tower and (hit.y <= ProjectileFX.FLOOR_Y or not Tower.clear(muzzle, hit)):
					continue
				var entry := _shot_interval(muzzle, muzzle.direction_to(hit), enemy).x
				if entry < minf(nearest_hit, reach):
					nearest_hit = entry
					intercept = hit
			if enemy.zombie_rig!=null:enemy.zombie_rig.probing=false

	return intercept


func _directional_aim_point(muzzle_height: float) -> Vector3:
	var origin := player.global_position
	var target := origin + aim * 3.5
	target.y = muzzle_height
	var nearest := 16.0 if selected_weapon == 1 else SHOTGUN_FULL_RANGE
	for enemy in enemies:
		if (city and not Avenue.clear(origin,enemy.position)) or (glacier and not Glacier.clear(origin,enemy.position)) or (tower and not Tower.clear(origin,enemy.position)): continue
		var offset := enemy.global_position - origin
		offset.y = 0.0
		var ahead := aim.dot(offset)
		var miss := offset - aim * ahead
		var radius := HIT_RADIUS if enemy.officer else WALKER_RADIUS
		if ahead > 0.0 and ahead < nearest and miss.length_squared() < radius * radius:
			nearest = ahead
			target = origin + aim * ahead
			target.y = _hit_center(enemy).y
			if Input.is_action_pressed("aim_head"):
				target = _head_target(enemy).origin
			elif Input.is_action_pressed("aim_low") and not enemy.crawling:
				var aim_line := target
				var best_offset := INF
				for side in [-1, 1]:
					var joints := _leg_segment(enemy, side)
					if joints.size() != 2:
						continue
					var calf := (joints[0] + joints[1]) * 0.5
					var lateral := Vector2(aim_line.x - calf.x, aim_line.z - calf.z).length_squared()
					if lateral < best_offset:
						best_offset = lateral
						target = calf
	return target


func _frost_step(from: Vector3, to: Vector3) -> Vector3:
	# Arrivals may start outside the playable span, but can only move inward there.
	to.x = clampf(to.x, clampf(from.x, -FROST_ENTRY, -FROST_X), clampf(from.x, FROST_X, FROST_ENTRY))
	to.z = clampf(to.z, -FROST_Z, FROST_Z)
	return to


func _move_in_arena(fighter: Fighter, amount: Vector3, margin: float) -> void:
	var next := fighter.position + amount
	if city:
		fighter.position = Avenue.hero_step(fighter.position,next) if fighter==player else Avenue.step(fighter.position,next)
		return
	if glacier:
		fighter.position = Glacier.hero_step(fighter.position,next) if fighter == player else Glacier.step(fighter.position,next)
		return
	if tower:
		fighter.position = Tower.step(fighter.position,next)
		return
	if court != null:
		fighter.position = court.step(fighter.position, next)
		return
	if grove:
		fighter.position = Grove.step(fighter.position, next)
		return
	if frost:
		fighter.position = _frost_step(fighter.position, next)
		return
	if wagon != null:
		next = _slide_by_wagon(fighter.position, next, margin)
	if world != null:
		next = world.resolve(fighter.position, next, margin * fighter.bulk)
	if encounters19.blocks(next) and not encounters19.blocks(fighter.position):
		next = fighter.position
	if is_finite(projectile_surfaces.shore_z): next.z = maxf(next.z,projectile_surfaces.shore_z + margin)
	if fighter != player or world != null:
		fighter.position = next
		return
	var west_edge := -ARENA.x
	fighter.position.x = clampf(next.x, west_edge + margin, ARENA.x - margin)
	fighter.position.z = clampf(next.z, (projectile_surfaces.shore_z if is_finite(projectile_surfaces.shore_z) else -ARENA.y) + margin, ARENA.y - margin)


# The evacuation wagon is aligned to the arena axes. Include its open door.
func _wagon_box(clearance: float) -> AABB:
	return AABB(wagon.position + Vector3(-1.84, -1.0, -0.87), Vector3(3.68, 3.0, 2.25)).grow(clearance)


func _slide_by_wagon(start: Vector3, goal: Vector3, clearance: float) -> Vector3:
	var box := _wagon_box(clearance)
	var low := box.position
	var high := box.end
	if start.z > low.z and start.z < high.z:
		if start.x <= low.x:
			goal.x = minf(goal.x, low.x)
		elif start.x >= high.x:
			goal.x = maxf(goal.x, high.x)
	if goal.x > low.x and goal.x < high.x:
		if start.z <= low.z:
			goal.z = minf(goal.z, low.z)
		elif start.z >= high.z:
			goal.z = maxf(goal.z, high.z)
	return goal


## A short straight walk must reach the pickup before it disappears. Test only
## when a token spawns, using the same clearance and obstacles as player movement.
func can_reach_pickup(goal: Vector3) -> bool:
	if city: return Avenue.inside(goal,.38) and Avenue.clear(player.position,goal)
	if glacier: return Glacier.inside(goal) and Glacier.clear(player.position,goal)
	if tower and not Tower.inside(goal): return false
	if court != null and not court.inside(goal): return false
	if grove and not Grove.inside(goal):
		return false
	if frost and (absf(goal.x) > FROST_X or absf(goal.z) > FROST_Z):
		return false
	if encounters19.blocks(goal): return false
	const RADIUS := 0.5
	var start := player.position
	if world == null:
		if absf(goal.x) > ARENA.x - RADIUS or absf(goal.z) > ARENA.y - RADIUS:
			return false
		if goal.z < projectile_surfaces.shore_z + RADIUS:
			return false
		if wagon != null and _wagon_box(RADIUS).intersects_segment(start, goal) != null:
			return false
	else:
		var steps := ceili(start.distance_to(goal) / 0.4)
		for i in range(1, steps + 1):
			if not world.clear_at(start.lerp(goal, float(i) / steps), RADIUS):
				return false
	return props.clear_at(goal, 1.2)


func _wagon_waypoint(start: Vector3, goal: Vector3) -> Vector3:
	var box := _wagon_box(0.40)
	if box.intersects_segment(start, goal) == null:
		return goal
	var outer := box.grow(0.22)
	var corners := [
		Vector3(outer.position.x, 0, outer.position.z), Vector3(outer.end.x, 0, outer.position.z),
		Vector3(outer.end.x, 0, outer.end.z), Vector3(outer.position.x, 0, outer.end.z)]
	var best := INF
	var waypoint := goal
	for i in 4:
		var first: Vector3 = corners[i]
		if box.intersects_segment(start, first) != null:
			continue
		for step in [-1, 1]:
			var length := start.distance_to(first)
			var current := first
			for j in 4:
				if box.intersects_segment(current, goal) == null:
					length += current.distance_to(goal)
					if length < best:
						best = length
						waypoint = first if start.distance_squared_to(first) > 0.015 or j == 0 else Vector3(corners[posmod(i+step,4)])
					break
				var following: Vector3 = corners[posmod(i+(j+1)*step,4)]
				length += current.distance_to(following)
				current = following
	return waypoint


# A melee swing is an action independent of the equipped gun. Aiming low
# makes even an animal standing inside the muzzle's minimum range selectable.
func _start_knife41(direction: Vector3) -> void:
	if ended or squad.leader_down or knife_time41 >= 0.: return
	knife_direction41 = direction.slide(Vector3.UP).normalized()
	if knife_direction41.is_zero_approx(): knife_direction41 = -player.global_basis.z.normalized()
	knife_time41 = 0.
	grenade_aiming = false
	rocket_fx.show_preview(Vector3.ZERO,ROCKET_RADIUS,false)
	if loadout == Loadout.M4A1: m4_audio.release()
	player.rotation.y = atan2(-knife_direction41.x,-knife_direction41.z)
	knife41.pose(0.,knife_direction41)
	sweep_voice41.pitch_scale = 1.0 + sin(age*5.)*.055
	sweep_voice41.play()


func _stop_knife41() -> void:
	if knife_time41 < 0.: return
	knife41.finish()
	knife_time41 = -1.


func _advance_knife41(delta: float) -> bool:
	if knife_time41 < 0. and InputMap.has_action("knife") and Input.is_action_just_pressed("knife"):
		var direction := aim
		if not using_pad:
			var point := _cursor_aim_point(get_viewport().get_mouse_position(),player.global_position.y+.42)
			var offset := (point-player.global_position).slide(Vector3.UP)
			if offset.length_squared() > .0025: direction = offset.normalized()
		_start_knife41(direction)
	if knife_time41 < 0.: return false
	var before := knife_time41
	knife_time41 += delta
	player.rotation.y = atan2(-knife_direction41.x,-knife_direction41.z)
	knife41.pose(minf(knife_time41,Knife41.DURATION),knife_direction41)
	if before < Knife41.IMPACT and knife_time41 >= Knife41.IMPACT:
		_knife_contact41()
	if knife_time41 >= Knife41.DURATION:
		_stop_knife41()
		return false
	return true


func _knife_contact41() -> void:
	# One cut, one target. Prefer low threats inside the sweep. Preserve
	# normal scoring, drops and death effects without simulating a bullet.
	var origin := player.global_position
	var target: Node3D
	var best := INF
	var point := Vector3.ZERO
	var direction := knife_direction41
	for group in [creatures.living,enemies]:
		for unit in group:
			if not is_instance_valid(unit) or unit.hp <= 0: continue
			var offset: Vector3 = (unit.global_position-origin).slide(Vector3.UP)
			var distance := offset.length()
			if distance > 1.85: continue
			var toward := offset/distance if distance>.001 else knife_direction41
			var facing := toward.dot(knife_direction41)
			if facing < .469 and distance>.26: continue
			var low: bool = unit is InfectedCreatures.Creature or unit.crawling
			var priority := distance + (1.-facing)*.65 + (0. if low else 2.4)
			if priority >= best: continue
			var height := .45 if low else 1.08
			var start := origin + Vector3.UP*height
			if tower and not Tower.clear(start,start+offset): continue
			if distance>.04 and not _surface_contact(start,toward,distance-.035).is_empty(): continue
			best = priority
			target = unit
			direction = toward
			point = start + offset - toward*minf(.16,distance*.25)
	if target == null: return
	strike_voice41.pitch_scale = 1. + .08*sin(age*3.)
	strike_voice41.play()
	projectile_fx.blood_spray(point,direction.rotated(Vector3.UP,.78),14,.63)
	camera_shake = maxf(camera_shake,.067)
	if target is InfectedCreatures.Creature:
		creatures.hurt(target,.86,direction,point)
		return
	var victim := target as Fighter
	var damage := ceili(_walker_health()*.56)
	if victim.crawling and not victim.giant and victim != boss19.target:
		damage = victim.hp
	victim.hp -= damage
	if victim.hp <= 0:
		_kill(victim,direction,point)
	else:
		if hud_fx != null: hud_fx.hit(false,false)
		victim.stagger = maxf(victim.stagger,.19)
		_play_hit(victim)
		if is_instance_valid(victim.zombie_rig): victim.zombie_rig.react_to_hit(direction,.21)


func _process_weapon(delta: float) -> void:
	if loadout == Loadout.M4A1:
		if not Input.is_action_pressed("fire") or Input.is_action_just_pressed("fire") or reload_delay > 0.0 or fire_lock:
			m4_audio.release()
	if fire_delay > 0.0:
		fire_delay -= delta
	if reload_delay > 0.0:
		reload_delay -= delta
		if reload_delay <= 0.0:
			if loadout == Loadout.ROCKET:
				var loaded := mini(_capacity(loadout) - ammo[loadout], rocket_stock)
				ammo[loadout] += loaded
				rocket_stock -= loaded
			else:
				ammo[loadout] = _capacity(loadout)
			_show_loaded_round()
	if Input.is_action_just_pressed("reload"):
		_start_reload()
	if player.mocap != null: player.mocap.reload_left = maxf(0.0,reload_delay)
	if _advance_knife41(delta):
		_advance_shotgun_cycle(delta)
		_jet36(delta,false)
		grenade_delay = maxf(0.,grenade_delay-delta)
		t40_delay = maxf(0.,t40_delay-delta)
		fire_delay = maxf(0.,fire_delay)
		return
	_aim_weapon()
	_advance_shotgun_cycle(delta)
	# A click that picked a perk card does not also fire when the run resumes.
	if fire_lock and not Input.is_action_pressed("fire"):
		fire_lock = false
	var held36:=Input.is_action_pressed("fire") and not fire_lock and reload_delay<=0.
	_jet36(delta,held36 and loadout==Loadout.FLAME and ammo[loadout]>0 and fire_delay<=0.)
	if loadout==Loadout.FLAME and held36 and ammo[loadout]==0:
		_start_reload()
	elif held36 and loadout!=Loadout.FLAME:
		# A speed perk can put two actions in one 60 Hz tick. Consume their
		# elapsed time while held, with a hard cap for very long ticks.
		for _due in 4:
			if fire_delay > 0.000001 or ended:
				break
			if ammo[loadout] <= 0:
				_start_reload()
				break
			_fire()
	# Never carry a backlog through release, a card choice or a reload.
	fire_delay = maxf(0.0, fire_delay)
	if perks != null and perks.rank("altweapon") > 0 and has_rifle and selected_weapon < 2 and not ended:
		_reload_holstered(delta)
	if loadout == Loadout.ROCKET and ammo[loadout] == 0 and fire_delay <= 0.0 and reload_delay <= 0.0:
		if rocket_stock > 0:
			_start_reload()
		else:
			# The last rocket is gone: drop the empty tube and go back to the guns.
			has_launcher = false
			_set_weapon(1 if has_rifle else 0)
	_process_grenade_input(delta)
	if grenade_aiming:
		rocket_fx.show_preview(_grenade_aim_point(), GRENADE_RADIUS, true)
	elif loadout == Loadout.ROCKET and not ended and ammo[loadout] > 0 and reload_delay <= 0.0:
		rocket_fx.show_preview(_rocket_aim_point(), ROCKET_RADIUS*_blast_scale36(_gun_rank(Loadout.ROCKET)), true)
	else:
		# Computing the center would scan the entire crowd for a hidden preview.
		rocket_fx.show_preview(Vector3.ZERO, ROCKET_RADIUS, false)


func _start_reload() -> void:
	if loadout == Loadout.TURRET or reload_delay > 0.0 or ammo[loadout] >= _capacity(loadout):
		return
	if loadout == Loadout.ROCKET and rocket_stock <= 0:
		return
	var quicker := perks.reload_scale() if perks != null else 1.0
	var rocket := loadout == Loadout.ROCKET
	reload_delay = (ROCKET_RELOAD if rocket else CombatAudio.RELOAD_TIMES[selected_weapon]) * quicker
	if loadout == Loadout.HEAVY_MG:
		reload_delay *= HEAVY_MG_RELOAD
	elif loadout == Loadout.DUAL_UZI:
		reload_delay *= UZI_RELOAD
	reload_sound.stream = CombatAudio.reload_clip(selected_weapon == 1)
	# Quick hands also hurry the sound, but only so far before it turns comic.
	reload_sound.pitch_scale = minf(1.3, 1.0 / quicker) * (0.72 if rocket else 1.0)
	reload_sound.play()
	if perks != null and perks.rank("shock") > 0:
		_shockwave(player.global_position, perks.shock_radius(), perks.rank("shock") >= 2)
	if player.mocap != null: player.mocap.reload_duration = reload_delay


func _fire() -> void:
	if loadout == Loadout.ROCKET:
		_fire_rocket()
		return
	ammo[loadout] -= 1
	shots_fired += 1
	var rifle := selected_weapon == 1
	combat_glow.shot_fired(rifle)
	fire_delay += (0.90 if loadout == Loadout.ROCKET else float(SHOT_INTERVALS[selected_weapon])) / float(RATE_FACTOR[loadout]) / _rate_scale()
	recoil = (0.62 if loadout == Loadout.HEAVY_MG else (0.26 if loadout == Loadout.DUAL_UZI else 0.46)) if rifle else 1.0
	# The Uzis take turns: this round leaves from the left one when it is its go.
	var right_muzzle := muzzle_marker
	if rifle and loadout == Loadout.DUAL_UZI:
		uzi_left = not uzi_left
		if uzi_left and is_instance_valid(left_uzi) and left_uzi.visible:
			muzzle_marker = left_uzi.get_node(^"Muzzle")
	if rifle and loadout == Loadout.AR:
		_ak_round()
	elif rifle and loadout == Loadout.HEAVY_MG:
		hmg_take.fire()
	elif rifle and loadout == Loadout.DUAL_UZI:
		uzi_takes[1 if uzi_left else 0].fire(LEFT_UZI_START if uzi_left else 0.0)
	elif rifle and loadout == Loadout.M4A1:
		m4_audio.fire()
	elif rifle and loadout==Loadout.SCOUT:
		suppressed36.play()
	else:
		shot_voices[selected_weapon].play()
	# Sample the firing hand after animation and the dual-Uzi hand swap.
	var muzzle := _shot_origin(_weapon_muzzle())
	var shot_direction := -muzzle_marker.global_basis.z.normalized()
	if aiming_at_cursor:
		var target := weapon_target
		if aiming_at_empty_space:
			# The running pose changes muzzle height after the frame's cursor pick.
			# Reproject the same pixel from the current hand.
			var pixel := camera.unproject_position(target)
			var origin := camera.project_ray_origin(pixel)
			var ray := camera.project_ray_normal(pixel)
			target = origin + ray * ((muzzle.y - origin.y) / ray.y)
		# A close target can be between the chest and the barrel tip.
		if (target - muzzle).dot(aim) < 0.0 and (target - player.global_position).dot(aim) >= 0.0:
			muzzle = Vector3(player.global_position.x, muzzle.y, player.global_position.z)
		if tower and aiming_at_empty_space and not enemies.is_empty():
			# A moving shoulder shifts the projected start, especially on a
			# rotation or with two Uzis. Only adjust depth on the final line.
			var cursor := camera.unproject_position(target)
			var hit := _path_intercept(muzzle, cursor, camera.project_ray_normal(cursor))
			if hit.is_finite():
				target = hit
		shot_direction = muzzle.direction_to(target)
		if shot_direction.is_zero_approx():
			shot_direction = aim
	var port := _ejection_port(rifle)
	if rifle:
		casings.eject(port, true, player_velocity)
	else:
		shotgun_cycle = 0.0
		shotgun_exit = port
		shotgun_carrier_velocity = player_velocity
	salvo += 1
	if not rifle:
		pattern_rotation = random.randf_range(0.0, TAU)
	var count := 1 if rifle else TRIAL_PELLETS
	for index in count:
		_launch_projectile(muzzle, shot_direction, rifle, index, count)
	if is_instance_valid(player.mocap):
		player.mocap.play_shot(rifle)
	if loadout!=Loadout.SCOUT:
		_muzzle_flash(muzzle, shot_direction, rifle)
	if not rifle and dragon_rounds36>0 and not (power_ups!=null and power_ups.active(PowerUps.Kind.DRAGON)):
		dragon_rounds36-=1
	muzzle_marker = right_muzzle


## The second weapon slot: the gun not in hand fires alongside from the same muzzle.
# Yedek Silah: the gun in the holster loads itself while the other one is in use, as long as
# its own reload takes. It never fires: every gun shoots only its own rounds at its own rate.
func _reload_holstered(delta: float) -> void:
	var slot := 1 if selected_weapon == 0 else 0
	var gun: int = _slot_loadout(slot)
	if slot != holster_slot or ammo[gun] >= _capacity(gun):
		holster_slot = slot
		holster_reload = 0.0
		return
	holster_reload += delta
	var needed: float = CombatAudio.RELOAD_TIMES[slot] * (perks.reload_scale() if perks != null else 1.0)
	if gun == Loadout.HEAVY_MG:
		needed *= HEAVY_MG_RELOAD
	elif gun == Loadout.DUAL_UZI:
		needed *= UZI_RELOAD
	if holster_reload >= needed:
		ammo[gun] = _capacity(gun)
		holster_reload = 0.0


func _ejection_port(rifle: bool) -> Transform3D:
	# Offset in barrel coordinates so the port stays on the receiver while aiming up or down.
	var offset := Vector3(0.071, -0.044, 0.48) if rifle else Vector3(0.062, -0.019, 0.56)
	if rifle and loadout == Loadout.DUAL_UZI:
		offset = Vector3(0.024, 0.004, 0.085)
	elif rifle and loadout == Loadout.M4A1:
		offset = Vector3(0.050, -0.010, 0.44)
	elif rifle and loadout == Loadout.HEAVY_MG:
		offset = Vector3(0.046, -0.010, 0.74)
	return Transform3D(muzzle_marker.global_basis.orthonormalized(), muzzle_marker.to_global(offset))


func _advance_shotgun_cycle(delta: float) -> void:
	if shotgun_cycle < 0.0:
		return
	if selected_weapon == 0:
		shotgun_exit = _ejection_port(false)
		shotgun_carrier_velocity = player_velocity
	var previous := shotgun_cycle
	shotgun_cycle = minf(shotgun_cycle + delta * _rate_scale(), SHOTGUN_CYCLE_TIME)
	var pull := smoothstep(0.46, SHOTGUN_EJECT_TIME, shotgun_cycle)
	var close := smoothstep(SHOTGUN_EJECT_TIME, SHOTGUN_CYCLE_TIME, shotgun_cycle)
	moving_grip.position.z = 0.072 * (pull - close)
	if previous < 0.46 and shotgun_cycle >= 0.46:
		pump_voice.play()
	var pump := weapon.get_node_or_null(^"Pump") as Node3D
	if pump != null:
		var rest := -0.403 if is_instance_valid(player.mocap) else -0.42
		pump.position.z = rest + 0.093 * (pull - close)
	if previous < SHOTGUN_EJECT_TIME and shotgun_cycle >= SHOTGUN_EJECT_TIME:
		casings.eject(shotgun_exit, false, shotgun_carrier_velocity)
	if shotgun_cycle >= SHOTGUN_CYCLE_TIME:
		shotgun_cycle = -1.0


func _muzzle_flash(muzzle: Vector3, shot_direction: Vector3, rifle: bool) -> void:
	gun_vfx.fire_muzzle(muzzle, shot_direction, rifle, muzzle_marker, false)


func _weapon_muzzle() -> Vector3:
	return muzzle_marker.global_position


func _shot_origin(tip: Vector3) -> Vector3:
	# An extended barrel can overlap a wall or mountain. Start on the player's
	# side and let the normal sweep resolve any wall between us and the target.
	if (tower and not Tower.clear(player.global_position, tip)) or (city and not Avenue.clear(player.global_position, tip)) or (glacier and not Glacier.clear(player.global_position, tip)):
		return Vector3(player.global_position.x, tip.y, player.global_position.z)
	return tip


func _aim_weapon() -> void:
	var muzzle := _weapon_muzzle()
	weapon_target = cursor_target if aiming_at_cursor else _directional_aim_point(muzzle.y)
	var mocap := player.mocap
	var pivot := mocap.aim_pivot() if is_instance_valid(mocap) else weapon.global_position
	var offset := muzzle - pivot
	var axis := -muzzle_marker.global_basis.z.normalized()
	var target := weapon_target - pivot
	if target.is_zero_approx():
		target = aim
	# Find a point on the bore at the same radius from the pivot as the target.
	# Rotating that radius onto the target aims the offset muzzle without moving the grip.
	var reach := maxf(target.length(), (offset + axis * 0.02).length())
	var along := offset.dot(axis)
	var lateral_squared := offset.length_squared() - along * along
	var bore := offset + axis * (sqrt(maxf(0.0, reach * reach - lateral_squared)) - along)
	var swing_rotation := Quaternion(bore.normalized(),target.normalized())
	var angle := swing_rotation.get_angle()
	if angle > deg_to_rad(32.0):
		swing_rotation = Quaternion.IDENTITY.slerp(swing_rotation,deg_to_rad(32.0)/angle)
	var swing := Basis(swing_rotation)
	if is_instance_valid(mocap):
		mocap.rotate_upper_body(swing)
		if selected_weapon == 0 and is_instance_valid(weapon):
			mocap.support_pose(weapon,moving_grip.position.z)
	else:
		weapon.global_basis = swing * weapon.global_basis


func _launch_projectile(muzzle: Vector3, direction: Vector3, rifle: bool, index: int, count: int) -> void:
	var projectile := Projectile.new()
	projectile.shot_position = player.global_position
	projectile.loadout = loadout
	projectile.grade=_gun_rank(loadout)
	projectile.leader_gun=bool(legendary36.get(loadout,false))
	projectile.power*=float(Grades36.POWER[projectile.grade])
	projectile.position = muzzle
	projectile.segment_origin = muzzle
	# A rotating camera and a backpedalling gun must not pull a fired
	# tracer off its original line (especially after the round has stopped).
	var follow_tip := not (tower and aiming_at_cursor)
	if follow_tip:
		projectile.anchor = muzzle_marker
		projectile.anchor_time = GunVfx.FLASH_FOLLOW
	projectile.direction = direction
	projectile.reach = ARENA.length() * 2.1
	projectile.speed = PELLET_GAME_SPEED if _is_shotgun(loadout) else projectile.reach / TRIAL_FLIGHT_SECONDS
	projectile.spread_applied = true
	if not rifle:
		if index > 0:
			# Spread is a cone around the actual center pellet, including Dragon's Breath.
			var basis := Basis.looking_at(direction, Vector3.RIGHT if absf(direction.y) > 0.98 else Vector3.UP)
			var sector := TAU / (count - 1)
			var phase := pattern_rotation + sector * (index - 1 + random.randf_range(-0.46, 0.46))
			var radius := TRIAL_SPREAD * (1.0-.09*(projectile.grade-1)) * sqrt(random.randf_range(0.04, 1.0))
			var offset := (basis.x * cos(phase) + basis.y * sin(phase)) * radius
			projectile.direction = (direction + offset).normalized()
	if loadout == Loadout.ROCKET:
		projectile.direction = muzzle.direction_to(weapon_target)
		projectile.reach = muzzle.distance_to(weapon_target)
		projectile.speed = 12.0
	projectile.salvo = salvo
	projectile.pellet = index
	projectile.pellet_count = count
	projectile.dragon = (power_ups != null and power_ups.active(PowerUps.Kind.DRAGON)) or (not rifle and dragon_rounds36>0) or projectile.leader_gun
	if projectile.dragon and index == 0:
		projectile.burst_distance = 0.0
	if projectile.dragon or not rifle or index == 0:
		projectile.tracer = projectile_fx.add_tracer(muzzle, false, index == 0, projectile.dragon, float(salvo+index*7))
		if follow_tip:
			projectile.tracer.anchor = muzzle_marker
			projectile.tracer.anchor_left = GunVfx.FLASH_FOLLOW
		if not projectile.dragon and (_is_shotgun(loadout) or _is_rifle(loadout)):
			projectile.tracer.max_tail = PELLET_TRACE_LENGTH
		if index == 0 and not (_is_shotgun(loadout) or _is_rifle(loadout)):
			combat_glow.begin_projectile(projectile.tracer.get_instance_id(), muzzle, direction, rifle, true)
	projectiles.append(projectile)


func _process_projectiles(delta: float) -> void:
	for index in range(projectiles.size() - 1, -1, -1):
		var projectile := projectiles[index]
		projectile.anchor_time -= delta
		# Bullet time slows every round in flight to a crawl the eye can follow.
		var flight: float = delta * power_ups.projectile_time(projectile.speed, projectile.loadout == Loadout.ROCKET)
		if projectile.loadout == Loadout.ROCKET:
			if not _advance_rocket(projectile, flight):
				projectiles.remove_at(index)
			continue
		var remaining_time := flight
		while remaining_time > 0.0:
			var speed := projectile.speed
			var previous_distance := projectile.traveled
			if not _advance_projectile(projectile, remaining_time):
				projectiles.remove_at(index)
				break
			# A second sweep in the same tick uses only the time left after the bounce.
			if projectile.speed == speed and projectile.traveled - previous_distance >= speed * remaining_time - 0.00001:
				break
			if projectile.traveled <= previous_distance and projectile.hits == 0:
				break
			remaining_time -= (projectile.traveled - previous_distance) / speed


func _advance_projectile(projectile: Projectile, delta: float) -> bool:
	var direction := projectile.direction
	var start := projectile.position
	var step := minf(projectile.speed * delta, projectile.reach - projectile.traveled)
	if step <= 0.0:
		_finish_tracer(projectile)
		return false
	var straight_range := DISTANT
	if projectile.loadout != Loadout.SCOPED_AR and not projectile.spread_applied:
		if projectile.traveled < straight_range - 0.00001:
			step = minf(step, straight_range - projectile.traveled)
		else:
			var yaw := random.randf_range(-0.034, 0.034)
			direction = direction.rotated(Vector3.UP, yaw).normalized()
			projectile.direction = direction
			projectile.segment_origin = start
			projectile.spread_applied = true
	var contact := _surface_contact(start, direction, step)
	if not contact.is_empty():
		var point: Vector3 = contact.position
		step = clampf((point - start).dot(direction), 0.0, step)

	# Bound the full horizontal sweep, including the extended crawl pose.
	var end := start + direction * step
	var sweep := Rect2(Vector2(start.x, start.z), Vector2.ZERO).expand(Vector2(end.x, end.z)).grow(3.0)
	var exit_point := Vector3.INF
	var target: Fighter
	var hit_region := HitRegion.TORSO
	for enemy in enemies:
		var at := enemy.global_position
		if not sweep.has_point(Vector2(at.x, at.z)):
			continue
		if not projectile.pierced.is_empty() and projectile.pierced.has(enemy):
			continue
		var interval := _shot_interval(start, direction, enemy)
		if interval.x < step or (contact.is_empty() and interval.x == step):
			step = interval.x
			target = enemy
			exit_point = start + direction * interval.y
			hit_region = int(interval.z)

	# On the first step, also test from behind the muzzle so an animal at point blank is hit.
	var behind := 0.9 if projectile.traveled == 0.0 and not projectile.ricocheted else 0.0
	var beast := creatures.ray_hit(start - direction * behind, direction, step + behind) if creatures.alive_count() > 0 else {}
	if not beast.is_empty():
		beast.t = maxf(0.0, float(beast.t) - behind)
		beast.exit = maxf(float(beast.t), float(beast.exit) - behind)
		step = beast.t
		target = null
	projectile.position = start + direction * step
	if projectile.burst_distance >= 0.0:
		var remaining := projectile.burst_distance - projectile.traveled
		var hit := target != null or not beast.is_empty() or not contact.is_empty()
		if remaining <= step or hit or projectile.traveled + step >= projectile.reach:
			rocket_fx.dragon_burst(start + direction * clampf(remaining, 0.0, step), direction, camera)
			projectile.burst_distance = -1.0
	projectile.traveled += step
	if projectile.tracer != null:
		if projectile.anchor_time > 0.0 and not projectile.ricocheted and is_instance_valid(projectile.anchor):
			projectile.segment_origin = projectile.anchor.global_position
		var tail := projectile.segment_origin
		if not projectile.dragon and (_is_shotgun(projectile.loadout) or _is_rifle(projectile.loadout)):
			tail = projectile.position.move_toward(tail, PELLET_TRACE_LENGTH)
		projectile.tracer.draw_segment(tail, projectile.position)
		if projectile.dragon and projectile.pellet == 0 and not projectile.ricocheted:
			cinema.illuminate(tail, projectile.position)
		combat_glow.move_projectile(projectile.tracer.get_instance_id(), projectile.position, direction)
	if not beast.is_empty():
		_creature_shot(projectile, beast)
		var passes := _is_shotgun(projectile.loadout) and not projectile.ricocheted and projectile.traveled <= SHOTGUN_FULL_RANGE and projectile.hits < 1
		if passes:
			projectile.hits += 1
			projectile.position += direction * (float(beast.exit) - float(beast.t) + 0.02)
			return true
		_finish_tracer(projectile)
		return false
	if is_instance_valid(target):
		if projectile.loadout == Loadout.TURRET:
			projectile.hits += 1
			_kill(target, projectile.direction, projectile.position, false, DeathVisual.Part.LEFT_ARM)
			if projectile.hits < 5 and projectile.traveled < projectile.reach:
				return true
			_finish_tracer(projectile)
			return false
		var through := _is_shotgun(projectile.loadout) and not projectile.ricocheted and Vector2(target.position.x-projectile.shot_position.x,target.position.z-projectile.shot_position.z).length() <= SHOTGUN_FULL_RANGE
		_projectile_impact(projectile, target, projectile.position, hit_region,exit_point)
		if projectile.leader_gun and leader_burst36<=0. and projectile.hits==0:
			_leader_impact36(projectile.position,target)
		# A pellet only carries on through a body it killed; a giant that survives stops it.
		if through and not enemies.has(target):
			projectile.hits += 1
			return true
		# Piercing rounds leave through the far side of the body and fly on, weaker.
		var piercing36:=int(perks.pierce() if perks!=null else 0)+int(projectile.grade==3 and _is_rifle(projectile.loadout))
		if projectile.hits < piercing36 and not projectile.ricocheted:
			projectile.hits += 1
			projectile.power *= 1.0 if perks!=null and perks.rank("armor") > 0 else 0.7
			projectile.pierced.append(target)
			var leave := exit_point.distance_to(projectile.position) if exit_point.is_finite() else 0.6
			projectile.position += direction * (leave + 0.05)
			projectile.traveled += leave + 0.05
			return true
		_finish_tracer(projectile)
		return false
	if not contact.is_empty():
		projectile_fx.surface_impact(projectile.position, contact.normal, contact.surface, projectile.dragon, frost or tower or glacier or city or map_id=="citadel")
	if not contact.is_empty() and contact.has("collider") and props.owns(contact.collider):
		var force := float(DAMAGE_POINTS[projectile.loadout]) * (1.5 if _is_shotgun(projectile.loadout) else 3.2)
		props.shot(contact.collider, projectile.position, direction, force)
		combat_glow.impact(projectile.position, contact.normal, contact.surface)
		if contact.surface == ProjectileSurfaces.METAL:
			_add_sparks(to_local(projectile.position), contact.normal, 5)
		_finish_tracer(projectile)
		return false
	if not contact.is_empty():
		damaged_scene.on_impact(self, projectile.position)
		return _strike_surface(projectile, contact.normal, contact.surface)
	if projectile.traveled >= projectile.reach:
		_finish_tracer(projectile)
		return false
	return true


func _fire_rocket() -> void:
	ammo[loadout] -= 1
	shots_fired += 1
	fire_delay += ROCKET_INTERVAL / _rate_scale()
	recoil = 1.0
	shot_voices[2].play()
	var muzzle := _shot_origin(_weapon_muzzle())
	var forward := -muzzle_marker.global_basis.z.normalized()
	var landing := _rocket_aim_point()
	var direction := muzzle.direction_to(landing)
	# The mouse preview fixes the launch direction once. Stick aim follows the tube.
	var heading := Vector2(forward.x, forward.z).normalized()
	if direction.is_zero_approx():
		direction = forward
	elif not aiming_at_cursor and heading.dot(Vector2(direction.x, direction.z).normalized()) < cos(deg_to_rad(12.0)):
		var across := Vector2(landing.x - muzzle.x, landing.z - muzzle.z).length()
		direction = Vector3(heading.x * across, landing.y - muzzle.y, heading.y * across).normalized()
	var projectile := Projectile.new()
	projectile.loadout = Loadout.ROCKET
	projectile.grade=_gun_rank(Loadout.ROCKET)
	projectile.leader_gun=bool(legendary36.get(Loadout.ROCKET,false))
	projectile.shot_position = player.global_position
	projectile.position = muzzle
	projectile.segment_origin = muzzle
	projectile.direction = direction
	projectile.reach = ROCKET_RANGE
	projectile.speed = ROCKET_LAUNCH_SPEED
	projectile.salvo = salvo
	projectile.pellet_count = 1
	projectile.flight = rocket_fx.launch(muzzle, direction, launcher.global_basis.get_scale().x if is_instance_valid(launcher) else 1.0)
	projectiles.append(projectile)
	salvo += 1
	_show_loaded_round()
	if is_instance_valid(launcher):
		var exhaust := launcher.get_node(^"Exhaust") as Node3D
		rocket_fx.backblast(exhaust.global_position, launcher.global_basis.z, muzzle, direction, launcher.global_basis.get_scale().x)
	if is_instance_valid(player.mocap):
		player.mocap.play_shot(false)
	camera_shake = maxf(camera_shake, 0.2)


## Where the next round lands: the walker or the ground under the cursor (the stick's aim point
## on a pad), pushed out to a safe distance if it is too close.
func _rocket_aim_point() -> Vector3:
	var target := weapon_target
	if aiming_at_cursor:
		var screen := get_viewport().get_mouse_position()
		var origin := camera.project_ray_origin(screen)
		var ray := camera.project_ray_normal(screen)
		target = origin + ray * ((ProjectileFX.FLOOR_Y - origin.y) / minf(ray.y, -0.001))
		var nearest := origin.distance_to(target)
		for enemy in enemies:
			var interval := _shot_interval(origin, ray, enemy)
			if interval.x < nearest:
				nearest = interval.x
				target = origin + ray * ((interval.x + interval.y) * 0.5)
	var from := player.global_position
	var flat := Vector2(target.x - from.x, target.z - from.z)
	var minimum:=ROCKET_MIN_RANGE*_blast_scale36(_gun_rank(Loadout.ROCKET)) if loadout==Loadout.ROCKET else ROCKET_MIN_RANGE
	if flat.length() < minimum:
		var heading := flat.normalized() if flat.length() > 0.05 else Vector2(aim.x, aim.z).normalized()
		target = Vector3(from.x + heading.x * minimum, ProjectileFX.FLOOR_Y, from.z + heading.y * minimum)
	return target


# A round flies until it meets the ground, a wall or prop, a walker or an animal, or its range ends.
func _advance_rocket(projectile: Projectile, delta: float) -> bool:
	projectile.speed = minf(ROCKET_TOP_SPEED, projectile.speed + ROCKET_BOOST * delta)
	var start := projectile.position
	var direction := projectile.direction
	var step := minf(projectile.speed * delta, projectile.reach - projectile.traveled)
	var struck := false
	var contact := _surface_contact(start, direction, step)
	if not contact.is_empty():
		var point: Vector3 = contact.position
		step = clampf((point - start).dot(direction), 0.0, step)
		struck = true
	var end := start + direction * step
	var sweep := Rect2(Vector2(start.x, start.z), Vector2.ZERO).expand(Vector2(end.x, end.z)).grow(3.0)
	for enemy in enemies:
		var at := enemy.global_position
		if not sweep.has_point(Vector2(at.x, at.z)):
			continue
		var interval := _shot_interval(start, direction, enemy)
		if interval.x <= step:
			step = maxf(0.0, interval.x)
			struck = true
	if creatures.alive_count() > 0:
		var beast := creatures.ray_hit(start, direction, step)
		if not beast.is_empty():
			step = maxf(0.0, float(beast.t))
			struck = true
	projectile.position = start + direction * step
	projectile.traveled += step
	rocket_fx.move(projectile.flight, projectile.position, direction)
	if struck or projectile.traveled >= projectile.reach - 0.00001:
		_detonate_rocket(projectile)
		return false
	return true


func _detonate_rocket(projectile: Projectile) -> void:
	rocket_fx.detonate(projectile.flight)
	var kills_before := kill_count
	var radius:=ROCKET_RADIUS*_blast_scale36(projectile.grade)
	_explode(projectile.position, radius, FireFx.Blast.FUEL, ROCKET_LOOK*float(Grades36.PLUME[projectile.grade]))
	if projectile.leader_gun:
		fire_fx._spill(projectile.position.slide(Vector3.UP),radius*.62,9.)
	# Each flight detonates once. Walkers and creatures both credit kill_count
	# synchronously, so a multi-target blast contributes exactly one hit.
	if kill_count > kills_before:
		hits_landed += 1
	rocket_fx.honeycomb(projectile.position, radius)
	camera_shake = maxf(camera_shake, 0.55)


func _show_loaded_round() -> void:
	if is_instance_valid(launcher):
		(launcher.get_node(^"Rocket") as Node3D).visible = ammo[Loadout.ROCKET] > 0


## Rank, supply timing and inventory. Shared by story, survival and extraction.
const Grades36 := preload("res://game/arsenal36.gd")
const K := CarrierGear.Kind
const S := Grades36.Source
const GUNS36 := {K.AK:Loadout.AR, K.M4A1:Loadout.M4A1, K.UZI:Loadout.DUAL_UZI, K.HMG:Loadout.HEAVY_MG, K.FLAME:Loadout.FLAME, K.SCOUT:Loadout.SCOUT, K.SWAT:Loadout.SWAT, K.ROCKET:Loadout.ROCKET}
var arsenal36 := Grades36.new()
var supply36 := preload("res://game/supply36.gd").new()
var armory_ui36 := preload("res://game/armory_ui36.gd").new()
var flame36 := preload("res://game/flame36.gd").new()
var ranks36 := {}
var legendary36 := {}
var supply_clock36 := 0.0
var nearby36 := {}
var carrier36: Node3D
var dragon_rounds36 := 0
var armor36 := 0
var flame_time36 := 0.0
var flame_reach36 := 0.0
var flame_tail_tick45 := 0.0
var suppressed36: AudioStreamPlayer
var leader_burst36:=0.

func _setup36()->void:
	arsenal36.setup(hash(str(random.seed)+"armory"))
	for layer in [supply36,flame36,armory_ui36]:
		add_child(layer)
		layer.setup(self)
	suppressed36=AudioStreamPlayer.new()
	suppressed36.bus=Mix32.GUNS
	suppressed36.stream=shot_voices[1].stream
	suppressed36.pitch_scale=.80
	suppressed36.volume_db=shot_voices[1].volume_db-11.0
	add_child(suppressed36)

func _gun_rank(gun:int)->int:
	return int(ranks36.get(gun,1))

func _gun_stat36(gun:int, rank:int)->String:
	if gun==Loadout.ROCKET:return ("Etki yarıçapı %.2f m"%[ROCKET_RADIUS*Grades36.BLAST[rank]]).replace(".",",")
	if gun==Loadout.FLAME:return ("Menzil %.1f m · %d yakıt"%[Grades36.REACH[rank],_mag36(gun,rank)]).replace(".",",")
	return ("Hasar %.1f · %d mermi%s"%[DAMAGE_POINTS[gun]*Grades36.POWER[rank],_mag36(gun,rank)," · −%d%% hız"%roundi((1.-HEAVY_MG_PACE)*100.) if gun==Loadout.HEAVY_MG else (" · Kalkan" if gun==Loadout.SWAT else "")]).replace(".",",")

func _mag36(gun:int, rank:int)->int:
	var size:=int(CAPACITY[gun])
	if gun!=Loadout.ROCKET:
		size=roundi(size*float(Grades36.MAG[rank]))
		if perks!=null:size=perks.capacity(size)
	return size

func _supply_site36()->Vector3:
	var rotation_start:=arsenal36.rng.randf_range(0.,TAU)
	for radius in [7.8,6.2,4.3,3.0]:
		for i in 18:
			var point:=player.position+Vector3.RIGHT.rotated(Vector3.UP,rotation_start+i*TAU/18.)*float(radius)
			point.y=0.
			if city and not Avenue.inside(point,1.1):continue
			if not can_reach_pickup(point) or (tower and not Tower.clear(player.position,point)):continue
			if encounters19.blocks(point) or not props.clear_at(point,1.1):continue
			if not camera.is_position_in_frustum(point+Vector3.UP):continue
			return point
	return Vector3.INF

func _offer36()->Dictionary:
	if is_instance_valid(carrier36) or supply36.busy() or not bonus_drops.is_empty() or ended or squad.leader_down:return {}
	return arsenal36.offer(supply_clock36,wave,boss19.enabled and mode=="survival")

func _advance36(delta:float)->void:
	supply36.advance(delta)
	leader_burst36=maxf(0.,leader_burst36-delta)
	if squad.leader_down or cinema.time>0. or waiting_relay or extracting:return
	supply_clock36+=delta
	if supply_clock36<arsenal36.due:return
	var event:=_offer36()
	if event.is_empty():return
	var source:=int(event.source)
	if source in [S.CACHE,S.AIR,S.BOSS]:
		var site:=_supply_site36()
		if not site.is_finite():
			arsenal36.due=supply_clock36+1.
			return
		if source==S.BOSS:
			_spawn_bonus(event.kind,site,null,3,"Lider")
			_show_feedback("Lider ödülü · Rütbe 3")
		else:
			supply36.deploy(site,source==S.AIR,event.kind,event.rank)
		arsenal36.confirm(supply_clock36)

func _open_supply36(at:Vector3, air:bool, kind:int, rank:int)->void:
	arsenal36.delivered(supply_clock36)
	armor36=mini(60,armor36+(35 if air else 20))
	grenades+=2 if air else 1
	if has_launcher:rocket_stock+=1
	if rifle_loadout==Loadout.M4A1:t40_rounds+=2
	for gun in [Loadout.HEAVY_SHOTGUN,rifle_loadout]:
		ammo[gun]=_capacity(gun)
	_spawn_bonus(kind,at,null,rank,"Hava ikmali" if air else "Askerî sandık")
	_show_feedback("Şarjörler doldu · Zırh %d · +%d bomba"%[armor36,2 if air else 1])

func _arm_carrier(enemy: Fighter, kind: int, rank:=1, elite:=false) -> void:
	var weapon := CarrierGear.equip(enemy.zombie_rig, kind)
	if weapon == null:return
	enemy.bonus = kind
	enemy.bonus_model = weapon
	enemy.cargo_rank=rank
	enemy.elite36=elite
	enemy.guard36=kind==K.SWAT
	if kind==K.HMG:enemy.hp=ceili(enemy.hp*1.75)
	if elite:
		CarrierGear.mark_elite(enemy.zombie_rig)
		enemy.hp=ceili(enemy.hp*2.5)
		enemy.pace*=1.13
	carrier36=enemy
	carriers_spawned+=1
	enemy.cargo_label=armory_ui36.mark(enemy,kind,rank,2.72,elite)

func _drop_carried36(enemy:Fighter)->void:
	if enemy.bonus==0:return
	_spawn_bonus(enemy.bonus,enemy.position,enemy.bonus_model,enemy.cargo_rank,"Elit" if enemy.elite36 else "Taşıyıcı")
	arsenal36.delivered(supply_clock36)
	if enemy==carrier36:carrier36=null
	enemy.guard36=false
	if is_instance_valid(enemy.cargo_label):enemy.cargo_label.queue_free()
	enemy.bonus=0
	enemy.bonus_model=null

func _get_nearby36()->Dictionary:
	if nearby36.is_empty() or supply36.can_open() or squad.leader_down:return {}
	var gun:=int(GUNS36[nearby36.kind])
	var old:=Loadout.ROCKET if gun==Loadout.ROCKET else rifle_loadout
	var rank:=int(nearby36.rank)
	var prev:=_gun_rank(old)
	return {"old_name":LOADOUT_NAMES[old],"old_rank":prev,"old_stat":_gun_stat36(old,prev),
		"name":LOADOUT_NAMES[gun],"rank":rank,"stat":_gun_stat36(gun,rank),
		"source":nearby36.source,"life":DROP_LIFE-float(nearby36.age),
		"swap":has_rifle if gun!=Loadout.ROCKET else has_launcher,"boss":nearby36.boss}

func _interact36()->bool:
	if ended or squad.leader_down or player.hp<=0:return false
	if supply36.can_open():
		supply36.open()
		return true
	if nearby36.is_empty() or not bonus_drops.has(nearby36):return false
	var entry:=nearby36
	var at:Vector3=entry.node.global_position
	if not _close36(at):return false
	nearby36={}
	bonus_drops.erase(entry)
	entry.node.queue_free()
	var incoming:=int(GUNS36[entry.kind])
	if incoming!=Loadout.ROCKET and has_rifle:
		var old_kind:=int(GUNS36.find_key(rifle_loadout))
		var old_rank:=_gun_rank(rifle_loadout)
		var old_boss:=bool(legendary36.get(rifle_loadout,false))
		_spawn_bonus(old_kind,at,null,old_rank,"Bıraktığın silah",int(ammo[rifle_loadout]),old_boss)
		# A swap must not refresh the timer or duplicate underbarrel rounds.
		bonus_drops.back().age=entry.age
	_collect_bonus(entry.kind,at,entry.rank,entry.rounds,entry.boss)
	return true

func _close36(point:Vector3)->bool:
	if player.position.distance_squared_to(point)>=PICKUP_REACH*PICKUP_REACH:return false
	if city and not Avenue.clear(player.position,point):return false
	if tower and not Tower.clear(player.position,point):return false
	if glacier and not Glacier.clear(player.position,point):return false
	return true


func _story_goal36()->bool:
	if mode!="story":return false
	if is_instance_valid(rifle_drop) and player.position.distance_to(rifle_drop.position)<1.65:return true
	if extracting and player.position.distance_to(EXTRACTION)<1.8:return true
	return waiting_relay and not relays.is_empty() and player.position.distance_to(_relay_for_wave())<1.5

## The carrier's weapon falls where it died and waits on a ring to be walked over.
func _spawn_bonus(kind: int, location: Vector3, carried: Node3D,rank:=1,source:="Taşıyıcı",rounds:=-1,boss:=false) -> void:
	var drop := Node3D.new()
	drop.position = Vector3(location.x, ProjectileFX.FLOOR_Y, location.z)
	add_child(drop)
	var model := carried
	if is_instance_valid(model):
		CarrierGear.release_shield(model)
		model.reparent(drop, true)
	else:
		if kind==K.AK:
			model=_weapon_model(drop,true)
		else:
			model=CarrierGear.build_weapon(kind)
			drop.add_child(model)
		model.scale = Vector3.ONE * CarrierGear.WEAPON_SCALE
		model.position.y = 1.4
	var release := model.global_transform
	if city:
		var source_at:=Vector3(location.x,0.,location.z)
		var resting:=Avenue.step(source_at,release.origin)
		release.origin=Vector3(resting.x,release.origin.y,resting.z)
	elif glacier:
		release.origin = Glacier.step(player.position,release.origin)
	elif tower:
		release.origin = Tower.step(player.position,release.origin)
	elif court != null:
		release.origin = court.step(court.center, release.origin)
	elif grove:
		release.origin = Grove.step(Grove.START, release.origin)
	elif frost:
		# A carrier can still be approaching from the unplayable ends of the wall.
		release.origin = _frost_step(Vector3.ZERO, release.origin)
	drop.global_position = Vector3(release.origin.x, drop.global_position.y, release.origin.z)
	model.global_transform = release
	# Fall flat: the tube on its side, the grenade on its flank.
	var start_rotation := model.quaternion
	var long_gun := kind != CarrierGear.Kind.GRENADE
	var length := -model.basis.z if long_gun else model.basis.y
	if long_gun and not is_instance_valid(carried):
		# Show the profile of stowed/swapped weapons. Actual falls keep the carrier's heading.
		length = camera.global_basis.x - 0.3 * camera.global_basis.z
	if Vector2(length.x, length.z).length_squared() < 0.001:
		length = model.basis.x
	var yaw := atan2(-length.x, -length.z)
	var rest_rotation := Quaternion(Vector3.UP, yaw) * (Quaternion(Vector3.BACK, PI * 0.5) if long_gun else Quaternion(Vector3.RIGHT, -PI * 0.5))
	var start_y := model.position.y
	var model_scale := model.scale
	var settle := func(progress: float) -> void:
		model.quaternion = start_rotation.slerp(rest_rotation, progress)
		model.scale = model_scale
		var floor := _lowest_point(model)
		model.position.y = floor + maxf(0.0, start_y - floor) * (1.0 - progress * progress)
	var drop_time := maxf(0.12, sqrt(2.0 * maxf(0.0, start_y) / 9.8))
	var fall := model.create_tween()
	fall.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	fall.tween_method(settle, 0.0, 1.0, drop_time)
	var color:Color=Grades36.TINT[rank]
	var glow := _mesh(drop, CarrierGear.pickup_ring(), Vector3(0, 0.014, 0), Vector3.ONE, _material(color, true))
	glow.rotation.y = yaw
	var special:=boss or source=="Lider"
	armory_ui36.mark(drop,kind,rank,1.05,special)
	bonus_drops.append({"node":drop,"kind":kind,"ring":glow,"age":0.,"rank":rank,"rounds":rounds,"source":source,"boss":special})


# How far below its origin a model reaches, in its parent's frame: what it rests on.
func _lowest_point(model: Node3D) -> float:
	var lowest := 0.0
	var attitude := Transform3D(model.basis, Vector3.ZERO)
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		var local := model.global_transform.affine_inverse() * mesh.global_transform
		var bounds: AABB = (attitude * local) * mesh.get_aabb()
		lowest = minf(lowest, bounds.position.y)
	return -lowest


func _tend_bonus_drops(delta: float) -> void:
	nearby36={}
	var best:=PICKUP_REACH*PICKUP_REACH
	for i in range(bonus_drops.size()-1,-1,-1):
		var entry:=bonus_drops[i]
		var drop:Node3D=entry.node
		entry.age+=delta
		var left:float=DROP_LIFE-entry.age
		if left<=0. or not is_instance_valid(drop):
			bonus_drops.remove_at(i)
			if is_instance_valid(drop):drop.queue_free()
			continue
		entry.ring.scale=Vector3.ONE*(1.+.08*sin(entry.age*5.))
		entry.ring.visible=left>6.0 or fposmod(entry.age*4.,1.)<.6
		var at:=drop.global_position
		if player.hp<=0 or squad.leader_down or not _close36(at):continue
		var kind:=int(entry.kind)
		if kind in [K.GRENADE,K.DRAGON] or (kind==K.ROCKET and has_launcher and _gun_rank(Loadout.ROCKET)>=int(entry.rank) and not entry.boss):
			bonus_drops.remove_at(i)
			_collect_bonus(kind,at,entry.rank,entry.rounds,entry.boss)
			drop.queue_free()
			continue
		var gap:=player.position.distance_squared_to(at)
		if gap<best:
			best=gap
			nearby36=entry

func _collect_bonus(kind:int,_at:Vector3,rank:=1,rounds:=-1,boss:=false)->void:
	if kind==K.ROCKET:
		var already:=has_launcher
		var current:=_gun_rank(Loadout.ROCKET) if already else 0
		if not already:ammo[Loadout.ROCKET]=0
		rocket_stock+=ROCKET_PICKUP
		if ammo[Loadout.ROCKET]==0 and rocket_stock>0:
			ammo[Loadout.ROCKET]=1
			rocket_stock-=1
		has_launcher=true
		ranks36[Loadout.ROCKET]=maxi(current,rank)
		legendary36[Loadout.ROCKET]=boss or (already and legendary36.get(Loadout.ROCKET,false))
		if not already or rank>current:
			_set_weapon(2)
			if Input.is_action_pressed("fire"):fire_lock=true
		_show_loaded_round()
		_show_feedback("RPG-7 · R%d · %d roket"%[_gun_rank(Loadout.ROCKET),ammo[Loadout.ROCKET]+rocket_stock])
	elif kind==K.GRENADE:
		var count:=GRENADE_PICKUP+rank-1
		grenades+=count
		_show_feedback("El bombası +%d · G ile fırlat"%count)
	elif kind==K.DRAGON:
		dragon_rounds36+=4+4*rank
		ranks36[Loadout.HEAVY_SHOTGUN]=maxi(rank,_gun_rank(Loadout.HEAVY_SHOTGUN))
		_show_feedback("SPAS-12 · R%d · %d Dragon’s Breath"%[_gun_rank(Loadout.HEAVY_SHOTGUN),dragon_rounds36])
	else:
		_take_rifle(kind,rank,rounds,boss)
		_show_feedback("%s · R%d"%[CarrierGear.TAKE_NOTES[kind],rank])
	if is_instance_valid(reload_sound) and reload_delay<=0.:
		reload_sound.stream=CombatAudio.reload_clip(kind not in [K.GRENADE,K.ROCKET,K.DRAGON])
		reload_sound.pitch_scale=1.25
		reload_sound.play()

func _take_rifle(kind:int,rank:=1,rounds:=-1,boss:=false)->void:
	var gun:=int(GUNS36[kind])
	rifle_loadout=gun
	has_rifle=true
	holster_reload=0.
	ranks36[gun]=clampi(rank,1,3)
	legendary36[gun]=boss
	ammo[gun]=_capacity(gun) if rounds<0 else mini(rounds,_capacity(gun))
	if gun==Loadout.M4A1 and rounds<0:t40_rounds+=T40_PICKUP
	_silence_bursts()
	_set_weapon(1)
	if Input.is_action_pressed("fire"):fire_lock=true

func _leader_impact36(point:Vector3,direct:Fighter)->void:
	leader_burst36=.29
	var center:=point.slide(Vector3.UP)
	if fire_fx.sprites.size()<fire_fx.MAX_SPRITES-6:
		fire_fx.explosion(center,.98,FireFx.Blast.EMBER)
	for other in enemies.duplicate():
		if other==direct or other.position.distance_squared_to(center)>2.25:continue
		if tower and not Tower.clear(center,other.position):continue
		if glacier and not Glacier.clear(center,other.position):continue
		var offset:Vector3=other.position+Vector3.UP-point
		if not _surface_contact(point,offset.normalized(),offset.length()).is_empty():continue
		other.hp-=roundi(_walker_health()*.42)
		if other.hp<=0:_kill(other,offset.normalized())

func _blast_scale36(rank:int)->float:
	return float(Grades36.BLAST[rank])

func _jet36(delta:float,firing:bool)->void:
	var rank:=_gun_rank(Loadout.FLAME)
	if not firing:
		flame_reach36=0.
		flame_time36=0.
		flame36.advance(delta,false,Vector3.ZERO,Vector3.FORWARD,0.,rank)
		if not ended and fall_time42<0.:_tick_flame45(delta,false)
		return
	var muzzle:=_shot_origin(_weapon_muzzle())
	var heading:=aim
	if aiming_at_cursor:
		var target:=weapon_target
		if aiming_at_empty_space:
			var pixel:=camera.unproject_position(target)
			var ray:=camera.project_ray_normal(pixel)
			var org:=camera.project_ray_origin(pixel)
			target=org+ray*((muzzle.y-org.y)/minf(ray.y,-.0001))
		heading=muzzle.direction_to(target)
		if heading.dot(aim)<.2:heading=aim
	heading.y=clampf(heading.y,-.18,.08)
	heading=heading.normalized()
	var reach:=float(Grades36.REACH[rank])
	flame_reach36=minf(reach,flame_reach36+delta*flame36.SPEED)
	var contact:=_surface_contact(muzzle,heading,flame_reach36)
	var limit:=flame_reach36 if contact.is_empty() else muzzle.distance_to(contact.position)
	flame_time36-=delta
	var charged:=flame_time36<=0.
	if charged:
		flame_time36+=.1
		ammo[loadout]-=1
		shots_fired+=1
		recoil=.18
		flame36.begin_charge(float(Grades36.POWER[rank])*(perks.damage_scale() if perks!=null else 1.))
	flame36.advance(delta,true,muzzle,heading,limit,rank)
	_tick_flame45(delta,charged)
	if charged and ammo[loadout]==0:_start_reload()

# Released fuel stays on its own contact clock, including when a new burst
# begins in another direction. A paid tick handles both fronts in one pass.
func _tick_flame45(delta:float,charged:bool)->void:
	if not charged and not flame36.has_tail_heat():
		flame_tail_tick45=0.
		return
	flame_tail_tick45-=delta
	if not charged and flame_tail_tick45>.000001:return
	flame_tail_tick45=1./30.
	_resolve_flame45()

# Track contact on the fuel that was paid for at launch. No extra ammunition,
# hits or repeated damage to the same target from an already processed charge.
func _flame_contact45(packet, target:Object, score_hit:bool)->bool:
	var id:=target.get_instance_id()
	var source=packet.source
	if source.contacts.has(id):return false
	source.contacts[id]=true
	if score_hit and not source.landed:
		source.landed=true
		hits_landed+=1
		if hud_fx!=null:hud_fx.hit(false,false)
	return true

func _resolve_flame45()->void:
	var impact:=flame36.hit_contact()
	if impact!=null and props.owns(impact.contact.collider) and _flame_contact45(impact,impact.contact.collider,false):
		props.shot(impact.contact.collider,impact.contact.position,impact.axis,2.)
	for enemy in enemies.duplicate():
		if not is_instance_valid(enemy) or enemy.hp<=0:continue
		var center:Vector3=enemy.global_position+Vector3.UP*(.55 if enemy.crawling else 1.1)
		var packet:=flame36.hot_packet(center,enemy.bulk)
		if packet==null or not _in_jet36(packet.origin,packet.axis,packet.limit,packet.spread,center,enemy.bulk):continue
		if not _flame_contact45(packet,enemy,true):continue
		# A sustained jet weakens the target but cannot skip or extend its burn.
		enemy.hp=maxi(1,enemy.hp-maxi(1,roundi(_walker_health()*.22*packet.source.damage_scale)))
		_ignite38(enemy)
	for animal in creatures.living.duplicate():
		if not is_instance_valid(animal):continue
		var center:Vector3=animal.global_position+Vector3.UP*.73
		var packet:=flame36.hot_packet(center,1.)
		if packet!=null and _in_jet36(packet.origin,packet.axis,packet.limit,packet.spread,center,1.):
			if not _flame_contact45(packet,animal,true):continue
			creatures.hurt(animal,.24*packet.source.damage_scale,packet.axis,center)

func _in_jet36(from:Vector3,dir:Vector3,limit:float,spread:float,point:Vector3,bulk:float)->bool:
	var gap:=point-from
	var dist:=gap.dot(dir)
	if dist<-.45 or dist>limit+.04:return false
	var radius:=.50*bulk+maxf(0.,dist)*spread
	var across:=gap-dir*dist
	across.y*=.48
	if across.length_squared()>radius*radius:return false
	if glacier:return Glacier.clear(from,point)
	if tower and not Tower.clear(from,point):return false
	return _surface_contact(from,gap.normalized(),gap.length()).is_empty()


## Holding the grenade key shows where it will land; letting go throws it.
func _process_grenade_input(delta: float) -> void:
	grenade_delay = maxf(0.0, grenade_delay - delta)
	if not InputMap.has_action("throw_grenade"):
		return
	t40_delay = maxf(0.0, t40_delay - delta)
	var launcher_up := selected_weapon == 1 and loadout == Loadout.M4A1 and not ended
	if launcher_up and InputMap.has_action("underbarrel") and Input.is_action_just_pressed("underbarrel"):
		_fire_t40()
	var throwing := Input.is_action_pressed("throw_grenade")
	var held := throwing and grenades > 0 and not ended
	if held:
		grenade_aiming = true
	elif grenade_aiming:
		grenade_aiming = false
		if grenades > 0 and grenade_delay <= 0.0:
			_throw_grenade(_grenade_aim_point())


func _grenade_aim_point() -> Vector3:
	var target := _rocket_aim_point()
	target.y = ProjectileFX.FLOOR_Y
	var from := player.global_position
	var offset := Vector2(target.x - from.x, target.z - from.z)
	if offset.length() > GRENADE_RANGE:
		offset = offset.normalized() * GRENADE_RANGE
	return Vector3(from.x + offset.x, ProjectileFX.FLOOR_Y, from.z + offset.y)


func _throw_grenade(target: Vector3) -> void:
	grenades -= 1
	grenade_delay = GRENADE_INTERVAL
	var heading := Vector3(target.x - player.global_position.x, 0.0, target.z - player.global_position.z)
	heading = heading.normalized() if heading.length_squared() > 0.01 else -player.global_basis.z
	var start := player.global_position + Vector3.UP * 2.5 + heading * 0.5 + heading.cross(Vector3.UP) * -0.35
	var node := Grenade.armed()
	node.scale = Vector3.ONE * GRENADE_SCALE
	add_child(node)
	node.global_position = start
	var across := Vector2(target.x - start.x, target.z - start.z).length()
	var time := clampf(across / 13.0, 0.42, 1.05)
	var velocity := (target - start) / time
	velocity.y += 0.5 * GRENADE_GRAVITY * time
	thrown.append({"node": node, "velocity": velocity, "fuse": GRENADE_FUSE, "axis": heading.cross(Vector3.UP).normalized()})
	if is_instance_valid(player.mocap):
		player.mocap.kick = -0.32
	if is_instance_valid(throw_voice):
		throw_voice.play()


# Grenades arc, bounce and roll until their fuse runs out.
func _process_thrown(delta: float) -> void:
	for entry in thrown.duplicate():
		var node: Node3D = entry.node
		var velocity: Vector3 = entry.velocity
		velocity.y -= GRENADE_GRAVITY * delta
		var at := node.global_position + velocity * delta
		if city:
			var block:=Avenue.contact(node.global_position,at)
			if not block.is_empty():
				var face:Vector3=block.normal
				at=block.position+face*.045
				if velocity.dot(face)<0.: velocity=velocity.bounce(face)*.59
		elif glacier and not Glacier.clear(node.global_position, at):
			# Slide to the local ice boundary. A mountain is not the tower's circular shaft.
			var safe := Glacier.step(node.global_position, at)
			var face := (safe - at).slide(Vector3.UP).normalized()
			at = safe
			if velocity.dot(face) < 0.: velocity = velocity.bounce(face) * .59
		elif tower and not Tower.clear(node.global_position,at):
			var n := at.slide(Vector3.UP).normalized()
			at = n*10.08+Vector3.UP*at.y
			if velocity.dot(n)<0.: velocity = velocity.bounce(n)*.59
		var rest := ProjectileFX.FLOOR_Y + Grenade.RADIUS * GRENADE_SCALE
		if at.y < rest:
			at.y = rest
			if velocity.y < -2.5:
				velocity = Vector3(velocity.x * 0.42, -velocity.y * 0.3, velocity.z * 0.42)
				if is_instance_valid(bounce_voice):
					bounce_voice.pitch_scale = random.randf_range(0.9, 1.15)
					bounce_voice.play()
				landing_fx.impact(at)
			else:
				velocity.y = 0.0
				velocity.x *= exp(-3.5 * delta)
				velocity.z *= exp(-3.5 * delta)
		node.global_position = at
		var flat := Vector2(velocity.x, velocity.z).length()
		node.rotate(entry.axis, -flat * delta / (Grenade.RADIUS * GRENADE_SCALE) * (1.0 if at.y <= rest + 0.001 else 0.45))
		entry.velocity = velocity
		entry.fuse -= delta
		entry.wisp = float(entry.get("wisp", 0.0)) + delta
		if entry.wisp > 0.045:
			entry.wisp = 0.0
			rocket_fx.fuse_wisp(at + node.global_basis.y.normalized() * 0.07 * GRENADE_SCALE, GRENADE_SCALE / 2.4)
		if entry.fuse <= 0.0:
			thrown.erase(entry)
			_detonate_grenade(at, node)


func _detonate_grenade(at: Vector3, node: Node3D, grade:=1, hand:=true) -> void:
	node.queue_free()
	var center := Vector3(at.x, ProjectileFX.FLOOR_Y, at.z)
	var radius := GRENADE_RADIUS * _blast_scale36(grade)
	_explode(center, radius, FireFx.Blast.FUEL, GRENADE_LOOK * float(Grades36.PLUME[grade]))
	rocket_fx.honeycomb(center, radius)
	if hand and not ended:
		var payload := Projectile.new()
		payload.fragment = true
		payload.grade = grade
		payload.pellet_count = 1
		fragments38.burst(self, center, radius, payload)
	camera_shake = maxf(camera_shake, 0.42)


## The T40 fires one 40 mm round from under the M4A1's barrel toward the aim point, in a flat arc.
func _fire_t40() -> void:
	if t40_rounds <= 0 or t40_delay > 0.0 or reload_delay > 0.0:
		return
	var rifle_node: Node3D = rifle_models.get(Loadout.M4A1)
	if not is_instance_valid(rifle_node):
		return
	t40_rounds -= 1
	t40_delay = T40_INTERVAL
	var mouth := rifle_node.get_node(^"LauncherMuzzle") as Node3D
	var start := _shot_origin(mouth.global_position)
	# Use the shared cursor point before applying this mode's own range.
	var target := _rocket_aim_point()
	var flat := Vector2(target.x - start.x, target.z - start.z)
	if flat.length() > T40_RANGE:
		flat = flat.normalized() * T40_RANGE
	elif flat.length() < ROCKET_MIN_RANGE:
		var ahead := -muzzle_marker.global_basis.z
		flat = (flat.normalized() if flat.length() > 0.2 else Vector2(ahead.x, ahead.z).normalized()) * ROCKET_MIN_RANGE
	target = Vector3(start.x + flat.x, ProjectileFX.FLOOR_Y, start.z + flat.y)
	var time := maxf(0.12, flat.length() / T40_SPEED)
	var velocity := (target - start) / time
	velocity.y += 0.5 * T40_GRAVITY * time
	var round := HeavyWeapons.t40_round()
	round.scale = Vector3.ONE * T40_SCALE
	add_child(round)
	round.global_position = start
	round.look_at(start + velocity, Vector3.UP)
	t40_flying.append({"node": round, "grade":_gun_rank(loadout), "velocity": velocity, "age": 0.0, "wisp": 0.0})
	if is_instance_valid(t40_voice):
		t40_voice.pitch_scale = random.randf_range(0.95, 1.05)
		t40_voice.play()
	combat_glow.shot_fired(false)
	gun_vfx.fire_muzzle(start, velocity.normalized(), false, mouth, false)
	if is_instance_valid(player.mocap):
		player.mocap.kick = minf(player.mocap.kick + 0.3, 0.32)
	recoil = 1.0
	camera_shake = maxf(camera_shake, 0.12)


# Rounds in flight burst on the first walker or animal they reach, or on the ground.
func _process_t40(delta: float) -> void:
	for entry in t40_flying.duplicate():
		var node: Node3D = entry.node
		if not is_instance_valid(node):
			t40_flying.erase(entry)
			continue
		var velocity: Vector3 = entry.velocity
		velocity.y -= T40_GRAVITY * delta * (power_ups.projectile_time(velocity.length(), true) if power_ups != null else 1.0)
		var step: float = delta * (power_ups.projectile_time(velocity.length(), true) if power_ups != null else 1.0)
		var from := node.global_position
		var at: Vector3 = from + velocity * step
		entry.velocity = velocity
		entry.age = float(entry.age) + step
		node.global_position = at
		if velocity.length_squared() > 0.01:
			node.look_at(at + velocity, Vector3.UP)
		entry.wisp = float(entry.wisp) + step
		if entry.wisp > 0.03:
			entry.wisp = 0.0
			rocket_fx.fuse_wisp(at, 0.9)
		var struck: bool = (city and not Avenue.clear(from,at)) or (glacier and not Glacier.clear(from,at)) or (tower and not Tower.clear(from,at)) or at.y <= ProjectileFX.FLOOR_Y + 0.05 or float(entry.age) > 3.0
		if not struck and float(entry.age) > 0.05:
			for enemy: Fighter in enemies:
				var body := enemy.global_position
				if at.y < body.y + 2.4 and Vector2(at.x - body.x, at.z - body.z).length() < HIT_RADIUS + 0.12:
					struck = true
					break
		if struck:
			t40_flying.erase(entry)
			_detonate_grenade(Vector3(at.x, maxf(at.y, ProjectileFX.FLOOR_Y), at.z), node, int(entry.get("grade",1)), false)


## Shows the gun that sits in the rifle slot: the AK-47, the M4A1 with its T40, the heavy machine
## gun, or a pair of Uzis held out at arm's length, one in each hand.
func _show_rifle_model() -> void:
	var mocap := player.mocap
	if not is_instance_valid(mocap):
		return
	var holder := mocap.rifle_muzzle
	var wanted := rifle_loadout
	if wanted != Loadout.AR and not rifle_models.has(wanted):
		var made: Node3D
		match wanted:
			Loadout.FLAME,Loadout.SWAT,Loadout.SCOUT:
				made=CarrierGear.player_weapon(GUNS36.find_key(wanted))
				holder.add_child(made)
			Loadout.M4A1:
				made = HeavyWeapons.m4a1()
				holder.add_child(made)
			Loadout.HEAVY_MG:
				made = HeavyWeapons.heavy_mg()
				holder.add_child(made)
			_:
				made = _uzi_frame(mocap, false)
				left_uzi = _uzi_frame(mocap, true)
		rifle_models[wanted] = made
	for kind in rifle_models:
		(rifle_models[kind] as Node3D).visible = kind == wanted and (kind != Loadout.DUAL_UZI or selected_weapon == 1)
	var ak := holder.get_node_or_null(^"AK47") as Node3D
	if ak != null:
		ak.visible = wanted == Loadout.AR
	var dual := wanted == Loadout.DUAL_UZI and selected_weapon == 1
	if is_instance_valid(left_uzi):
		left_uzi.visible = dual
	if dual:
		mocap.hold_dual(rifle_models[Loadout.DUAL_UZI], left_uzi)
		muzzle_marker = (rifle_models[Loadout.DUAL_UZI] as Node3D).get_node(^"Muzzle")
	else:
		mocap.hold_dual(null, null)


# One Uzi in a frame whose origin is the wrist, laid out as the right hand holds the rifle (from
# the weapon mount); the left one is the mirror image.
func _uzi_frame(mocap: MocapHero, left: bool) -> Node3D:
	var mount: Node3D = mocap.weapon_mount
	var frame := Node3D.new()
	frame.name = "LeftUzi" if left else "RightUzi"
	mount.add_child(frame)
	var wrist := mount.transform.affine_inverse() * Vector3.ZERO
	if left:
		wrist.x = -wrist.x
	var muzzle_at: Vector3 = RIFLE_MUZZLES[Loadout.DUAL_UZI] - wrist
	var gun := HeavyWeapons.uzi()
	gun.position = muzzle_at
	frame.add_child(gun)
	var muzzle := Node3D.new()
	muzzle.name = "Muzzle"
	muzzle.position = muzzle_at
	frame.add_child(muzzle)
	return frame


## Picking up a rifle-slot bonus weapon: it replaces the gun in that slot, comes loaded and goes
## straight into the hands. The M4A1 brings T40 rounds with it.
# Rockets and barrels: kills walkers and animals in reach, hurts the player, throws props.
func _explode(center: Vector3, radius: float, kind: int, look := -1.0, artillery := false) -> void:
	if tower and center.slide(Vector3.UP).length_squared()<100.21:
		center=center.slide(Vector3.UP).normalized()*10.012+Vector3.UP*center.y
	damaged_scene.blast(self, center, radius)
	if squad.active: squad.blast(self, center, radius)
	var ground := Vector2(center.x, center.z)
	for enemy: Fighter in enemies.duplicate():
		var at := enemy.global_position
		if ground.distance_to(Vector2(at.x, at.z)) <= radius and (not tower or Tower.clear(center,at)) and (not city or Avenue.clear(center,at)) and (not glacier or Glacier.clear(center,at)):
			if boss19.absorb_blast(enemy): continue
			_kill(enemy, (at - center + Vector3.UP * 0.1).normalized(), at)
	creatures.blast(center, radius)
	props.blast(center, radius)
	var player_at := player.global_position
	var distance := ground.distance_to(Vector2(player_at.x, player_at.z))
	if distance < radius and (not tower or Tower.clear(center,player_at)) and (not city or Avenue.clear(center,player_at)) and (not glacier or Glacier.clear(center,player_at)):
		_damage_player(maxi(1, roundi(45.0 * (1.0 - distance / radius))))
	combat_glow.impact(center, Vector3.UP, &"stone")
	projectile_fx.surface_impact(center, Vector3.UP, &"stone", true, frost or tower or glacier or city or map_id=="citadel")
	if artillery:
		power_ups.artillery_impact39(center)
	else:
		_play_blast(center, 0.0)
	for heading in 3:
		_add_sparks(to_local(center) + Vector3.UP * 0.4, Vector3(1, 0, 0).rotated(Vector3.UP, heading * TAU / 3.0), 10)
	fire_fx.explosion(center, radius if look < 0.0 else look, kind)


func _barrel_blast(center: Vector3, radius: float) -> void:
	if ended:
		return
	_explode(center, radius, FireFx.Blast.FUEL)
	camera_shake = maxf(camera_shake, 0.5)


const PROP_COUNT := 9

# Barrels, drums and crates around the arena, clear of the player and the wagon.
func _scatter_props() -> void:
	for index in PROP_COUNT:
		var kind := PhysicsProps.Kind.BARREL if index % 3 == 0 else (PhysicsProps.Kind.CRATE if index % 3 == 1 else PhysicsProps.Kind.DRUM)
		for attempt in 12:
			var at := Vector3(random.randf_range(-ARENA.x * 0.42, ARENA.x * 0.42), 0.0, random.randf_range(-ARENA.y * 0.36, ARENA.y * 0.36))
			if is_finite(projectile_surfaces.shore_z) and at.z < projectile_surfaces.shore_z + 2.0:
				continue
			if at.distance_to(player.position) < 5.0 or not props.clear_at(at, 1.6):
				continue
			if wagon != null and _wagon_box(1.0).has_point(Vector3(at.x, wagon.position.y, at.z)):
				continue
			props.spawn(kind, at)
			# A cluster: a second prop leaning beside some of them.
			if index % 2 == 0:
				props.spawn(PhysicsProps.Kind.DRUM if kind == PhysicsProps.Kind.BARREL else kind, at + Vector3(random.randf_range(0.7, 0.9), 0.0, random.randf_range(-0.4, 0.4)))
			break


func _surface_contact(start: Vector3, direction: Vector3, step: float) -> Dictionary:
	var contact := {}
	if tower and start.x*start.x+start.z*start.z<100.0 and start.y<16.:
		var normal := start.slide(Vector3.UP).normalized()
		return {"position":normal*10.01+Vector3.UP*start.y,"normal":normal,"surface":&"stone"}
	if direction.y < -0.0001:
		var floor_distance := maxf(0.0, (start.y - ProjectileFX.FLOOR_Y) / -direction.y)
		if floor_distance <= step:
			step = floor_distance
			var point := start + direction * step
			contact = {"position": point, "normal": Vector3.UP, "surface": &"stone" if tower or city else projectile_surfaces.floor_at(point)}
	if step <= 0.0:
		return contact
	if city:
		var block := Avenue.contact(start,start+direction*step)
		return contact if block.is_empty() else block
	if glacier:
		# Use the same exact segment test as movement. Only the final segment
		# against a mountain needs refinement for impact placement.
		if not Glacier.clear(start,start+direction*step):
			var lo := 0.0
			var hi := step
			for i in 11:
				var mid := (lo+hi)*.5
				if Glacier.clear(start,start+direction*mid):
					lo=mid
				else:
					hi=mid
			return {"position":start+direction*lo,"normal":-direction,"surface":&"stone"}
		return contact
	var ray := PhysicsRayQueryParameters3D.create(start, start + direction * step, ProjectileSurfaces.LAYER)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		contact = {"position": hit.position, "normal": hit.normal, "surface": hit.collider.get_meta(&"projectile_surface", ProjectileSurfaces.STONE), "collider": hit.collider}
	return contact


func _strike_surface(projectile: Projectile, normal: Vector3, surface: StringName) -> bool:
	var point := projectile.position
	var outgoing := projectile.direction.bounce(normal).normalized()
	var incidence := -projectile.direction.dot(normal)
	var hard := surface != ProjectileSurfaces.EARTH
	var had_tracer := projectile.tracer != null
	_finish_tracer(projectile)
	if projectile.loadout == Loadout.TURRET or not hard or projectile.ricocheted or incidence <= 0.025 or incidence >= 0.57 or projectile.reach - projectile.traveled <= RICOCHET_OFFSET:
		return false
	projectile.ricocheted = true
	projectile.direction = outgoing
	projectile.speed *= RICOCHET_SPEED
	projectile.reach = minf(projectile.reach, projectile.traveled + RICOCHET_REACH)
	projectile.position = point + normal * RICOCHET_OFFSET
	projectile.segment_origin = projectile.position
	if had_tracer:
		projectile.tracer = projectile_fx.add_tracer(projectile.position, false, false, projectile.dragon, float(projectile.pellet*7))
		if projectile.pellet == 0 and not (_is_shotgun(projectile.loadout) or _is_rifle(projectile.loadout)):
			combat_glow.begin_projectile(projectile.tracer.get_instance_id(), projectile.position, outgoing, projectile.pellet_count == 1, false)
	return true


func _finish_tracer(projectile: Projectile) -> void:
	if projectile.tracer != null:
		combat_glow.end_projectile(projectile.tracer.get_instance_id())
		var fade := 0.115 if _is_shotgun(projectile.loadout) or _is_rifle(projectile.loadout) else ProjectileFX.TRACER_FADE
		if projectile.dragon:
			fade = .29
			projectile.tracer.anchor = null
		effects.append({"node": projectile.tracer, "time": fade, "duration": fade, "kind": "tracer"})
		projectile.tracer = null


func _hit_center(enemy: Fighter) -> Vector3:
	if is_instance_valid(enemy.zombie_rig):
		var segments := enemy.zombie_rig.torso_segment()
		if segments.size() == 2:
			return (segments[0] + segments[1]) * 0.5
	if enemy.crawling:
		return enemy.to_global(Vector3(0.0, 0.47, -0.22))
	return enemy.global_position + Vector3.UP * 1.34


func _head_target(enemy: Fighter) -> Transform3D:
	if is_instance_valid(enemy.zombie_rig):
		return enemy.zombie_rig.head_target()
	if is_instance_valid(enemy.visual_actor) and enemy.visual_actor.visible:
		return enemy.visual_actor.call("head_target")
	var basis := enemy.body.global_basis.orthonormalized()
	var center := enemy.body.to_global(Vector3(0.0, 1.43, -0.065))
	return Transform3D(basis, center)


func _body_interval(origin: Vector3, direction: Vector3, enemy: Fighter) -> Vector2:
	var radius := HIT_RADIUS if enemy.officer else WALKER_RADIUS
	if is_instance_valid(enemy.zombie_rig):
		var segments := enemy.zombie_rig.torso_segment()
		if segments.size() == 2:
			var heavy := enemy.zombie_rig.body_type == 2
			return ShotGeometry.segment_interval(origin, direction, segments, radius * (1.33 if heavy else 0.92) * enemy.bulk, (0.39 if heavy else 0.29) * enemy.bulk, 0.13 * enemy.bulk, enemy.global_basis.x)
	var radii := Vector3(radius, TORSO_HALF_HEIGHT, 0.32)
	if enemy.crawling:
		radii = Vector3(radius, 0.31, 0.58)
	var axes := enemy.global_basis.orthonormalized().transposed()
	return ShotGeometry.ellipsoid_interval(axes * (origin - _hit_center(enemy)), axes * direction, radii)


func _shot_interval(origin: Vector3, direction: Vector3, enemy: Fighter) -> Vector3:
	# Reject distant rays before reading the animated hit volumes.
	var relative := enemy.global_position + Vector3.UP - origin
	var along := maxf(0.0, relative.dot(direction))
	if (relative - direction * along).length_squared() > 9.0:
		return Vector3(INF, INF, HitRegion.TORSO)
	var torso := _body_interval(origin, direction, enemy)
	var closest := Vector3(torso.x, torso.y, HitRegion.TORSO)
	var head := _head_target(enemy)
	var head_radii := (Vector3(0.15, 0.18, 0.17) if enemy.officer else Vector3(0.14, 0.17, 0.16)) * enemy.bulk
	if not is_instance_valid(enemy.zombie_rig):
		head_radii *= 1.26
	var axes := head.basis.transposed()
	var skull := ShotGeometry.ellipsoid_interval(axes * (origin - head.origin), axes * direction, head_radii)
	if skull.x < closest.x:
		closest = Vector3(skull.x, skull.y, HitRegion.HEAD)
	for side in [-1, 1]:
		if enemy.missing_leg != side:
			var calf_width := (0.18 if enemy.officer else 0.15) * enemy.bulk
			var calf := ShotGeometry.segment_interval(origin, direction, _leg_segment(enemy, side), calf_width, calf_width, 0.10)
			if is_instance_valid(enemy.zombie_rig):
				var joints := enemy.zombie_rig.limb_segment(&"left_foot" if side < 0 else &"right_foot")
				var foot := ShotGeometry.segment_interval(origin, direction, joints, 0.11, 0.095, 0.05)
				if foot.x < calf.x:
					calf = foot
			if calf.x < closest.x:
				closest = Vector3(calf.x, calf.y, side)
		var thigh_width := (0.18 if enemy.officer else 0.16) * enemy.bulk
		var thigh := ShotGeometry.segment_interval(origin, direction, _thigh_segment(enemy, side), thigh_width, thigh_width, 0.025)
		if thigh.x < closest.x:
			closest = Vector3(thigh.x, thigh.y, HitRegion.LEFT_THIGH if side < 0 else HitRegion.RIGHT_THIGH)
		var arm_width := (0.105 if enemy.officer else 0.095) * enemy.bulk
		var forearm := ShotGeometry.segment_interval(origin, direction, _arm_segment(enemy, side), arm_width, arm_width, 0.09)
		if is_instance_valid(enemy.zombie_rig):
			if enemy.zombie_rig.missing_parts.has(&"left_arm" if side < 0 else &"right_arm"):
				forearm = Vector2(INF, INF)
			else:
				var hand_segment := enemy.zombie_rig.limb_segment(&"left_hand" if side < 0 else &"right_hand")
				var palm := ShotGeometry.segment_interval(origin, direction, hand_segment, 0.085, 0.08, 0.04)
				if palm.x < forearm.x:
					forearm = palm
		if forearm.x < closest.x:
			closest = Vector3(forearm.x, forearm.y, HitRegion.LEFT_FOREARM if side < 0 else HitRegion.RIGHT_FOREARM)
		var shoulder := ShotGeometry.segment_interval(origin, direction, _arm_segment(enemy, side, true), arm_width * 1.22, arm_width * 1.22, 0.03)
		if shoulder.x < closest.x:
			closest = Vector3(shoulder.x, shoulder.y, HitRegion.LEFT_UPPER_ARM if side < 0 else HitRegion.RIGHT_UPPER_ARM)
	return closest


func _arm_segment(enemy: Fighter, side: int, upper := false) -> PackedVector3Array:
	if is_instance_valid(enemy.zombie_rig):
		if upper:
			return enemy.zombie_rig.limb_segment(&"left_upper_arm" if side < 0 else &"right_upper_arm")
		return enemy.zombie_rig.limb_segment(&"left_arm" if side < 0 else &"right_arm")
	var joint := enemy.left_arm if side < 0 else enemy.right_arm
	if not is_instance_valid(joint):
		return PackedVector3Array()
	var elbow := joint.to_global(Vector3(0, -0.24, 0))
	return PackedVector3Array([joint.global_position, elbow]) if upper else PackedVector3Array([elbow, joint.to_global(Vector3(0, -0.49, 0))])


func _thigh_segment(enemy: Fighter, side: int) -> PackedVector3Array:
	if is_instance_valid(enemy.zombie_rig):
		return enemy.zombie_rig.limb_segment(&"left_thigh" if side < 0 else &"right_thigh")
	var joint := enemy.left_leg if side < 0 else enemy.right_leg
	if not is_instance_valid(joint):
		return PackedVector3Array()
	return PackedVector3Array([joint.global_position, joint.to_global(Vector3(0, -0.28, 0))])


func _leg_part(side: int) -> StringName:
	return &"left_leg" if side < 0 else &"right_leg"


func _leg_segment(enemy: Fighter, side: int) -> PackedVector3Array:
	if is_instance_valid(enemy.zombie_rig):
		var posed: PackedVector3Array = enemy.zombie_rig.limb_segment(_leg_part(side))
		if posed.size() == 2:
			return posed
	var joint := enemy.left_leg if side < 0 else enemy.right_leg
	if not is_instance_valid(joint):
		return PackedVector3Array()
	return PackedVector3Array([joint.to_global(Vector3(0, -0.28, 0)), joint.to_global(Vector3(0, -0.57, -0.04))])


func _range_points(distance: float) -> float:
	return 10.0 if distance <= 8.0 else (7.0 if distance <= 10.0 else 5.0)

func _count_hit(projectile: Projectile) -> void:
	if projectile.fragment: return # No trigger pull or marksmanship credit for a throw.
	if squad.active: squad.credit(projectile)
	if projectile.salvo != counted_salvo:
		counted_salvo = projectile.salvo
		hits_landed += 1


func _projectile_impact(projectile: Projectile, enemy: Fighter, point: Vector3, hit_region := HitRegion.TORSO, exit_point := Vector3.INF) -> void:
	_count_hit(projectile)
	if hud_fx != null:
		hud_fx.hit(false, hit_region == HitRegion.HEAD)
	var offset := projectile.shot_position - enemy.global_position
	var distance := Vector2(offset.x, offset.z).length()
	var points := float(DAMAGE_POINTS[projectile.loadout])
	if projectile.fragment:
		points = 10.0 # Fragment falloff is already in power.
	elif _is_shotgun(projectile.loadout):
		points = 10.0 if distance <= SHOTGUN_FULL_RANGE else (7.0 if distance <= SHOTGUN_FULL_RANGE + 2.0 else 5.0)
	elif _is_rifle(projectile.loadout):
		points *= _range_points(distance) / 10.0
	var count := projectile.pellet_count
	var share := _walker_health() * points / (10.0 * count) * projectile.power * (perks.damage_scale() if perks != null else 1.0)
	if projectile.ricocheted:
		share *= RICOCHET_DAMAGE
	if projectile.dragon:
		share *= DRAGON_DAMAGE
	var head := hit_region == HitRegion.HEAD
	var calf := hit_region in [HitRegion.LEFT_CALF, HitRegion.RIGHT_CALF]
	var forearm := hit_region in [HitRegion.LEFT_FOREARM, HitRegion.RIGHT_FOREARM]
	var close_blast := _is_shotgun(projectile.loadout) and points == 10.0 and not projectile.ricocheted
	if head:
		share *= HEAD_DAMAGE_SCALE
	elif calf:
		share *= LEG_DAMAGE_SCALE
	elif forearm or hit_region in [HitRegion.LEFT_UPPER_ARM, HitRegion.RIGHT_UPPER_ARM, HitRegion.LEFT_THIGH, HitRegion.RIGHT_THIGH]:
		share *= ARM_DAMAGE_SCALE
	if enemy.bonus!=0 and hit_region in [HitRegion.RIGHT_FOREARM,HitRegion.RIGHT_UPPER_ARM]:
		_drop_carried36(enemy)
		enemy.guard36=false
	if enemy.guard36 and hit_region==HitRegion.TORSO and projectile.direction.dot(enemy.global_basis.z)>.25 and projectile.grade<3:
		share*=.36
		close_blast=false
	var total := share + enemy.damage_remainder
	var damage := floori(total + 0.000001)
	enemy.damage_remainder = total - damage
	if forearm:
		if hit_region == HitRegion.LEFT_FOREARM:
			enemy.left_arm_damage += damage
		else:
			enemy.right_arm_damage += damage
	# A giant shrugs off the instant kills; its head still takes extra damage.
	if enemy.giant:
		enemy.hp -= damage
	else:
		enemy.hp = 0 if head or close_blast else enemy.hp - damage

	var first_hit := enemy.last_hit_salvo != projectile.salvo
	if first_hit:
		enemy.last_hit_salvo = projectile.salvo
		enemy.stagger = 0.15 if count == 1 else 0.25
		_play_hit(enemy)
		if enemy.hp > 0 and enemy.zombie_rig != null:
			enemy.zombie_rig.react_to_hit(projectile.direction, 0.15 if count == 1 else 0.24)
		_play_impact(point, count, head)
	if is_instance_valid(enemy.zombie_rig) and not (head and enemy.hp <= 0):
		enemy.zombie_rig.mark_entry(point, projectile.direction, hit_region)
		if exit_point.is_finite(): enemy.zombie_rig.mark_entry(exit_point,-projectile.direction,hit_region)
	var scatter := 9 if count == 1 else (22 if first_hit else 5)
	var pump_action := projectile.loadout in [Loadout.HEAVY_SHOTGUN, Loadout.PUMP]
	var split := pump_action and close_blast and hit_region==HitRegion.TORSO and _abdominal_hit(enemy,point)
	var volume := 4 * (23 if head else scatter)
	if split: volume *= 2
	projectile_fx.blood_spray(point,-projectile.direction,volume if exit_point.is_finite() else volume*3,1.16)
	if exit_point.is_finite():
		projectile_fx.blood_spray(exit_point,projectile.direction,volume*2,1.65)

	if close_blast:
		_side_blast(projectile, enemy)
	if enemy.hp > 0:
		if projectile.dragon:
			_ignite38(enemy)
		if perks != null and perks.rank("poison") > 0 and not poisoned.has(enemy) and enemy != boss19.target:
			poisoned[enemy] = [POISON_TIME, 0.0, 0.0]
			power_ups.sicken(enemy, Color(0.35, 1.0, 0.15))
	if enemy.hp <= 0:
		var severed := _fatal_limb(enemy, hit_region, damage)
		if close_blast and severed < 0 and not head:
			severed = DeathVisual.Part.LEFT_ARM if enemy.to_local(point).x < 0.0 else DeathVisual.Part.RIGHT_ARM
		_kill(enemy, projectile.direction, point, head, severed,split)
	elif forearm and is_instance_valid(enemy.zombie_rig):
		_detach_arm(enemy, hit_region == HitRegion.LEFT_FOREARM, projectile.direction)
	elif calf:
		_damage_leg(enemy, hit_region, damage, projectile.direction)


func _abdominal_hit(enemy: Fighter, point: Vector3) -> bool:
	if not is_instance_valid(enemy.zombie_rig): return false
	var torso := enemy.zombie_rig.torso_segment()
	if torso.size()!=2: return false
	var spine := torso[1]-torso[0]
	var along := (point-torso[0]).dot(spine)/maxf(spine.length_squared(),0.0001)
	return along >= -0.24 and along <= 0.50

func _side_blast(projectile: Projectile, target: Fighter) -> void:
	for other in enemies:
		if other == target or other.last_side_blast == projectile.salvo or other.zombie_rig == null:
			continue
		var separation := other.position - target.position
		if separation.length_squared() > 1.15 * 1.15 or absf(separation.dot(projectile.direction)) > 0.82:
			continue
		if (other.position - projectile.shot_position).slide(Vector3.UP).length() > SHOTGUN_FULL_RANGE:
			continue
		var part_from := _hit_center(target)
		var part_to := _hit_center(other)
		if not _surface_contact(part_from, part_from.direction_to(part_to), part_from.distance_to(part_to)).is_empty():
			continue
		other.last_side_blast = projectile.salvo
		_detach_arm(other, other.to_local(target.position).x < 0.0, projectile.direction)

func _detach_arm(enemy: Fighter, left: bool, direction: Vector3) -> void:
	var part := &"left_arm" if left else &"right_arm"
	var mesh := enemy.zombie_rig.limb_mesh(part)
	var joints := enemy.zombie_rig.limb_segment(part)
	if not enemy.zombie_rig.missing_parts.has(part) and joints.size() == 2:
		var index := DeathVisual.Part.LEFT_ARM if left else DeathVisual.Part.RIGHT_ARM
		_prune_effect_nodes(detached_limbs)
		var loose := DeathVisual.spawn_lost_limb(self, camera, enemy.position.y, enemy.officer, index, enemy.global_basis.x, joints, direction, mesh)
		loose.connect("piece_landed", projectile_fx.ground_splash)
		detached_limbs.append(loose)
		enemy.zombie_rig.set_limb_lost(part)


func _fatal_limb(enemy: Fighter, hit_region: int, damage: int) -> int:
	match hit_region:
		HitRegion.LEFT_FOREARM: return DeathVisual.Part.LEFT_ARM
		HitRegion.RIGHT_FOREARM: return DeathVisual.Part.RIGHT_ARM
		HitRegion.LEFT_CALF: return DeathVisual.Part.LEFT_LEG
		HitRegion.RIGHT_CALF: return DeathVisual.Part.RIGHT_LEG
	return -1


func _damage_leg(enemy: Fighter, side: int, damage: int, direction: Vector3) -> void:
	if enemy.missing_leg != 0:
		return
	if side < 0:
		enemy.left_leg_damage += damage
	else:
		enemy.right_leg_damage += damage
	var segment := _leg_segment(enemy, side)
	var leg := _leg_part(side)
	if segment.size() == 2:
		var source: MeshInstance3D
		if is_instance_valid(enemy.zombie_rig) and enemy.zombie_rig.has_method("limb_mesh"):
			source = enemy.zombie_rig.call("limb_mesh", leg) as MeshInstance3D
		var side_axis := enemy.global_basis.x.normalized() * side
		var index := DeathVisual.Part.LEFT_LEG if side < 0 else DeathVisual.Part.RIGHT_LEG
		_prune_effect_nodes(detached_limbs)
		var loose := DeathVisual.spawn_lost_limb(self, camera, enemy.global_position.y, enemy.officer, index, side_axis, segment, direction, source)
		loose.connect("piece_landed", projectile_fx.ground_splash)
		detached_limbs.append(loose)
	enemy.missing_leg = side
	enemy.crawling = true
	enemy.attack = 0.0
	enemy.stagger = maxf(enemy.stagger, 0.28)
	if is_instance_valid(enemy.zombie_rig) and enemy.zombie_rig.has_method("set_limb_lost"):
		enemy.zombie_rig.call("set_limb_lost", leg)
	else:
		_shorten_fallback_leg(enemy.left_leg if side < 0 else enemy.right_leg)


func _shorten_fallback_leg(joint: Node3D) -> void:
	if not is_instance_valid(joint):
		return
	for child in joint.get_children():
		if child is MeshInstance3D:
			if child.mesh == limb_geometry:
				child.position.y *= 0.49
				child.scale.y *= 0.49
			else:
				child.hide()


func _walker_health() -> int:
	return 65 + (mini(30, chapter_index * 3) if mode == "story" else 0)


func _play_hit(fighter: Fighter) -> void:
	if is_instance_valid(fighter.visual_actor) and fighter.visual_actor.has_method("play_hit"):
		fighter.visual_actor.call("play_hit")


func _prepare_wave() -> void:
	echo_trail.reset()
	combos.reset()
	second_pulse.prepare(self)
	# Keep the same reward rotation and cooldown across waves.
	if power_ups != null and (mode == "survival" or wave == 1):
		power_ups.begin_stage()
	wave_spawned = 0
	packs_spawned = 0
	wave_kills = 0
	wave_clock = 0.0
	wave_quota = Survival.quota(wave) if mode == "survival" else chapter_wave_size + mini(3, wave - 1)
	if squad.active: wave_quota = squad.scale_quota(wave_quota)
	if mode == "survival":
		reinforcements = Survival.Reinforcements.new()
		reinforcements.base = wave_quota
		if perks != null: wave_quota += reinforcements.cards(perks.ranks,0.)
	spawn_delay = 0.15
	wave_delay = 1.4 if wave == 1 else 1.2
	waiting_relay = false
	second_wind_used = false
	if hud_fx != null:
		if mode == "survival":
			var last := final_wave > 0 and wave >= final_wave
			var subtitle := cleared_note if cleared_note != "" else str(map_info.get("name", ""))
			hud_fx.wave_banner("SON DALGA" if last else "DALGA %d" % wave, subtitle, Color("#ff6a4a") if last else HudFx.CREAM)
		else:
			hud_fx.wave_banner("DALGA %d / %d" % [wave, int(chapter.waves)], str(chapter.title))
		cleared_note = ""


func _story_wave_size(chapters: Array) -> int:
	var prior_total := 0
	var minimum := 0
	var quota := 0
	for index in range(clampi(chapter_index, 0, chapters.size() - 1) + 1):
		var entry: Dictionary = chapters[index]
		var count := int(entry.waves)
		var extra := floori(count * (count - 1) * 0.5)
		minimum = maxi(minimum, int(entry.quota))
		quota = maxi(minimum, ceili(float(prior_total + 1 - extra) / count))
		prior_total = quota * count + extra
	return quota


# Score multipliers and unspent card choices grant no combat advantage.
func _active_support() -> float:
	if power_ups == null: return 0.
	var power := 0.
	if power_ups.active(PowerUps.Kind.ARTILLERY): power += 1.
	if power_ups.active(PowerUps.Kind.DRAGON): power += .9
	if power_ups.active(PowerUps.Kind.BULLET_TIME): power += .8
	if power_ups.active(PowerUps.Kind.FREEZE): power += .8
	if power_ups.active(PowerUps.Kind.SHIELD): power += .75
	if power_ups.active(PowerUps.Kind.MEND): power += .45
	return minf(1.,power)


func _process_wave(delta: float) -> void:
	if evacuation:
		evac.advance(self, delta)
		return
	if ended or waiting_relay or extracting or cinema.time > 0.0:
		return
	if second_pulse.active:
		second_pulse.advance(self, delta)
		return
	if wave_delay > 0.0:
		wave_delay -= delta
		return
	if mode == "survival":
		wave_quota += reinforcements.advance(_active_support(),delta,wave_clock)
		wave_clock = minf(Survival.SPAWN_SECONDS, wave_clock + delta)
		var due := reinforcements.due(wave_clock,wave_quota)
		# Drain the due queue over physics ticks, including after a crowded fight.
		if wave_spawned < due and enemies.size()<LIVE_LIMIT:
			_spawn_enemy()
		# Both queues reach their final entry on the same tick. Saturating one
		# queue must never suppress the other or silently complete a pending pack.
		var packs_due := floori(wave_clock * Survival.animal_packs(wave) / Survival.SPAWN_SECONDS + 0.00001)
		if not pack_kinds.is_empty() and packs_spawned < packs_due:
			if _spawn_pack():
				packs_spawned += 1
			if packs_spawned < packs_due:
				return
		if wave_clock < Survival.SPAWN_SECONDS or wave_spawned < wave_quota:
			return
	elif wave_spawned < wave_quota:
		spawn_delay -= delta
		if spawn_delay <= 0.0 and enemies.size() < mini(14, 5 + floori(chapter_index / 2.0)):
			_spawn_enemy()
			spawn_delay = lerpf(0.78, 0.41, _infected_pressure())
		return
	if _living_threats() > 0:
		return
	if second_pulse.begin(self):
		return
	var bonus: int = Survival.wave_bonus(wave) if mode == "survival" else 150 * wave
	score += bonus
	if not squad.leader_down: player.hp = mini(100, player.hp + 18)
	cleared_note = "DALGA %d TEMİZLENDİ   ·   +%d PUAN   ·   +18 CAN" % [wave, bonus]
	if mode == "survival":
		if wave >= Survival.MAX_WAVE or (final_wave > 0 and wave >= final_wave):
			_finish(true)
			return
		wave += 1
		_prepare_wave()
	else:
		waiting_relay = true
		_show_feedback("Alan temiz")


# A ground point just outside the visible screen, away from the player.
func _frost_entry(size: Vector2) -> Vector3:
	# Project the walkway onto the screen. Its two exits shift with zoom and camera bias.
	var point := Vector3(player.position.x, 0.0, random.randf_range(-1.55, 1.55))
	var pixel := camera.unproject_position(point)
	var axis := camera.unproject_position(point + Vector3.RIGHT) - pixel
	var direction := -1.0 if random.randf() < 0.5 else 1.0
	for i in 2:
		var edge := Vector2(size.x if axis.x * direction > 0.0 else 0.0, size.y if axis.y * direction > 0.0 else 0.0)
		var distance := (edge - pixel).abs() / axis.abs().max(Vector2(0.01, 0.01))
		point.x = player.position.x + direction * maxf(10.0, minf(distance.x, distance.y) + 4.0)
		if absf(point.x) <= FROST_ENTRY:
			return point
		direction = -direction
	point.x = -FROST_ENTRY if player.position.x > 0.0 else FROST_ENTRY
	return point


func _offscreen_point() -> Vector3:
	var size := get_viewport().get_visible_rect().size
	if city:
		city_entry+=1
		return Avenue.entry(player.position,random,city_entry)
	if glacier:
		glacier_entry = -glacier_entry if glacier_entry!=0 else (-1 if random.randf()<.5 else 1)
		return Glacier.entry(player.position,random,glacier_entry)
	if tower: return Tower.entry(player.position,random)
	if court != null: return court.entry(player.position, random)
	if frost:
		return _frost_entry(size)
	if grove:
		return Grove.entry(camera, player.position, random, size)
	var border := size.y * 0.14
	var edges := [Vector2(-border, random.randf()*size.y), Vector2(size.x+border, random.randf()*size.y), Vector2(random.randf()*size.x,-border), Vector2(random.randf()*size.x,size.y+border)]
	edges.shuffle()
	var point := Vector3.INF
	for pixel: Vector2 in edges:
		var origin := camera.project_ray_origin(pixel)
		var ray := camera.project_ray_normal(pixel)
		if absf(ray.y) < 0.01:
			continue
		point = origin - ray * origin.y / ray.y
		if point.z >= projectile_surfaces.shore_z+0.6 and point.distance_squared_to(player.position) > 40.0:
			break
	if not point.is_finite() or point.z < projectile_surfaces.shore_z+0.6:
		point = player.position + camera.global_basis.x * (size.aspect()*camera.size+6.0)
		point.z = maxf(point.z,projectile_surfaces.shore_z+0.6)
	if world != null:
		point = world.resolve(point, point, 0.8)
	return point


# Ground radius the camera can see, with a margin for actors entering the view.
func _view_reach() -> float:
	var half_height := camera.size * 0.5
	var half_width := half_height * get_viewport().get_visible_rect().size.aspect()
	var elevation := maxf(0.35, absf(camera.global_basis.z.y))
	return Vector2(half_width, half_height / elevation).length() + 10.0


# Barrels, drums and crates appear with the chunks of an endless map.
func _on_chunk_loaded(area: Rect2, rng: RandomNumberGenerator) -> void:
	if mode != "survival" or rng.randf() > float(map_info.get("props", 0.0)):
		return
	var at := Vector3(area.position.x + rng.randf_range(3.0, area.size.x - 3.0), 0.0, area.position.y + rng.randf_range(3.0, area.size.y - 3.0))
	if is_instance_valid(player) and at.distance_to(player.position) < 6.0:
		return
	if not world.clear_at(at, 1.6) or not props.clear_at(at, 1.6):
		return
	var roll := rng.randi() % 3
	var kind := PhysicsProps.Kind.BARREL if roll == 0 else (PhysicsProps.Kind.CRATE if roll == 1 else PhysicsProps.Kind.DRUM)
	props.spawn(kind, at)
	if rng.randf() < 0.6:
		var beside := at + Vector3(rng.randf_range(0.7, 0.9), 0.0, rng.randf_range(-0.4, 0.4))
		if world.clear_at(beside, 0.5):
			props.spawn(PhysicsProps.Kind.DRUM if kind == PhysicsProps.Kind.BARREL else kind, beside)


# Endless maps: bring stragglers left far behind back to the edge of the view, and
# forget remains, stains and props the player has long since left.
func _tend_endless(delta: float) -> void:
	leash_clock -= delta
	if leash_clock <= 0.0:
		leash_clock = 0.5
		var leash := maxf(48.0, _view_reach() + 14.0)
		for enemy in enemies:
			if enemy.swing_time >= 0.0 or enemy.leap_timer > 0.0 or enemy.leap_prep > 0.0:
				continue
			if enemy.position.distance_squared_to(player.position) > leash * leash:
				enemy.position = _offscreen_point()
				enemy.reset_physics_interpolation()
		for creature in creatures.living:
			if creature.position.distance_squared_to(player.position) > leash * leash:
				creature.position = _offscreen_point()
				creature.reset_physics_interpolation()
	if player.position.distance_squared_to(prune_anchor) > 40.0 * 40.0:
		prune_anchor = player.position
		var keep := _view_reach() + 46.0
		props.prune_far(player.position, keep)
		remains.forget_far(player.position, keep)
		casings.archive.forget_far(player.position, keep)
		projectile_fx.forget_far(player.position, keep)
		var reach := keep * 8.0
		var here := Vector2(player.position.x * 8.0, player.position.z * 8.0)
		for cell: Vector2i in body_cells.keys():
			if Vector2(cell).distance_squared_to(here) > reach * reach:
				body_cells.erase(cell)


# Night maps: a torch on the player's shoulder lights the way the gun points.
# Where the last blow most likely came from, for the damage direction marker.
func _nearest_threat() -> Vector3:
	var best := 16.0
	var source := Vector3.INF
	for enemy in enemies:
		var distance := enemy.position.distance_squared_to(player.position)
		if distance < best:
			best = distance
			source = enemy.position
	for creature in creatures.living:
		var distance := creature.position.distance_squared_to(player.position)
		if distance < best:
			best = distance
			source = creature.position
	return source


## A summary of the run for the results screen.
func stats() -> Dictionary:
	return {
		"score": score, "wave": wave, "kills": kill_count, "shots": shots_fired, "hits": hits_landed,
		"headshots": headshots, "best_combo": hud_fx.best_combo if hud_fx != null else 0, "time": age,
		"map": str(map_info.get("name", "")), "map_id": map_id,
		"level": perks.level if perks != null else 0, "perks": perks.ranks.duplicate() if perks != null else {},
	}


func _create_flashlight() -> void:
	flashlight = SpotLight3D.new()
	flashlight.name = "Flashlight"
	flashlight.light_color = Color("#fff1d6")
	flashlight.light_energy = 4.2
	flashlight.spot_range = 26.0
	flashlight.spot_angle = 30.0
	flashlight.spot_angle_attenuation = 0.85
	flashlight.spot_attenuation = 0.7
	flashlight.shadow_enabled = cinema.quality > 0
	flashlight.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(flashlight)
	var fill := OmniLight3D.new()
	fill.name = "Close fill"
	fill.light_color = Color("#b8c8ff")
	fill.light_energy = 0.55
	fill.omni_range = 7.0
	fill.position = Vector3(0, 2.6, 0)
	player.add_child(fill)
	_aim_flashlight()


func _aim_flashlight() -> void:
	var body := player.get_global_transform_interpolated().origin
	var heading := Vector3(aim.x, 0.0, aim.z)
	if heading.length_squared() < 0.0001:
		heading = Vector3.FORWARD
	heading = heading.normalized()
	flashlight.global_position = body + Vector3.UP * 1.5 + heading * 0.3
	flashlight.look_at(body + heading * 7.0, Vector3.UP)


func _spawn_enemy() -> void:
	if nemesis_enabled and nemesis.spawn_if_due(self):
		return
	if boss19.spawn_if_due(self): return
	var officer := wave == 1 and wave_spawned == 0
	var enemy := _create_fighter(officer)
	enemy.position = _offscreen_point()
	var mix_quota := maxi(1,wave_quota-reinforcements.permanent-reinforcements.temporary)
	if mode == "survival":
		var fierce := Survival.composition(wave).y
		enemy.sprinter = floori((wave_spawned+1)*fierce/float(mix_quota)) > floori(wave_spawned*fierce/float(mix_quota))
	enemy.gait = random.randf_range(0.0, TAU)
	enemy.pace = random.randf_range(0.91, 1.12) * (1.08 if officer else 1.0)
	var offset := player.position - enemy.position
	if city: offset = Avenue.waypoint(enemy.position,player.position)-enemy.position
	elif glacier: offset = Glacier.waypoint(enemy.position,player.position)-enemy.position
	enemy.rotation.y = atan2(-offset.x, -offset.z)
	enemy.pose_phase = wave_spawned % 12
	if enemy.zombie_rig != null:
		enemy.zombie_rig.gait_style = random.randi_range(0,4)
		if not officer and not enemy.sprinter and supply_clock36>=arsenal36.due and not is_instance_valid(carrier36):
			var cargo:=_offer36()
			if not cargo.is_empty() and cargo.source in [S.CARRIER,S.ELITE]:
				_arm_carrier(enemy,cargo.kind,cargo.rank,cargo.source==S.ELITE)
				if enemy.bonus!=0:arsenal36.confirm(supply_clock36)
		enemy.leaper = wave >= 3 and enemy.sprinter and floori((wave_spawned+1)*Survival.composition(wave).y/float(mix_quota)) % 3 == 1
		if enemy.leaper: enemy.zombie_rig.make_leaper()
		if mode == "survival" and not officer and enemy.bonus == 0 and not enemy.leaper and not enemy.sprinter and random.randf() < Survival.giant_share(wave):
			_make_giant(enemy)
	if enemy.zombie_rig!=null and not enemy.giant and not officer and enemies.size()>=35 and camera.size>13.:
		enemy.zombie_rig.detail(true)
	if glacier: enemy.reset_physics_interpolation()
	enemies.append(enemy)
	wave_spawned += 1
	if officer:
		_show_feedback("Dönüşmüş özel harekâtçı yaklaşıyor")


const GIANT_BULK := 1.9

func _make_giant(enemy: Fighter) -> void:
	enemy.giant = true
	enemy.bulk = GIANT_BULK
	enemy.scale = Vector3.ONE * GIANT_BULK
	enemy.hp = _walker_health() * 7
	enemy.pace *= 0.8
	Mutant37.giant(enemy.zombie_rig)
	enemy.zombie_rig.foot_planted.connect(_giant_step)
	_show_feedback("Mutasyona uğramış dev yaklaşıyor")


func _giant_step(at: Vector3) -> void:
	if not is_instance_valid(player) or ended:
		return
	var offset := at - player.global_position
	if offset.length_squared() < 16.0 * 16.0:
		landing_fx.impact(at)
		projectile_fx.surface_impact(at, Vector3.UP, &"earth", false, frost or tower or glacier or city or map_id=="citadel")
		footsteps.play_heavy_step(offset, camera.global_basis.x)


# Packs of infected animals run in on their own schedule, on top of the walker quota.
func _spawn_pack() -> bool:
	var slots := ANIMAL_LIMIT - creatures.alive_count()
	if slots <= 0 or pack_kinds.is_empty():
		return false
	var kind := &"wolf" if wave >= 4 and random.randf() < 0.35 else &"dog"
	if not pack_kinds.has(kind):
		kind = pack_kinds[0]
	var at:Vector3
	if glacier:
		# Alternate packs independently of irregular walker and boss spawn times.
		glacier_pack = -glacier_pack if glacier_pack!=0 else (-1 if random.randf()<.5 else 1)
		at=Glacier.entry(player.position,random,glacier_pack)
	else:
		at = _offscreen_point()
	var toward := (player.position - at).slide(Vector3.UP).normalized()
	if city: toward=at.direction_to(Avenue.waypoint(at,player.position))
	elif glacier: toward = at.direction_to(Glacier.waypoint(at,player.position))
	var side := Vector3.UP.cross(toward)
	var count := random.randi_range(1, 2) if kind == &"wolf" else random.randi_range(2, 3)
	count = mini(count, slots)
	var spawned := 0
	for index in count:
		var spot := at + side * (index - (count - 1) * 0.5) * 1.1 - toward * random.randf_range(0.0, 0.8)
		if city:
			spot=Avenue.step(at,spot)
		elif glacier:
			spot = Glacier.step(at,spot)
		elif tower:
			spot = Tower.step(at,spot)
		elif court != null:
			spot = court.step(court.center, spot)
		elif frost:
			spot = _frost_step(at, spot)
		elif grove:
			spot = Grove.step(at, spot)
		if creatures.spawn(kind, spot, toward) != null:
			spawned += 1
	return spawned > 0


# Bodies shoulder loose props aside; only walkers near a prop are tested.
func _bump_props() -> void:
	if props.props.is_empty():
		return
	props.index_props()
	props.bump(player.global_position, player_velocity, 0.42)
	for enemy in enemies:
		props.bump(enemy.global_position, enemy.motion_velocity, 0.36 * enemy.bulk)
	for creature in creatures.living:
		props.bump(creature.position, creature.velocity, 0.3)


func _creature_step(from: Vector3, to: Vector3) -> Vector3:
	if city: return Avenue.step(from,to)
	if glacier: return Glacier.step(from,to)
	if tower: return Tower.step(from,to)
	if court != null: return court.step(from, to)
	if frost:
		return _frost_step(from, to)
	if grove:
		return Grove.step(from, to)
	if world != null:
		return world.resolve(from, to, 0.35)
	if wagon != null:
		to = _slide_by_wagon(from, to, 0.35)
	if is_finite(projectile_surfaces.shore_z):
		to.z = maxf(to.z, projectile_surfaces.shore_z + 0.35)
	to.x = clampf(to.x, -ARENA.x - 30.0, ARENA.x + 30.0)
	to.z = clampf(to.z, -ARENA.y - 30.0, ARENA.y + 30.0)
	return to


func _creature_bite(damage: int) -> void:
	_damage_player(damage)


func _creature_killed(_kind: StringName, _at: Vector3, points: float) -> void:
	if enemies.is_empty():
		cinema.try_closeup(self, _at)
	kill_count += 1
	wave_kills += 1
	var gained := roundi((Survival.kill_points(wave) if mode == "survival" else 100) * points)
	score += gained
	if hud_fx != null:
		hud_fx.hit(true, false)
		hud_fx.popup(_at + Vector3.UP * 1.0, "+%d" % gained, HudFx.GOLD)
	_reward_kill(2.0 if _kind == &"wolf" else 1.0, _at)


func _creature_shot(projectile: Projectile, hit: Dictionary) -> void:
	_count_hit(projectile)
	if hud_fx != null:
		hud_fx.hit(false, false)
	var creature: Node3D = hit.creature
	var offset := projectile.shot_position - creature.global_position
	var distance := Vector2(offset.x, offset.z).length()
	var points := float(DAMAGE_POINTS[projectile.loadout])
	if projectile.fragment:
		points = 10.0
	elif _is_shotgun(projectile.loadout):
		points = 10.0 if distance <= SHOTGUN_FULL_RANGE else (7.0 if distance <= SHOTGUN_FULL_RANGE + 2.0 else 5.0)
	elif _is_rifle(projectile.loadout):
		points *= _range_points(distance) / 10.0
	var fraction := points / (10.0 * projectile.pellet_count) * projectile.power * (perks.damage_scale() if perks != null else 1.0)
	if projectile.ricocheted:
		fraction *= RICOCHET_DAMAGE
	if projectile.dragon:
		fraction *= DRAGON_DAMAGE
	if hit.head:
		fraction *= HEAD_DAMAGE_SCALE
	var point := projectile.position
	_play_impact(point, projectile.pellet_count, hit.head)
	projectile_fx._show_impact(point, projectile.direction, 1.0)
	creatures.hurt(creature, fraction, projectile.direction, point)


func _intensity() -> float:
	return 1.0 + 2.0 * Survival.pressure(wave) + 0.5 * _wave_milestones() if mode == "survival" else 1.0

func _wave_milestones() -> int:
	return floori(kill_count / 10.0) - floori((kill_count - wave_kills) / 10.0)

func _infected_pressure() -> float:
	if mode == "survival":
		return Survival.pressure(wave)
	return clampf((chapter_index + 0.55 * (wave - 1)) / 20.0, 0.0, 1.0)


# Two of twelve spawn slots peel off in opposite directions. The offset
# fades before melee so they always close the last few metres directly.
func _flank_goal(enemy: Fighter, offset: Vector3, distance: float, goal: Vector3) -> Vector3:
	if distance <= 3.2 or (enemy.pose_phase != 2 and enemy.pose_phase != 9):
		return goal
	if enemy.giant or enemy.leaper or enemy.crawling or enemy.officer:
		return goal
	var side := 1.0 if enemy.pose_phase == 2 else -1.0
	var arc := minf(4.6, distance * 0.62) * smoothstep(3.2, 6.5, distance)
	return goal + Vector3(-offset.z, 0, offset.x) * (side * arc / distance)


# A giant parts its immediate neighbours only as far as it actually moves.
# Use the existing one-metre hash and collision resolver, never a crowd scan.
func _clear_giant_lane(at: Vector3, travel: Vector3) -> void:
	var step := travel.length()
	if step < 0.0001:
		return
	var forward := travel / step
	var right := Vector3(-forward.z, 0, forward.x)
	var key := Vector2i(floori(at.x), floori(at.z))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var bucket: Variant = enemy_cells.get(key + Vector2i(dx, dz))
			if bucket == null:
				continue
			for other: Fighter in bucket:
				if other.giant or other.crawling or other.swing_time >= 0.0 or paralysed.has(other):
					continue
				if other.leap_timer > 0.0 or other.leap_prep > 0.0:
					continue
				var offset := other.position - at
				if offset.length_squared() >= 1.0 or forward.dot(offset) < 0.0:
					continue
				var lateral := right.dot(offset)
				var side := signf(lateral) if absf(lateral) > 0.001 else (1.0 if other.pose_phase % 2 == 0 else -1.0)
				var push := minf(step * 1.25, 0.09) * (1.0 - smoothstep(0.44, 1.0, absf(lateral)))
				_move_in_arena(other, right * (side * push), 0.4)


func _move_enemies(delta: float) -> void:
	var pressure := _infected_pressure()
	var intensity := _intensity()
	var frame := Engine.get_physics_frames()
	# The camera uses an orthographic KEEP_HEIGHT projection. Include a border
	# for raised arms, airborne creatures and actors about to enter the view.
	var half_height := camera.size * 0.5
	var half_width := half_height * get_viewport().get_visible_rect().size.aspect()
	var view := camera.global_transform.affine_inverse()
	# Only the last pose before a frame is drawn is ever seen. When a slow frame runs two or
	# three physics ticks to catch up, each infected is posed on the first of them only, so a
	# late wave does not pose the crowd three times per frame (the spiral that drops a 60-strong
	# crowd to ~12 fps). With one tick per frame nothing changes.
	var drawn_frame := Engine.get_process_frames()
	# Count the physics ticks of each rendered frame. Two or more mean the game is behind: the
	# crowd rules below then start at a smaller crowd, and the stride for far infected counts
	# rendered frames instead of ticks (else, posed once per frame, they would all pose every
	# frame however far behind the game is).
	if drawn_frame != crowd_tick_frame:
		crowd_tick_frame = drawn_frame
		crowd_ticks_last = crowd_ticks
		crowd_ticks = 0
	crowd_ticks += 1
	var behind := crowd_ticks_last >= 2
	var pose_clock := drawn_frame if behind else frame
	var chase_range := lerpf(7.0, 10.3, pressure) * intensity
	var hunger_step := delta * lerpf(0.48, 1.24, pressure) * intensity
	var gait_gain := (1.0 + 0.35 * log(intensity)) * reinforcements.speed_scale()
	var walk_rate := lerpf(0.98, 1.25, pressure)
	var crawl_rate := lerpf(0.84, 1.11, pressure)
	var chase_rate := lerpf(0.88, 1.19, pressure)
	var crowded := enemies.size() >= (24 if behind else 40)
	var near_range := (4.0 if behind else 5.0) if crowded else 10.0
	var active_run := is_physics_processing()
	var survival := mode == "survival"
	var tactics := survival and crowd_tactics
	var all_steer := enemies.size() < 36
	var packed_crowd:=enemies.size()>=36
	var detail_slots:=4 if crowd_ticks==1 else 0
	var here := player.position
	var bucket_count := 0
	enemy_cells.clear()
	for actor in enemies:
		var at := actor.position
		var key := Vector2i(floori(at.x), floori(at.z))
		var bucket: Variant = enemy_cells.get(key)
		if bucket == null:
			if bucket_count == _separation_buckets.size():
				_separation_buckets.append([])
			bucket = _separation_buckets[bucket_count]
			bucket.clear()
			bucket_count += 1
			enemy_cells[key] = bucket
		bucket.append(actor)
	for enemy in enemies:
		enemy.motion_velocity = Vector3.ZERO
		if burning.has(enemy) and burning[enemy].left <= MocapZombie.BUCKLE_TIME:
			continue
		if paralysed.has(enemy):
			paralysed[enemy] -= delta
			if paralysed[enemy] > 0.0:
				continue
			paralysed.erase(enemy)
		if squad.active: here = squad.target(enemy.position).position
		var offset := here - enemy.position
		var distance := offset.length()
		# Preserve full geometry near the player, on bosses, and for close-ups.
		# Hysteresis avoids toggling either side of the distance threshold.
		if detail_slots>0 and enemy.zombie_rig!=null and (drawn_frame+enemy.pose_phase)%3==0:
			var compact:=packed_crowd and not enemy.giant and not enemy.officer and camera.size>13.0 and distance>(3.0 if enemy.zombie_rig.lighter else 4.0)
			if compact!=enemy.zombie_rig.lighter:
				enemy.zombie_rig.detail(compact)
				detail_slots-=1
		enemy.stagger = maxf(0.0, enemy.stagger - delta)
		if enemy.knock.length_squared() > 0.0001:
			_move_in_arena(enemy, enemy.knock * delta, 0.4)
			enemy.knock = enemy.knock.move_toward(Vector3.ZERO, delta * 30.0)
		enemy.attack_cooldown = maxf(0.0, enemy.attack_cooldown - delta)
		if distance < chase_range:
			enemy.hunger = move_toward(enemy.hunger, 1.0, hunger_step)
		else:
			enemy.hunger = move_toward(enemy.hunger, 0.0, delta * 0.34)
		enemy.chasing = enemy.sprinter if survival else enemy.hunger > (0.36 if enemy.chasing else 0.66)
		if enemy.crawling and not enemy.crawl_applied:
			_enter_enemy_crawl(enemy)
		if enemy.swing_time >= 0.0:
			_advance_enemy_swing(enemy, pressure, delta)
			if ended:
				return
			continue
		if enemy.zombie_rig != null and enemy.zombie_rig.collapse_left > 0.0:
			enemy.zombie_rig.locomote(&"crawl", 0.0, delta)
			continue

		var has_crawl_strike := enemy.crawling and enemy.zombie_rig != null and enemy.zombie_rig.has_crawl_strike
		var attack_reach := (1.60 if has_crawl_strike else (1.05 if enemy.crawling else 0.96)) * enemy.bulk
		var stop_distance := (1.38 * enemy.bulk) if has_crawl_strike else attack_reach * 0.81
		var period:=1 if all_steer or distance<=attack_reach+.48 else (2 if distance<4.0 else 4)
		if period==1 or enemy.separation_heading.is_zero_approx() or (frame+enemy.pose_phase)%period==0:
			var goal := here
			if senses.enabled and enemy != boss19.target:
				goal = senses.goal(self, enemy, here)
			if echo_trail.active:
				goal = echo_trail.goal(enemy.position, goal)
			var lure:=supply36.lure(enemy) if supply36.busy() and enemy!=boss19.target else Vector3.INF
			if lure.is_finite():goal=lure
			if tactics and goal == here and wagon == null:
				goal = _flank_goal(enemy, offset, distance, goal)
			if city:
				if not Avenue.inside(goal,.35) or (not lure.is_finite() and (distance>5. or not Avenue.clear(here,goal))): goal=here
				goal=Avenue.waypoint(enemy.position,goal)
			elif glacier:
				if (distance>5. and not lure.is_finite()) or not Glacier.inside(goal,.12) or not Glacier.clear(here,goal): goal=here
				goal=Glacier.waypoint(enemy.position,goal)
			elif tower:
				goal = Tower.waypoint(enemy.position,Tower.step(here,goal))
			elif court != null:
				goal = court.step(court.center, goal)
			elif frost:
				goal.z = clampf(goal.z, -FROST_Z, FROST_Z)
			elif grove:
				goal = Grove.step(Grove.START, goal)
			var route := offset if goal == here else goal - enemy.position
			if wagon != null:
				route = _wagon_waypoint(enemy.position,goal)-enemy.position
			elif world != null:
				route = world.detour(enemy.position, goal, 0.4 * enemy.bulk)
			var desired_heading := CrowdSteering.separate(enemy,route,enemy_cells)
			if (city or glacier) and distance>attack_reach+.48:
				desired_heading=desired_heading.lerp(route.normalized(),.34)
			if distance > attack_reach + .48 and not enemy.separation_heading.is_zero_approx() and desired_heading.dot(enemy.separation_heading) > .12:
				# Time since this actor last sampled its neighbours. Do not lag on sharp turns.
				var interval := delta * period
				var eased := enemy.separation_heading.lerp(desired_heading, 1.0-exp(-16.0*interval))
				desired_heading = eased.normalized()*desired_heading.length()
			enemy.separation_heading = desired_heading
			if tactics and enemy.giant and not enemy.crawling:
				enemy.separation_heading = enemy.separation_heading.lerp(route.normalized(), 0.7)
		var steering := enemy.separation_heading
		var target_direction := offset if distance <= attack_reach else steering
		if enemy.leap_timer>0.0 or enemy.leap_prep>0.0: target_direction=enemy.leap_heading
		if target_direction.length_squared() > 0.000001:
			var facing := atan2(-target_direction.x, -target_direction.z)
			var turn_rate := 2.3 if enemy.crawling else 4.0
			enemy.rotation.y = rotate_toward(enemy.rotation.y, facing, delta * turn_rate)
		var forward := -enemy.basis.z.normalized()
		var faces_player := (distance <= 0.001 or forward.dot(offset / distance) >= 0.965) and (not city or distance>attack_reach or Avenue.clear(enemy.position,here))
		if enemy.leap_prep<=0.0 and enemy.leap_timer <= 0.0 and distance <= attack_reach and faces_player and enemy.attack_cooldown <= 0.0 and enemy.stagger <= 0.0:
			_begin_enemy_swing(enemy)
			continue

		var animation: StringName = &"walk"
		var playback_rate := walk_rate
		if enemy.crawling:
			animation = &"crawl"
			playback_rate = crawl_rate
		elif enemy.chasing:
			animation = &"chase_fast" if enemy.sprinter else &"chase"
			playback_rate = chase_rate
		playback_rate *= gait_gain * enemy.pace * (0.22 if enemy.stagger > 0.0 else 1.0)
		if glacier and not enemy.crawling and enemy.stagger<=0. and distance>8.:
			# Use a running gait for the long approach. Normal melee pace in the fork.
			animation=&"chase_fast"
			playback_rate=maxf(playback_rate,lerpf(1.,1.52,smoothstep(8.,16.,distance)))
		var pace := MocapZombie.ground_speed(animation, playback_rate) * enemy.bulk
		if glacier and distance>12. and enemy.stagger<=0. and not enemy.crawling and not camera.is_position_in_frustum(enemy.position+Vector3.UP):
			pace=maxf(pace,5.2)
		var before := enemy.position
		var rig_height := enemy.zombie_rig.position.y if enemy.zombie_rig != null else 0.0
		var jumping := false
		if enemy.leaper and not enemy.crawling:
			enemy.leap_cooldown = maxf(0.0,enemy.leap_cooldown-delta)
			if enemy.leap_timer==0.0 and enemy.leap_prep==0.0 and enemy.leap_cooldown==0.0 and enemy.stagger==0.0 and distance>2.4 and distance<8.0 and forward.dot(offset.normalized())>0.84 and (not city or Avenue.clear(enemy.position,here)) and (not glacier or Glacier.clear(enemy.position,here)):
				enemy.leap_prep = 0.34
				enemy.leap_heading = offset.slide(Vector3.UP).normalized()
				enemy.leap_speed = minf(distance,4.3)/0.58
				enemy.leap_cooldown = random.randf_range(2.3,3.1)
				infected_audio.windup(enemy.position,player.position,camera.global_basis.x,1.0,false)
			if enemy.leap_prep>0.0:
				jumping = true
				enemy.leap_prep = maxf(0.0,enemy.leap_prep-delta)
				enemy.zombie_rig.position.y = -0.13*sin(PI*enemy.leap_prep/0.34)
				if enemy.stagger>0.0:
					enemy.leap_prep = 0.0
					enemy.zombie_rig.position.y = 0.0
				elif enemy.leap_prep==0.0:
					enemy.leap_timer = 0.58
			elif enemy.leap_timer>0.0:
				jumping = true
				var flight_step := minf(delta,enemy.leap_timer)
				enemy.leap_timer = maxf(0.0,enemy.leap_timer-flight_step)
				var phase := 1.0-enemy.leap_timer/0.58
				enemy.zombie_rig.position.y = 4.0*phase*(1.0-phase)
				_move_in_arena(enemy,enemy.leap_heading*enemy.leap_speed*flight_step,0.4)
				if enemy.leap_timer==0.0:
					landing_fx.impact(enemy.position)
					projectile_fx.surface_impact(enemy.position, Vector3.UP, &"earth", false, frost or tower or glacier or city or map_id=="citadel")
					casings.step_on(enemy.position,enemy.leap_heading)
					enemy.attack_cooldown = 0.48
					if enemy.position.distance_squared_to(here)<0.85*0.85:
						_damage_player(16, true, enemy)
						if perks != null and perks.rank("coldblood") > 0 and not ended:
							_paralyse(enemy)
		if not jumping and distance > stop_distance and not steering.is_zero_approx():
			var remaining := distance - stop_distance
			var approach := remap(smoothstep(0.0, 0.44, remaining), 0.0, 1.0, 0.15, 1.0)
			var alignment := maxf(0.0, forward.dot(steering.normalized()))
			var step := minf(pace * approach * alignment * delta, remaining)
			_move_in_arena(enemy, steering * step, 0.4)
			if tactics and enemy.giant and not enemy.crawling:
				_clear_giant_lane(before, enemy.position - before)
		enemy.motion_velocity = (enemy.position - before) / delta
		var speed := enemy.motion_velocity.length()
		if enemy.zombie_rig != null:
			enemy.motion_velocity.y += (enemy.zombie_rig.position.y - rig_height) / delta
		if enemy.zombie_rig != null:
			# A blocked infected in a crowd stops for a tick or two at a time; switching to the
			# idle clip each time made its arms flick between the run and idle poses.
			enemy.still_time = enemy.still_time + delta if speed < 0.004 else 0.0
			if enemy.still_time > 0.25 and not enemy.crawling:
				animation = &"idle"
			enemy.pose_elapsed += delta
			var in_view := view * (enemy.global_position + Vector3.UP)
			var visible_pose := absf(in_view.x) <= half_width + 2.0 and absf(in_view.y) <= half_height + 2.0
			# Large crowds pose visible infected beyond 6 m on alternate ticks and beyond 14 m on
			# every third; near ones below are posed on every rendered frame. Posing is the
			# largest per-tick cost of a late wave (about 0.08 ms per infected).
			var pose_stride := 1
			if crowded and distance >= 4.0:
				pose_stride = 18 if not visible_pose else (3 if distance >= 14.0 else (2 if distance >= near_range else 1))
				# Preserve nearby motion and reactions. Only stagger distant walk cycles.
				if visible_pose and distance >= 10.0 and cinema.quality < 2:
					pose_stride = 4 if cinema.quality == 0 or distance > 16.0 else 3
			var full_rate := pose_stride == 1 or (pose_stride < 18 and (pose_clock + enemy.pose_phase) % pose_stride == 0)
			# Near, visible infected are posed on every rendered frame for smooth limbs above 60 fps.
			var per_frame := visible_pose and distance < near_range and active_run
			var due := per_frame or full_rate or (frame + enemy.pose_phase) % 18 == 0 or enemy.pose_elapsed >= 0.30
			if due and (enemy.posed_frame != drawn_frame or (per_frame and enemy.zombie_rig.clip!=animation)):
				enemy.zombie_rig.locomote(animation, speed / enemy.bulk, enemy.pose_elapsed, per_frame)
				enemy.pose_elapsed = 0.0
				enemy.posed_frame = drawn_frame
		else:
			var cycle_distance := FALLBACK_CHASE_CYCLE if animation == &"chase" else FALLBACK_WALK_CYCLE
			var stride := cycle_distance * 0.48 * minf(speed / 0.12, 1.0)
			_animate_fighter(enemy, stride, delta, speed * delta * TAU / cycle_distance)


func _enter_enemy_crawl(enemy: Fighter) -> void:
	enemy.leap_prep = 0.0
	enemy.leap_timer = 0.0
	if enemy.zombie_rig != null: enemy.zombie_rig.position.y = 0.0
	enemy.crawl_applied = true
	enemy.swing_time = -1.0
	enemy.swing_hands.clear()
	enemy.attack = 0.0
	enemy.attack_cooldown = 0.38
	if enemy.zombie_rig != null:
		enemy.zombie_rig.enter_crawl()
	else:
		if is_instance_valid(enemy.visual_actor):
			enemy.visual_actor.hide()
		enemy.body.show()


func _begin_enemy_swing(enemy: Fighter) -> void:
	enemy.swing_time = 0.0
	enemy.swing_connected = false
	enemy.swing_duration = 0.92
	if enemy.zombie_rig != null:
		enemy.swing_duration = enemy.zombie_rig.begin_attack(enemy.crawling)
	else:
		_animate_fighter(enemy, 0.0, 0.0)
	enemy.attack = enemy.swing_duration
	enemy.swing_hands = _enemy_hands(enemy)
	infected_audio.windup(enemy.global_position, player.global_position, camera.global_basis.x, enemy.hunger, enemy.crawling)


func _advance_enemy_swing(enemy: Fighter, pressure: float, delta: float) -> void:
	var previous := enemy.swing_time
	enemy.swing_time = minf(enemy.swing_time + delta, enemy.swing_duration)
	enemy.attack = enemy.swing_duration - enemy.swing_time
	if enemy.zombie_rig != null:
		enemy.zombie_rig.advance_attack(enemy.swing_time - previous)
	else:
		_animate_fighter(enemy, 0.0, delta)
	if not enemy.swing_connected:
		var hands_now := _enemy_hands(enemy)
		_check_enemy_contact(enemy, previous, hands_now)
		enemy.swing_hands = hands_now
	if enemy.swing_time >= enemy.swing_duration:
		enemy.swing_time = -1.0
		enemy.attack = 0.0
		enemy.attack_cooldown = maxf(0.14, lerpf(0.66, 0.32, pressure) / _intensity())


func _enemy_hands(enemy: Fighter) -> PackedVector3Array:
	if enemy.zombie_rig != null:
		return enemy.zombie_rig.hand_positions()
	return PackedVector3Array([
		enemy.left_arm.to_global(Vector3(0, -0.49, 0)),
		enemy.right_arm.to_global(Vector3(0, -0.49, 0)),
	])


func _check_enemy_contact(enemy: Fighter, previous: float, hands_now: PackedVector3Array) -> void:
	if city and not Avenue.clear(enemy.position,player.position):return
	var span := enemy.swing_time - previous
	if span <= 0.0:
		return
	var windows := FALLBACK_HAND_CONTACT
	if enemy.zombie_rig != null:
		if enemy.crawling:
			windows = CRAWL_HAND_CONTACT if enemy.zombie_rig.has_crawl_strike else LEGACY_CRAWL_HAND_CONTACT
		else:
			windows = UPRIGHT_HAND_CONTACT
	var victim: Node3D = squad.target(enemy.position) if squad.active else player
	var hero_bottom := victim.global_position + Vector3.UP * 0.13
	var hero_top := victim.global_position + Vector3.UP * 1.64
	for index in mini(enemy.swing_hands.size(), hands_now.size()):
		if not enemy.swing_hands[index].is_finite() or not hands_now[index].is_finite():
			continue
		var window: Vector2 = windows[index]
		var from := maxf(previous, window.x * enemy.swing_duration)
		var to := minf(enemy.swing_time, window.y * enemy.swing_duration)
		if window == Vector2.ZERO or from > to:
			continue
		var a := enemy.swing_hands[index].lerp(hands_now[index], (from - previous) / span)
		var b := enemy.swing_hands[index].lerp(hands_now[index], (to - previous) / span)
		var nearest := Geometry3D.get_closest_points_between_segments(a, b, hero_bottom, hero_top)
		if nearest[0].distance_squared_to(nearest[1]) <= 0.47 * 0.47:
			enemy.swing_connected = true
			if victim != player or immunity <= 0.0:
				_damage_player(34 if enemy.giant else (12 if enemy.crawling else (27 if enemy.officer else 18)), true, enemy)
				if perks != null and perks.rank("coldblood") > 0 and not ended:
					_paralyse(enemy)
			return


func _damage_player(damage: int, paced := true, attacker: Fighter = null) -> void:
	if not ended and cinema.time <= 0.0 and damage > 0 and squad.active and squad.redirect(self, damage, paced, attacker): return
	if ended or cinema.time > 0.0 or damage <= 0 or revival_left > 0.0 or (paced and immunity > 0.0):
		return
	# The shield bubble, and a tough reloader swapping magazines, take nothing.
	if power_ups != null and power_ups.active(PowerUps.Kind.SHIELD):
		combos.on_block(self)
		return
	if perks != null and perks.rank("toughreload") > 0 and reload_delay > 0.0:
		if hud_fx != null and paced:
			hud_fx.popup(player.global_position + Vector3.UP * 2.0, "BLOK", Color("#9fd8ff"), false)
		immunity = 0.4
		return
	if loadout==Loadout.SWAT and is_instance_valid(attacker) and aim.dot(player.position.direction_to(attacker.position))>.25:
		damage=maxi(1,roundi(damage*.45))
	if armor36>0:
		var absorbed:=mini(damage,armor36)
		armor36-=absorbed
		damage-=absorbed
		if damage==0:
			if paced:immunity=.5
			if hud_fx!=null:hud_fx.popup(player.position+Vector3.UP*2.,"ZIRH −%d"%absorbed,Color("#b5dff4"),false)
			return
	if perks != null:
		damage = maxi(1, roundi(damage * perks.damage_taken_scale()))
		if perks.rank("adrenaline") > 0:
			adrenaline = 4.0
		if perks.rank("secondwind") > 0 and not second_wind_used and player.hp - damage <= 0:
			_second_wind()
			return
	player.hp = maxi(0, player.hp - damage)
	_play_hit(player)
	if paced:
		immunity = 0.66
	camera_shake = maxf(camera_shake, 0.32)
	if hud_fx != null:
		hud_fx.hurt_from(_nearest_threat())
	if player.hp == 0:
		if squad.active:
			squad.knock_leader(self)
			return
		if nemesis_enabled and mode == "survival" and is_instance_valid(attacker):
			nemesis.remember(self, attacker)
		if is_instance_valid(attacker):
			fall_axis42 = (player.position-attacker.position).slide(Vector3.UP).normalized()
		_finish(false)


func _kill(enemy: Fighter, direction: Vector3, point := Vector3.INF, head := false, severed := -1, split := false) -> void:
	if enemies.has(enemy): combos.on_kill(self, enemy)
	var burn: Burn38 = burning.get(enemy)
	var burned_out := burn != null and burn.left <= .00001
	if burn != null and is_instance_valid(enemy.zombie_rig):
		if is_instance_valid(enemy.zombie_rig.outfit):
			enemy.zombie_rig.outfit.set_instance_shader_parameter(&"scorch38", 1.0 if burned_out else 0.0)
	burning.erase(enemy)
	poisoned.erase(enemy)
	plagued.erase(enemy)
	paralysed.erase(enemy)
	if power_ups != null:
		power_ups.release(enemy)
		power_ups.cure(enemy)
	if not enemies.has(enemy):
		return
	if not split and enemy.leaper and enemy.zombie_rig != null: enemy.zombie_rig.position.y = 0.0
	enemies.erase(enemy)
	var leader_down36:=enemy==boss19.target
	boss19.defeated(self, enemy)
	if leader_down36 and arsenal36.boss_down():
		if _offer36().get("source",-1)==S.BOSS:
			_spawn_bonus(arsenal36.pending.kind,enemy.position,null,3,"Lider")
			arsenal36.confirm(supply_clock36)
		else:
			_show_feedback("Liderin R3 silahı ikmal sırasına alındı")
	if enemies.is_empty():
		cinema.try_closeup(self, enemy.position)
	kill_count += 1
	wave_kills += 1
	if mode == "survival" and kill_count % 10 == 0:
		_show_feedback("SÜRÜ YOĞUNLUĞU ×%.1f" % _intensity())
	var gained: int = Survival.kill_points(wave) if mode == "survival" else (180 if enemy.officer else 100)
	if power_ups != null:
		if power_ups.active(PowerUps.Kind.DOUBLE_SCORE):
			gained *= 2
		power_ups.on_zombie_killed(enemy.global_position)
	score += gained
	if head:
		headshots += 1
	_reward_kill(8.0 if enemy.giant else (3.0 if enemy.officer else (2.0 if enemy.leaper else 1.0)), enemy.global_position)
	if nemesis_enabled and nemesis.target == enemy and not ended:
		nemesis.recover(self)
	if hud_fx != null:
		hud_fx.hit(true, head)
		var tag := "KAFA +%d" if head else ("DEV +%d" if enemy.giant else "+%d")
		hud_fx.popup(enemy.global_position + Vector3.UP * 1.9 * enemy.bulk, tag % gained, Color("#ff7a52") if head or enemy.giant else HudFx.GOLD, head or enemy.giant or split)
	if enemy.officer and not has_rifle and not is_instance_valid(rifle_drop):
		_spawn_rifle(enemy.position, enemy.carried_rifle)
	if enemy.officer and is_instance_valid(enemy.cargo_label):
		enemy.cargo_label.queue_free()
	_drop_carried36(enemy)
	var head_center := _head_target(enemy).origin if head else Vector3.INF
	var corpse: Node3D
	if split:
		corpse = WaistSplit.spawn(self,enemy,point,direction)
	else:
		if point.is_finite() and is_instance_valid(enemy.zombie_rig):
			var patches := enemy.zombie_rig.entry_patches
			for i in range(maxi(0,patches.size()-3),patches.size()):
				projectile_fx.start_bleeding(patches[i],false)
			if head or patches.is_empty(): projectile_fx.attach_bleeding(enemy.zombie_rig.skeleton,point)
		var can_revive := not burned_out and not head and not enemy.giant and not enemy.officer and second_pulse.expected(self)
		corpse = DeathVisual.spawn(self, enemy, camera, enemy.officer, direction, point, severed, random, enemy.missing_leg, enemy.zombie_rig, head_center, not can_revive, burned_out)
		if can_revive:
			second_pulse.remember(corpse)
	if burn != null:
		fire_fx.burn_remains(corpse, enemy, enemy.bulk, projectile_surfaces.floor_at)
	corpse.connect("piece_landed", projectile_fx.ground_splash)
	if burned_out:
		corpse.connect("body_settled", _burn_settled.bind(enemy.bulk))
	else:
		corpse.connect("body_settled", _body_settled)
	corpses.append(corpse)
	corpse.tree_exiting.connect(func(): corpses.erase(corpse),CONNECT_ONE_SHOT)
	if corpses.size()>CORPSE_LIMIT:
		var oldest: Node3D=corpses.pop_front()
		# Revivable bodies must leave the candidate list immediately.
		if second_pulse.expected(self) and not (oldest is DeathVisual and oldest.burned_out):
			oldest.call("retire")
		else:
			retiring39.append(oldest)

func archive_body(rig: Node3D) -> void:
	if not is_instance_valid(rig) or DisplayServer.get_name()=="headless": return
	var outfit: MeshInstance3D=rig.get("outfit")
	if not is_instance_valid(outfit): return
	var key := "%s/%s/%s/%s"%[rig.get("body_type"),rig.get("clip"),rig.get("collapsed_bones"),rig.get("leaping_form")]
	var ash: Material
	if rig.get("clip") in MocapZombie.BURN_FALL:
		ash = outfit.get_active_material(0)
		if ash != null: key += "/ash" + str(ash.get_instance_id())
	if corpse_meshes.has(key):
		remains.stamp(key,corpse_meshes[key],outfit.global_transform,16,4.0)
		return
	# A new pose is skinned on a worker thread; the body stays in place until it is ready.
	var skeleton: Skeleton3D = rig.get("skeleton")
	if not corpse_bakes.has(key):
		# Archive from the same fixed bind mesh irrespective of the last live
		# LOD. This avoids a pose cache whose detail depends on the first death.
		var source:=MocapZombie.Wardrobe.crowd_mesh(int(rig.get("body_type")),true)
		corpse_bakes[key] = CorpseBake.start(outfit, skeleton,source,ash)
	rig.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	rig.reparent(remains)
	rig.reset_physics_interpolation()
	rig.set_process(false)
	pending_bodies.append([key, rig])


func _finish_corpse_bakes() -> void:
	var uploads:=1
	var remaining:=3
	for index in range(pending_bodies.size() - 1, -1, -1):
		if remaining==0:break
		var key: String = pending_bodies[index][0]
		var rig: Node3D = pending_bodies[index][1]
		if not corpse_meshes.has(key):
			if not corpse_bakes.has(key):
				if is_instance_valid(rig):
					rig.hide()
					rig.queue_free()
				pending_bodies.remove_at(index)
				continue
			if uploads==0 or not CorpseBake.done(corpse_bakes[key]):
				continue
			uploads-=1
			var mesh := CorpseBake.finish(corpse_bakes[key])
			corpse_bakes.erase(key)
			if mesh == null:
				if is_instance_valid(rig):
					rig.hide()
					rig.queue_free()
				pending_bodies.remove_at(index)
				continue
			corpse_meshes[key] = mesh
		if is_instance_valid(rig):
			var outfit: MeshInstance3D = rig.get("outfit")
			remains.stamp(key,corpse_meshes[key],outfit.global_transform,16,4.0)
			rig.queue_free()
			remaining-=1
		pending_bodies.remove_at(index)


func _prune_effect_nodes(nodes: Array[Node3D]) -> void:
	for index in range(nodes.size() - 1, -1, -1):
		if not is_instance_valid(nodes[index]):
			nodes.remove_at(index)
	if nodes.size() >= CORPSE_LIMIT:
		nodes.pop_front().queue_free()


func _finish(victory: bool) -> void:
	if ended:
		return
	_stop_knife41()
	ended = true
	cinema.stop()
	squad.close()
	encounters19.clear()
	field_events.clear()
	if not victory and is_instance_valid(player) and player.hp <= 0 and is_instance_valid(player.mocap):
		_begin_fall42()
		return
	flame36.advance(1.0,false,Vector3.ZERO,Vector3.FORWARD,0.,1)
	finished.emit(victory, score, wave)


func _begin_fall42() -> void:
	# End combat now. Only a terminal hit gets this shot, never a revive,
	# extraction, victory or manual exit. Score and play time stay frozen.
	if fall_axis42.is_zero_approx():
		var source := _nearest_threat()
		if source.is_finite(): fall_axis42 = (player.position-source).slide(Vector3.UP).normalized()
	if fall_axis42.is_zero_approx(): fall_axis42 = -aim.normalized()
	if fall_axis42.is_zero_approx(): fall_axis42 = player.global_basis.z
	fall_time42 = 0.
	fall_zoom42 = camera.size
	fall_view42 = camera.global_position
	player_velocity = Vector3.ZERO
	fire_lock = true
	_silence_bursts()
	reload_sound.stop()
	grenade_aiming = false
	rocket_fx.show_preview(Vector3.ZERO,ROCKET_RADIUS,false)
	for layer in get_children():
		if layer is CanvasLayer: layer.hide()
	if is_instance_valid(hud_fx): hud_fx.hide()
	if breath42.stream != null: breath42.play()
	player.mocap.play_death42(0.,fall_axis42)


func _advance_fall42(delta: float) -> void:
	var previous := fall_time42
	fall_time42 += delta
	player.mocap.play_death42(fall_time42,fall_axis42)
	# Let nearby attackers finish their swing without another contact check.
	for enemy in enemies:
		if enemy.attack > 0. and is_instance_valid(enemy.zombie_rig):
			enemy.zombie_rig.advance_attack(minf(delta,enemy.attack))
			enemy.attack = maxf(0.,enemy.attack-delta)
	if previous < .60 and fall_time42 >= .60 and knee42.stream != null:
		knee42.play()
	var impact := MocapHero.Fall42.IMPACT
	if previous < impact and fall_time42 >= impact and landing42.stream != null:
		landing42.play()
	_jet36(delta,false)
	_process_effects(delta)
	projectile_fx.advance(delta)
	combat_glow.advance(delta)
	# Push towards the body without changing the view angle or looking
	# outside the original frame at an arena boundary.
	var ease := smoothstep(0.,1.38,fall_time42)
	var focus := player.global_position + Vector3.UP*.54 + fall_axis42*.28
	var push := (focus-fall_view42).slide(camera.global_basis.z.normalized())
	camera.size = lerpf(fall_zoom42,minf(fall_zoom42,6.4),ease)
	camera.global_position = fall_view42 + push*(1.-camera.size/maxf(.01,fall_zoom42))
	if fall_time42 >= MocapHero.DEATH_DURATION42 + .28:
		fall_time42 = -1.
		finished.emit(false,score,wave)


func _relay_for_wave() -> Vector3:
	return relays[mini(wave - 1, relays.size() - 1)].position


func _interact() -> void:
	if mode!="story" or ended: return
	if is_instance_valid(rifle_drop) and player.position.distance_to(rifle_drop.position)<1.65:
		rifle_drop.queue_free()
		rifle_drop = null
		has_rifle = true
		rifle_loadout = Loadout.AR
		_set_weapon(1)
	elif waiting_relay and not relays.is_empty() and player.position.distance_to(_relay_for_wave())<1.5:
		_activate_relay()
	elif extracting and player.position.distance_to(EXTRACTION)<1.8:
		_finish(true)

func _activate_relay() -> void:
	var index := mini(wave - 1, relays.size() - 1)
	relay_lights[index].material_override = _material(MINT, true)
	relay_tags[index].modulate = MINT
	relay_tags[index].text = "HAZIR"
	relay_sound.play()
	waiting_relay = false
	if wave == int(chapter.waves):
		extracting = true
		extraction_marker.show()
		_show_feedback("Hat açık. Tahliye noktasına ilerle.")
		return
	wave += 1
	_prepare_wave()
	_show_feedback("Kontrol noktası etkin")


func _create_objectives() -> void:
	var count := int(chapter.waves)
	for i in count:
		var relay := Node3D.new()
		relay.position = RELAY_LOCATIONS[i % RELAY_LOCATIONS.size()]
		add_child(relay)
		relays.append(relay)
		_mesh(relay, box_geometry, Vector3(0, 0.36, 0), Vector3(0.43, 0.72, 0.42), _material(Color("#415155")))
		_mesh(relay, box_geometry, Vector3(0, 0.76, 0), Vector3(0.59, 0.15, 0.52), _material(Color("#687878")))
		ProjectileSurfaces.add_box(relay, Vector3(0, 0.36, 0), Vector3(0.43, 0.72, 0.42), ProjectileSurfaces.METAL)
		ProjectileSurfaces.add_box(relay, Vector3(0, 0.76, 0), Vector3(0.59, 0.15, 0.52), ProjectileSurfaces.METAL)
		var light := _mesh(relay, box_geometry, Vector3(0, 0.70, 0.275), Vector3(0.32, 0.09, 0.025), _material(ACCENT, true))
		relay_lights.append(light)
		var tag := str(i + 1)
		if i == count - 1:
			tag = "RÖLE" if chapter_index == 0 else "TERMİNAL"
		relay_tags.append(_world_label(relay, tag, 1.28, ACCENT))
	extraction_marker = Node3D.new()
	extraction_marker.position = EXTRACTION
	add_child(extraction_marker)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.88
	ring.outer_radius = 0.96
	_mesh(extraction_marker, ring, Vector3(0, 0.04, 0), Vector3.ONE, _material(MINT, true))
	_world_label(extraction_marker, "TAHLİYE", 0.95, MINT)
	extraction_marker.hide()


func _spawn_rifle(location: Vector3, carried: Node3D = null) -> void:
	if mode == "survival":
		return
	rifle_drop = Node3D.new()
	rifle_drop.position = location
	add_child(rifle_drop)
	if is_instance_valid(carried):
		carried.reparent(rifle_drop, true)
		rifle_drop_model = carried
	else:
		rifle_drop_model = _weapon_model(rifle_drop, true)
		rifle_drop_model.scale = Vector3.ONE * CarrierGear.WEAPON_SCALE
		rifle_drop_model.position.y = 1.12

	# Keep the ring and pickup directly under the weapon, including prone drops.
	var release := rifle_drop_model.global_transform
	rifle_drop.global_position = Vector3(release.origin.x, rifle_drop.global_position.y, release.origin.z)
	rifle_drop_model.global_transform = release
	var model := rifle_drop_model
	var start_rotation := model.quaternion
	var forward := -model.basis.z
	if Vector2(forward.x, forward.z).length_squared() < 0.001:
		forward = model.basis.y
	var yaw := atan2(-forward.x, -forward.z)
	var roll := PI * 0.5 if model.basis.x.y >= 0.0 else -PI * 0.5
	var rest_rotation := Quaternion(Vector3.UP, yaw) * Quaternion(Vector3.BACK, roll)
	var start_y := model.position.y
	var start_clearance := maxf(0.0, start_y - _lowest_point(model))
	var duration := maxf(0.08, sqrt(2.0 * start_clearance / 9.8))
	var drop := model.create_tween()
	drop.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	drop.tween_method(func(progress: float):
		model.quaternion = start_rotation.slerp(rest_rotation, progress)
		model.position.y = _lowest_point(model) + start_clearance * (1.0 - progress * progress)
	, 0.0, 1.0, duration)
	var glow := _mesh(rifle_drop, CarrierGear.pickup_ring(), Vector3(0, 0.014, 0), Vector3.ONE, _material(MINT, true))
	glow.rotation.y = yaw
	armory_ui36.mark(rifle_drop,K.AK,1,1.04)


func _weapon_available(slot: int) -> bool:
	return slot == 0 or (slot == 1 and has_rifle) or (slot == 2 and has_launcher)


func _next_weapon() -> int:
	for step in range(1, 4):
		var slot := (selected_weapon + step) % 3
		if _weapon_available(slot):
			return slot
	return selected_weapon


func _is_shotgun(slot: int) -> bool:
	return slot in [Loadout.HEAVY_SHOTGUN, Loadout.DOUBLE_BARREL, Loadout.PUMP]


func _attach_trial_mesh(holder: Node3D) -> void:
	if moving_grip.get_parent() == muzzle_marker:
		return
	var file := FileAccess.open("res://game/art/pump_trial/extreme.meshbin", FileAccess.READ)
	if file==null or file.get_length()<4: return
	for child in holder.find_children("*", "MeshInstance3D", true, false):
		child.hide()
	muzzle_marker.add_child(moving_grip)
	for idx in file.get_32():
		var moves := file.get_32() == 1
		var n := file.get_32()
		var color := Color(file.get_float(), file.get_float(), file.get_float())
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color.linear_to_srgb()
		mat.metallic = file.get_float()
		mat.roughness = file.get_float()
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		for slot in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL]:
			var data := file.get_buffer(12*n).to_float32_array()
			var vectors := PackedVector3Array()
			vectors.resize(n)
			for k in n:
				vectors[k] = Vector3(data[3*k],data[3*k+1],data[3*k+2])
			arrays[slot] = vectors
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		display_mesh = MeshInstance3D.new()
		display_mesh.mesh = mesh
		display_mesh.material_override = mat
		(moving_grip if moves else muzzle_marker).add_child(display_mesh)


func _attach_ak(holder: Node3D) -> void:
	if muzzle_marker.has_node(^"AK47"):
		return
	var model := CarrierGear.ak47()
	if model == null:
		return
	for part in holder.find_children("*", "MeshInstance3D", true, false):
		part.hide()
	muzzle_marker.add_child(model)

func _slot_loadout(index: int) -> int:
	return rifle_loadout if index == 1 else int(WEAPON_LOADOUTS[index])


func _is_rifle(slot: int) -> bool:
	return slot in RIFLE_LOADOUTS


func _set_weapon(index: int, profile := -1) -> void:
	_stop_knife41()
	var next_loadout: int = _slot_loadout(index) if profile < 0 else profile
	if loadout == Loadout.M4A1 and next_loadout != Loadout.M4A1:
		m4_audio.silence()
	loadout = next_loadout
	selected_weapon = index
	if reload_delay > 0.0 and is_instance_valid(reload_sound):
		reload_sound.stop()
	reload_delay = 0.0
	if is_instance_valid(player.mocap):
		if not is_instance_valid(weapon):
			weapon = _mounted_shotgun(player.mocap.weapon_mount)
		if not is_instance_valid(launcher):
			launcher = RPG7.build()
			launcher.position = LAUNCHER_OFFSET
			player.mocap.weapon_mount.add_child(launcher)
			player.mocap.carry_launcher(launcher)
		weapon.visible = index == 0
		launcher.visible = index == 2
		_show_loaded_round()
		player.mocap.equip_rifle(index == 1)
		if index!=1:_show_rifle_model()
		if index == 2:
			muzzle_marker = launcher.get_node(^"Muzzle")
			return
		muzzle_marker = player.mocap.rifle_muzzle if index == 1 else weapon.get_node(^"Muzzle")
		if index == 0:
			muzzle_marker.position = Vector3(0,0.045,-0.98)
		if index == 1:
			var mount := player.mocap.weapon_mount
			player.mocap.rifle.global_transform = mount.global_transform
			muzzle_marker.global_transform = mount.global_transform * Transform3D(Basis.IDENTITY, RIFLE_MUZZLES.get(rifle_loadout, Vector3(0,0.075,-0.68)))
			_attach_ak(player.mocap.rifle)
			_show_rifle_model()
		else:
			_attach_trial_mesh(weapon)
		return
	if is_instance_valid(weapon):
		if moving_grip.get_parent() == muzzle_marker:
			muzzle_marker.remove_child(moving_grip)
			for mesh in moving_grip.get_children():
				mesh.queue_free()
		weapon.queue_free()
	if index == 2:
		weapon = RPG7.build()
		player.add_child(weapon)
		launcher = weapon
	else:
		weapon = _weapon_model(player, index == 1)
	weapon.position = Vector3(0.28, 0.91, -0.25) * FIGHTER_MODEL_SCALE
	weapon.scale = Vector3.ONE * FIGHTER_MODEL_SCALE
	muzzle_marker = weapon.get_node(^"Muzzle")
	if index == 2:
		_show_loaded_round()
		return
	if index == 1:
		_attach_ak(weapon)
	else:
		_attach_trial_mesh(weapon)


func _mounted_shotgun(mount: Node3D) -> Node3D:
	var model := Node3D.new()
	model.name = "Shotgun"
	mount.add_child(model)
	var dark := _material(Color("#343733"))
	var steel := _material(Color("#717976"))
	var wood := _material(Color("#795033"))
	var stock := _mesh(model, box_geometry, Vector3(0, -0.036, 0.148), Vector3(0.086, 0.105, 0.32), wood)
	stock.rotation.x = -0.10
	_mesh(model, box_geometry, Vector3(0, -0.052, 0.31), Vector3(0.086, 0.107, 0.025), dark)
	_mesh(model, box_geometry, Vector3(0, 0.024, -0.14), Vector3(0.093, 0.097, 0.27), dark)
	var tube := CylinderMesh.new()
	tube.radial_segments = 12
	var barrel := _mesh(model, tube, Vector3(0, 0.048, -0.485), Vector3(0.061, 0.22, 0.061), steel)
	barrel.rotation.x = PI * 0.5
	var magazine := _mesh(model, tube, Vector3(0, -0.006, -0.45), Vector3(0.044, 0.18, 0.044), dark)
	magazine.rotation.x = PI * 0.5
	var pump := _mesh(model, tube, Vector3(0, -0.013, -0.403), Vector3(0.094, 0.102, 0.091), wood)
	pump.name = "Pump"
	pump.rotation.x = PI * 0.5
	_add_muzzle_marker(model)
	return model


func _weapon_model(parent: Node3D, rifle: bool) -> Node3D:
	var model := Node3D.new()
	parent.add_child(model)
	if rifle:
		var ak := CarrierGear.ak47()
		if ak != null:
			_add_muzzle_marker(model)
			var muzzle := model.get_node(^"Muzzle") as Node3D
			muzzle.position = RIFLE_MUZZLES[Loadout.AR]
			muzzle.add_child(ak)
			return model
	var steel := _material(Color("#657a78") if rifle else Color("#849390"))
	var stock := _material(Color("#303b43") if rifle else Color("#9d6141"))
	_mesh(model, box_geometry, Vector3(0, 0, 0.13), Vector3(0.15, 0.15, 0.42), stock)
	_mesh(model, box_geometry, Vector3(0, 0.025, -0.21), Vector3(0.13, 0.13, 0.44), steel)
	_mesh(model, box_geometry, Vector3(0, 0.048, -0.53), Vector3(0.078, 0.078, 0.35), steel)
	if rifle:
		var magazine := _mesh(model, box_geometry, Vector3(0, -0.11, -0.18), Vector3(0.095, 0.24, 0.14), stock)
		magazine.rotation.x = -0.3
		_mesh(model, box_geometry, Vector3(0, 0.12, -0.26), Vector3(0.075, 0.09, 0.19), stock)
	else:
		var pump := _mesh(model, box_geometry, Vector3(0, -0.023, -0.42), Vector3(0.16, 0.12, 0.26), stock)
		pump.name = "Pump"
	_add_muzzle_marker(model)
	return model


func _add_muzzle_marker(model: Node3D) -> void:
	var marker := Node3D.new()
	marker.name = "Muzzle"
	marker.position = Vector3(0, 0.048, -0.705)
	model.add_child(marker)


func _create_fighter(officer: bool, is_player := false, skin_override := -1) -> Fighter:
	var fighter := Fighter.new()
	fighter.officer = officer
	fighter.hp = 100 if is_player else (140 if officer else _walker_health())
	add_child(fighter)
	fighter.body = Node3D.new()
	fighter.body.scale = Vector3.ONE * FIGHTER_MODEL_SCALE
	fighter.add_child(fighter.body)
	if not is_player:
		var skin_index := skin_override if skin_override >= 0 else (wave_spawned + wave) % 3
		fighter.zombie_rig = MocapZombie.attach(fighter, officer, skin_index) as MocapZombie
		if fighter.zombie_rig != null:
			if cinema.quality < 2:
				fighter.zombie_rig.outfit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			fighter.zombie_rig.foot_planted.connect(_foot_contact.bind(false, fighter.get_instance_id()))
			fighter.body.hide()
			if officer and mode == "story" and not has_rifle:
				_attach_slung_rifle(fighter)
				fighter.cargo_label=armory_ui36.mark(fighter,K.AK,1,2.72)
			return fighter
	var torso_color := Color("#c57743") if is_player else Color("#77776c")
	if officer:
		torso_color = Color("#384d5c")
	elif not is_player:
		torso_color = torso_color.lerp(Color("#685b54"), random.randf_range(0.0, 1.0))
	var torso := _material(torso_color)
	var skin := _material(Color("#ceb191") if is_player else Color("#a7a387"))
	var dark := _material(Color("#2a343a") if is_player or officer else Color("#41493e"))
	var body := fighter.body
	_mesh(body, box_geometry, Vector3(0, 0.93, 0), Vector3(0.47, 0.58, 0.28), torso)
	for x in [-0.19, 0.19]:
		_mesh(body, sphere_geometry, Vector3(x, 1.10, -0.025), Vector3(0.30, 0.34, 0.32), torso)
	_mesh(body, box_geometry, Vector3(0, 0.65, 0), Vector3(0.46, 0.095, 0.31), dark)
	_mesh(body, sphere_geometry, Vector3(0, 1.40, -0.065), Vector3(0.32, 0.39, 0.33), skin)
	if is_player or officer:
		_mesh(body, sphere_geometry, Vector3(0, 1.52, -0.035), Vector3(0.39, 0.30, 0.37), dark)
		_mesh(body, box_geometry, Vector3(0, 0.91, 0.18), Vector3(0.32, 0.40, 0.11), dark)
	if is_player:
		_mesh(body, box_geometry, Vector3(0, 0.93, 0.247), Vector3(0.24, 0.07, 0.025), _material(ACCENT, true))
		for x in [-0.15, 0.15]:
			_mesh(body, box_geometry, Vector3(x, 1.01, -0.155), Vector3(0.065, 0.36, 0.04), dark)
	else:
		var eyes := _material(Color("#ff9475") if officer else Color("#eee88e"), true)
		for x in [-0.061, 0.061]:
			_mesh(body, sphere_geometry, Vector3(x, 1.43, -0.226), Vector3(0.042, 0.035, 0.026), eyes)
	if officer:
		_mesh(body, box_geometry, Vector3(0, 0.99, -0.16), Vector3(0.29, 0.08, 0.068), _material(Color("#859d9b")))
		if mode == "story" and not has_rifle:
			fighter.cargo_label=armory_ui36.mark(fighter,K.AK,1,1.84 * FIGHTER_MODEL_SCALE)
	fighter.left_leg = _limb(body, Vector3(-0.145, 0.64, 0), 0.58, 0.16, dark)
	fighter.right_leg = _limb(body, Vector3(0.145, 0.64, 0), 0.58, 0.16, dark)
	for leg in [fighter.left_leg, fighter.right_leg]:
		_mesh(leg, box_geometry, Vector3(0, -0.57, -0.06), Vector3(0.17, 0.12, 0.27), dark)
	fighter.left_arm = _limb(body, Vector3(-0.31, 1.15, 0), 0.49, 0.14, torso)
	fighter.right_arm = _limb(body, Vector3(0.31, 1.15, 0), 0.49, 0.14, torso)
	for arm in [fighter.left_arm, fighter.right_arm]:
		_mesh(arm, sphere_geometry, Vector3(0, -0.49, 0), Vector3(0.145, 0.15, 0.15), skin)
	if is_player:
		fighter.left_arm.rotation.x = 0.95
		fighter.right_arm.rotation.x = 1.15
	elif officer:
		var carried := _weapon_model(fighter.right_arm, true)
		fighter.carried_rifle = carried
		carried.position = Vector3(0.025, -0.31, 0)
		carried.rotation.x = 1.18
		carried.scale = Vector3.ONE * 0.75
	if is_player:
		fighter.mocap = MocapHero.attach(fighter) as MocapHero
		if is_instance_valid(fighter.mocap):
			fighter.mocap.foot_planted.connect(_foot_contact.bind(true, fighter.get_instance_id()))
			fighter.body.hide()
			return fighter
	return fighter


func _attach_slung_rifle(officer: Fighter) -> void:
	var gun := _weapon_model(officer, true)
	CarrierGear.sling(officer.zombie_rig, gun)
	officer.carried_rifle = gun


var _print_offsets39 := {}

# Each footprint is the union of nine overlapping squares. Write only the
# new strip at each step. Cache integer offsets, not world coordinates.
func _stamp_body39(at: Vector3, axis: Vector3) -> void:
	var previous := Vector2i.ZERO
	for i in range(-4,5):
		var c := at + axis * i * .16
		var cell := Vector2i(floori(c.x*8.),floori(c.z*8.))
		var step := cell-previous if i > -4 else Vector2i(8,8)
		previous = cell
		if step == Vector2i.ZERO: continue
		if not _print_offsets39.has(step):
			var wet: Array[Vector2i] = []
			var body: Array[Vector2i] = []
			for x in range(-2,3):
				for z in range(-2,3):
					var offset := Vector2i(x,z)
					var before := (offset+step).abs()
					if before.x>2 or before.y>2: wet.append(offset)
					if absi(x)<=1 and absi(z)<=1 and (before.x>1 or before.y>1): body.append(offset)
			_print_offsets39[step]=[wet,body]
		var strips: Array = _print_offsets39[step]
		if projectile_fx.floor_clearance.is_valid() and projectile_fx.floor_clearance.call(c) < .45:
			for delta: Vector2i in strips[0]:
				if projectile_fx.on_floor_cell(cell+delta): projectile_fx.wet_cells[cell+delta]=true
			for delta: Vector2i in strips[1]:
				if projectile_fx.on_floor_cell(cell+delta): body_cells[cell+delta]=true
			continue
		for delta: Vector2i in strips[0]: projectile_fx.wet_cells[cell+delta]=true
		for delta: Vector2i in strips[1]: body_cells[cell+delta]=true

func _burn_settled(at: Vector3, axis: Vector3, bulk: float) -> void:
	if projectile_surfaces.floor_at(at) == &"water": return
	_stamp_body39(at, axis)
	fire_fx.cooling_body(at, bulk)


func _body_settled(at: Vector3, axis: Vector3) -> void:
	if projectile_surfaces.floor_at(at) == &"water": return
	at.y = ProjectileFX.FLOOR_Y
	projectile_fx._add_stain(at, axis if axis.length_squared() > 0.1 else Vector3.FORWARD, 0.72, 1.75, 0.3, 0.4, 0.93)
	# The sound footprint covers the body even when the torso fell onto existing blood.
	_stamp_body39(at,axis)

# A foot on a settled corpse or on a fresh one lying close by.
func _on_body(at: Vector3) -> bool:
	if body_cells.has(Vector2i(floori(at.x * 8.0), floori(at.z * 8.0))):
		return true
	for corpse in corpses:
		if is_instance_valid(corpse) and corpse.get("landed") == true:
			var shadow: Node3D = corpse.get("_shadow")
			if is_instance_valid(shadow) and shadow.global_position.distance_squared_to(at) < 0.30 * 0.30:
				return true
	return false


func _foot_contact(at: Vector3, is_player: bool, actor_id := 0) -> void:
	if not is_instance_valid(player) or ended:
		return
	if not is_player:
		casings.step_on(at, at.direction_to(player.global_position).slide(Vector3.UP).normalized())
	var surface := &"earth" if grove or map_id=="oasis" else (&"gravel" if frost or tower or glacier or city or map_id=="citadel" else projectile_surfaces.step_at(at))
	if _on_body(at):
		surface = &"body"
	elif projectile_fx.wet_at(at):
		surface = &"blood"
	damaged_scene.step(self, at, is_player, surface, actor_id)
	if is_player:
		footsteps.play_hero_step(clampf(player_velocity.length() / JOG_SPEED, 0.0, 1.0), surface)
	else:
		footsteps.play_infected_step(at - player.global_position, camera.global_basis.x, surface)


func _limb(parent: Node3D, at: Vector3, length: float, width: float, material: StandardMaterial3D) -> Node3D:
	var joint := Node3D.new()
	joint.position = at
	parent.add_child(joint)
	_mesh(joint, limb_geometry, Vector3(0, -length / 2.0, 0), Vector3(width, length / 2.0, width), material)
	return joint


func _animate_fighter(fighter: Fighter, stride: float, delta: float, gait_advance := 0.0) -> void:
	fighter.stride = lerpf(fighter.stride, stride, minf(1.0, delta * 10.0))
	fighter.gait += delta * (5.2 + fighter.stride * 6.5) if fighter == player else gait_advance
	var step := sin(fighter.gait) * fighter.stride
	fighter.left_leg.rotation.x = step * 0.62
	fighter.right_leg.rotation.x = -step * 0.62
	fighter.body.position.y = absf(step) * 0.066
	if is_instance_valid(fighter.visual_actor):
		fighter.visual_actor.call("set_motion", fighter.stride, fighter.gait)
	if fighter != player:
		fighter.body.rotation.x = -1.14 if fighter.crawling else (-0.17 + fighter.stagger * 0.65)
		if fighter.crawling:
			fighter.body.position.y = 0.31
			fighter.body.position.z = 0.76
		var phase := fighter.swing_time / fighter.swing_duration
		var reach := sin(PI * clampf((phase - 0.17) / 0.67, 0.0, 1.0)) * 0.68
		fighter.left_arm.rotation.x = 0.92 - step * 0.21 + reach
		fighter.right_arm.rotation.x = 1.08 + step * 0.29 + reach
		fighter.left_arm.rotation.z = reach * 0.38
		fighter.right_arm.rotation.z = -reach * 0.38


func _world_label(parent: Node3D, message: String, height: float, color: Color) -> Label3D:
	var tag := Label3D.new()
	tag.position.y = height
	tag.text = message
	tag.font_size = 40
	tag.outline_size = 8
	tag.pixel_size = 0.0065
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.modulate = color
	parent.add_child(tag)
	return tag


func _mesh(parent: Node3D, mesh: Mesh, at: Vector3, dimensions: Vector3, material: StandardMaterial3D) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = at
	instance.scale = dimensions
	instance.material_override = material
	parent.add_child(instance)
	return instance


func _material(color: Color, glow := false) -> StandardMaterial3D:
	var key := color.to_html() + str(glow)
	if materials.has(key):
		return materials[key]
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.89
	material.emission_enabled = glow
	if glow:
		material.emission = color
		material.emission_energy_multiplier = 0.6
	materials[key] = material
	return material


func _add_sparks(origin: Vector3, direction: Vector3, count: int) -> void:
	for i in count:
		var velocity := direction.rotated(Vector3.UP, random.randf_range(-0.57, 0.57)) * random.randf_range(1.3, 6.2)
		velocity.y = random.randf_range(-0.4, 2.6)
		var spark := _mesh(self, box_geometry, origin, Vector3(0.028, 0.028, 0.15), _material(Color("#ffb965"), true))
		if velocity.length_squared() > 0.000001:
			var up := Vector3.RIGHT if absf(velocity.normalized().y) > 0.99 else Vector3.UP
			spark.look_at(to_global(origin + velocity), up)
		spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		effects.append({"node": spark, "time": random.randf_range(0.09, 0.21), "kind": "spark", "velocity": velocity})


func _process_effects(delta: float) -> void:
	for i in range(effects.size() - 1, -1, -1):
		var effect := effects[i]
		effect.time -= delta
		var node: Node3D = effect.node
		if effect.time <= 0.0:
			if effect.kind=="tracer":
				projectile_fx.release_tracer(node as ProjectileFX.Tracer)
			else:
				node.queue_free()
			effects.remove_at(i)
		elif effect.kind == "tracer":
			var tracer := node as ProjectileFX.Tracer
			(tracer.streak.material_override as ShaderMaterial).set_shader_parameter("visibility_weight", smoothstep(0.0, 1.0, effect.time / effect.duration))
		elif effect.kind == "rocket_blast":
			node.scale += Vector3.ONE * delta * 13.0
		elif effect.kind == "rocket_smoke":
			node.position.y += delta * 0.45
			node.scale += Vector3.ONE * delta * 0.35
		elif effect.kind == "spark":
			node.position += Vector3(effect.velocity) * delta
			effect.velocity += Vector3.DOWN * delta * 5.4


func _create_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 2
	# HUD widgets jump to new screen places; draw them where they are.
	layer.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(layer)
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	hit_vignette = ColorRect.new()
	hit_vignette.color = Color(0.85, 0.15, 0.09, 0)
	hit_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hit_vignette)
	hit_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	hud_fx = HudFx.new()
	root.add_child(hud_fx)
	hud_fx.setup(self, map_info.get("accent", ACCENT))

	hunt_arrow = Polygon2D.new()
	hunt_arrow.polygon = PackedVector2Array([Vector2(11,0),Vector2(-7,7),Vector2(-3,0),Vector2(-7,-7)])
	hunt_arrow.color = ACCENT
	root.add_child(hunt_arrow)
	hunt_arrow.hide()

	# Frameless corners: small text and a thin bar over the world instead of four big
	# panels, so the map around the player stays in view. The map name is in the wave
	# banner and the pause menu.
	var top_left := HudWidgets.corner(root, Vector2(0, 0), Vector4(24, 14, 480, 80))
	stage_hud = HudWidgets.bare_label(top_left, 12, Color(ACCENT, 0.85))
	stage_hud.visible = mode == "story"
	wave_hud = HudWidgets.bare_label(top_left, 22, WHITE)
	counter_hud = HudWidgets.bare_label(top_left, 13, Color("#d7e2df"))

	var bottom_left := HudWidgets.corner(root, Vector2(0, 1), Vector4(24, -90, 560, -16))
	goal_hud = HudWidgets.bare_label(bottom_left, 14, WHITE)
	help_hud = HudWidgets.bare_label(bottom_left, 12, Color("#c3d2d2"))
	var health_row := HBoxContainer.new()
	health_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	health_row.add_theme_constant_override("separation", 10)
	bottom_left.add_child(health_row)
	health_hud = HudWidgets.bare_label(health_row, 17, WHITE)
	health_hud.custom_minimum_size.x = 76
	var bar_background := StyleBoxFlat.new()
	bar_background.bg_color = Color(0.05, 0.07, 0.07, 0.7)
	bar_background.border_color = Color(0, 0, 0, 0.6)
	bar_background.set_border_width_all(1)
	var bar_fill := StyleBoxFlat.new()
	bar_fill.bg_color = MINT
	bar_fill.set_corner_radius_all(2)
	bar_background.set_corner_radius_all(2)
	health_fill = bar_fill
	health_bar = ProgressBar.new()
	health_bar.show_percentage = false
	health_bar.custom_minimum_size = Vector2(190, 8)
	health_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	health_bar.add_theme_stylebox_override("background", bar_background)
	health_bar.add_theme_stylebox_override("fill", bar_fill)
	health_row.add_child(health_bar)

	var bottom_right := HudWidgets.corner(root, Vector2(1, 1), Vector4(-300, -70, -24, -14))
	var weapon_row := HBoxContainer.new()
	weapon_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	weapon_row.alignment = BoxContainer.ALIGNMENT_END
	weapon_row.add_theme_constant_override("separation", 12)
	bottom_right.add_child(weapon_row)
	grenade_hud = HudWidgets.bare_label(weapon_row, 15, Color("#d9e04a"), HORIZONTAL_ALIGNMENT_RIGHT)
	grenade_hud.size_flags_vertical = Control.SIZE_SHRINK_END
	weapon_hud = HudWidgets.bare_label(weapon_row, 15, Color(ACCENT, 0.95), HORIZONTAL_ALIGNMENT_RIGHT)
	weapon_hud.size_flags_vertical = Control.SIZE_SHRINK_END
	ammo_hud = HudWidgets.bare_label(weapon_row, 26, WHITE, HORIZONTAL_ALIGNMENT_RIGHT)

	crosshair = HudWidgets.label(root, 20, WHITE)
	crosshair.text = "+"
	crosshair.modulate = Color(1, 1, 1, 0.85)

	if perks != null:
		var cards := CanvasLayer.new()
		cards.layer = 4
		cards.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(cards)
		perk_picker = PerkPicker.new()
		cards.add_child(perk_picker)
		perk_picker.setup(perks, random)
		perk_picker.chosen.connect(_perk_chosen)
		perk_picker.closed.connect(_perks_closed)


func _living_threats() -> int:
	return enemies.size() + creatures.alive_count()


func _update_hunt_arrow() -> void:
	hunt_arrow.hide()
	var count := _living_threats()
	if wave_spawned < wave_quota or count == 0 or count > 3:
		return
	var screen := get_viewport().get_visible_rect().size
	var center := screen*0.5
	var best := INF
	var chosen := Vector2.ZERO
	for group in [enemies, creatures.living]:
		for enemy: Node3D in group:
			var pixel := camera.unproject_position(enemy.position + Vector3.UP)
			if (city and not Avenue.clear(player.position,enemy.position)) or (glacier and not Glacier.clear(player.position,enemy.position)) or (tower and not Tower.clear(player.position,enemy.position)):
				var waypoint := Avenue.waypoint(player.position,enemy.position) if city else (Glacier.waypoint(player.position,enemy.position) if glacier else Tower.waypoint(player.position,enemy.position))
				pixel = center + (camera.unproject_position(waypoint)-camera.unproject_position(player.position)).normalized()*screen.length()
			if Rect2(Vector2.ZERO, screen).has_point(pixel):
				continue
			var distance := enemy.position.distance_squared_to(player.position)
			if distance < best:
				best = distance
				chosen = pixel - center
	if best==INF or chosen.is_zero_approx(): return
	var inset := center-Vector2(34,100)
	hunt_arrow.position = center+chosen/maxf(absf(chosen.x)/maxf(inset.x,1),absf(chosen.y)/maxf(inset.y,1))
	hunt_arrow.rotation = chosen.angle()
	hunt_arrow.show()

func _update_hud() -> void:
	crosshair.visible = using_pad
	if using_pad:
		crosshair.position = camera.unproject_position(weapon_target) - crosshair.size * 0.5
	hit_vignette.visible = immunity > 0.0
	if hit_vignette.visible:
		hit_vignette.color.a = immunity * 0.07
	if hud_fx != null:
		hud_fx.set_score(score)
	if age<hud_clock: return
	hud_clock=age+0.08
	_update_hunt_arrow()
	if mode == "story":
		stage_hud.text = "%s  /  BÖLÜM %02d  ·  %s" % [chapter.act, chapter_index + 1, str(chapter.title)]
	var remaining := maxi(0, wave_quota - wave_spawned) + _living_threats() + second_pulse.remaining
	if mode == "story":
		wave_hud.text = "DALGA %d/%d" % [wave, chapter.waves]
		counter_hud.text = "KALAN %d" % remaining
	else:
		wave_hud.text = "DALGA %s" % (("%d/%d" % [wave, final_wave]) if final_wave > 0 else str(wave))
		counter_hud.text = "KALAN %d   ·   %d LEŞ   ·   ×%.1f" % [remaining, kill_count, _intensity()]
	health_hud.text = "CAN %d" % player.hp
	health_bar.value = player.hp
	health_fill.bg_color = Color("#e0402c").lerp(Color("#f2b04e"), clampf((player.hp - 15) / 30.0, 0.0, 1.0)).lerp(MINT, clampf((player.hp - 45) / 30.0, 0.0, 1.0))
	if world != null:
		world.set_vitality(player.hp / 100.0)
	var weapon_name: String = LOADOUT_NAMES[loadout]
	if bool(legendary36.get(loadout,false)):weapon_name="★ "+weapon_name
	armory_ui36.refresh(weapon_name,_gun_rank(loadout),_get_nearby36() if not _story_goal36() else {})
	ammo_hud.text = "%02d / %02d" % [ammo[loadout], rocket_stock if loadout == Loadout.ROCKET else _capacity(loadout)]
	if loadout==Loadout.FLAME:
		ammo_hud.text="%d%% YAKIT"%roundi(100.*ammo[loadout]/_capacity(loadout))
	if reload_delay > 0.0:
		ammo_hud.text = "Doluyor"
	grenade_hud.text = "  ·  ".join(PackedStringArray(([("BOMBA ×%d" % grenades)] if grenades > 0 else []) + ([("T40 ×%d" % t40_rounds)] if rifle_loadout == Loadout.M4A1 and has_rifle else [])))
	if dragon_rounds36>0:grenade_hud.text+=(" · " if not grenade_hud.text.is_empty() else "")+"DB ×%d"%dragon_rounds36
	if armor36>0:grenade_hud.text+=(" · " if not grenade_hud.text.is_empty() else "")+"ZIRH %d"%armor36
	var interact_key := "A / Çarpı" if using_pad else "F"
	if is_instance_valid(rifle_drop) and player.position.distance_to(rifle_drop.position) < 1.65:
		goal_hud.text = "%s  ·  Otomatik tüfeği al" % interact_key
	elif extracting:
		goal_hud.text = "%s  ·  Tahliyeye geç" % interact_key if player.position.distance_to(EXTRACTION) < 1.8 else "Tahliye noktasına ilerle"
	elif waiting_relay:
		var objective := str(chapter.objective) if wave == int(chapter.waves) else "Kontrol noktasını etkinleştir"
		goal_hud.text = "%s  ·  %s" % [interact_key, objective] if player.position.distance_to(_relay_for_wave()) < 1.5 else ("Son terminale ilerle" if wave == int(chapter.waves) else "Kontrol noktası %d’ye ilerle" % wave)
	elif feedback_time > 0.0:
		goal_hud.text = feedback
	elif mode == "story":
		goal_hud.text = str(chapter.objective)
	elif hunt_arrow.visible:
		goal_hud.text = "Son tehdide ilerle"
	else:
		goal_hud.text = ""
	help_hud.text = "Sol çubuk koş  ·  Sağ çubuk nişan  ·  RT ateş  ·  R3 bıçak" if using_pad else ("WASD koş  ·  Sol tık ateş  ·  Sağ tık bıçak  ·  R doldur  ·  Tab silah  ·  Ctrl çömel" + ("  ·  G bomba" if grenades > 0 else ""))
	# Key help at the start of a run and again when the player picks up a gamepad.
	if using_pad != help_pad:
		help_pad = using_pad
		help_until = age + 6.0
	help_hud.modulate.a = clampf((help_until - age) / 0.7, 0.0, 1.0)
	help_hud.visible = age < help_until
	# Fade only temporary feedback. Keep objectives and interact keys legible.
	goal_hud.modulate.a = smoothstep(0.0, 0.26, feedback_time) if feedback_time > 0.0 and goal_hud.text == feedback else 1.0
	if evacuation: evac.update_hud(self)



func _show_feedback(message: String) -> void:
	feedback = message
	feedback_time = 2.6


func _create_audio() -> void:
	breath42.stream = Assets.sound("res://game/last_breath42.wav")
	landing42.stream = Assets.sound("res://game/impact42.wav")
	knee42.stream = landing42.stream
	knee42.pitch_scale = 1.14
	knee42.volume_db = -9.
	for voice42 in [breath42,knee42,landing42]:
		voice42.bus = Mix32.FOLEY
		add_child(voice42)
	breath42.volume_db = -1.
	landing42.volume_db = -3.
	sweep_voice41.stream = Assets.sound("res://game/sweep41.wav")
	strike_voice41.stream = Assets.sound("res://game/strike41.wav")
	for blade_voice in [sweep_voice41,strike_voice41]:
		blade_voice.bus = Mix32.FOLEY
		blade_voice.volume_db = -6.5
		add_child(blade_voice)
	level_voice = AudioStreamPlayer.new()
	level_voice.bus = Mix32.CUES
	level_voice.volume_db = -11.0
	level_voice.stream = Synth.level_up()
	add_child(level_voice)
	for i in 3:
		var voice := AudioStreamPlayer.new()
		voice.bus = Mix32.BLAST
		voice.stream = Synth.boom(i)
		voice.volume_db = -5.0
		add_child(voice)
		blast_voices.append(voice)
	pump_voice.bus = Mix32.FOLEY
	add_child(pump_voice)
	pump_voice.stream = Assets.sound("res://game/art/pump_trial/pump.mp3")
	pump_voice.volume_db = -2.0
	for rifle: bool in [false, true]:
		var voice := AudioStreamPlayer.new()
		voice.stream = Assets.sound(AK_SINGLE) if rifle else Assets.sound("res://game/art/pump_trial/shot.mp3")
		voice.bus = Mix32.GUNS
		voice.volume_db = Mix32.AK_SINGLE if rifle else Mix32.SPAS
		voice.max_polyphony = 4
		add_child(voice)
		shot_voices.append(voice)
	var rifle_interval := float(SHOT_INTERVALS[1])
	hmg_take = GunTake.new()
	add_child(hmg_take)
	hmg_take.setup(Assets.sound("res://game/sfx/hmg_auto.ogg"), HMG_LOOP_OFFSET, Assets.sound("res://game/sfx/hmg_last.ogg"),
			rifle_interval / float(RATE_FACTOR[Loadout.HEAVY_MG]), Mix32.HMG_AUTO)
	hmg_take.last_voice.volume_db = Mix32.HMG_LAST
	for side in 2:
		# Each Uzi fires every other round of the pair: the right one a little to the right, the left
		# one a little to the left and a shade lower. The mix carries an outdoor echo, so letting go
		# leaves the burst ringing out instead of stopping dead.
		var hand := "l" if side == 1 else "r"
		var take := GunTake.new()
		add_child(take)
		take.setup(Assets.sound("res://game/sfx/uzi_auto_%s.ogg" % hand), UZI_LOOP_OFFSET, Assets.sound("res://game/sfx/uzi_last_%s.ogg" % hand),
				2.0 * rifle_interval / float(RATE_FACTOR[Loadout.DUAL_UZI]), Mix32.UZI_AUTO, 0.97 if side == 1 else 1.0, 0.05, 0.09)
		take.last_voice.volume_db = Mix32.UZI_LAST
		uzi_takes.append(take)
	add_child(m4_audio)
	t40_voice = AudioStreamPlayer.new()
	t40_voice.bus = Mix32.GUNS
	t40_voice.stream = Synth.whomp()
	t40_voice.volume_db = -5.0
	t40_voice.max_polyphony = 2
	add_child(t40_voice)
	ak_auto_voice = AudioStreamPlayer.new()
	ak_auto_voice.bus = Mix32.GUNS
	ak_auto_voice.stream = Assets.sound(AK_AUTO)
	ak_auto_voice.volume_db = Mix32.AK_AUTO
	add_child(ak_auto_voice)
	var launch_voice := AudioStreamPlayer.new()
	launch_voice.stream = Synth.rocket_launch()
	launch_voice.bus = Mix32.GUNS
	launch_voice.volume_db = -7.2
	launch_voice.max_polyphony = 2
	add_child(launch_voice)
	shot_voices.append(launch_voice)
	throw_voice = AudioStreamPlayer.new()
	throw_voice.bus = Mix32.FOLEY
	throw_voice.stream = Synth.grenade_throw()
	throw_voice.volume_db = -13.0
	add_child(throw_voice)
	bounce_voice = AudioStreamPlayer.new()
	bounce_voice.bus = Mix32.FOLEY
	bounce_voice.stream = Synth.grenade_bounce()
	bounce_voice.volume_db = -4.5
	bounce_voice.max_polyphony = 3
	add_child(bounce_voice)
	splash_voice = AudioStreamPlayer2D.new()
	splash_voice.bus = Mix32.FOLEY
	splash_voice.stream = CombatAudio.splash()
	splash_voice.max_distance = 8192.0
	splash_voice.attenuation = 0.0
	add_child(splash_voice)
	projectile_fx.connect("floor_splash", _on_floor_splash)
	reload_sound = AudioStreamPlayer.new()
	reload_sound.bus = Mix32.FOLEY
	reload_sound.volume_db = -0.5
	reload_sound.stream = CombatAudio.reload_clip(false)
	add_child(reload_sound)
	relay_sound = AudioStreamPlayer.new()
	relay_sound.bus = Mix32.CUES
	relay_sound.volume_db = -5.5
	relay_sound.stream = _make_sound(0.075, 330.0, 49.0, 0.32)
	add_child(relay_sound)
	impact_voice = AudioStreamPlayer2D.new()
	impact_voice.bus = Mix32.FOLEY
	impact_voice.stream = CombatAudio.impact()
	impact_voice.max_distance = 8192.0
	impact_voice.attenuation = 0.0
	impact_voice.max_polyphony = 3
	add_child(impact_voice)


func _play_impact(at: Vector3, pellet_count: int, head: bool) -> void:
	var distance := at.distance_to(player.global_position)
	impact_voice.position = camera.unproject_position(at)
	var level := 7.5 if head else (6.5 if pellet_count == 1 else 5.5)
	impact_voice.volume_db = level - distance * 0.7
	impact_voice.play()


func _casing_surface42(at: Vector3) -> StringName:
	# Always use the landing point. No texture readback or camera-space lookup
	# is needed on the seven arenas, including their mixed-material borders.
	if grove:
		# The main trail and fork use the same centre lines as grove_floor.
		var z := at.z + 5.5
		var trail := absf(at.x - (11. - .78*z + .48*sin(z*.62)))
		if at.z < 15. and trail < .57: return &"stone"
		if trail < 1.08 or absf(at.z - (6. + 2.*sin(at.x*.31) + .82*sin(at.x*.59))) < .32: return &"earth"
		return &"grass"
	if frost: return &"snow" if absf(at.z) > 1.6 else &"stone"
	if glacier: return &"ice" if Glacier.inside(at,1.1) else &"snow"
	if tower: return &"stone"
	if city: return &"concrete"
	if map_id=="citadel":
		return &"snow" if absf(at.x)>13.5 or at.z>14. else &"stone"
	if map_id=="oasis":
		# Approximate the irregular apron and the submerged edges in plate UVs.
		var u := .5 + at.x/Court.WIDTH
		var v := .5 + at.z/Court.DEPTH
		var side := absf(u-.5)
		if v>.888-.103*minf(1.,side*2.) or (side>.24 and v<.393-.12*(side-.24)): return &"water"
		if v<.327 and side<.067: return &"stone"
		if (v>.732 and v<.824 and side>.075) or (v>.48 and v<.64 and u>.263 and u<.36): return &"stone"
		return &"sand"
	var floor_kind := projectile_surfaces.floor_at(at)
	return projectile_surfaces.step_at(at) if floor_kind==&"earth" else floor_kind


func _on_casing_contact(at: Vector3, rifle: bool, strength: float) -> void:
	var distance := at.distance_to(player.global_position)
	if frost and at.y < -1.:
		# The deep snow muffles impacts below the parapet.
		distance *= .55
		strength *= .55
	if distance > 9. or strength < .1: return
	casing_audio.play_contact(camera.unproject_position(at),distance,rifle,_casing_surface42(at),strength)


func _on_floor_splash(at: Vector3) -> void:
	var distance := at.distance_to(player.global_position)
	if distance > 9.0 or splash_voice.playing:
		return
	splash_voice.position = camera.unproject_position(at)
	splash_voice.volume_db = 5.0 - distance * 0.9
	splash_voice.play()


func _make_sound(duration: float, frequency: float, decay: float, noise_level: float) -> AudioStreamWAV:
	const SAMPLE_RATE := 22050
	var sample_count := roundi(duration * SAMPLE_RATE)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	var filter := 0.0
	for i in sample_count:
		var time := float(i) / SAMPLE_RATE
		var noise := random.randf_range(-1.0, 1.0)
		filter = lerpf(filter, noise, 0.53)
		var pulse := sin(TAU * frequency * time / (1.0 + time * 4.5))
		var sound := (filter * noise_level + pulse * (1.0 - noise_level)) * exp(-time * decay)
		data.encode_s16(i * 2, roundi(sound * 24500.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.data = data
	return stream


# ---------------------------------------------------------------- levels and perks

func _rate_scale() -> float:
	return (perks.rate_scale() if perks != null else 1.0) * (1.25 if adrenaline > 0.0 else 1.0)


## Walking and running pace for the gun in hand: the heavy machine gun weighs the carrier down.
func _carry_pace() -> float:
	return HEAVY_MG_PACE if selected_weapon == 1 and rifle_loadout == Loadout.HEAVY_MG else 1.0


func _speed_scale() -> float:
	return combos.speed_scale(self) * (perks.speed_scale() if perks != null else 1.0) * (1.25 if adrenaline > 0.0 else 1.0)


func _capacity(slot: int) -> int:
	return _mag36(slot,_gun_rank(slot))


# Experience, healing and burning corpses for one kill.
func _reward_kill(experience: float, at: Vector3) -> void:
	if perks == null or ended:
		return
	if perks.leech() > 0 and player.hp > 0:
		player.hp = mini(100, player.hp + perks.leech())
	if not bursting and perks.ember_chance() > 0.0 and random.randf() < perks.ember_chance():
		_ember_burst.call_deferred(at)
	var gained := perks.gain(experience)
	if gained > 0:
		_level_flourish()


func _level_flourish() -> void:
	if hud_fx != null:
		hud_fx.level_up(perks.level)
	level_voice.play()
	var at := player.global_position
	_ring(at, Color("#f2b04e"), 3.2, 0.7)
	_light_pillar(at)


# A short column of light on the player.
func _light_pillar(at: Vector3) -> void:
	var pillar := MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.top_radius = 0.62
	tube.bottom_radius = 0.62
	tube.height = 4.2
	tube.cap_top = false
	tube.cap_bottom = false
	pillar.mesh = tube
	pillar.material_override = _glow_material(Color("#ffc46a"), 0.32)
	pillar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pillar.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(pillar)
	pillar.global_position = at + Vector3.UP * 2.1
	var light := OmniLight3D.new()
	light.light_color = Color("#ffcf7a")
	light.light_energy = 2.6
	light.omni_range = 6.0
	light.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(light)
	light.global_position = at + Vector3.UP * 1.4
	var fade := create_tween().set_parallel(true)
	fade.tween_property(pillar, "scale", Vector3(0.05, 1.3, 0.05), 0.65).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	fade.tween_property(pillar.material_override, "albedo_color:a", 0.0, 0.65)
	fade.tween_property(light, "light_energy", 0.0, 0.6)
	fade.chain().tween_callback(func():
		pillar.queue_free()
		light.queue_free())


func _glow_material(color: Color, alpha: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.no_depth_test = false
	material.albedo_color = Color(color, alpha)
	return material


# A flat ring racing out over the ground.
func _ring(at: Vector3, color: Color, radius: float, duration: float, alpha := 0.6) -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.9
	torus.outer_radius = 1.0
	torus.rings = 48
	torus.ring_segments = 6
	ring.mesh = torus
	ring.material_override = _glow_material(color, alpha)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(ring)
	ring.global_position = at + Vector3.UP * 0.12
	ring.scale = Vector3(0.3, 0.05, 0.3)
	var grow := create_tween().set_parallel(true)
	grow.tween_property(ring, "scale", Vector3(radius, 0.05, radius), duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	grow.tween_property(ring.material_override, "albedo_color:a", 0.0, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	grow.chain().tween_callback(ring.queue_free)


func _play_blast(at: Vector3, extra_db: float) -> void:
	if blast_voices.is_empty():
		return
	var voice := blast_voices[blast_count % blast_voices.size()]
	voice.stream = Synth.boom(blast_count)
	blast_count += 1
	var distance := at.distance_to(player.global_position)
	voice.volume_db = -0.7 + extra_db - clampf(distance - 4.0, 0.0, 30.0) * 0.45
	voice.pitch_scale = random.randf_range(0.9, 1.08)
	voice.play()


# A burning corpse bursts: walkers close by go down, giants are scorched.
func _ember_burst(at: Vector3) -> void:
	if ended or perks == null:
		return
	var radius := perks.ember_radius()
	var ground := Vector2(at.x, at.z)
	bursting = true
	for enemy: Fighter in enemies.duplicate():
		var spot := enemy.global_position
		if ground.distance_to(Vector2(spot.x, spot.z)) > radius:
			continue
		var push := (spot - at + Vector3.UP * 0.1).normalized()
		if enemy.giant:
			enemy.hp -= _walker_health() * 2
			enemy.stagger = maxf(enemy.stagger, 0.45)
			if enemy.hp <= 0:
				_kill(enemy, push, spot)
		else:
			_kill(enemy, push, spot)
	creatures.blast(at, radius)
	props.blast(at, radius * 0.8)
	bursting = false
	combat_glow.impact(at, Vector3.UP, &"stone")
	_add_sparks(to_local(at) + Vector3.UP * 0.4, Vector3(0.0, 1.0, 0.0), 16)
	fire_fx.explosion(at, radius, FireFx.Blast.EMBER)
	camera_shake = maxf(camera_shake, 0.3)
	_play_blast(at, -3.0)


# A pressure wave from the player: walkers in reach are thrown back and stagger.
func _shockwave(center: Vector3, radius: float, wound: bool) -> void:
	for enemy: Fighter in enemies.duplicate():
		if enemy.leap_timer > 0.0:
			continue
		var away := enemy.global_position - center
		away.y = 0.0
		var distance := away.length()
		if distance > radius:
			continue
		var direction := away / distance if distance > 0.01 else Vector3.RIGHT.rotated(Vector3.UP, random.randf() * TAU)
		var shove := (radius - distance) * 0.7 + 0.8
		enemy.knock = direction * sqrt(60.0 * shove) / maxf(1.0, enemy.bulk)
		enemy.stagger = maxf(enemy.stagger, 0.7)
		if enemy.zombie_rig != null and enemy.swing_time < 0.0:
			enemy.zombie_rig.react_to_hit(direction, 0.35)
		if wound:
			enemy.hp -= roundi(_walker_health() * 0.25)
			if enemy.hp <= 0:
				_kill(enemy, direction, enemy.global_position)
	props.blast(center, radius * 0.6)
	_ring(center, Color("#8fd0ff"), radius, 0.34, 0.45)
	camera_shake = maxf(camera_shake, 0.24)
	var voice := blast_voices[blast_count % blast_voices.size()]
	blast_count += 1
	voice.stream = Synth.whomp()
	voice.volume_db = -6.1
	voice.pitch_scale = 1.0
	voice.play()


func _second_wind() -> void:
	combos.on_revive(self)
	second_wind_used = true
	player.hp = 35
	revival_left = 2.0
	immunity = revival_left
	_shockwave(player.global_position, 5.5, true)
	if hud_fx != null:
		hud_fx.wave_banner("SON NEFES", "Bir şans daha", Color("#6fd6b0"))


func _open_perks() -> void:
	if perks == null or perk_picker == null or perks.pending <= 0 or choosing or ended:
		return
	choosing = true
	Input.action_release("fire")
	if hud_fx != null:
		hud_fx.hide()
	perk_picker.open(using_pad)
	get_tree().paused = true


## Close the cards at once, leaving the tree paused (the pause menu is taking over).
func close_perks_now() -> void:
	if not choosing:
		return
	choosing = false
	fire_lock = true
	perk_picker.hide()
	if hud_fx != null:
		hud_fx.show()


func _perk_chosen(id: String) -> void:
	if perks != null and perks.take(id):
		_apply_perk_effect(id)


func _apply_perk_effect(id: String) -> void:
	if mode == "survival" and not evacuation and perks != null:
		wave_quota += reinforcements.cards(perks.ranks,wave_clock)
	match id:
		"supply":
			player.hp = mini(100, player.hp + 35)
			score += 500
		"mag":
			# A bigger magazine arrives full.
			for slot in [Loadout.HEAVY_SHOTGUN, rifle_loadout]:
				ammo[slot] = _capacity(slot)
		"bandage":
			player.hp = 100
			if hud_fx != null:
				hud_fx.popup(player.global_position + Vector3.UP * 2.2, "+CAN", Color("#7dff9a"), true)


func _perks_closed() -> void:
	if not choosing:
		return
	choosing = false
	fire_lock = true
	if hud_fx != null:
		hud_fx.show()
	get_tree().paused = false
	# Ease back into the fight instead of snapping to full speed.
	Engine.time_scale = 0.35
	var ease_in := create_tween()
	ease_in.set_ignore_time_scale(true)
	ease_in.tween_property(Engine, "time_scale", 1.0, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


# ---------------------------------------------------------------- perks and power-ups

func _tend_perk_effects(delta: float) -> void:
	if perks == null or ended:
		return
	var regen: float = perks.regen_rate()
	if regen > 0.0 and player.hp > 0 and player.hp < 100:
		regen_store += regen * delta
		var whole := int(regen_store)
		if whole > 0:
			regen_store -= whole
			player.hp = mini(100, player.hp + whole)
	_tend_poison(delta)
	if ended:
		return
	_tend_plague(delta)


# Poison eats a walker's remaining health evenly, so it falls when the five seconds run out.
func _tend_poison(delta: float) -> void:
	for key in poisoned.keys():
		if not is_instance_valid(key) or not enemies.has(key):
			poisoned.erase(key)
			continue
		var enemy: Fighter = key
		var state: Array = poisoned[enemy]
		var step := minf(delta, state[0])
		state[1] += float(maxi(enemy.hp, 0)) * step / maxf(state[0], 0.0001)
		state[0] -= delta
		state[2] -= delta
		if state[2] <= 0.0:
			state[2] = 0.09
			rocket_fx.tinted_wisp(enemy.global_position + Vector3(random.randf_range(-0.25, 0.25), random.randf_range(0.9, 1.7), random.randf_range(-0.25, 0.25)), Color(0.45, 0.95, 0.2), 1.6)
		var whole := int(state[1])
		if whole > 0:
			state[1] -= whole
			enemy.hp -= whole
		if enemy.hp <= 0 or state[0] <= 0.0:
			poisoned.erase(enemy)
			_kill(enemy, -enemy.global_transform.basis.z)
			if ended:
				return


# The plague: walkers near the player catch it, the sick pass it on and waste away.
func _tend_plague(delta: float) -> void:
	if perks.rank("plague") <= 0:
		return
	plague_clock -= delta
	if plague_clock <= 0.0:
		plague_clock = 0.25
		var hero := player.global_position
		var sick := plagued.keys()
		for enemy: Fighter in enemies:
			if plagued.has(enemy):
				continue
			var at := enemy.global_position
			if Vector2(at.x - hero.x, at.z - hero.z).length() < PLAGUE_REACH:
				_infect(enemy)
				continue
			for carrier in sick:
				if is_instance_valid(carrier) and carrier.global_position.distance_to(at) < PLAGUE_SPREAD and random.randf() < 0.35:
					_infect(enemy)
					break
	for key in plagued.keys():
		if not is_instance_valid(key) or not enemies.has(key):
			plagued.erase(key)
			continue
		var enemy: Fighter = key
		var state: Array = plagued[enemy]
		state[0] += PLAGUE_DAMAGE * delta * (0.5 if enemy.giant else 1.0)
		state[1] -= delta
		if state[1] <= 0.0:
			state[1] = 0.16
			rocket_fx.tinted_wisp(enemy.global_position + Vector3(random.randf_range(-0.3, 0.3), random.randf_range(0.4, 1.6), random.randf_range(-0.3, 0.3)), Color(0.72, 0.78, 0.2), 1.3)
		var whole := int(state[0])
		if whole > 0:
			state[0] -= whole
			enemy.hp -= whole
			if enemy.hp <= 0:
				plagued.erase(enemy)
				_kill(enemy, -enemy.global_transform.basis.z)
				if ended:
					return


func _infect(enemy: Fighter) -> void:
	plagued[enemy] = [0.0, 0.0]
	if not poisoned.has(enemy):
		power_ups.sicken(enemy, Color(0.75, 0.85, 0.12))


func _paralyse(enemy: Fighter) -> void:
	paralysed[enemy] = PARALYSIS
	enemy.swing_time = -1.0
	enemy.attack = 0.0
	enemy.leap_prep = 0.0
	enemy.leap_timer = 0.0
	if enemy.zombie_rig != null:
		enemy.zombie_rig.position.y = 0.0
	power_ups.encase(enemy, PARALYSIS, Color(0.66, 0.78, 1.0))
	combos.on_frost(self, enemy)
	if hud_fx != null:
		hud_fx.popup(enemy.global_position + Vector3.UP * 2.1, "FELÇ", Color("#9fd8ff"), false)


func _power_up_started(kind: int) -> void:
	if kind == PowerUps.Kind.FREEZE:
		for enemy in enemies:
			enemy.swing_time = -1.0
			enemy.attack = 0.0
	camera_shake = maxf(camera_shake, 0.18)


func _power_up_ended(kind: int) -> void:
	if kind == PowerUps.Kind.BULLET_TIME:
		echo_trail.offer(self)


## One AK round: the first of a pull is the single shot, the second starts the full-auto take.
func _ak_round() -> void:
	ak_burst += 1
	ak_quiet = 0.0
	if ak_burst == 1:
		shot_voices[1].play()
	elif ak_burst == 2 or not ak_auto_voice.playing or ak_end_at >= 0.0:
		ak_end_at = -1.0
		ak_auto_voice.play(AK_ENTRY)


func _tend_ak_sound(delta: float) -> void:
	if ak_burst == 0 and ak_end_at < 0.0:
		return
	ak_quiet += delta
	var at := ak_auto_voice.get_playback_position() if ak_auto_voice.playing else 0.0
	if ak_burst > 0 and ak_quiet > AK_BURST_GAP:
		# Fire stopped: finish at the next gap between rounds with the take's own ending.
		ak_burst = 0
		ak_end_at = -1.0
		if ak_auto_voice.playing and at < AK_TAIL:
			ak_end_at = AK_TAIL
			for gap: float in AK_GAPS:
				if gap >= at:
					ak_end_at = gap
					break
	if not ak_auto_voice.playing:
		ak_end_at = -1.0
		return
	if ak_end_at >= 0.0:
		if at >= ak_end_at:
			ak_end_at = -1.0
			if at < AK_TAIL:
				ak_auto_voice.play(AK_TAIL)
	elif ak_burst > 0 and at >= AK_LOOP_END:
		ak_auto_voice.play(AK_LOOP_START)


## Stops all recorded bursts, including the last M4A1 decay.
func _silence_bursts() -> void:
	m4_audio.silence()
	if hmg_take != null:
		hmg_take.silence()
		for take in uzi_takes:
			take.silence()
	ak_burst = 0
	ak_end_at = -1.0
	if is_instance_valid(ak_auto_voice):
		ak_auto_voice.stop()


## An artillery shell lands on a smoke marker.
func _artillery_blast(at: Vector3, radius: float, look: float) -> void:
	if ended:
		return
	var center := Vector3(at.x, ProjectileFX.FLOOR_Y, at.z)
	_explode(center, radius, FireFx.Blast.FUEL, look, true)
	rocket_fx.honeycomb(center, radius)
	camera_shake = maxf(camera_shake, 0.36)


# ---------------------------------------------------------------- fire

const BURN_TIME := 2.0

func _ignite38(enemy: Fighter) -> void:
	if burning.has(enemy) or enemy.hp <= 0 or not enemies.has(enemy):
		return
	var burn := Burn38.new()
	burn.left = BURN_TIME
	burning[enemy] = burn
	fire_fx.burn_body(enemy, BURN_TIME)

# Burning fuel sets walkers alight; once lit they burn on even after leaving it.
func _process_burning(delta: float) -> void:
	if ended:
		return
	if not fire_fx.pools.is_empty():
		for enemy in enemies:
			if not burning.has(enemy) and fire_fx.burning_at(enemy.global_position):
				_ignite38(enemy)
		# Standing in the fire hurts on its own clock. It must not grant the hit immunity
		# that paces melee, or a player in the flames would shrug off nearly every bite.
		if fire_fx.burning_at(player.global_position):
			fire_sting -= delta
			if fire_sting <= 0.0:
				fire_sting = 0.7
				_damage_player(6, false)
				if ended:
					return
	if burning.is_empty():
		return
	# A despawn can leave a freed key. Validate before the Fighter cast,
	# otherwise the typed loop itself aborts and retries on every tick.
	for key in burning.keys():
		if not is_instance_valid(key) or not enemies.has(key):
			burning.erase(key)
			continue
		var enemy: Fighter = key
		var state: Burn38 = burning[enemy]
		state.left -= delta
		var rig := enemy.zombie_rig
		if is_instance_valid(rig) and state.left <= MocapZombie.BUCKLE_TIME:
			var dt := maxf(0., minf(delta + state.left, MocapZombie.BUCKLE_TIME) - maxf(0., state.left))
			rig.buckle(dt)
			if enemy.leaper:
				rig.position.y *= maxf(0.,state.left)/maxf(.00001, maxf(0.,state.left)+dt)
		if state.left <= .00001:
			enemy.hp = 0
			_kill(enemy, -enemy.global_transform.basis.z)
			continue
		if is_instance_valid(rig) and is_instance_valid(rig.outfit):
			rig.outfit.set_instance_shader_parameter(&"scorch38", 1.0-state.left/BURN_TIME)
