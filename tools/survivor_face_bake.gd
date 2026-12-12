extends Node
# Rebuilds game/cast_fix/survivor_color.webp and survivor_normal.webp (see game/cast_fix/CREDITS.md).
# Run it as a scene script inside a build that has the art pack, headless:
#   MH_DIR=<folder with MakeHuman base.obj and the skin PNG> MH_SKIN=middleage_lightskinned_male_diffuse.png
#   Brassfall.exe --headless -- <output folder>
# It reads the survivor maps from game/art/cast, never from game/cast_fix.
#
# Re-registers the survivor's face texture on his face geometry.
# The shipped bake painted the face about 3.5 cm too high on the head (eyes on the forehead, lips on the
# nose tip). This tool takes the face as it looks from straight ahead, moves it with a thin-plate warp
# defined by landmark pairs (where a feature is painted -> where the geometry has it) and writes it back
# into the same atlas charts. Output: <out>/survivor_color.webp, survivor_normal.webp and PNG previews.
const Wardrobe := preload("res://game/wardrobe.gd")
const PPM := 3000.0            # front-view raster, pixels per metre
const X0 := -0.14; const Y1 := 1.84
const W := 840; const H := 1050   # covers x -0.14..0.14, y 1.49..1.84

# Landmarks in pixels of the 4000 px/m landmark sheets (centre x=0 at 520, y=1.68 at 520).
# [geometry x, y,  painted x, y]
const PAIRS := [
	[540, 380, 540, 315], [330, 402, 325, 345], [760, 428, 765, 352],   # cap edge
	[540, 455, 545, 365], [420, 505, 410, 382], [655, 505, 690, 382],   # forehead, brows
	[420, 548, 413, 421], [655, 548, 689, 421],                         # eyes
	[462, 552, 455, 428], [612, 552, 648, 428], [372, 548, 368, 421], [705, 548, 738, 421],  # eye corners
	[537, 540, 548, 420],                                               # nose root
	[540, 705, 546, 560], [478, 720, 488, 583], [600, 720, 603, 583], [540, 748, 546, 603],  # nose
	[540, 848, 535, 692], [447, 848, 432, 690], [632, 848, 652, 690],   # mouth
	[540, 800, 540, 650], [540, 895, 540, 735],                         # lips
	[540, 985, 545, 868],                                               # chin
	[380, 700, 370, 590], [700, 700, 712, 590],                         # cheeks
	[360, 900, 350, 800], [715, 900, 730, 800],                         # jaw
]
# Fixed points: the cap above, the ears and sideburns, the collar.
const FIXED := [[540, 150], [300, 180], [780, 180], [120, 300], [920, 300], [200, 620], [860, 620], [215, 760], [850, 760], [250, 1040], [830, 1040], [540, 1110], [380, 1090], [700, 1090], [160, 450], [900, 450]]

# Hero geometry landmark -> the same landmark on the MakeHuman base mesh (sheet pixels: hero 4000 px/m,
# MakeHuman 400 px/dm with centre x=0, y=7.1 at 520).
const SKIN_PAIRS := [
	[420, 548, 390, 445], [655, 548, 650, 445], [468, 552, 438, 448], [607, 552, 604, 448], [372, 548, 345, 442], [703, 548, 697, 442],
	[420, 505, 390, 392], [655, 505, 650, 392], [538, 500, 520, 395], [537, 545, 520, 445],
	[540, 705, 520, 578], [478, 720, 455, 612], [600, 720, 585, 612], [540, 748, 520, 630],
	[540, 848, 520, 712], [447, 848, 418, 712], [632, 848, 622, 712], [540, 800, 520, 680], [540, 890, 520, 748],
	[540, 985, 520, 880], [540, 400, 520, 300], [350, 700, 300, 600], [725, 700, 740, 600],
	[340, 900, 330, 790], [730, 900, 710, 790], [260, 560, 245, 450], [820, 560, 795, 450], [540, 1090, 520, 1000],
]
const MPP := 300.0             # MakeHuman front view, pixels per decimetre
const MX0 := -1.3; const MY1 := 8.7
const MW := 780; const MH := 900
var skin_front: Image
var sp := []; var swx := []; var swy := []
var match_tone := Color.WHITE

