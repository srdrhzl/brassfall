extends RefCounted
## Vector icons for perks, drawn with canvas primitives so they stay sharp at any size:
## large on the level-up cards, small in the HUD tray and on the results screen.
## `at` is the icon center and `r` its radius; shapes are laid out on a unit square.


static func draw(canvas: CanvasItem, id: String, at: Vector2, r: float, color: Color) -> void:
	var w := maxf(1.5, r * 0.11)
	match id:
		"reload":
			# A magazine inside a turning arrow.
			_round_box(canvas, at + Vector2(-0.18, -0.36) * r, Vector2(0.36, 0.62) * r, color)
			for i in 3:
				canvas.draw_line(at + Vector2(-0.1, -0.22 + i * 0.16) * r, at + Vector2(0.1, -0.22 + i * 0.16) * r, Color(0, 0, 0, 0.35), w * 0.6, true)
			canvas.draw_arc(at, r * 0.82, deg_to_rad(-60), deg_to_rad(220), 28, color, w, true)
			_arrow_head(canvas, at + Vector2(cos(deg_to_rad(-60)), sin(deg_to_rad(-60))) * r * 0.82, Vector2(0.55, 1).normalized(), r * 0.26, color)
		"rate":
			# Three chevrons racing forward.
			for i in 3:
				var x := (-0.55 + i * 0.38) * r
				var a := 0.45 + i * 0.25
				canvas.draw_polyline(PackedVector2Array([at + Vector2(x, -0.42 * r), at + Vector2(x + 0.34 * r, 0), at + Vector2(x, 0.42 * r)]), Color(color, a), w * 1.4, true)
		"mag":
			# A long curved magazine with a plus.
			var body := PackedVector2Array([at + Vector2(-0.2, -0.72) * r, at + Vector2(0.18, -0.72) * r, at + Vector2(0.3, 0.62) * r, at + Vector2(-0.08, 0.72) * r])
			canvas.draw_colored_polygon(body, color)
			for i in 4:
				var y := -0.5 + i * 0.3
				canvas.draw_line(at + Vector2(-0.14 + y * 0.08, y) * r, at + Vector2(0.18 + y * 0.08, y) * r, Color(0, 0, 0, 0.35), w * 0.6, true)
			canvas.draw_line(at + Vector2(0.5, -0.12) * r, at + Vector2(0.86, -0.12) * r, color, w * 1.2, true)
			canvas.draw_line(at + Vector2(0.68, -0.3) * r, at + Vector2(0.68, 0.06) * r, color, w * 1.2, true)
		"pierce":
			# A round passing through two plates.
			for x: float in [-0.12, 0.3]:
				canvas.draw_rect(Rect2(at + Vector2(x - 0.05, -0.58) * r, Vector2(0.1, 1.16) * r), Color(color, 0.55))
			canvas.draw_line(at + Vector2(-0.9, 0) * r, at + Vector2(0.55, 0) * r, color, w * 1.3, true)
			_bullet(canvas, at + Vector2(0.62, 0) * r, Vector2.RIGHT, r * 0.34, color)
		"caliber":
			# One heavy cartridge.
			_bullet(canvas, at + Vector2(0, -0.86) * r, Vector2.UP, r * 0.8, color)
			canvas.draw_rect(Rect2(at + Vector2(-0.27, -0.12) * r, Vector2(0.54, 0.76) * r), color)
			canvas.draw_rect(Rect2(at + Vector2(-0.33, 0.66) * r, Vector2(0.66, 0.16) * r), color)
			# Seam between bullet and case, and a band near the rim.
			canvas.draw_line(at + Vector2(-0.27, -0.1) * r, at + Vector2(0.27, -0.1) * r, Color(0, 0, 0, 0.5), w, true)
			canvas.draw_line(at + Vector2(-0.27, 0.6) * r, at + Vector2(0.27, 0.6) * r, Color(0, 0, 0, 0.45), w * 0.8, true)
		"leech":
			# A drop of blood with a plus.
			canvas.draw_colored_polygon(_drop(at + Vector2(0, 0.08) * r, r * 0.62), color)
			canvas.draw_line(at + Vector2(-0.18, 0.22) * r, at + Vector2(0.18, 0.22) * r, Color(0, 0, 0, 0.55), w * 1.2, true)
			canvas.draw_line(at + Vector2(0, 0.04) * r, at + Vector2(0, 0.4) * r, Color(0, 0, 0, 0.55), w * 1.2, true)
		"stride":
			# A running arrow with speed lines.
			canvas.draw_line(at + Vector2(-0.4, 0) * r, at + Vector2(0.5, 0) * r, color, w * 1.4, true)
			_arrow_head(canvas, at + Vector2(0.78, 0) * r, Vector2.RIGHT, r * 0.42, color)
			for y: float in [-0.36, 0.36]:
				canvas.draw_line(at + Vector2(-0.85, y) * r, at + Vector2(0.1, y) * r, Color(color, 0.55), w, true)
		"skin":
			# A shield.
			var shield := PackedVector2Array([at + Vector2(0, -0.78) * r, at + Vector2(0.62, -0.52) * r, at + Vector2(0.56, 0.12) * r,
				at + Vector2(0, 0.8) * r, at + Vector2(-0.56, 0.12) * r, at + Vector2(-0.62, -0.52) * r])
			canvas.draw_colored_polygon(shield, Color(color, 0.85))
			canvas.draw_polyline(PackedVector2Array([at + Vector2(0, -0.55) * r, at + Vector2(0, 0.55) * r]), Color(0, 0, 0, 0.3), w, true)
		"secondwind":
			# A heart with a pulse line.
			canvas.draw_colored_polygon(_heart(at + Vector2(0, 0.02) * r, r * 0.74), Color(color, 0.85))
			canvas.draw_polyline(PackedVector2Array([at + Vector2(-0.9, 0.05) * r, at + Vector2(-0.35, 0.05) * r, at + Vector2(-0.18, -0.4) * r,
				at + Vector2(0.05, 0.45) * r, at + Vector2(0.22, 0.05) * r, at + Vector2(0.9, 0.05) * r]), Color(0.05, 0.06, 0.06, 0.9), w * 1.3, true)
		"adrenaline":
			# A lightning bolt.
			canvas.draw_colored_polygon(PackedVector2Array([at + Vector2(0.12, -0.84) * r, at + Vector2(-0.46, 0.1) * r, at + Vector2(-0.04, 0.1) * r,
				at + Vector2(-0.16, 0.84) * r, at + Vector2(0.48, -0.16) * r, at + Vector2(0.06, -0.16) * r]), color)
		"embers":
			# A flame with a hot core.
			canvas.draw_colored_polygon(_flame(at + Vector2(0, 0.12) * r, r * 0.8), color)
			canvas.draw_colored_polygon(_flame(at + Vector2(0, 0.36) * r, r * 0.4), Color(1, 0.95, 0.75, 0.9))
		"shock":
			# A burst with expanding rings.
			canvas.draw_circle(at, r * 0.16, color)
			for i in 3:
				var radius := r * (0.38 + i * 0.22)
				canvas.draw_arc(at, radius, -PI * 0.3, PI * 0.3, 12, Color(color, 1.0 - i * 0.25), w, true)
				canvas.draw_arc(at, radius, PI * 0.7, PI * 1.3, 12, Color(color, 1.0 - i * 0.25), w, true)
		"supply":
			# A medical cross.
			canvas.draw_rect(Rect2(at + Vector2(-0.18, -0.62) * r, Vector2(0.36, 1.24) * r), color)
			canvas.draw_rect(Rect2(at + Vector2(-0.62, -0.18) * r, Vector2(1.24, 0.36) * r), color)
		_:
			canvas.draw_circle(at, r * 0.5, color)


