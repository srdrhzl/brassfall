# Scanned props

All models come from [Poly Haven](https://polyhaven.com) and are **CC0 1.0** (public domain): no attribution is required, credited here anyway.
Each was taken from its 1k glTF, merged into one mesh, reduced with meshoptimizer (Godot `ImporterMesh.generate_lods`) and packed
into two WebP textures: `_albedo` (diffuse × ambient occlusion, metallic in alpha) and `_surface` (OpenGL normal in rg, roughness in b).

| File | Poly Haven model | Triangles (1k glTF → game) |
|---|---|---|
| barrel_red | [Barrel 01](https://polyhaven.com/a/Barrel_01) | 2682 → 1340 |
| drum | [Barrel 03](https://polyhaven.com/a/barrel_03) | 1473 → 1473 |
| crate | [Wooden Crate 02](https://polyhaven.com/a/wooden_crate_02) | 5176 → 2588 |
| tyre | [Old Tyre](https://polyhaven.com/a/old_tyre) | 2880 → 1440 |
| rock_a | [Rock 07](https://polyhaven.com/a/rock_07) | 14844 → 926 |
| rock_b | [Namaqualand Boulder 03](https://polyhaven.com/a/namaqualand_boulder_03) | 64826 → 2024 |
| rock_c | [Namaqualand Boulder 05](https://polyhaven.com/a/namaqualand_boulder_05) | 89618 → 1400 |
| barrier_striped | [Concrete Road Barrier](https://polyhaven.com/a/concrete_road_barrier) | 60928 → 952 |
| barrier_plain | [Concrete Road Barrier 02](https://polyhaven.com/a/concrete_road_barrier_02) | 23822 → 1488 |
| stump_a | [Tree Stump 01](https://polyhaven.com/a/tree_stump_01) | 41046 → 1282 |
| stump_b | [Tree Stump 02](https://polyhaven.com/a/tree_stump_02) | 62345 → 1947 |
| trashbag | [Trash Bag](https://polyhaven.com/a/trashbag) | 4482 → 1120 |
| utility_a | [Utility Box 01](https://polyhaven.com/a/utility_box_01) | 4404 → 868 |
| utility_b | [Utility Box 02](https://polyhaven.com/a/utility_box_02) | 6268 → 720 |
| hydrant | [Fire Hydrant](https://polyhaven.com/a/fire_hydrant) (aged variant) | 22888 → 1430 |
| lpg | [Small LPG Tank](https://polyhaven.com/a/small_lpg_tank) | 15042 → 938 |

# Weapons

| File | Source | Licence | Triangles (source → game) |
|---|---|---|---|
| m4a1 | "M4A1 pack.zip" supplied by the project owner (`М4А1 texture.fbx` and `Image_0.png`, made in Blender 4.2; the single `Mesh_0`/`Material_0` layout looks like an AI-generated model). Turned to face -Z, scaled to 0.84 m, reduced with meshoptimizer; no normal or roughness map was supplied, so the surface map is flat at roughness 0.55 | Owner-supplied; licence to be confirmed by the owner before release | 183404 → 11462 |
| uzi | Mac-10 (`SM_MAC10.fbx` and its PBR maps) from "Classic Weapons Pack" v1.3 by Stein Games, `license.txt`: "The license is CC0 1.0". Used for both of the "Çift Uzi" pistols: no CC0 Uzi model was found, and the Mac-10 has the same compact machine-pistol shape | CC0 1.0 | 12694 → 6346 |

The heavy machine gun, the T40 launcher and its 40 mm round are built in code (`game/heavy_weapons.gd`).
The "MG-negev-ng7.zip" model in the owner's folder was not used: it contains a model ripped from a commercial game.