var v: PackedVector3Array
var uv: PackedVector2Array
var idx: PackedInt32Array
var atlas: Image
var front: Image
var front_z: PackedFloat32Array
var cp := []       # control points (Vector2, metres)
var wx := []; var wy := []   # TPS weights

func sheet(px: float, py: float) -> Vector2:
	return Vector2((px - 520.0) / 4000.0, 1.68 + (520.0 - py) / 4000.0)

func _ready():
	var out: String = OS.get_cmdline_user_args()[0]
	var mesh: ArrayMesh = Wardrobe._load_character("survivor")
	# always from the art pack, never from an earlier output of this tool
	atlas = _image(load("res://game/art/cast/survivor_color.jpg"))
	var normal := _image(load("res://game/art/cast/survivor_normal.jpg"))
	print("BAKE albedo ", atlas.get_size(), " normal ", normal.get_size())
	var a := mesh.surface_get_arrays(0)
	v = a[Mesh.ARRAY_VERTEX]; uv = a[Mesh.ARRAY_TEX_UV]; idx = a[Mesh.ARRAY_INDEX]
	var head := []
	for t in range(0, idx.size(), 3):
		var c := (v[idx[t]] + v[idx[t+1]] + v[idx[t+2]]) / 3.0
		if c.y > 1.50 and absf(c.x) < 0.135 and c.z > -0.22: head.append(t)
	print("BAKE head triangles ", head.size())
	_front_view(head)
	front.save_png(out + "/front_before.png")
	_solve()
	var warped := Image.create(W, H, false, Image.FORMAT_RGB8)
	for y in H:
		for x in W:
			var g := Vector2(X0 + (x + 0.5) / PPM, Y1 - (y + 0.5) / PPM)
			warped.set_pixel(x, y, _sample_front(g + _shift(g)))
	warped.save_png(out + "/front_after_flat.png")
	_skin_view(OS.get_environment("MH_DIR"), OS.get_environment("MH_SKIN"))
	skin_front.save_png(out + "/skin_front.png")
	_solve_skin()
	var fitted := Image.create(W, H, false, Image.FORMAT_RGB8)
	for y in H:
		for x in W:
			fitted.set_pixel(x, y, _sample_skin(Vector2(X0 + (x + 0.5) / PPM, Y1 - (y + 0.5) / PPM)))
	fitted.save_png(out + "/skin_fitted.png")
	# complexion: match the clean skin to the hero's own skin where his texture is sound (cheeks, forehead)
	# The darker half of his samples is cracks and smears of the old bake; the lighter half is skin.
	var samples := []; var theirs := Color(0, 0, 0); var total := 0
	for box in [[365, 620, 455, 700], [625, 620, 715, 700], [485, 440, 595, 480]]:
		for sy in range(box[1], box[3], 4):
			for sx in range(box[0], box[2], 4):
				var g := sheet(sx, sy)
				samples.append(_sample_front(g + _shift(g))); theirs += _sample_skin(g); total += 1
	samples.sort_custom(func(p, q): return p.get_luminance() > q.get_luminance())
	var mine := Color(0, 0, 0); var kept := total / 2
	for i in kept: mine += samples[i]
	match_tone = Color((mine.r / kept) / (theirs.r / total), (mine.g / kept) / (theirs.g / total), (mine.b / kept) / (theirs.b / total))
	print("BAKE hero skin ", mine / kept, " clean skin ", theirs / total)
	print("BAKE tone ", match_tone)
	var preview := Image.create(W, H, false, Image.FORMAT_RGB8)
	for y in H:
		for x in W:
			var g := Vector2(X0 + (x + 0.5) / PPM, Y1 - (y + 0.5) / PPM)
			preview.set_pixel(x, y, warped.get_pixel(x, y).lerp(_skin_colour(g), _face(g)))
	preview.save_png(out + "/front_new_flat.png")
	# coverage of every triangle in the atlas, so padding never runs into a neighbouring chart
	var size := atlas.get_width()
	var covered := PackedByteArray(); covered.resize(size * size)
	for t in range(0, idx.size(), 3):
		var p0 := uv[idx[t]] * size; var p1 := uv[idx[t+1]] * size; var p2 := uv[idx[t+2]] * size
		var lo := p0.min(p1).min(p2).floor(); var hi := p0.max(p1).max(p2).ceil()
		var area := (p1 - p0).cross(p2 - p0)
		if absf(area) < 1e-9: continue
		for y in range(maxi(int(lo.y), 0), mini(int(hi.y) + 1, size)):
			for x in range(maxi(int(lo.x), 0), mini(int(hi.x) + 1, size)):
				var q := Vector2(x + 0.5, y + 0.5)
				var b0 := (p1 - q).cross(p2 - q) / area; var b1 := (p2 - q).cross(p0 - q) / area
				if b0 >= 0.0 and b1 >= 0.0 and b0 + b1 <= 1.0: covered[y * size + x] = 1
	print("BAKE coverage done")
	var result: Image = atlas.duplicate()
	var flat: Image = normal.duplicate()
	var written := PackedByteArray(); written.resize(size * size)
	var count := 0
	for pad in [false, true]:
		for t in head:
			var a0 := v[idx[t]]; var a1 := v[idx[t+1]]; var a2 := v[idx[t+2]]
			if maxf(_weight(a0), maxf(_weight(a1), _weight(a2))) <= 0.0: continue
			var p0 := uv[idx[t]] * size; var p1 := uv[idx[t+1]] * size; var p2 := uv[idx[t+2]] * size
			var area := (p1 - p0).cross(p2 - p0)
			if absf(area) < 1e-9: continue
			var m := 3 if pad else 0
			var lo := p0.min(p1).min(p2).floor() - Vector2(m, m); var hi := p0.max(p1).max(p2).ceil() + Vector2(m, m)
			for y in range(maxi(int(lo.y), 0), mini(int(hi.y) + 1, size)):
				for x in range(maxi(int(lo.x), 0), mini(int(hi.x) + 1, size)):
					var at := y * size + x
					if written[at] == 1: continue
					var q := Vector2(x + 0.5, y + 0.5)
					var b0 := (p1 - q).cross(p2 - q) / area; var b1 := (p2 - q).cross(p0 - q) / area; var b2 := 1.0 - b0 - b1
					var inside := b0 >= 0.0 and b1 >= 0.0 and b2 >= 0.0
					if pad:
						if covered[at] == 1 or inside: continue
						# within about 2.5 texels of the triangle
						var d := minf(_segment(q, p0, p1), minf(_segment(q, p1, p2), _segment(q, p2, p0)))
						if d > 2.6: continue
					elif not inside: continue
					var pos := a0 * b0 + a1 * b1 + a2 * b2
					var w := _weight(pos)
					written[at] = 1
					if w <= 0.0: continue
					var g := Vector2(pos.x, pos.y)
					var fresh := _sample_front(g + _shift(g))
					var f := _face(g)
					if f > 0.0:
						fresh = fresh.lerp(_skin_colour(g), f)
					result.set_pixel(x, y, result.get_pixel(x, y).lerp(fresh, w))
					flat.set_pixel(x, y, flat.get_pixel(x, y).lerp(Color(0.5, 0.5, 1.0), w * 0.85))
					count += 1
	print("BAKE texels rewritten ", count)
	result.save_png(out + "/survivor_color.png")
	result.save_webp(out + "/survivor_color.webp", true, 0.93)
	flat.save_webp(out + "/survivor_normal.webp", true, 0.93)
	get_tree().quit()

