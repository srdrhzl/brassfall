# Brassfall v22.1 · Keep only the two newest Survival maps

Claude Opus 5.5, effort high. Branch claude/opus55-two-maps-v22-1, main base 3245e942b6fa314d4e55a9f42c6f60a90ac6cafa. Investigate, implement and test in the isolated Godot 4.7.2 work copy. Codex will review the diff and evidence, sync this branch and independently verify and publish to main. Do not publish directly or access external services.

- Keep exactly grove (Yitik Muhafız) and frost (Ayaz Surları) in Survival. Remove the eight earlier map definitions and obsolete choices, including map-specific settings. Use grove as default. No old map may be selected or launched, including by old IDs or saved preferences.
- Preserve story chapter layouts, progression, shared assets, both remaining maps' visuals, controls, restart and return to menu. Keep project changes tightly scoped.
- Cover stale IDs, both map choices, startup, restart and story with tests. Update the Windows check for exactly both maps. Run available tests and report what actually ran, limitations and changed files.
- No licensed assets, binaries, private data or caches in Git. Only modify this isolated copy. Godot executable is ../../godot17_tools/Godot_v4.7.2-stable_win64.exe. Use an isolated temporary profile for tests.

## Delivery status

Claude Code 2.1.345 was invoked with --model claude-opus-5-5 --effort high in an isolated copy. The request failed with connection_failed (DNS ENOTFOUND). No implementation or test evidence was received from Opus. Codex took over the change and verification.
