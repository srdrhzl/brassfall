# Corrected cast maps

`survivor_color.webp` and `survivor_normal.webp` replace the survivor's maps from the art pack
(`game/art/cast/survivor_color.jpg`, `survivor_normal.jpg`). `game/wardrobe.gd` loads a map from
this folder when one exists and falls back to the art pack otherwise.

Why: the original bake painted the face about 3.5 cm too high on the head, so the eyes sat on the
forehead, the lips on the tip of the nose and the forehead on the edge of the cap. The mesh and
its UVs are unchanged; only texels of the front of the head were rewritten.

How (`tools/survivor_face_bake.gd`):

1. The head's own texture is moved onto the matching geometry (cap edge, temples, neck).
2. The face skin (brow to chin, between the temples) is taken from a MakeHuman skin texture,
   fitted to the hero's face with landmark pairs, toned to his own complexion, with eyes,
   eyebrows and stubble painted in.
3. The normal map is flattened over the rewritten area, because its detail was out of place too.

## Sources

| Used for | Asset | Source | Licence |
|---|---|---|---|
| Face skin | `middleage_lightskinned_male_diffuse.png` | MakeHuman bundled assets, https://download.tuxfamily.org/makehuman/assets/1.1/base/skins/textures/ | CC0 1.0 |
| Fitting the skin to the face | `base.obj` (MakeHuman base mesh; not shipped) | https://github.com/makehumancommunity/makehuman/blob/master/makehuman/data/3dobjs/base.obj | CC0 1.0 |

MakeHuman releases its base mesh and bundled textures under CC0 1.0 Universal:
https://github.com/makehumancommunity/makehuman/blob/master/LICENSE.md (section C) and
`LICENSE.ASSETS.md` in the same repository. Attribution is not required; credited here anyway.
Everything else in the two maps is the survivor's original texture.