func _image(texture: Texture2D) -> Image:
	var image := texture.get_image()
	print("BAKE format ", image.get_format())
	if image.is_compressed(): image.decompress()
	image.convert(Image.FORMAT_RGB8)
	return image

func _segment(q: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 1e-12), 0.0, 1.0)
	return q.distance_to(a + ab * t)

# How much of a point is repainted: all of the front of the face, fading out towards the ears.
func _weight(pos: Vector3) -> float:
	var side := smoothstep(-0.092, -0.060, pos.z)
	var low := smoothstep(1.535, 1.555, pos.y)
	return side * low

# The face seen from straight ahead: nearest surface per pixel, coloured from the atlas.
func _front_view(head: Array) -> void:
	front = Image.create(W, H, false, Image.FORMAT_RGB8)
	front_z = PackedFloat32Array(); front_z.resize(W * H); front_z.fill(-1e9)
	var size := float(atlas.get_width())
	for t in head:
		var a0 := v[idx[t]]; var a1 := v[idx[t+1]]; var a2 := v[idx[t+2]]
		var p0 := Vector2((a0.x - X0) * PPM, (Y1 - a0.y) * PPM); var p1 := Vector2((a1.x - X0) * PPM, (Y1 - a1.y) * PPM); var p2 := Vector2((a2.x - X0) * PPM, (Y1 - a2.y) * PPM)
		var area := (p1 - p0).cross(p2 - p0)
		if absf(area) < 1e-9: continue
		var lo := p0.min(p1).min(p2).floor(); var hi := p0.max(p1).max(p2).ceil()
		# keep samples a little inside the chart so the dark gutters between charts are not picked up
		var u0 := uv[idx[t]] * size; var u1 := uv[idx[t+1]] * size; var u2 := uv[idx[t+2]] * size
		var uc := (u0 + u1 + u2) / 3.0
		for y in range(maxi(int(lo.y), 0), mini(int(hi.y) + 1, H)):
			for x in range(maxi(int(lo.x), 0), mini(int(hi.x) + 1, W)):
				var q := Vector2(x + 0.5, y + 0.5)
				var b0 := (p1 - q).cross(p2 - q) / area; var b1 := (p2 - q).cross(p0 - q) / area; var b2 := 1.0 - b0 - b1
				if b0 < -0.001 or b1 < -0.001 or b2 < -0.001: continue
				var z := a0.z * b0 + a1.z * b1 + a2.z * b2
				if z <= front_z[y * W + x]: continue
				front_z[y * W + x] = z
				var s := u0 * b0 + u1 * b1 + u2 * b2
				var pull := minf(1.2 / maxf(s.distance_to(uc), 0.001), 1.0) if minf(b0, minf(b1, b2)) < 0.12 else 0.0
				s = s.lerp(uc, pull * 0.6)
				front.set_pixel(x, y, _bilinear(atlas, s.x - 0.5, s.y - 0.5))
	# fill the background from the nearest surface so samples just off the silhouette stay sensible
	for pass_index in 40:
		var next: Image = front.duplicate()
		var changed := false
		var filled := front_z.duplicate()
		for y in H:
			for x in W:
				if front_z[y * W + x] > -1e8: continue
				var sum := Color(0, 0, 0); var n := 0
				for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var xx: int = x + o.x; var yy: int = y + o.y
					if xx < 0 or yy < 0 or xx >= W or yy >= H or front_z[yy * W + xx] < -1e8: continue
					sum += front.get_pixel(xx, yy); n += 1
				if n > 0:
					next.set_pixel(x, y, sum / n); filled[y * W + x] = 0.0; changed = true
		front = next; front_z = filled
		if not changed: break

