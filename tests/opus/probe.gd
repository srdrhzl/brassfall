extends Node
# Opus measurement entry point. Run from the project root:
#   godot --path . res://tests/opus/probe.tscn --audio-driver Dummy -- <output_dir> <scenario> [count]
# Scenarios:
#   ragdoll pair | ragdoll natural 32  joint-guard restores during split falls
#   frames 60                          frame times: start, crowd with shotgun, crowd with AK
#   firsts                             first use of each spawn, shot, kill and split against the second
#   remains 30                         split cost and frame cost of archived halves
#   crowd 72                           per-tick crowd cost, animation and shadow variants
#   maps                               every map: start time, streaming, 50 m walk, screenshots
#                                      (env MAPS=dust,night limits the list, NOSNAP=1 skips images)
func _ready():
	var args := OS.get_cmdline_user_args()
	var which: String = args[1] if args.size() > 1 else "firsts"
	var scripts := {
		"ragdoll": "res://tests/opus/ragdoll_probe.gd",
		"frames": "res://tests/opus/frame_benchmark.gd",
		"firsts": "res://tests/opus/first_use_hitches.gd",
		"remains": "res://tests/opus/split_remains.gd",
		"crowd": "res://tests/opus/crowd_cost.gd",
		"maps": "res://tests/opus/endless_maps.gd",
	}
	var node := Node.new()
	node.set_script(load(scripts[which]))
	add_child(node)
