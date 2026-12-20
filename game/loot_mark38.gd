extends Control
## Each path is in a 30 × 16 view box. The marker is drawn once, then moved as
## a whole in screen space so the silhouettes stay crisp even at max zoom.
const K := preload("res://game/carrier_gear.gd").Kind
const Grades := preload("res://game/arsenal36.gd")
const INK := Color("#09131a")
const LIGHT := Color("#fff6e7")
const EMBER := Color("#ff8a60")
const BOX := Vector2(52, 26)
var target: Node3D
var height: float
var kind: int
var rank: int
var special: bool


func bind(actor: Node3D, item: int, grade: int, lift: float, elite: bool) -> void:
	target = actor
	kind = item
	rank = clampi(grade, 1, 3)
	height = lift
	special = elite
	size = BOX
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()
	actor.tree_exiting.connect(queue_free)


func _fill(path: Array, tint := LIGHT) -> void:
	var points := PackedVector2Array()
	for i in range(0, path.size(), 2):
		points.append(Vector2(path[i], path[i + 1]))
	draw_colored_polygon(points, tint)


func _draw() -> void:
	var accent: Color = Grades.TINT[rank]
	var bevel := PackedVector2Array([Vector2(4,1),Vector2(48,1),Vector2(51,4),Vector2(51,18),
		Vector2(48,21),Vector2(30,21),Vector2(26,25),Vector2(22,21),Vector2(4,21),
		Vector2(1,18),Vector2(1,4),Vector2(4,1)])
	draw_polyline(bevel, Color(INK, 0.68), 3, true)
	draw_colored_polygon(bevel, Color(INK, 0.93))
	draw_polyline(bevel, Color(accent, 0.70), 1, true)
	_fill([22,21,30,21,26,25], accent)
	if special:
		_fill([18,0,34,0,31,3,21,3], EMBER)
	for i in rank:
		var y := 11 + i * 4 - 2 * (rank - 1)
		_fill([38,y,43,y-3,48,y,48,y+3,43,y,38,y+3], accent)
	draw_set_transform(Vector2(5,3))
	match kind:
		K.AK:
			_fill([0,6,8,5,9,3,17,3,17,4,22,4,22,5,26,5,26,3,27,3,27,5,30,5,30,7,22,7,20,8,10,8,9,13,6,13,7,8,5,8,0,11])
			_fill([13,7,17,7,18,10,22,13,20,16,15,13], accent)
		K.M4A1:
			_fill([0,4,6,4,6,6,9,6,9,2,16,2,16,5,23,5,23,3,24,3,24,6,30,6,30,8,24,8,24,10,17,10,17,9,16,9,17,14,13,14,12,9,10,9,9,13,6,13,7,8,4,8,0,11])
			draw_rect(Rect2(11,3,3,2), INK)
			draw_rect(Rect2(18,9,8,3), accent)
		K.ROCKET:
			_fill([0,4,6,6,20,6,20,9,14,9,14,13,12,13,12,9,9,9,8,14,6,14,7,9,5,9,0,11])
			_fill([17,6,22,3,25,3,30,7,25,11,22,11,17,9], accent)
			draw_rect(Rect2(11,3,4,3), LIGHT)
		K.UZI:
			for n in 2:
				draw_set_transform(Vector2(6+n*11,3+n*5))
				_fill([0,0,14,0,14,2,17,2,17,4,12,4,12,6,9,6,9,4,6,4,5,10,1,10,2,4,0,4], LIGHT if n==0 else accent)
		K.HMG:
			_fill([0,4,6,4,7,5,8,5,8,3,17,3,18,4,23,4,23,5,30,5,30,7,24,7,27,12,25,12,22,7,18,7,18,9,10,9,8,13,5,13,6,8,0,10])
			draw_rect(Rect2(11,8,8,7), accent)
			draw_rect(Rect2(12,10,6,1), INK)
		K.SCOUT:
			_fill([0,6,8,6,8,4,16,4,16,5,20,5,20,6,24,6,24,8,18,8,14,9,15,14,12,14,11,9,9,9,8,13,6,13,7,8,0,11])
			draw_rect(Rect2(8,1,8,2), accent)
			draw_rect(Rect2(11,2,2,3), accent)
			draw_rect(Rect2(22,5,8,4), LIGHT)
		K.GRENADE:
			draw_circle(Vector2(9,4), 3, LIGHT, false, 1.5, true)
			_fill([11,1,19,1,25,8,24,10,18,4,11,4])
			_fill([11,5,19,5,21,8,21,13,18,16,12,16,9,13,9,8], accent)
			draw_rect(Rect2(9,9,12,1), INK)
			draw_rect(Rect2(14,5,2,11), INK)
		K.DRAGON:
			for n in 2:
				draw_rect(Rect2(8+n*8,1,6,10), LIGHT)
				draw_rect(Rect2(7+n*8,12,8,3), Color("#ffa248"))
				draw_rect(Rect2(9+n*8,3,4,2), INK)
		K.SWAT:
			_fill([15,0,24,3,23,11,15,16,7,11,6,3])
			draw_rect(Rect2(9,4,12,3), INK)
			_fill([15,8,21,8,21,10,15,14], accent)
		K.FLAME:
			_fill([1,6,4,5,10,5,10,7,15,7,15,9,10,9,10,12,8,12,8,9,6,9,5,14,2,14,3,9,1,9])
			_fill([16,9,19,6,21,8,22,4,20,0,26,4,28,8,30,6,29,12,26,15,20,15,17,13], Color("#ff812e"))
			_fill([20,12,23,9,23,12,26,10,25,14,22,15], LIGHT)