func _bilinear(image: Image, x: float, y: float) -> Color:
	var w := image.get_width(); var h := image.get_height()
	var x0 := clampi(int(floor(x)), 0, w - 1); var y0 := clampi(int(floor(y)), 0, h - 1)
	var x1 := mini(x0 + 1, w - 1); var y1 := mini(y0 + 1, h - 1)
	var fx := clampf(x - x0, 0.0, 1.0); var fy := clampf(y - y0, 0.0, 1.0)
	return image.get_pixel(x0, y0).lerp(image.get_pixel(x1, y0), fx).lerp(image.get_pixel(x0, y1).lerp(image.get_pixel(x1, y1), fx), fy)

func _sample_front(p: Vector2) -> Color:
	return _bilinear(front, (p.x - X0) * PPM - 0.5, (Y1 - p.y) * PPM - 0.5)

# Thin-plate spline through the landmark shifts.
func _kernel(r2: float) -> float:
	return 0.0 if r2 < 1e-14 else r2 * log(r2) * 0.5

func _solve() -> void:
	var shifts := []
	for p in PAIRS:
		var g := sheet(p[0], p[1]); cp.append(g); shifts.append(sheet(p[2], p[3]) - g)
	for p in FIXED:
		cp.append(sheet(p[0], p[1])); shifts.append(Vector2.ZERO)
	var n := cp.size()
	var m := n + 3
	for axis in 2:
		var rows := []
		for i in m:
			var row := PackedFloat64Array(); row.resize(m + 1)
			rows.append(row)
		for i in n:
			for j in n: rows[i][j] = _kernel(cp[i].distance_squared_to(cp[j])) + (1e-7 if i == j else 0.0)
			rows[i][n] = 1.0; rows[i][n+1] = cp[i].x; rows[i][n+2] = cp[i].y
			rows[n][i] = 1.0; rows[n+1][i] = cp[i].x; rows[n+2][i] = cp[i].y
			rows[i][m] = shifts[i].x if axis == 0 else shifts[i].y
		for c in m:
			var best := c
			for r in range(c + 1, m):
				if absf(rows[r][c]) > absf(rows[best][c]): best = r
			var swap = rows[c]; rows[c] = rows[best]; rows[best] = swap
			var d: float = rows[c][c]
			for k in range(c, m + 1): rows[c][k] /= d
			for r in m:
				if r == c: continue
				var f: float = rows[r][c]
				if f == 0.0: continue
				for k in range(c, m + 1): rows[r][k] -= f * rows[c][k]
		var solution := PackedFloat64Array()
		for i in m: solution.append(rows[i][m])
		if axis == 0: wx = solution
		else: wy = solution

