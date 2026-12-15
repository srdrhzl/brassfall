extends RefCounted
## Per-run visual movement history. No changes to actor transforms or gameplay RNG.
## One scalar texel per 3.125 cm of the causeway, updated on footfalls only.
var W := 3072
var H := 192
var PPU := 32.0
const FAR := Vector2(1000.,1000.)
var _sole: Image
var _print: ImageTexture
var _last := FAR
var _stride := 0.0
var _side := 1.0
var _wake := FAR
var _trail := FAR

func advance(at: Vector3, delta: float, snow: ShaderMaterial, meadow: ShaderMaterial, enemies: Array) -> void:
	var here := Vector2(at.x, at.z)
	var travel := here - _last
	_last = here
	var dist := travel.length()
	if dist > 2.0:
		_wake = here
		_trail = here
		_stride = 0.
		dist = 0.
	if snow != null:
		if _sole == null:
			_sole = Image.create(W, H, false, Image.FORMAT_R8)
			_sole.fill(Color.BLACK)
			_print = ImageTexture.create_from_image(_sole)
			snow.set_shader_parameter("impressions", _print)
		if dist < .0001:
			return
		_stride += dist
		var spacing := clampf(.49 + .066 * dist / maxf(.001, delta), .53, .89)
		if _stride >= spacing:
			_stride = fmod(_stride, spacing)
			var along := travel / dist
			var side := Vector2(-along.y, along.x)
			_stamp(here + side * _side * .127 - along * _stride, along, side)
			_side *= -1.
			_print.update(_sole)
	elif meadow != null:
		# The wake follows the body with a slower second stage so the grass
		# behind the heels regains its height rather than snapping upright.
		_wake = _wake.lerp(here, 1. - exp(-7.5 * delta))
		_trail = _trail.lerp(_wake, 1. - exp(-4.1 * delta))
		meadow.set_shader_parameter("wake",Vector4(_wake.x,_wake.y,_trail.x,_trail.y))
		var near1 := FAR
		var near2 := FAR
		var limit1 := 110.0
		var limit2 := 110.0
		for other: Node3D in enemies:
			if not is_instance_valid(other) or not other.visible:
				continue
			var pos := Vector2(other.position.x, other.position.z)
			var d2 := here.distance_squared_to(pos)
			if d2 < limit1:
				near2 = near1
				limit2 = limit1
				near1 = pos
				limit1 = d2
			elif d2 < limit2:
				near2 = pos
				limit2 = d2
		meadow.set_shader_parameter("disturbance",Vector4(near1.x,near1.y,near2.x,near2.y))

func _stamp(pos: Vector2, along: Vector2, cross_dir: Vector2) -> void:
	var centre := pos * PPU + Vector2(W, H) * .5
	var cell := Vector2i(centre)
	for y in range(maxi(0,cell.y-8), mini(H,cell.y+9)):
		for x in range(maxi(0,cell.x-8), mini(W,cell.x+9)):
			var offset := Vector2(x+.5, y+.5) - centre
			var v := offset.dot(along)
			var u := offset.dot(cross_dir)
			# Rounded toe, narrower heel and a raised arch between them.
			var toe := Vector2(u*.40, (v-2.1)*.265).length()
			var heel := Vector2(u*.46, (v+3.4)*.432).length()
			var w := 1. - smoothstep(.70, 1.18, minf(toe,heel))
			if w > 0.0 and w > _sole.get_pixel(x,y).r:
				_sole.set_pixel(x,y,Color(w,0.,0.))
