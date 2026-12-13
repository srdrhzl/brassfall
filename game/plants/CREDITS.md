# Plant credits

All plants are built from Poly Haven models and textures (https://polyhaven.com), released
under CC0 1.0 (public domain, https://polyhaven.com/license). Attribution is not required.

| Files | Poly Haven asset | Used as |
|---|---|---|
| olive_a.*, olive_a_* | [Island Tree 01](https://polyhaven.com/a/island_tree_01) | Zeytinlik: olive tree (gnarled trunk, leaves tinted grey-green) |
| olive_b.*, olive_b_* | [Island Tree 02](https://polyhaven.com/a/island_tree_02) | Zeytinlik: olive tree |
| olive_c.*, olive_c_* | [Island Tree 03](https://polyhaven.com/a/island_tree_03) | Zeytinlik: olive tree |
| shrub_0..3.*, shrub_blades_* | [Shrub 02](https://polyhaven.com/a/shrub_02) | Zeytinlik: shrubs |
| bush_0..4.*, bush_* | [Wild Rooibos Bush](https://polyhaven.com/a/wild_rooibos_bush) | Zeytinlik: small bushes |
| deadwood_0..2.*, deadwood_bark_* | [Dry Branches Medium 01](https://polyhaven.com/a/dry_branches_medium_01) | Zeytinlik: fallen dead wood |
| tuft_green_*, tuft_dry_*, tuft_surface.webp | [Grass Medium 01](https://polyhaven.com/a/grass_medium_01) (its grass clump texture) | Zeytinlik: grass tufts |

How they were made (tool: the scratch `plantbake.gd` scene, run in the game's own engine):

- Trunks and branches: the 1k glTF meshes, reduced with Godot's LOD generator.
- Leaves: the original leaf cards are clustered into voxels; each occupied voxel gets two crossed
  cards that show a 4-tile atlas rendered from the leaves inside a ball around it, so a tree
  needs about 2 000 leaf triangles instead of hundreds of thousands.
- Grass: patches of 5-8 tufts, each three leaning cards cut from the clump photos in the
  texture's alpha.
- `<name>.res`: an ArrayMesh, one surface per part. `<name>.json`: part list, height, radius.
- `<tex>_albedo.webp`: rgb = colour × occlusion, alpha = cut-out. `<tex>_surface.webp`: rg =
  normal x/y, blue = roughness. Shaders are in `game/plant_kit.gd`.