func _shift(g: Vector2) -> Vector2:
	var n := cp.size()
	var sx: float = wx[n] + wx[n+1] * g.x + wx[n+2] * g.y
	var sy: float = wy[n] + wy[n+1] * g.x + wy[n+2] * g.y
	for i in n:
		var k := _kernel(g.distance_squared_to(cp[i]))
		sx += wx[i] * k; sy += wy[i] * k
	return Vector2(sx, sy)


# Where the clean skin replaces the hero's own: below the cap edge, inside the face outline.
func _face(g: Vector2) -> float:
	var dx := g.x - 0.005
	var edge := 1.7155 - 2.2 * dx * dx - 0.03 * absf(dx)      # lower edge of the cap
	var top := 1.0 - smoothstep(edge - 0.010, edge - 0.001, g.y)
	var half := 0.070 - 0.012 * smoothstep(1.66, 1.58, g.y)     # the jaw is narrower than the cheekbones
	var side := 1.0 - smoothstep(half - 0.020, half, absf(dx))
	var low := smoothstep(1.545, 1.565, g.y)
	return top * side * low

func _soft(image: Image) -> Image:
	var small: Image = image.duplicate()
	small.convert(Image.FORMAT_RGBF)
	var w := W; var h := H
	for k in 4:
		w = w / 2; h = h / 2
		small.resize(w, h, Image.INTERPOLATE_BILINEAR)
	small.resize(W, H, Image.INTERPOLATE_CUBIC)
	return small

func _sample_skin(g: Vector2) -> Color:
	var n := sp.size()
	var sx: float = swx[n] + swx[n+1] * g.x + swx[n+2] * g.y
	var sy: float = swy[n] + swy[n+1] * g.x + swy[n+2] * g.y
	for i in n:
		var k := _kernel(g.distance_squared_to(sp[i]))
		sx += swx[i] * k; sy += swy[i] * k
	return _bilinear(skin_front, (sx - MX0) * MPP - 0.5, (MY1 - sy) * MPP - 0.5)

func _solve_skin() -> void:
	var targets := []
	for p in SKIN_PAIRS:
		sp.append(sheet(p[0], p[1])); targets.append(Vector2((p[2] - 520.0) / 400.0, 7.1 + (520.0 - p[3]) / 400.0))
	swx = _tps(sp, targets, 0); swy = _tps(sp, targets, 1)

