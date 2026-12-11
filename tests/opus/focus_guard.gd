extends Node
## Keeps a test running through the game's own focus pause.
##
## main.gd pauses a run when its window loses focus (NOTIFICATION_APPLICATION_FOCUS_OUT).
## A test window that opens behind another window would stop there and time out, which
## looks like a freeze but is not one. The guard resumes the run on the next frame and
## logs it, so a test log shows when it happened.

var main: Node

static func attach(game: Node) -> void:
	var guard = load("res://tests/opus/focus_guard.gd").new()
	guard.main = game
	guard.process_mode = Node.PROCESS_MODE_ALWAYS
	game.add_child(guard)

func _process(_delta: float) -> void:
	if is_instance_valid(main) and main.game_paused:
		main._resume()
		print("FOCUS_PAUSE resumed")
