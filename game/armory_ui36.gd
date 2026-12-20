extends CanvasLayer
## Keep the permanent insignia in the existing ammo row. The comparison is
## a read-only overlay, so it never takes keyboard focus or eats a shot.
const Ui := preload("res://game/ui_theme.gd")
const Mark := preload("res://game/loot_mark38.gd")
const Grades := preload("res://game/arsenal36.gd")
const BOSS := Color("#ff8a60")
const PAPER := Color("#fff6e7")
const QUIET := Color("#b7c7ca")
const INK := Color("#0b1419")
const PANEL_WIDTH := 363
const ROW := 26
const FIELDS := ["name", "rank", "stat", "old_name", "old_rank", "old_stat", "source", "swap", "boss"]

var _run
var _name_label: Label
var _badge: Control
var _drawer: Control
var _strong := Ui.font(700)
var _regular := Ui.font(500)
var _grade := 0
var _hand := ""
var _data := {}
var _pad := false
var _seconds := -1
var _marks: Array[Mark] = []


func setup(run) -> void:
	_run = run
	layer = 3
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_name_label = run.weapon_hud
	var row := _name_label.get_parent()
	_badge = Control.new()
	_badge.name = "Rutbe"
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge.custom_minimum_size = Vector2(33, 22)
	_badge.size_flags_vertical = Control.SIZE_SHRINK_END
	_badge.draw.connect(_draw_badge)
	row.add_child(_badge)
	row.move_child(_badge, _name_label.get_index())
	_drawer = Control.new()
	_drawer.name = "SilahKarsilastirma"
	_drawer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drawer.draw.connect(_draw_drawer)
	add_child(_drawer)
	_drawer.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_drawer.hide()
	visibility_changed.connect(_sync_badge)


func mark(actor: Node3D, kind: int, rank: int, height: float, special := false) -> Control:
	var icon := Mark.new()
	icon.bind(actor, kind, rank, height, special)
	add_child(icon)
	move_child(icon, 0)
	_marks.append(icon)
	icon.tree_exiting.connect(_marks.erase.bind(icon))
	return icon


func _process(_delta: float) -> void:
	if _marks.is_empty() or not visible or not is_instance_valid(_run.camera):
		return
	var camera: Camera3D = _run.camera
	var area := get_viewport().get_visible_rect().grow(28)
	var focus: Node3D = _run.nearby36.get("node") if _drawer.visible else null
	for i in _marks.size():
		var icon := _marks[i]
		var actor := icon.target
		if not is_instance_valid(actor) or not actor.is_visible_in_tree() or actor == focus:
			icon.hide()
			continue
		var at := actor.get_global_transform_interpolated().origin + Vector3.UP * icon.height
		var screen := camera.unproject_position(at)
		if not area.has_point(screen) or camera.is_position_behind(at):
			icon.hide()
			continue
		var pos := (screen - Vector2(Mark.BOX.x * .5, Mark.BOX.y)).round()
		# Space nearby markers vertically without redrawing the silhouettes.
		for n in i:
			var earlier := _marks[n]
			if earlier.visible and Rect2(pos, Mark.BOX).intersects(earlier.get_rect()):
				pos.y = earlier.position.y - Mark.BOX.y - 2
		icon.position = pos
		icon.show()


func _sync_badge() -> void:
	if is_instance_valid(_badge):
		_badge.visible = visible and _grade > 0


func refresh(active: String, rank: int, nearby: Dictionary) -> void:
	if not is_instance_valid(_name_label):
		return
	# Reuse the existing label even if Run's general HUD updated in between.
	if _name_label.text != active:
		_name_label.text = active
	if rank != _grade or _hand != active:
		_hand = active
		_grade = rank
		_sync_badge()
		_badge.queue_redraw()
		_name_label.add_theme_color_override("font_color", _tint(rank))
	if nearby.is_empty() or not _name_label.is_visible_in_tree():
		_drawer.hide()
		return
	var seconds := maxi(0, ceili(float(nearby.get("life", 0.0))))
	var pad: bool = _run.using_pad
	var swap: bool = nearby.get("swap", false)
	# Ignore fractional countdown changes. Drawing and font shaping happen
	# on a new prompt, an input change or a new second, never per shot.
	var dirty := not _drawer.visible or _seconds != seconds or _pad != pad
	if not dirty:
		for field in FIELDS:
			if _data.get(field) != nearby.get(field):
				dirty = true
				break
	if dirty:
		_drawer.offset_left = 24
		_drawer.offset_right = 24 + PANEL_WIDTH
		_drawer.offset_top = -108 - ROW * (2 if swap else 1)
		_drawer.offset_bottom = -104
		_data = nearby.duplicate()
		_seconds = seconds
		_pad = pad
		_drawer.show()
		_drawer.queue_redraw()


