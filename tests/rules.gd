extends SceneTree

const Survival = preload("res://game/survival.gd")
const Geometry = preload("res://game/shot_geometry.gd")

func _initialize() -> void:
	var valid := Survival.quota(1) == 10 and Survival.quota(30) == 245
	var hit := Geometry.ellipsoid_interval(Vector3(0,0,5), Vector3.FORWARD, Vector3.ONE)
	valid = valid and hit.is_equal_approx(Vector2(4,6))
	var miss := Geometry.ellipsoid_interval(Vector3(3,0,5), Vector3.FORWARD, Vector3.ONE)
	valid = valid and is_inf(miss.x)
	print("PASS wave and intersection rules" if valid else "FAIL wave and intersection rules")
	quit(0 if valid else 1)
