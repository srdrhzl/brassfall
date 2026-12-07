extends RefCounted

# Depth layers above the playable surface prevent overlapping decals flickering.
const SURFACE := 0.0
const CASING := SURFACE + 0.008
const STAIN := SURFACE + 0.022
const FLASH := SURFACE + 0.026
const LIGHT := SURFACE + 0.027
