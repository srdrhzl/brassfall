# Fire and explosion flipbook credits

All four sheets come from the free VFX image sequences and flipbooks published by Unity Labs
(https://unity.com/blog/engine-platform/free-vfx-image-sequences-flipbooks), released under
CC0 1.0 (public domain): "Here are some image sequences we want to share with you under CC0 license.
Feel free to use them in your projects!" Attribution is not required.

| File | Source sequence | Grid | Use |
|---|---|---|---|
| explosion_big.webp | Explosion02HD (2048 × 2048) | 5 × 5, 25 frames | fuel drum and rocket fireballs |
| explosion_small.webp | Explosion00 (1024 × 1024) | 5 × 5, 25 frames | side lobes and burning-corpse bursts |
| flame.webp | Flame02 (2048 × 1024) | 16 × 4, 64 frames, looping | burning fuel, scraps and bodies |
| smoke.webp | WispySmoke01 (1024 × 1024) | 8 × 8, 64 frames, looping | smoke columns, dust rings, scorch marks |

They were downloaded as the "Flipbooks" archives (`<name>-flipbooks.zip`). The game uses the TGA
sheets inside them, converted with Godot's `Image.fix_alpha_edges()` and saved as lossy WebP
(quality 0.92). The pixels are otherwise unchanged; the timing, size, tint and lighting are done
at run time in `game/fire_fx.gd`.
