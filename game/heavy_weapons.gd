extends RefCounted
## The rifle-slot bonus weapons: an M4A1 with a T40 launcher under the barrel, a pair of
## machine pistols for the "Çift Uzi", and a belt-fed heavy machine gun.
##
## Every weapon is built in the muzzle's frame, the frame the AK-47 uses: the muzzle at the
## origin, the bore along -Z, the body running back along +Z, top +Y. The M4A1 and the machine
## pistol are scanned meshes (game/models, see CREDITS.md); the machine gun, the launcher and
## its 40 mm round are turned and boxed here, like the RPG-7.

const RPG7 := preload("res://game/rpg7.gd")
const ModelKit := preload("res://game/model_kit.gd")

## Muzzle of each scanned mesh in its own frame (measured from the baked mesh: the mean of the
## vertices at the very front).
const M4_MUZZLE := Vector3(-0.002, 0.042, -0.415)
const UZI_MUZZLE := Vector3(0.0, 0.0956, -0.149)
## Where the hand closes on the machine pistol's grip, in its own frame.
const UZI_GRIP := Vector3(0.0, 0.036, 0.007)
## The launcher's mouth in the rifle's muzzle frame: under the handguard, behind the front sight.
const T40_MUZZLE := Vector3(0.0, -0.062, 0.205)


## The M4A1 with its T40 under the barrel. "Launcher" is the T40 and "LauncherMuzzle" its mouth.
static func m4a1() -> Node3D:
	var root := Node3D.new()
	root.name = "M4A1"
	var body := _scanned("m4a1")
	if body != null:
		body.position = -M4_MUZZLE
		root.add_child(body)
	var launcher := t40()
	launcher.name = "Launcher"
	root.add_child(launcher)
	var mouth := Node3D.new()
	mouth.name = "LauncherMuzzle"
	mouth.position = T40_MUZZLE
	root.add_child(mouth)
	return root


## A machine pistol with its muzzle at the origin.
static func uzi() -> Node3D:
	var root := Node3D.new()
	root.name = "Uzi"
	var body := _scanned("uzi")
	if body != null:
		body.position = -UZI_MUZZLE
		root.add_child(body)
	return root


## Where the grip sits relative to the muzzle (both in the pistol's frame).
static func uzi_grip_from_muzzle() -> Vector3:
	return UZI_GRIP - UZI_MUZZLE


static func _scanned(name: String) -> MeshInstance3D:
	var mesh := ModelKit.mesh(name)
	if mesh == null:
		return null
	var instance := MeshInstance3D.new()
	instance.name = "Body"
	instance.mesh = mesh
	instance.material_override = ModelKit.material(name)
	return instance


## T40: a short 40 mm tube on a rail clamp, with its own trigger housing and grip guard.
## Built in the rifle's muzzle frame, so it can be added to the rifle as it is.
static func t40() -> Node3D:
	var root := Node3D.new()
	var axis := T40_MUZZLE.y
	var olive := material(&"olive")
	var dark := RPG7.material(&"dark")
	var steel := RPG7.material(&"steel")
	# Barrel: a 40 mm bore in a ribbed tube, slightly flared at the mouth.
	var tube := RPG7._part(root, RPG7.lathe(([
		Vector2(0.205, 0.0200), Vector2(0.205, 0.0262), Vector2(0.214, 0.0272), Vector2(0.222, 0.0262),
		Vector2(0.420, 0.0262), Vector2(0.420, 0.0200)]), 22), olive)
	tube.position.y = axis
	var bore := RPG7._part(root, RPG7.lathe([Vector2(0.208, 0.0), Vector2(0.208, 0.0201), Vector2(0.300, 0.0201), Vector2(0.300, 0.0)], 18), material(&"bore"))
	bore.position.y = axis
	for z in [0.255, 0.300, 0.345]:
		var rib := RPG7._part(root, RPG7.lathe(RPG7._band(z, 0.0276, 0.010), 22), dark)
		rib.position.y = axis
	# Rail clamp up to the handguard and the breech housing behind the tube.
	RPG7._box(root, Vector3(0, axis + 0.030, 0.315), Vector3(0.026, 0.016, 0.200), dark)
	RPG7._box(root, Vector3(0, axis + 0.002, 0.448), Vector3(0.050, 0.052, 0.058), olive)
	RPG7._box(root, Vector3(0, axis + 0.002, 0.479), Vector3(0.046, 0.046, 0.006), dark)
	# Trigger, its guard and the release latch on the left.
	RPG7._box(root, Vector3(0, axis - 0.038, 0.452), Vector3(0.006, 0.022, 0.006), steel).rotation.x = 0.3
	RPG7._box(root, Vector3(0, axis - 0.054, 0.448), Vector3(0.014, 0.005, 0.054), dark)
	RPG7._box(root, Vector3(-0.026, axis + 0.004, 0.430), Vector3(0.006, 0.016, 0.022), steel)
	# Leaf sight on top of the clamp.
	RPG7._box(root, Vector3(-0.018, axis + 0.050, 0.290), Vector3(0.004, 0.024, 0.016), dark)
	return root


