extends Node
# Round 16: the photographed olive grove (Zeytinlik).
#  - The map exists, uses the grove ground style and is lit by its photographed sky.
#  - Olive trees, shrubs, grass and path-side walls are built; nothing solid stands on a path.
#  - Trees and walls stop walkers and bullets; the walls are low cover (shots above them pass).
#  - Trees and walls do not depend on the order chunks are built in.
#  - Paths sound like gravel underfoot.
const EndlessWorld := preload("res://game/endless_world.gd")
const WorldMaps := preload("res://game/world_maps.gd")
const PlantKit := preload("res://game/plant_kit.gd")
const ProjectileSurfaces := preload("res://game/projectile_surfaces.gd")

var fails := 0
var checks := 0

func _ready() -> void:
	call_deferred("go")

func check(ok: bool, what: String) -> void:
	checks += 1
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		fails += 1

func _world(at: Vector3) -> EndlessWorld:
	var world := EndlessWorld.new()
	add_child(world)
	world.setup(WorldMaps.find("olive"), 4242, false)
	world.prebuild(at, 46.0)
	return world

# Instance origins of every plant or model kind in the built chunks, keyed by kind.
func _placed(world: EndlessWorld) -> Dictionary:
	var by_mesh := {}
	for kind in world._shared:
		by_mesh[world._shared[kind][0]] = kind
	var result := {}
	for key in world.chunks:
		var chunk = world.chunks[key]
		for child in chunk.node.get_children():
			if child is MultiMeshInstance3D and child.multimesh and by_mesh.has(child.multimesh.mesh):
				var kind: StringName = by_mesh[child.multimesh.mesh]
				if not result.has(kind):
					result[kind] = []
				for i in child.multimesh.instance_count:
					result[kind].append(child.global_transform * child.multimesh.get_instance_transform(i).origin)
	return result

func _count(placed: Dictionary, prefix: String) -> int:
	var total := 0
	for kind in placed:
		if str(kind).begins_with(prefix):
			total += placed[kind].size()
	return total

