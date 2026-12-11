extends RefCounted
## The menu look: a condensed system font, dark glass panels and amber accents.

const INK := Color(0.035, 0.045, 0.045, 0.86)
const LINE := Color("#3a4644")
const GOLD := Color("#e9ad5f")
const CREAM := Color("#f6e8d1")
const MUTED := Color("#a9b6b2")


static func font(weight := 500, condensed := true) -> SystemFont:
	var face := SystemFont.new()
	face.font_names = PackedStringArray(["Bahnschrift", "Segoe UI", "Arial", "Sans-Serif"])
	face.font_weight = weight
	face.font_stretch = 87 if condensed else 100
	face.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	return face


static func spaced(weight: int, spacing: int) -> FontVariation:
	var variation := FontVariation.new()
	variation.base_font = font(weight)
	variation.spacing_glyph = spacing
	return variation


static func box(background: Color, border: Color, width := 1, radius := 4, left := -1) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(width)
	if left >= 0:
		style.border_width_left = left
	style.set_corner_radius_all(radius)
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	style.anti_aliasing = true
	return style


static func build() -> Theme:
	var theme := Theme.new()
	theme.default_font = font(500)
	theme.default_font_size = 18
	theme.set_color("font_color", "Label", CREAM)
	theme.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.6))
	theme.set_constant("outline_size", "Label", 2)

	theme.set_stylebox("normal", "Button", box(Color(0.06, 0.075, 0.075, 0.72), LINE, 1, 4, 3))
	theme.set_stylebox("hover", "Button", box(Color(0.16, 0.12, 0.07, 0.9), GOLD, 1, 4, 5))
	theme.set_stylebox("pressed", "Button", box(Color(0.24, 0.16, 0.08, 0.95), GOLD, 1, 4, 6))
	theme.set_stylebox("focus", "Button", box(Color(0, 0, 0, 0), GOLD, 1, 4, 5))
	theme.set_stylebox("disabled", "Button", box(Color(0.05, 0.05, 0.05, 0.5), Color(LINE, 0.5), 1, 4, 3))
	theme.set_color("font_color", "Button", CREAM)
	theme.set_color("font_hover_color", "Button", Color("#ffe2b0"))
	theme.set_color("font_pressed_color", "Button", Color("#ffd28a"))
	theme.set_color("font_focus_color", "Button", Color("#ffe2b0"))
	theme.set_color("font_disabled_color", "Button", Color(MUTED, 0.5))
	theme.set_font_size("font_size", "Button", 18)

	var field := box(Color(0.03, 0.04, 0.04, 0.85), LINE, 1, 3)
	field.content_margin_left = 10
	field.content_margin_right = 10
	theme.set_stylebox("normal", "LineEdit", field)
	theme.set_stylebox("focus", "LineEdit", box(Color(0, 0, 0, 0), GOLD, 1, 3))
	theme.set_color("font_color", "LineEdit", CREAM)

	theme.set_stylebox("panel", "PanelContainer", box(INK, LINE, 1, 6))
	theme.set_stylebox("panel", "Panel", box(INK, LINE, 1, 6))
	var rule := StyleBoxLine.new()
	rule.color = Color(GOLD, 0.35)
	rule.thickness = 1
	theme.set_stylebox("separator", "HSeparator", rule)
	theme.set_constant("separation", "HSeparator", 14)

	var track := box(Color(0.1, 0.12, 0.12, 0.9), Color(0, 0, 0, 0), 0, 3)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	theme.set_stylebox("slider", "HSlider", track)
	theme.set_stylebox("grabber_area", "HSlider", box(Color(GOLD, 0.8), Color(0, 0, 0, 0), 0, 3))
	theme.set_stylebox("grabber_area_highlight", "HSlider", box(GOLD, Color(0, 0, 0, 0), 0, 3))

	theme.set_stylebox("normal", "OptionButton", box(Color(0.06, 0.075, 0.075, 0.72), LINE, 1, 4, 3))
	theme.set_stylebox("hover", "OptionButton", box(Color(0.16, 0.12, 0.07, 0.9), GOLD, 1, 4, 5))
	theme.set_stylebox("pressed", "OptionButton", box(Color(0.24, 0.16, 0.08, 0.95), GOLD, 1, 4, 6))
	theme.set_stylebox("focus", "OptionButton", box(Color(0, 0, 0, 0), GOLD, 1, 4, 5))
	theme.set_stylebox("panel", "PopupMenu", box(Color(0.04, 0.05, 0.05, 0.97), LINE, 1, 4))
	theme.set_stylebox("hover", "PopupMenu", box(Color(0.24, 0.16, 0.08, 0.95), Color(0, 0, 0, 0), 0, 2))
	theme.set_color("font_color", "PopupMenu", CREAM)

	theme.set_stylebox("normal", "CheckButton", box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0))
	theme.set_stylebox("hover", "CheckButton", box(Color(0.16, 0.12, 0.07, 0.5), Color(0, 0, 0, 0), 0))
	theme.set_stylebox("pressed", "CheckButton", box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0))
	theme.set_stylebox("focus", "CheckButton", box(Color(0, 0, 0, 0), GOLD, 1, 4))
	theme.set_color("font_color", "CheckButton", CREAM)

	var scroll := StyleBoxFlat.new()
	scroll.bg_color = Color(1, 1, 1, 0.05)
	scroll.set_corner_radius_all(3)
	var grabber := StyleBoxFlat.new()
	grabber.bg_color = Color(GOLD, 0.45)
	grabber.set_corner_radius_all(3)
	for bar in ["VScrollBar", "HScrollBar"]:
		theme.set_stylebox("scroll", bar, scroll)
		theme.set_stylebox("grabber", bar, grabber)
		theme.set_stylebox("grabber_highlight", bar, grabber)
		theme.set_stylebox("grabber_pressed", bar, grabber)
	return theme
