extends RefCounted
const INK := Color("#172126")

static func panel(parent: Control, anchor: Vector2, offsets: Vector4) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(panel)
	panel.anchor_left = anchor.x
	panel.anchor_right = anchor.x
	panel.anchor_top = anchor.y
	panel.anchor_bottom = anchor.y
	panel.offset_left = offsets.x
	panel.offset_top = offsets.y
	panel.offset_right = offsets.z
	panel.offset_bottom = offsets.w
	var style := StyleBoxFlat.new()
	style.bg_color = Color(INK, 0.82)
	style.border_color = Color("#425255")
	style.set_corner_radius_all(4)
	style.shadow_color = Color(0, 0, 0, 0.35)
	style.shadow_size = 6
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", style)
	return panel


static func panel_content(panel: PanelContainer) -> VBoxContainer:
	var content := VBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation", 2)
	panel.add_child(content)
	return content


static func label(parent: Control, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color("#101615"))
	label.add_theme_constant_override("outline_size", 3)
	parent.add_child(label)
	return label


## A frameless corner group: the map stays visible behind it. Grows away from its corner.
static func corner(parent: Control, anchor: Vector2, offsets: Vector4) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 1)
	parent.add_child(box)
	box.anchor_left = anchor.x
	box.anchor_right = anchor.x
	box.anchor_top = anchor.y
	box.anchor_bottom = anchor.y
	box.offset_left = offsets.x
	box.offset_top = offsets.y
	box.offset_right = offsets.z
	box.offset_bottom = offsets.w
	box.grow_horizontal = Control.GROW_DIRECTION_BEGIN if anchor.x > 0.5 else Control.GROW_DIRECTION_END
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN if anchor.y > 0.5 else Control.GROW_DIRECTION_END
	box.alignment = BoxContainer.ALIGNMENT_END if anchor.y > 0.5 else BoxContainer.ALIGNMENT_BEGIN
	return box


## Text drawn straight over the world: a thicker dark outline and a soft drop shadow keep
## it readable on snow and sand without a panel behind it.
static func bare_label(parent: Control, font_size: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := label(parent, font_size, color)
	label.horizontal_alignment = align
	label.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.04, 0.9))
	label.add_theme_constant_override("outline_size", 5)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.45))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.add_theme_constant_override("shadow_outline_size", 6)
	return label


