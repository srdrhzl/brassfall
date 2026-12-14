# Brassfall v21 · Ayaz Surları and the lost guardian

Assigned to Claude Opus 5.5, high effort. Use branch claude/opus55-ayaz-verdant-v21 only. Investigate, implement and test the following in the active Godot 4.7.2 project. Codex owns independent verification, release and main.

- Improve the playable snow ramparts. Seat the relic against the masonry, embed it in drifted snow, vary stonework, refine lighting and snow relief.
- Create a selectable, fully 3D survival environment inspired by the supplied wooded ruins. Its defining elements are an enormous weathered fallen armoured guardian, a ruined arched entrance, broken mossy stone, meadow, wildflowers, forest depth and sunlit path. No screenshot plane, video UI, purchases or third-party assets. Preserve visibility of playable ground.
- Extend the cohesive lighting and contrast treatment to existing maps with their own palettes and quality settings. Keep menus, player input, movement, spawning, restart and earlier map IDs working.
- Add regression tests, check rendered scenes and the Windows build. Report changed files, test logs and limitations. Keep binaries and licensed artwork out of git.

## Delivery

The Claude Code request using claude-opus-5-5 at high effort ended with connection_failed (ENOTFOUND) before any API response or implementation. Codex completed the fallback implementation and independently verified it. No Claude-authored work has been received.

## Result, 2026-12-14

No implementation was returned by Claude. Codex shipped c3d11d87d3c263a775bc2e3fffab471cf8ba7109 to main and verified the remote head and all 33 source, test and documentation blobs. The isolated Windows release loaded all ten maps, captured both 1798 × 707 views and confirmed movement, camera follow and two active enemies. The separate menu-scene scanner reports the same seven out-of-view terrain meshes as on the previous main. See reviews/V21.md for results, the v20 field operations compatibility patch and reproduction steps. No licensed assets or executables were committed.
