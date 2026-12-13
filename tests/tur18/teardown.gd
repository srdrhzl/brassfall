extends RefCounted
## The dummy audio driver retires voices asynchronously in real time, even
## under --fixed-fps. Let it consume play requests before releasing the nodes.
static func silence(root: Node) -> void:
	var tree := root.get_tree()
	var until := Time.get_ticks_msec() + 95
	while Time.get_ticks_msec() < until:
		OS.delay_msec(1)
		await tree.process_frame
	for kind in ["AudioStreamPlayer", "AudioStreamPlayer2D", "AudioStreamPlayer3D"]:
		for voice in root.find_children("*", kind, true, false):
			voice.stop()
	until = Time.get_ticks_msec() + 140
	while Time.get_ticks_msec() < until:
		OS.delay_msec(1)
		await tree.process_frame
