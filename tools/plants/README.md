# Plant and ground bake tools (round 16)

These scripts made `game/plants/*` and the Poly Haven sets in `game/ground/`. They are not part
of the game (the export skips `tools/`). Run each one as the main scene of a Godot 4.7 project
that contains the repo, with the environment variables set.

| Script | What it makes | Environment |
|---|---|---|
| `plantbake.gd` | `game/plants/<name>.res`, `.json`, `<tex>_albedo.webp`, `<tex>_surface.webp` from Poly Haven 1k glTF plants | `PB_JOBS` (`grove.json` or `olive_b.json`), `PB_SRC` (folder with the downloads, put in place of `{src}`), `PB_DST` (output), `PB_PREVIEW` (optional PNG previews) |
| `groundconv.gd` | `game/ground/<id>_albedo.webp` / `_normal.webp` from Poly Haven 2k ground maps, and the grass tuft card textures | `GC_SRC`, `GC_DST`, `GC_SIZE` (1024), `GC_LIST` (ids), `GC_GRASS` (see the script) |

Job files (`PB_JOBS`):

- `grove.json`: island_tree_01 / 03 → olive_a / olive_c, shrub_02 → shrub_0..3 (split per node),
  wild_rooibos_bush → bush_0..4, dry_branches_medium_01 → deadwood_0..2
- `olive_b.json`: island_tree_02 → olive_b (baked on its own with its own settings)

The grass tufts are not baked from models: `groundconv.gd` packs the clump photos of Grass
Medium 01 into `tuft_*` textures and `game/plant_kit.gd` builds the patches at load time.

All sources are CC0 (see `game/plants/CREDITS.md` and `game/ground/CREDITS.md`).
