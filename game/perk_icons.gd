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
		"fastshot":
			# Two rounds racing side by side, trailing speed streaks.
			for lane: Vector2 in [Vector2(0.88, -0.32), Vector2(0.58, 0.32)]:
				var tail := lane.x - 0.78
				for streak: Vector2 in [Vector2(0, 0.7), Vector2(-0.12, 0.4), Vector2(0.12, 0.4)]:
					canvas.draw_line(at + Vector2(tail - 0.1 - streak.y, lane.y + streak.x) * r, at + Vector2(tail - 0.1, lane.y + streak.x) * r, Color(color, streak.y * 0.8), w * 0.9, true)
				_bullet(canvas, at + lane * r, Vector2.RIGHT, r * 0.78, color)
				canvas.draw_line(at + Vector2(lane.x - 0.33, lane.y - 0.19) * r, at + Vector2(lane.x - 0.33, lane.y + 0.19) * r, Color(0, 0, 0, 0.45), w * 0.8, true)
		"armor":
			# A pointed armour-piercing round punching through a riveted plate.
			var plate := Color(color, 0.62)
			canvas.draw_colored_polygon(_poly(at, r, [Vector2(-0.36, -0.82), Vector2(-0.04, -0.82), Vector2(-0.04, -0.32), Vector2(-0.12, -0.22),
				Vector2(-0.2, -0.34), Vector2(-0.28, -0.22), Vector2(-0.36, -0.3)]), plate)
			canvas.draw_colored_polygon(_poly(at, r, [Vector2(-0.36, 0.3), Vector2(-0.28, 0.22), Vector2(-0.2, 0.34), Vector2(-0.12, 0.22),
				Vector2(-0.04, 0.32), Vector2(-0.04, 0.82), Vector2(-0.36, 0.82)]), plate)
			for y: float in [-0.66, 0.66]:
				canvas.draw_circle(at + Vector2(-0.2, y) * r, r * 0.055, Color(0, 0, 0, 0.45))
			# Shards blown out of the exit side.
			for shard: Vector2 in [Vector2(0.16, -0.4), Vector2(0.34, -0.58), Vector2(0.22, 0.44)]:
				canvas.draw_colored_polygon(_poly(at + shard * r, r, [Vector2(-0.06, -0.08), Vector2(0.1, 0.0), Vector2(-0.04, 0.08)]), plate)
			canvas.draw_colored_polygon(_poly(at, r, [Vector2(0.94, 0), Vector2(0.5, -0.17), Vector2(-0.86, -0.17), Vector2(-0.86, 0.17), Vector2(0.5, 0.17)]), color)
			# Hardened core band behind the tip.
			canvas.draw_line(at + Vector2(0.44, -0.17) * r, at + Vector2(0.44, 0.17) * r, Color(0, 0, 0, 0.5), w, true)
			canvas.draw_line(at + Vector2(-0.66, -0.17) * r, at + Vector2(-0.66, 0.17) * r, Color(0, 0, 0, 0.35), w * 0.7, true)
		"regen":
			# A heart with plus signs rising off it.
			canvas.draw_colored_polygon(_heart(at + Vector2(-0.14, 0.14) * r, r * 0.64), Color(color, 0.85))
			canvas.draw_colored_polygon(_plus(at + Vector2(0.6, -0.5) * r, r * 0.26, r * 0.1), color)
			canvas.draw_colored_polygon(_plus(at + Vector2(0.14, -0.82) * r, r * 0.15, r * 0.065), Color(color, 0.6))
			canvas.draw_colored_polygon(_plus(at + Vector2(-0.12, 0.2) * r, r * 0.2, r * 0.08), Color(0, 0, 0, 0.4))
		"poison":
			# A round with a toxic drop running off its nose.
			canvas.draw_colored_polygon(_slug(at + Vector2(0.62, -0.42) * r, Vector2.RIGHT, r * 1.36, r * 0.24), color)
			canvas.draw_line(at + Vector2(-0.38, -0.66) * r, at + Vector2(-0.38, -0.18) * r, Color(0, 0, 0, 0.4), w * 0.8, true)
			canvas.draw_colored_polygon(_drop(at + Vector2(0.3, 0.3) * r, r * 0.4), color)
			canvas.draw_circle(at + Vector2(0.22, 0.42) * r, r * 0.07, Color(0, 0, 0, 0.4))
			canvas.draw_circle(at + Vector2(0.38, 0.28) * r, r * 0.045, Color(0, 0, 0, 0.4))
			canvas.draw_colored_polygon(_drop(at + Vector2(-0.2, 0.58) * r, r * 0.17), Color(color, 0.6))
		"fastloader":
			# A magazine with a double fast-forward arrow.
			_bullet(canvas, at + Vector2(-0.55, -0.86) * r, Vector2.UP, r * 0.4, color)
			_round_box(canvas, at + Vector2(-0.78, -0.52) * r, Vector2(0.46, 1.22) * r, color)
			for i in 4:
				var y := -0.32 + i * 0.24
				canvas.draw_line(at + Vector2(-0.68, y) * r, at + Vector2(-0.42, y) * r, Color(0, 0, 0, 0.35), w * 0.6, true)
			for i in 2:
				var x := -0.14 + i * 0.46
				canvas.draw_colored_polygon(_poly(at, r, [Vector2(x, -0.44), Vector2(x + 0.48, 0), Vector2(x, 0.44)]), Color(color, 0.65 + i * 0.35))
		"runner":
			# A boot mid-stride with speed lines.
			var boot := _poly(at + Vector2(0.16, 0) * r, r, [Vector2(-0.34, -0.78), Vector2(0.12, -0.78), Vector2(0.14, -0.06), Vector2(0.52, 0.1),
				Vector2(0.72, 0.24), Vector2(0.78, 0.44), Vector2(0.74, 0.58), Vector2(-0.36, 0.58), Vector2(-0.42, 0.3)], deg_to_rad(-12))
			canvas.draw_colored_polygon(boot, color)
			# Sole, cuff and laces.
			var sole := _poly(at + Vector2(0.16, 0) * r, r, [Vector2(-0.38, 0.44), Vector2(0.76, 0.44)], deg_to_rad(-12))
			canvas.draw_line(sole[0], sole[1], Color(0, 0, 0, 0.45), w, true)
			for y: float in [-0.62, -0.42, -0.22]:
				var lace := _poly(at + Vector2(0.16, 0) * r, r, [Vector2(-0.04, y), Vector2(0.12, y)], deg_to_rad(-12))
				canvas.draw_line(lace[0], lace[1], Color(0, 0, 0, 0.4), w * 0.7, true)
			for line: Vector3 in [Vector3(-0.42, -0.95, -0.4), Vector3(-0.08, -1.0, -0.36), Vector3(0.26, -0.9, -0.36)]:
				canvas.draw_line(at + Vector2(line.y, line.x) * r, at + Vector2(line.z, line.x) * r, Color(color, 0.55), w, true)
		"expert":
			# Five cards fanned out, a star on the top one.
			for i: int in [0, 4, 1, 3, 2]:
				var card := _poly(at + Vector2(0, 0.46) * r, r, [Vector2(-0.21, -1.2), Vector2(0.21, -1.2), Vector2(0.21, -0.36), Vector2(-0.21, -0.36)], deg_to_rad(-40.0 + i * 20.0))
				canvas.draw_colored_polygon(card, Color(color, 0.7 + 0.15 * (2 - absi(i - 2))))
				card.append(card[0])
				canvas.draw_polyline(card, Color(0.04, 0.05, 0.05, 0.75), w * 0.8, true)
			canvas.draw_colored_polygon(_star(at + Vector2(0, -0.32) * r, r * 0.17, r * 0.07, 5), Color(0, 0, 0, 0.5))
		"toughreload":
			# A magazine held safe inside a shield.
			var outline := _poly(at, r, [Vector2(0, -0.84), Vector2(0.68, -0.56), Vector2(0.62, 0.14), Vector2(0, 0.86), Vector2(-0.62, 0.14), Vector2(-0.68, -0.56)])
			canvas.draw_colored_polygon(outline, Color(color, 0.22))
			outline.append(outline[0])
			canvas.draw_polyline(outline, color, w * 1.4, true)
			_round_box(canvas, at + Vector2(-0.17, -0.44) * r, Vector2(0.34, 0.72) * r, color)
			for i in 3:
				var y := -0.26 + i * 0.18
				canvas.draw_line(at + Vector2(-0.09, y) * r, at + Vector2(0.09, y) * r, Color(0, 0, 0, 0.35), w * 0.6, true)
		"coldblood":
			# A snowflake around a drop of blood.
			for i in 6:
				var dir := Vector2.UP.rotated(i * TAU / 6.0)
				canvas.draw_line(at + dir * r * 0.2, at + dir * r * 0.86, color, w * 1.3, true)
				for branch: Vector2 in [Vector2(0.44, 0.22), Vector2(0.68, 0.16)]:
					for side: float in [-1.0, 1.0]:
						canvas.draw_line(at + dir * r * branch.x, at + (dir * branch.x + dir.rotated(side * PI / 3.6) * branch.y) * r, color, w, true)
			canvas.draw_colored_polygon(_drop(at + Vector2(0, 0.04) * r, r * 0.26), color)
			canvas.draw_colored_polygon(_drop(at + Vector2(0, 0.06) * r, r * 0.14), Color(0, 0, 0, 0.35))
		"bandage":
			# Two crossed plasters with gauze pads.
			for angle: float in [deg_to_rad(-45), deg_to_rad(45)]:
				var strip := _capsule(at, r * 0.86, r * 0.24, angle)
				canvas.draw_colored_polygon(strip, color)
				strip.append(strip[0])
				canvas.draw_polyline(strip, Color(0.04, 0.05, 0.05, 0.6), w * 0.8, true)
				canvas.draw_colored_polygon(_poly(at, r, [Vector2(-0.24, -0.15), Vector2(0.24, -0.15), Vector2(0.24, 0.15), Vector2(-0.24, 0.15)], angle), Color(0, 0, 0, 0.3))
			for dot: Vector2 in [Vector2(-0.08, 0), Vector2(0.08, 0), Vector2(0, -0.08), Vector2(0, 0.08)]:
				canvas.draw_circle(at + dot * r, r * 0.03, Color(0, 0, 0, 0.4))
		"altweapon":
			# Two rifles crossed: barrels up and out, stocks down.
			var rifle := [Vector2(-1.1, -0.1), Vector2(-0.45, -0.16), Vector2(0.4, -0.16), Vector2(0.4, -0.1), Vector2(1.1, -0.1), Vector2(1.1, 0.0),
				Vector2(0.4, 0.04), Vector2(0.22, 0.06), Vector2(0.27, 0.36), Vector2(0.07, 0.38), Vector2(0.04, 0.06), Vector2(-0.26, 0.06),
				Vector2(-0.34, 0.32), Vector2(-0.5, 0.3), Vector2(-0.46, 0.06), Vector2(-0.6, 0.08), Vector2(-1.1, 0.26)]
			for side: float in [1.0, -1.0]:
				var points := []
				for p: Vector2 in rifle:
					points.append(Vector2(p.x * side * 0.8, p.y * 1.45))
				var gun := _poly(at + Vector2(0, -0.04) * r, r, points, deg_to_rad(-45.0 * side))
				canvas.draw_colored_polygon(gun, color)
				gun.append(gun[0])
				canvas.draw_polyline(gun, Color(0.04, 0.05, 0.05, 0.75), w * 0.8, true)
		"plague":
			# A three-lobed germ shedding spores.
			for i in 3:
				var dir := Vector2.UP.rotated(i * TAU / 3.0)
				var lobe := at + dir * r * 0.5
				canvas.draw_line(at, lobe, color, r * 0.26, true)
				canvas.draw_circle(lobe, r * 0.29, color)
				for k in 3:
					var spike := dir.rotated(deg_to_rad(-60.0 + k * 60.0))
					canvas.draw_line(lobe + spike * r * 0.24, lobe + spike * r * 0.42, color, w, true)
				canvas.draw_circle(lobe + dir * r * 0.03, r * 0.11, Color(0, 0, 0, 0.45))
				canvas.draw_circle(at - dir * r * 0.74, r * 0.08, Color(color, 0.6))
			canvas.draw_circle(at, r * 0.24, color)
			canvas.draw_circle(at, r * 0.08, Color(0, 0, 0, 0.45))
		"pu_mend":
			canvas.draw_circle(at, r * 0.83, Color(color, 0.18))
			canvas.draw_arc(at, r * 0.84, 0, TAU, 48, color, w, true)
			for extent in [Vector2(1.14, 0.38), Vector2(0.38, 1.14)]:
				canvas.draw_rect(Rect2(at - extent * r * 0.5, extent * r), color)
		"pu_double":
			for sign_x in [-1, 1]:
				canvas.draw_line(at + Vector2(-0.83, 0.36 * sign_x) * r, at + Vector2(-0.24, -0.36 * sign_x) * r, color, w * 1.5, true)
			canvas.draw_polyline(_poly(at, r, [Vector2(0.03, -0.36), Vector2(0.2, -0.57), Vector2(0.63, -0.57), Vector2(0.79, -0.4), Vector2(0.79, -0.14), Vector2(0.07, 0.48), Vector2(0.07, 0.57), Vector2(0.87, 0.57)]), color, w * 1.6, true)
		"pu_perk":
			var card := Rect2(at + Vector2(-0.4,-0.47) * r, Vector2(1.02,1.32) * r)
			canvas.draw_rect(card, Color(color, 0.2))
			canvas.draw_rect(card, color, false, w, true)
			canvas.draw_polyline(_poly(at, r, [Vector2(-0.69,0.56), Vector2(-0.69,-0.76), Vector2(0.32,-0.76)]), color, w, true)
			canvas.draw_colored_polygon(_star(at + Vector2(0.11,0.18) * r, r * 0.42, r * 0.18, 5), color)
		"pu_bullettime":
			# An hourglass with a slowed round crawling past.
			var glass := _poly(at + Vector2(-0.2, 0) * r, r, [Vector2(-0.4, -0.7), Vector2(0.4, -0.7), Vector2(0.07, 0), Vector2(0.4, 0.7), Vector2(-0.4, 0.7), Vector2(-0.07, 0)])
			canvas.draw_colored_polygon(glass, Color(color, 0.2))
			glass.append(glass[0])
			canvas.draw_polyline(glass, color, w, true)
			canvas.draw_colored_polygon(_poly(at + Vector2(-0.2, 0) * r, r, [Vector2(-0.2, -0.36), Vector2(0.2, -0.36), Vector2(0, -0.06)]), color)
			canvas.draw_colored_polygon(_poly(at + Vector2(-0.2, 0) * r, r, [Vector2(-0.36, 0.7), Vector2(0, 0.36), Vector2(0.36, 0.7)]), color)
			canvas.draw_line(at + Vector2(-0.2, 0) * r, at + Vector2(-0.2, 0.4) * r, color, w * 0.6, true)
			for y: float in [-0.78, 0.78]:
				canvas.draw_rect(Rect2(at + Vector2(-0.74, y - 0.07) * r, Vector2(1.08, 0.14) * r), color)
			for x: float in [0.22, 0.36]:
				canvas.draw_circle(at + Vector2(x, 0) * r, r * 0.05, Color(color, 0.5))
			_bullet(canvas, at + Vector2(0.94, 0) * r, Vector2.RIGHT, r * 0.46, color)
		"pu_shield":
			# A bubble shield around a small figure.
			canvas.draw_circle(at, r * 0.84, Color(color, 0.22))
			canvas.draw_arc(at, r * 0.84, 0, TAU, 48, color, w * 1.4, true)
			canvas.draw_arc(at, r * 0.64, deg_to_rad(200), deg_to_rad(250), 12, Color(color.lightened(0.6), 0.85), w * 1.1, true)
			canvas.draw_circle(at + Vector2(0, -0.2) * r, r * 0.17, color)
			var body := PackedVector2Array()
			for i in 13:
				var t := PI + PI * float(i) / 12.0
				body.append(at + (Vector2(0, 0.5) + Vector2(cos(t) * 0.34, sin(t) * 0.42)) * r)
			canvas.draw_colored_polygon(body, color)
		"pu_freeze":
			# A cluster of big ice crystals with a glint.
			for side: float in [-1.0, 1.0]:
				_crystal(canvas, at + Vector2(0.14 * side, 0.74) * r, r * 0.9, r * 0.2, deg_to_rad(32.0 * side), Color(color, 0.75))
			_crystal(canvas, at + Vector2(0, 0.76) * r, r * 1.64, r * 0.26, 0.0, color)
			canvas.draw_colored_polygon(_star(at + Vector2(0.56, -0.5) * r, r * 0.2, r * 0.05, 4), color)
			canvas.draw_colored_polygon(_star(at + Vector2(-0.6, -0.22) * r, r * 0.12, r * 0.035, 4), Color(color, 0.7))
		"pu_dragon":
			# A round with flames licking up off it.
			for flame: Vector3 in [Vector3(-0.5, 0.5, 0.7), Vector3(0.38, 0.54, 0.8), Vector3(-0.04, 0.8, 1.0)]:
				canvas.draw_colored_polygon(_flame(at + Vector2(flame.x, 0.02) * r, r * flame.y), Color(color, flame.z))
			canvas.draw_colored_polygon(_flame(at + Vector2(-0.04, 0.1) * r, r * 0.42), Color(1, 0.95, 0.75, 0.9))
			var round := _slug(at + Vector2(0.9, 0.42) * r, Vector2.RIGHT, r * 1.62, r * 0.22)
			canvas.draw_colored_polygon(round, color)
			round.append(round[0])
			canvas.draw_polyline(round, Color(0.04, 0.05, 0.05, 0.8), w * 0.8, true)
			canvas.draw_line(at + Vector2(-0.3, 0.22) * r, at + Vector2(-0.3, 0.62) * r, Color(0, 0, 0, 0.4), w * 0.8, true)
		"pu_artillery":
			# A barrage of shells raining onto a target mark.
			var ring := _ellipse(at + Vector2(0, 0.62) * r, r * 0.72, r * 0.24)
			canvas.draw_colored_polygon(ring, Color(color, 0.2))
			ring.append(ring[0])
			canvas.draw_polyline(ring, color, w, true)
			for x: float in [-1.0, 1.0]:
				canvas.draw_line(at + Vector2(0.6 * x, 0.62) * r, at + Vector2(0.92 * x, 0.62) * r, color, w, true)
			for shell: Array in [[Vector2(-0.5, 0.08), 0.66, 0.15, 0.65], [Vector2(0.5, 0.08), 0.66, 0.15, 0.65], [Vector2(0, 0.5), 0.98, 0.21, 1.0]]:
				var tip: Vector2 = at + shell[0] * r
				var length: float = shell[1] * r
				var half: float = shell[2] * r
				var tail := tip - Vector2(0, length)
				canvas.draw_line(tail - Vector2(0, length * 0.12), tail - Vector2(0, length * 0.42), Color(color, shell[3] * 0.5), w * 0.8, true)
				canvas.draw_colored_polygon(_slug(tip, Vector2.DOWN, length, half), Color(color, shell[3]))
				canvas.draw_line(tail + Vector2(-half, length * 0.2), tail + Vector2(half, length * 0.2), Color(0, 0, 0, 0.45), w * 0.8, true)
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