## The 40 mm round in flight: an olive body with a brass driving band and a yellow-marked ogive.
static func t40_round() -> Node3D:
	var shell := Node3D.new()
	shell.name = "T40 round"
	RPG7._part(shell, RPG7.lathe(([
		Vector2(-0.030, 0.0), Vector2(-0.030, 0.0060), Vector2(-0.026, 0.0130), Vector2(-0.018, 0.0178),
		Vector2(-0.008, 0.0198), Vector2(0.018, 0.0198), Vector2(0.024, 0.0180), Vector2(0.024, 0.0)]), 18), material(&"olive"))
	RPG7._part(shell, RPG7.lathe(RPG7._band(0.010, 0.0204, 0.008), 18), material(&"brass"))
	RPG7._part(shell, RPG7.lathe(RPG7._band(-0.010, 0.0202, 0.004), 18), material(&"marking"))
	return shell


## A belt-fed machine gun, about 1.1 m: flash hider, long barrel with a carry handle and folded
## bipod, perforated heat shield, a box receiver with a hinged feed cover, the ammunition box
## hung on the left with the belt running into the feed tray, pistol grip and a solid stock.
## The pistol grip is where the AK-47's is (0.68 m behind the muzzle), so the hands and the
## muzzle point stay where the rifle animations put them.
static func heavy_mg() -> Node3D:
	var root := Node3D.new()
	root.name = "HeavyMG"
	var steel := RPG7.material(&"steel")
	var dark := RPG7.material(&"dark")
	var grip := RPG7.material(&"grip")
	var olive := material(&"olive")
	var brass := material(&"brass")
	# Flash hider, barrel and gas tube.
	RPG7._part(root, RPG7.lathe(([
		Vector2(0.000, 0.0080), Vector2(0.000, 0.0150), Vector2(0.070, 0.0150), Vector2(0.074, 0.0120), Vector2(0.074, 0.0080)]), 16), dark)
	for slot in 5:
		var cut := RPG7._box(root, Vector3(0, 0, 0.030), Vector3(0.0305, 0.004, 0.044), material(&"bore"))
		cut.rotation.z = slot * PI / 5.0
	RPG7._part(root, RPG7.lathe(([Vector2(0.070, 0.0), Vector2(0.070, 0.0118), Vector2(0.560, 0.0118), Vector2(0.560, 0.0)]), 16), steel)
	RPG7._part(root, RPG7.lathe(RPG7._band(0.180, 0.0136, 0.020), 16), dark)
	var gas := RPG7._part(root, RPG7.lathe(([Vector2(0.180, 0.0), Vector2(0.180, 0.0085), Vector2(0.500, 0.0085), Vector2(0.500, 0.0)]), 12), dark)
	gas.position.y = -0.026
	# Front sight post on its block.
	RPG7._box(root, Vector3(0, 0.020, 0.100), Vector3(0.016, 0.016, 0.022), dark)
	RPG7._box(root, Vector3(0, 0.040, 0.100), Vector3(0.004, 0.026, 0.006), dark)
	# Folded bipod under the barrel, hinged at the gas block.
	for side in [-1.0, 1.0]:
		var leg := RPG7._box(root, Vector3(0.013 * side, -0.048, 0.300), Vector3(0.008, 0.010, 0.250), steel)
		leg.rotation.y = 0.015 * side
		RPG7._box(root, Vector3(0.013 * side, -0.048, 0.168), Vector3(0.014, 0.012, 0.020), material(&"rubber"))
	RPG7._box(root, Vector3(0, -0.036, 0.440), Vector3(0.040, 0.020, 0.030), dark)
	# Barrel carry handle.
	RPG7._box(root, Vector3(0, 0.030, 0.430), Vector3(0.016, 0.026, 0.016), dark)
	RPG7._box(root, Vector3(0, 0.030, 0.520), Vector3(0.016, 0.026, 0.016), dark)
	var handle := RPG7._grip(root, Vector3(0, 0.050, 0.475), 0.120, 0.024, grip)
	handle.rotation.x = PI * 0.5
	# Heat shield: a box shroud with rows of cooling holes.
	RPG7._box(root, Vector3(0, -0.004, 0.555), Vector3(0.062, 0.066, 0.120), dark)
	for row in 2:
		for column in 4:
			var hole := RPG7._box(root, Vector3(0.0315, 0.006 - row * 0.024, 0.512 + column * 0.028), Vector3(0.004, 0.012, 0.016), material(&"bore"))
			hole.rotation.x = 0.0
			var other := RPG7._box(root, Vector3(-0.0315, 0.006 - row * 0.024, 0.512 + column * 0.028), Vector3(0.004, 0.012, 0.016), material(&"bore"))
			other.rotation.x = 0.0
	# Receiver with its feed cover, cover latch and rear sight.
	RPG7._box(root, Vector3(0, -0.004, 0.760), Vector3(0.072, 0.098, 0.300), steel)
	RPG7._box(root, Vector3(0, 0.054, 0.700), Vector3(0.076, 0.022, 0.190), dark)
	RPG7._box(root, Vector3(0, 0.068, 0.618), Vector3(0.040, 0.008, 0.030), dark)
	RPG7._box(root, Vector3(0, 0.074, 0.820), Vector3(0.030, 0.016, 0.026), dark)
	RPG7._box(root, Vector3(0, 0.090, 0.820), Vector3(0.004, 0.020, 0.006), dark)
	RPG7._box(root, Vector3(0.037, 0.010, 0.740), Vector3(0.004, 0.030, 0.070), dark)
	RPG7._box(root, Vector3(0.040, 0.012, 0.770), Vector3(0.010, 0.008, 0.040), steel)
	# Ammunition box on the left and the belt rising into the feed tray.
	RPG7._box(root, Vector3(-0.086, -0.058, 0.690), Vector3(0.082, 0.130, 0.150), olive)
	RPG7._box(root, Vector3(-0.086, 0.008, 0.690), Vector3(0.086, 0.008, 0.154), RPG7.material(&"dark"))
	RPG7._box(root, Vector3(-0.128, -0.050, 0.690), Vector3(0.002, 0.030, 0.080), material(&"marking"))
	RPG7._box(root, Vector3(-0.048, -0.040, 0.690), Vector3(0.008, 0.040, 0.110), dark)
	for link in 6:
		var t := link / 5.0
		var round := RPG7._part(root, RPG7.lathe(([Vector2(-0.034, 0.0), Vector2(-0.034, 0.0022), Vector2(-0.026, 0.0046), Vector2(0.020, 0.0060), Vector2(0.030, 0.0060), Vector2(0.030, 0.0)]), 8), brass)
		round.position = Vector3(lerpf(-0.074, -0.040, t), lerpf(0.020, 0.030, t * t), 0.640 + link * 0.020)
		round.rotation.y = 0.12
		RPG7._box(root, round.position + Vector3(0, -0.004, 0.0), Vector3(0.012, 0.004, 0.010), dark)
	# Pistol grip, trigger and guard.
	var pistol := RPG7._grip(root, Vector3(0, -0.105, 0.712), 0.110, 0.036, grip)
	pistol.rotation.x = -0.30
	RPG7._box(root, Vector3(0, -0.064, 0.672), Vector3(0.005, 0.024, 0.006), steel).rotation.x = 0.35
	RPG7._box(root, Vector3(0, -0.082, 0.668), Vector3(0.014, 0.005, 0.060), dark)
	RPG7._box(root, Vector3(0, -0.068, 0.640), Vector3(0.014, 0.030, 0.006), dark)
	# Stock: a tapered solid stock with a rubber butt plate and the top shoulder strap.
	var stock := RPG7._box(root, Vector3(0, -0.034, 1.000), Vector3(0.050, 0.096, 0.220), grip)
	stock.rotation.x = 0.06
	RPG7._box(root, Vector3(0, -0.040, 1.116), Vector3(0.054, 0.120, 0.016), material(&"rubber"))
	RPG7._box(root, Vector3(0, 0.020, 0.958), Vector3(0.020, 0.010, 0.150), dark)
	RPG7._box(root, Vector3(0, -0.006, 0.896), Vector3(0.060, 0.080, 0.016), dark)
	# Sling swivels.
	RPG7._box(root, Vector3(0, -0.030, 0.360), Vector3(0.006, 0.014, 0.020), dark)
	RPG7._box(root, Vector3(0, -0.090, 1.070), Vector3(0.006, 0.014, 0.020), dark)
	return root


static var _materials := {}


static func material(kind: StringName) -> StandardMaterial3D:
	if _materials.has(kind):
		return _materials[kind]
	var made := StandardMaterial3D.new()
	made.cull_mode = BaseMaterial3D.CULL_DISABLED
	match kind:
		&"olive":
			made.albedo_color = Color("#4b5236")
			made.metallic = 0.25
			made.roughness = 0.62
		&"brass":
			made.albedo_color = Color("#b8913f")
			made.metallic = 0.85
			made.roughness = 0.34
		&"marking":
			made.albedo_color = Color("#c9a43a")
			made.roughness = 0.6
		&"bore":
			made.albedo_color = Color("#0c0d0c")
			made.roughness = 0.9
		_:
			made.albedo_color = Color("#1d1e1c")
			made.roughness = 0.9
	_materials[kind] = made
	return made