func _tps(points: Array, values: Array, axis: int) -> PackedFloat64Array:
	var n := points.size(); var m := n + 3
	var rows := []
	for i in m:
		var row := PackedFloat64Array(); row.resize(m + 1); rows.append(row)
	for i in n:
		for j in n: rows[i][j] = _kernel(points[i].distance_squared_to(points[j])) + (2e-6 if i == j else 0.0)
		rows[i][n] = 1.0; rows[i][n+1] = points[i].x; rows[i][n+2] = points[i].y
		rows[n][i] = 1.0; rows[n+1][i] = points[i].x; rows[n+2][i] = points[i].y
		rows[i][m] = values[i].x if axis == 0 else values[i].y
	for c in m:
		var best := c
		for r in range(c + 1, m):
			if absf(rows[r][c]) > absf(rows[best][c]): best = r
		var swap = rows[c]; rows[c] = rows[best]; rows[best] = swap
		var d: float = rows[c][c]
		for k in range(c, m + 1): rows[c][k] /= d
		for r in m:
			if r == c: continue
			var f: float = rows[r][c]
			if f == 0.0: continue
			for k in range(c, m + 1): rows[r][k] -= f * rows[c][k]
	var solution := PackedFloat64Array()
	for i in m: solution.append(rows[i][m])
	return solution

# The MakeHuman head seen from straight ahead with its skin texture, eyes painted into the sockets.
func _skin_view(folder: String, skin_name: String) -> void:
	var skin := Image.load_from_file(folder + "/" + skin_name)
	skin.convert(Image.FORMAT_RGB8)
	var sw := float(skin.get_width()); var sh := float(skin.get_height())
	var vs := PackedVector3Array(); var vts := PackedVector2Array()
	skin_front = Image.create(MW, MH, false, Image.FORMAT_RGB8)
	var depth := PackedFloat32Array(); depth.resize(MW * MH); depth.fill(-1e9)
	var group := ""
	var file := FileAccess.open(folder + "/base.obj", FileAccess.READ)
	var quads := []
	while not file.eof_reached():
		var p := file.get_line().split(" ", false)
		if p.size() == 0: continue
		if p[0] == "v": vs.append(Vector3(float(p[1]), float(p[2]), float(p[3])))
		elif p[0] == "vt": vts.append(Vector2(float(p[1]) * sw, (1.0 - float(p[2])) * sh))
		elif p[0] == "g": group = p[1]
		elif p[0] == "f" and group == "body":
			var corners := []
			for k in range(1, p.size()):
				var q := p[k].split("/")
				corners.append(Vector2i(int(q[0]) - 1, int(q[1]) - 1))
			quads.append(corners)
	for corners in quads:
		if vs[corners[0].x].y < 5.6: continue
		for k in range(1, corners.size() - 1):
			var c := [corners[0], corners[k], corners[k + 1]]
			var a0 := vs[c[0].x]; var a1 := vs[c[1].x]; var a2 := vs[c[2].x]
			var p0 := Vector2((a0.x - MX0) * MPP, (MY1 - a0.y) * MPP); var p1 := Vector2((a1.x - MX0) * MPP, (MY1 - a1.y) * MPP); var p2 := Vector2((a2.x - MX0) * MPP, (MY1 - a2.y) * MPP)
			var area := (p1 - p0).cross(p2 - p0)
			if absf(area) < 1e-9: continue
			var lo := p0.min(p1).min(p2).floor(); var hi := p0.max(p1).max(p2).ceil()
			for y in range(maxi(int(lo.y), 0), mini(int(hi.y) + 1, MH)):
				for x in range(maxi(int(lo.x), 0), mini(int(hi.x) + 1, MW)):
					var q := Vector2(x + 0.5, y + 0.5)
					var b0 := (p1 - q).cross(p2 - q) / area; var b1 := (p2 - q).cross(p0 - q) / area; var b2 := 1.0 - b0 - b1
					if b0 < -0.001 or b1 < -0.001 or b2 < -0.001: continue
					var z := a0.z * b0 + a1.z * b1 + a2.z * b2
					if z <= depth[y * MW + x]: continue
					depth[y * MW + x] = z
					var s: Vector2 = vts[c[0].y] * b0 + vts[c[1].y] * b1 + vts[c[2].y] * b2
					skin_front.set_pixel(x, y, _bilinear(skin, s.x - 0.5, s.y - 0.5))
	# background takes the skin's base colour so nothing dark bleeds in at the outline
	var base := skin.get_pixel(4, 4)
	for y in MH:
		for x in MW:
			if depth[y * MW + x] < -1e8: skin_front.set_pixel(x, y, base)
	# eyes: the sockets are flat red in the skin texture
	for side: float in [-1.0, 1.0]:
		var centre := Vector2(side * 0.308, 7.284)
		var cx := int((centre.x - MX0) * MPP); var cy := int((MY1 - centre.y) * MPP)
		var hole := {}
		for y in range(cy - 40, cy + 40):
			for x in range(cx - 75, cx + 75):
				var c := skin_front.get_pixel(x, y)
				if c.r - c.g > 0.30 and c.r - c.b > 0.22: hole[Vector2i(x, y)] = true
		for at: Vector2i in hole:
			var d := Vector2(at.x + 0.5 - (centre.x - MX0) * MPP, at.y + 0.5 - (MY1 - centre.y) * MPP) / MPP   # decimetres, y down
			var r := d.length()
			var colour := Color(0.80, 0.76, 0.72) * (1.0 - 1.6 * absf(d.x))
			if r < 0.064:
				colour = Color(0.33, 0.26, 0.17).lerp(Color(0.12, 0.09, 0.07), smoothstep(0.040, 0.064, r))
				if r < 0.024: colour = Color(0.04, 0.035, 0.03)
				if Vector2(d.x + 0.018, d.y + 0.020).length() < 0.009: colour = Color(0.92, 0.92, 0.90)
			# shadow of the upper lid and lash line
			var above := 0
			for k in range(1, 7):
				if not hole.has(Vector2i(at.x, at.y - k)): above += 1
			colour = colour * (1.0 - 0.09 * above)
			colour.a = 1.0
			skin_front.set_pixel(at.x, at.y, colour)


