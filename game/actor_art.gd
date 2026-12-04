extends Node3D

const SHEETS := {
	"hero": "res://game/art/hero.png",
	"walker": "res://game/art/walker.png",
	"officer": "res://game/art/officer.png",
}
const RIFLE_SHEET := "res://game/art/hero_rifle.png"
const HEIGHTS := {"hero": 2.45, "walker": 2.14, "officer": 2.40}
const FACING := [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]
const SHOTGUN_MUZZLES := [
	Vector2(0.947, 0.195), Vector2(0.600, 0.375), Vector2(0.081, 0.201), Vector2(0.630, 0.033),
]
const RIFLE_MUZZLES := [
	Vector2(0.936, 0.214), Vector2(0.609, 0.381), Vector2(0.089, 0.207), Vector2(0.656, 0.043),
]

class Sheet extends RefCounted:
	var texture: Texture2D
	var regions: Array[Rect2] = []
	var foot_centers: Array[float] = []
	var cell_size: Vector2

static var _sheets: Dictionary = {}

var _actor: Node3D
var _camera: Camera3D
var _sprite: Sprite3D
var _sheet: Sheet
var _role: String
var _facing := -1
var _rifle_equipped := false
var _stride := 0.0
var _gait := 0.0
var _last_step_position := Vector3.ZERO


static func attach(actor: Node3D, role: String, camera: Camera3D) -> Node3D:
	if not SHEETS.has(role):
		return null
	var sheet := _load_sheet(SHEETS[role])
	if sheet == null:
		return null
	var art := new()
	art.name = "Actor Art"
	art._actor = actor
	art._camera = camera
	art._role = role
	art._last_step_position = actor.global_position
	art.top_level = true
	actor.add_child(art)
	art._make_sprite(sheet)
	art._process(0.0)
	return art


static func _load_sheet(path: String) -> Sheet:
	if _sheets.has(path):
		return _sheets[path]
	if not ResourceLoader.exists(path, "Texture2D"):
		return null
	var texture := load(path) as Texture2D
	if texture == null:
		return null
	var pixels := texture.get_image()
	if pixels == null or pixels.is_empty():
		return null
	if pixels.is_compressed() and pixels.decompress() != OK:
		return null
	if not pixels.detect_alpha():
		return null
	pixels.convert(Image.FORMAT_RGBA8)
	var sheet := Sheet.new()
	sheet.texture = texture
	var frame_size := Vector2i(Vector2(pixels.get_size()) * 0.5)
	if frame_size.x < 2 or frame_size.y < 2:
		return null
	sheet.cell_size = Vector2(frame_size)
	for index in FACING.size():
		var origin := Vector2i(index % 2, floori(index / 2.0)) * frame_size
		var frame_pixels := pixels.get_region(Rect2i(origin, frame_size))
		var bounds := _silhouette_bounds(frame_pixels)
		if not bounds.has_area():
			return null
		# The lower part approximates the standing footprint without counting a
		# muzzle, pack or extended arms in the horizontal anchor.
		var boots := bounds
		boots.size.y = maxi(1, roundi(bounds.size.y * 0.26))
		boots.position.y = bounds.end.y - boots.size.y
		var footprint := _silhouette_bounds(frame_pixels.get_region(boots))
		var center := float(footprint.position.x) + footprint.size.x * 0.5
		sheet.regions.append(Rect2(origin + bounds.position, bounds.size))
		sheet.foot_centers.append(center)
	_sheets[path] = sheet
	return sheet


static func _silhouette_bounds(pixels: Image) -> Rect2i:
	# Ignore the very faint matte left outside the antialiased silhouette.
	var mask := pixels.get_data()
	var size := pixels.get_size()
	var left := size.x
	var top := size.y
	var right := 0
	var bottom := 0
	for y in size.y:
		var row := y * size.x * 4 + 3
		for x in size.x:
			if mask[row + x * 4] < 16:
				continue
			left = mini(left, x)
			right = maxi(right, x + 1)
			top = mini(top, y)
			bottom = y + 1
	return Rect2i(left, top, maxi(0, right - left), maxi(0, bottom - top))


func _make_sprite(sheet: Sheet) -> void:
	_sprite = Sprite3D.new()
	_sprite.name = "Facing Sprite"
	_sprite.region_enabled = true
	_sprite.transparent = true
	_sprite.shaded = false
	_sprite.double_sided = false
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sprite)
	_sheet = sheet
	_sprite.texture = sheet.texture


func set_rifle_equipped(equipped: bool) -> bool:
	if _role != "hero":
		return false
	var sheet := _load_sheet(RIFLE_SHEET if equipped else SHEETS["hero"])
	if sheet == null:
		return false
	_rifle_equipped = equipped
	if sheet != _sheet:
		_sheet = sheet
		_sprite.texture = sheet.texture
		_apply_facing(_facing)
	return true


func muzzle_position() -> Vector3:
	_process(0.0)
	var cell_origin := Vector2(_facing % 2, floori(_facing / 2.0)) * _sheet.cell_size
	var muzzles := RIFLE_MUZZLES if _rifle_equipped else SHOTGUN_MUZZLES
	var texel: Vector2 = cell_origin + muzzles[_facing] * _sheet.cell_size
	var region := _sheet.regions[_facing]
	var pivot := Vector2(region.position.x + _sheet.foot_centers[_facing], region.end.y)
	var local := (texel - pivot) * _sprite.pixel_size
	return global_transform * Vector3(local.x, -local.y, 0.13)


func set_motion(stride: float, gait: float) -> void:
	var position_now := _actor.global_position
	var distance := position_now.distance_squared_to(_last_step_position)
	_last_step_position = position_now
	_stride = clampf(stride, 0.0, 1.0) if distance > 0.000004 and distance < 1.0 else 0.0
	_gait = gait


func _process(_delta: float) -> void:
	var camera_axes := _camera.global_basis.orthonormalized()
	var direction := -_actor.global_basis.z
	var projected := Vector2(direction.dot(camera_axes.x), -direction.dot(camera_axes.y)).normalized()
	var facing := posmod(roundi(projected.angle() / (PI * 0.5)), FACING.size())
	# Hold the current facing briefly at diagonal boundaries to avoid flicker.
	if _facing < 0 or projected.dot(FACING[facing]) > projected.dot(FACING[_facing]) + 0.12:
		_apply_facing(facing)
	var step := sin(_gait) * _stride
	var rock := step * 0.035 + _actor.rotation.z
	var lift := absf(step) * 0.027
	global_transform = Transform3D(camera_axes * Basis(Vector3.BACK, rock), _actor.global_position + camera_axes.y * lift)


func _apply_facing(facing: int) -> void:
	_facing = facing
	var region := _sheet.regions[facing]
	_sprite.region_rect = region
	_sprite.pixel_size = float(HEIGHTS[_role]) / region.size.y
	# Sprite offsets are local XY pixels. Put the bottom boot line on the origin.
	_sprite.offset = Vector2(region.size.x * 0.5 - _sheet.foot_centers[facing], region.size.y * 0.5)
