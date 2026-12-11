# Ground material credits

All ground photos come from ambientCG (https://ambientcg.com), released under CC0 1.0 (public
domain, https://docs.ambientcg.com/license). Attribution is not required.

| Files | ambientCG material | Map |
|---|---|---|
| ground088_* | Ground088 (https://ambientcg.com/a/Ground088) | Toz Ovası: packed dirt |
| ground085_* | Ground085 (https://ambientcg.com/a/Ground085) | Toz Ovası: stony patches |
| concrete047a_* | Concrete047A (https://ambientcg.com/a/Concrete047A) | Konteyner Limanı slabs, suburb pavement |
| asphalt031_* | Asphalt031 (https://ambientcg.com/a/Asphalt031) | patched harbour slabs, suburb roads |
| ground048_* | Ground048 (https://ambientcg.com/a/Ground048) | Kül Ormanı: dark soil |
| ground042_* | Ground042 (https://ambientcg.com/a/Ground042) | Kül Ormanı: leaf litter |
| snow006_* | Snow006 (https://ambientcg.com/a/Snow006) | Buz Geçidi: snow |
| snow012_* | Snow012 (https://ambientcg.com/a/Snow012) | Buz Geçidi: thawed patches |
| grass004_* | Grass004 (https://ambientcg.com/a/Grass004) | Yağmurlu Banliyö: lawns |
| ground049a_* | Ground049A (https://ambientcg.com/a/Ground049A) | Kızıl Kanyon: sand |
| rock061_* | Rock061 (https://ambientcg.com/a/Rock061) | Kızıl Kanyon: rock crust |

Each comes from the material's "1K-JPG" download, packed into two 512 × 512 lossy WebP maps
(see `game/ground_photos.gd`):

- `<name>_albedo.webp`: rgb = Color × AmbientOcclusion, alpha = Displacement
- `<name>_normal.webp`: rg = NormalGL x/y, blue = Roughness