# Clean skin in the hero's complexion, with his stubble and the shade of the cap.
func _skin_colour(g: Vector2) -> Color:
	var c := _sample_skin(g)
	c = Color(c.r * match_tone.r, c.g * match_tone.g, c.b * match_tone.b)
	var dx := g.x - 0.005
	# beard area: under the nose, around the mouth, the chin and up the jaw towards the sideburns
	var top := 1.624 + 0.045 * smoothstep(0.030, 0.062, absf(dx))
	var beard := 1.0 - smoothstep(top - 0.012, top, g.y)
	var lips := Vector2(dx / 0.027, (g.y - 1.5965) / 0.0125).length()
	beard *= smoothstep(0.85, 1.25, lips)
	# thinner on the cheeks beside the mouth than on the lip, chin and jaw
	var cheek := smoothstep(0.022, 0.034, absf(dx)) * (1.0 - smoothstep(0.046, 0.058, absf(dx))) * smoothstep(1.585, 1.60, g.y)
	beard *= 1.0 - 0.55 * cheek
	var grain := fposmod(sin(floor(g.x * 1700.0) * 127.1 + floor(g.y * 1700.0) * 311.7) * 43758.5453, 1.0)
	var amount := beard * (0.30 + 0.16 * grain)
	c = c.lerp(Color(0.21, 0.17, 0.15), amount)
	# eyebrows, a touch stronger than the clean skin has them
	var arch := 1.6840 + 0.0022 * sin(clampf((absf(dx) - 0.010) / 0.042, 0.0, 1.0) * PI)
	var brow := smoothstep(0.009, 0.015, absf(dx)) * (1.0 - smoothstep(0.042, 0.055, absf(dx))) * (1.0 - smoothstep(0.5, 1.3, absf(g.y - arch) / 0.0032))
	c = c.lerp(Color(0.17, 0.13, 0.10), 0.42 * brow * (0.75 + 0.25 * grain))
	# lips closer to the skin tone
	var skin_here := Color(0.80 * match_tone.r, 0.62 * match_tone.g, 0.52 * match_tone.b)
	c = c.lerp(skin_here, 0.42 * (1.0 - smoothstep(0.8, 1.2, lips)))
	var edge := 1.7155 - 2.2 * dx * dx - 0.03 * absf(dx)
	var shade := 1.0 - 0.22 * smoothstep(edge - 0.022, edge, g.y)
	return Color(c.r * shade, c.g * shade, c.b * shade)
