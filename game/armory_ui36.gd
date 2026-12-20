extends CanvasLayer
## Keep the permanent insignia in the existing ammo row. The comparison is
## a read-only overlay, so it never takes keyboard focus or eats a shot.
const Ui := preload("res://game/ui_theme.gd")
const RANKS := [Color("#c6d5de"), Color("#75e4ff"), Color("#ffbf58")]
const BOSS := Color("#ff8a60")
const PAPER := Color("#fff6e7")
const QUIET := Color("#b7c7ca")
const INK := Color("#0b1419")
const PANEL_WIDTH := 266
const HEIGHT := 82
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
var _width := 0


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
	var w := PANEL_WIDTH * (2 if swap else 1)
	if _width != w:
		_width = w
		_drawer.offset_left = 24
		_drawer.offset_right = 24 + w
		_drawer.offset_top = -104 - HEIGHT
		_drawer.offset_bottom = -104
	# Ignore fractional countdown changes. Drawing and font shaping happen
	# on a new prompt, an input change or a new second, never per shot.
	var dirty := not _drawer.visible or _seconds != seconds or _pad != pad
	if not dirty:
		for field in FIELDS:
			if _data.get(field) != nearby.get(field):
				dirty = true
				break
	if dirty:
		_data = nearby.duplicate()
		_seconds = seconds
		_pad = pad
		_drawer.show()
		_drawer.queue_redraw()


func _tint(rank: int) -> Color:
	return RANKS[clampi(rank, 1, 3) - 1]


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


func _draw_weapon(x: int, found: bool, ink: Color) -> void:
	var prefix := "" if found else "old_"
	var rank := int(_data.get(prefix + "rank", 1))
	_chevrons(_drawer, Vector2(x + 19, 43), rank, ink, false)
	_caption(str(rank), x + 30, 49, 14, 17, ink)
	_caption(str(_data.get(prefix + "name", "")), x + 48, 49, PANEL_WIDTH - 58, 18, PAPER if found else Color("#d4e1e0"))
	_caption(str(_data.get(prefix + "stat", "")), x + 13, 70, PANEL_WIDTH - 23, 14, Color("#dfe8ea") if found else QUIET, false)


func _draw_drawer() -> void:
	if _data.is_empty():
		return
	var source := str(_data.get("source", "")).replace("i", "İ").to_upper()
	var boss := bool(_data.get("boss", false)) or "BOSS" in source or "PATRON" in source or "LİDER" in source
	var rank := int(_data.get("rank", 1))
	var ink := _tint(rank)
	var accent := BOSS if boss else ink
	var x := _width - PANEL_WIDTH
	var frame := Rect2(0, 0, _width, HEIGHT)
	_drawer.draw_rect(frame.grow(2), Color(INK, 0.43))
	_drawer.draw_rect(frame, Color(INK, 0.94))
	_drawer.draw_rect(frame, Color(QUIET, 0.24), false, 1)
	if x > 0:
		_caption("MEVCUT SİLAH", 13, 21, 145, 12, QUIET)
		_draw_weapon(0, false, _tint(int(_data.get("old_rank", 1))))
		_drawer.draw_line(Vector2(x, 2), Vector2(x, HEIGHT - 2), Color(QUIET, 0.34), 1)
		_drawer.draw_polyline(PackedVector2Array([Vector2(x-21,11), Vector2(x-16,16), Vector2(x-21,21)]), accent, 2, true)
	_drawer.draw_rect(Rect2(x, 0, PANEL_WIDTH, HEIGHT), Color(accent, 0.062))
	_drawer.draw_rect(Rect2(x, 0, PANEL_WIDTH, 2), accent)
	var key_width := 38 if _pad else 21
	_drawer.draw_rect(Rect2(x + 12, 7, key_width, 18), accent)
	_caption("A / ×" if _pad else "F", x + 12, 21, key_width, 14, INK, true, HORIZONTAL_ALIGNMENT_CENTER)
	var action_left := x + 19 + key_width
	var action_width := 62 if x > 0 else 24
	_caption("DEĞİŞTİR" if x > 0 else "AL", action_left, 21, action_width, 13, accent)
	var source_left := action_left + action_width + 4
	_caption(source, source_left, 21, x + PANEL_WIDTH - 54 - source_left, 12, accent if boss else QUIET)
	_caption("%d sn" % _seconds, x + PANEL_WIDTH - 52, 21, 41, 13, Color("#ff896e") if _seconds <= 6 else PAPER, true, HORIZONTAL_ALIGNMENT_RIGHT)
	_draw_weapon(x, true, ink)