func go() -> void:
	var info := WorldMaps.find("olive")
	check(str(info.get("id", "")) == "olive" and int(info.get("style", 0)) == 6 and bool(info.get("endless", false)), "Zeytinlik is an endless map with the grove ground")
	for name in ["olive_a", "olive_b", "olive_c", "shrub_0", "bush_0", "deadwood_0"]:
		check(PlantKit.exists(name) and PlantKit.mesh(name) != null, "plant %s is in the game" % name)
	var world := _world(Vector3.ZERO)
	var env: Environment = world.environment
	check(env.background_mode == Environment.BG_SKY and env.sky != null and env.sky.sky_material is PanoramaSkyMaterial and (env.sky.sky_material as PanoramaSkyMaterial).panorama != null, "the photographed sky is behind the map")
	check(env.ambient_light_source == Environment.AMBIENT_SOURCE_SKY and env.tonemap_mode == Environment.TONE_MAPPER_FILMIC, "the sky lights the shade and the image is tone-mapped like film")
	var placed := _placed(world)
	var trees := _count(placed, "p_olive")
	var grass := _count(placed, "g_")
	var stones := _count(placed, "m_rock")
	print("GROVE chunks %d trees %d shrubs %d grass %d stones %d" % [world.chunks.size(), trees, _count(placed, "p_shrub"), grass, stones])
	check(trees >= world.chunks.size() * 3, "olive trees stand in every part of the grove (%d)" % trees)
	check(grass >= world.chunks.size() * 120, "grass patches cover the ground (%d)" % grass)
	check(_count(placed, "p_shrub") > 0 and _count(placed, "p_bush") > 0, "shrubs and small bushes grow between the trees")
	var on_path := 0
	var nearest := INF
	for kind in placed:
		if str(kind).begins_with("p_olive") or str(kind).begins_with("p_shrub"):
			for at: Vector3 in placed[kind]:
				var clear: float = world.grove_path(at) - world.grove_path_width(at)
				nearest = minf(nearest, clear)
				if clear < 0.5:
					on_path += 1
	check(on_path == 0, "no tree or shrub stands on a path (closest %.1f m from its edge)" % nearest)
	check(world.step_at(Vector3(0.0, 0.0, 0.28 * 0.0 + 7.0 * sin(0.0) + 3.0 * sin(1.3))) == &"gravel" and world.step_at(Vector3(0.0, 0.0, 35.0 + 3.0 * sin(1.3))) != &"gravel", "a path sounds like gravel, the grass does not")
	# A walker heading into a trunk stops at its bark.
	var tree: Vector3 = placed[placed.keys().filter(func(k): return str(k).begins_with("p_olive"))[0]][0]
	var stop: Vector3 = world.resolve(tree + Vector3(3.0, 0.0, 0.0), tree, 0.35)
	check(Vector2(stop.x - tree.x, stop.z - tree.z).length() > 0.5, "a walker cannot pass through an olive trunk (stopped %.2f m from its middle)" % Vector2(stop.x - tree.x, stop.z - tree.z).length())
	await get_tree().physics_frame
	await get_tree().physics_frame
	# Walls: cast from each path's middle out to each side, low and at chest height.
	var space := world.get_world_3d().direct_space_state
	var low := 0
	var high := 0
	var stone_hits := 0
	for step in range(-13, 14):
		var x := step * 3.0 + 1.5
		var bend := 0.28 * x + 7.0 * sin(x * 0.045) + 3.0 * sin(x * 0.11 + 1.3)
		var slope := 0.28 + 0.315 * cos(x * 0.045) + 0.33 * cos(x * 0.11 + 1.3)
		var across := Vector3(-slope, 0.0, 1.0).normalized()
		for k in [-1, 0, 1]:
			var centre := Vector3(x, 0.0, bend + k * 70.0)
			if Vector2(centre.x, centre.z).length() < 14.0:
				continue
			for side: float in [-1.0, 1.0]:
				var reach := world.grove_path_width(centre) + 1.75
				for height in [0.4, 1.3]:
					var query := PhysicsRayQueryParameters3D.create(centre + Vector3.UP * height, centre + across * side * reach + Vector3.UP * height, ProjectileSurfaces.LAYER)
					var hit := space.intersect_ray(query)
					if hit.is_empty():
						continue
					if height < 1.0:
						low += 1
						if hit.collider.get_meta(&"projectile_surface", &"") == ProjectileSurfaces.STONE:
							stone_hits += 1
					else:
						high += 1
	print("GROVE wall rays low %d (stone %d) high %d" % [low, stone_hits, high])
	check(stone_hits >= 8, "dry-stone walls run beside the paths and stop low shots (%d hits)" % stone_hits)
	check(high * 4 <= low, "the walls are low: shots at chest height pass over them (%d of %d)" % [high, low])
	# Built from another point, the chunks both worlds share hold the same trees and walls.
	var other := _world(Vector3(30.0, 0.0, 30.0))
	var again := _placed(other)
	var shared_keys: Array = world.chunks.keys().filter(func(k): return other.chunks.has(k))
	var same := true
	var compared := 0
	for kind in placed:
		if not (str(kind).begins_with("p_olive") or str(kind).begins_with("m_rock")):
			continue
		var lists := []
		for source in [placed, again]:
			var keep := []
			for p: Vector3 in source.get(kind, []):
				# A wall piece can lay a stone just over its chunk's border: leave the borders out.
				var inside := fposmod(p.x, EndlessWorld.CHUNK) > 3.0 and fposmod(p.x, EndlessWorld.CHUNK) < EndlessWorld.CHUNK - 3.0 and fposmod(p.z, EndlessWorld.CHUNK) > 3.0 and fposmod(p.z, EndlessWorld.CHUNK) < EndlessWorld.CHUNK - 3.0
				if inside and shared_keys.has(Vector2i(floori(p.x / EndlessWorld.CHUNK), floori(p.z / EndlessWorld.CHUNK))):
					keep.append(Vector3i(roundi(p.x * 100.0), roundi(p.y * 100.0), roundi(p.z * 100.0)))
			keep.sort()
			lists.append(keep)
		compared += lists[0].size()
		if lists[0] != lists[1]:
			same = false
			print("GROVE differs %s %d vs %d" % [kind, lists[0].size(), lists[1].size()])
	check(same and shared_keys.size() >= 9 and compared > 50, "trees and walls do not depend on where the world started (%d shared chunks, %d things)" % [shared_keys.size(), compared])
	print("GROVE_DONE checks %d fails=%d" % [checks, fails])
	get_tree().quit()