## Unit-square points rotated by `angle`, scaled by `r` and moved to `center`.
static func _poly(center: Vector2, r: float, points: Array, angle := 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Vector2 in points:
		out.append(center + p.rotated(angle) * r)
	return out


## A bullet outline like _bullet's, with its own half-width.
static func _slug(tip: Vector2, direction: Vector2, length: float, half: float) -> PackedVector2Array:
	var side := direction.orthogonal()
	var points := PackedVector2Array()
	points.append(tip)
	for i in range(1, 7):
		var t := float(i) / 6.0
		points.append(tip - direction * minf(length * 0.42, half * 2.2) * t + side * half * sqrt(t))
	points.append(tip - direction * length + side * half)
	points.append(tip - direction * length - side * half)
	for i in range(6, 0, -1):
		var t := float(i) / 6.0
		points.append(tip - direction * minf(length * 0.42, half * 2.2) * t - side * half * sqrt(t))
	return points


static func _plus(center: Vector2, arm: float, half: float) -> PackedVector2Array:
	return PackedVector2Array([center + Vector2(-half, -arm), center + Vector2(half, -arm), center + Vector2(half, -half), center + Vector2(arm, -half),
		center + Vector2(arm, half), center + Vector2(half, half), center + Vector2(half, arm), center + Vector2(-half, arm),
		center + Vector2(-half, half), center + Vector2(-arm, half), center + Vector2(-arm, -half), center + Vector2(-half, -half)])


static func _star(center: Vector2, outer: float, inner: float, tips: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in tips * 2:
		var angle := -PI * 0.5 + i * PI / tips
		points.append(center + Vector2(cos(angle), sin(angle)) * (outer if i % 2 == 0 else inner))
	return points


## A pill shape along `angle`: `reach` from the center to each rounded end.
static func _capsule(center: Vector2, reach: float, radius: float, angle: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var along := Vector2.RIGHT.rotated(angle)
	for end: float in [1.0, -1.0]:
		var hub := center + along * (reach - radius) * end
		for i in 11:
			var t := -PI * 0.5 + PI * float(i) / 10.0
			points.append(hub + along.rotated(t) * radius * end)
	return points


static func _ellipse(center: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 32:
		var t := float(i) / 32.0 * TAU
		points.append(center + Vector2(cos(t) * rx, sin(t) * ry))
	return points


## A faceted crystal standing on `base`, tilted by `angle`, with a shaded half.
static func _crystal(canvas: CanvasItem, base: Vector2, height: float, half: float, angle: float, color: Color) -> void:
	var up := Vector2.UP.rotated(angle)
	var side := up.orthogonal()
	var tip := base + up * height
	var shoulder := height - half * 1.5
	canvas.draw_colored_polygon(PackedVector2Array([tip, base + up * shoulder - side * half, base - side * half, base + side * half,
		base + up * shoulder + side * half]), color)
	canvas.draw_colored_polygon(PackedVector2Array([tip, base + up * shoulder - side * half, base - side * half, base]), Color(0, 0, 0, 0.22))
	canvas.draw_line(tip, base, Color(0, 0, 0, 0.3), maxf(1.0, half * 0.12), true)