func _tint(rank: int) -> Color:
	return Grades.TINT[clampi(rank, 1, 3)]


func _chevrons(canvas: Control, center: Vector2, rank: int, ink: Color, edge: bool) -> void:
	var n := clampi(rank, 1, 3)
	for i in n:
		var pos := center + Vector2(0, (i - (n - 1) * 0.5) * 5)
		var points := PackedVector2Array([pos + Vector2(-6, 2), pos + Vector2(0, -1.5), pos + Vector2(6, 2)])
		if edge:
			canvas.draw_polyline(points, Color(INK, 0.98), 5.5, true)
		canvas.draw_polyline(points, ink, 2.5, true)


func _draw_badge() -> void:
	var ink := _tint(_grade)
	_chevrons(_badge, Vector2(11, 11), _grade, ink, true)
	var number := str(_grade)
	_badge.draw_string_outline(_strong, Vector2(22, 17), number, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 5, Color(INK, 0.96))
	_badge.draw_string(_strong, Vector2(22, 17), number, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, ink)


func _caption(value: String, x: int, y: int, width: int, px: int, ink: Color, bold := true, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var font: Font = _strong if bold else _regular
	while px > 11 and font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
		px -= 1
	if font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
		while not value.is_empty() and font.get_string_size(value + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
			value = value.left(-1)
		value = value.strip_edges() + "…"
	_drawer.draw_string(font, Vector2(x, y), value, align, width, px, ink)


func _draw_weapon(y: int, found: bool, ink: Color) -> void:
	var prefix := "" if found else "old_"
	var rank := int(_data.get(prefix + "rank", 1))
	_chevrons(_drawer, Vector2(55, y + 13), rank, ink, false)
	_caption(str(_data.get(prefix + "name", "")), 69, y + 18, 101, 15, PAPER if found else QUIET)
	_caption(str(_data.get(prefix + "stat", "")), 174, y + 18, PANEL_WIDTH - 182, 13, PAPER if found else QUIET, false, HORIZONTAL_ALIGNMENT_RIGHT)


func _draw_drawer() -> void:
	if _data.is_empty():
		return
	var ink := _tint(int(_data.get("rank", 1)))
	var accent := BOSS if _data.get("boss", false) else ink
	var frame := Rect2(Vector2.ZERO, _drawer.size)
	_drawer.draw_rect(frame.grow(2), Color(INK, 0.43))
	_drawer.draw_rect(frame, Color(INK, 0.94))
	_drawer.draw_rect(frame, Color(QUIET, 0.24), false, 1)
	_drawer.draw_rect(Rect2(0, 0, PANEL_WIDTH, ROW), Color(accent, 0.10))
	_drawer.draw_rect(Rect2(6, 4, 33, 18), accent)
	_caption("A / ×" if _pad else "F", 6, 18, 33, 14, INK, true, HORIZONTAL_ALIGNMENT_CENTER)
	_draw_weapon(0, true, ink)
	if _data.get("swap", false):
		_caption("ELDE", 6, ROW + 17, 33, 12, QUIET, true, HORIZONTAL_ALIGNMENT_CENTER)
		_draw_weapon(ROW, false, _tint(int(_data.get("old_rank", 1))))
	var left := clampf(float(_seconds) / _run.DROP_LIFE, 0, 1)
	_drawer.draw_rect(Rect2(0, frame.size.y - 3, PANEL_WIDTH * left, 2), BOSS if _seconds <= 6 else accent)