static func _round_box(canvas: CanvasItem, corner: Vector2, extent: Vector2, color: Color) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(int(extent.x * 0.2))
	box.anti_aliasing = true
	canvas.draw_style_box(box, Rect2(corner, extent))


static func _arrow_head(canvas: CanvasItem, tip: Vector2, direction: Vector2, length: float, color: Color) -> void:
	var side := direction.orthogonal() * length * 0.55
	canvas.draw_colored_polygon(PackedVector2Array([tip, tip - direction * length + side, tip - direction * length - side]), color)


static func _bullet(canvas: CanvasItem, tip: Vector2, direction: Vector2, length: float, color: Color) -> void:
	var side := direction.orthogonal()
	var half := length * 0.26
	var points := PackedVector2Array()
	points.append(tip)
	for i in range(1, 7):
		var t := float(i) / 6.0
		points.append(tip - direction * length * 0.42 * t + side * half * sqrt(t))
	points.append(tip - direction * length + side * half)
	points.append(tip - direction * length - side * half)
	for i in range(6, 0, -1):
		var t := float(i) / 6.0
		points.append(tip - direction * length * 0.42 * t - side * half * sqrt(t))
	canvas.draw_colored_polygon(points, color)


static func _drop(center: Vector2, size: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	points.append(center + Vector2(0, -1.25) * size)
	for i in range(1, 24):
		var t := lerpf(-PI * 0.15, PI * 1.15, float(i) / 24.0)
		points.append(center + Vector2(cos(t), sin(t)) * size * 0.72 + Vector2(0, 0.08) * size)
	return points


static func _heart(center: Vector2, size: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 40:
		var t := float(i) / 40.0 * TAU
		var x := 16.0 * pow(sin(t), 3)
		var y := 13.0 * cos(t) - 5.0 * cos(2 * t) - 2.0 * cos(3 * t) - cos(4 * t)
		points.append(center + Vector2(x, -y) * size / 17.0)
	return points


static func _flame(base: Vector2, size: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 33:
		var t := float(i) / 32.0
		var angle := t * TAU
		# A teardrop leaning up: round bottom, pinched wavy top.
		var radius := 0.55 * (1.0 - 0.55 * pow(maxf(0.0, -sin(angle)), 1.6))
		var lift := pow(maxf(0.0, -sin(angle)), 2.2) * 0.75
		points.append(base + Vector2(cos(angle) * radius + 0.08 * sin(angle * 3.0) * lift, sin(angle) * 0.55 - lift) * size)
	return points
