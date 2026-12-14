extends RefCounted
## A 96 m repeating ravine below the parapet, generated once on the loading screen.
## Both banks share a draw call, with the detailed grid concentrated in view.

const WIDTH := 96.0
const COLUMNS := 320
const STRIDE := COLUMNS + 1
static var _mesh: ArrayMesh

const GLACIER := """
shader_type spatial;
uniform sampler2D drift_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D vein_map : filter_linear_mipmap, repeat_enable;
varying vec3 pos;
varying vec3 slope;

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	slope = MODEL_NORMAL_MATRIX * NORMAL;
}

// Project across the three local faces so sharp drops retain their detail.
float relief(vec3 p, vec3 w) {
	return dot(w, vec3(texture(drift_map, p.zy).r,
		texture(drift_map, p.xz).r, texture(drift_map, p.xy).r));
}

void fragment() {
	vec3 up = normalize(slope);
	vec3 w = up*up;
	w *= w;
	w /= dot(w, vec3(1.0));
	// Compact layers of sediment and blue ice follow a tilted bedding plane.
	vec3 p = pos;
	p.y += dot(p.xz, vec2(0.24, -0.13));
	float bank = relief(p*0.034, w);
	p.y += (bank-0.5)*1.45;
	float ledges = relief(p*vec3(0.080, 0.39, 0.093), w);
	float crust = relief(p*0.37, w);
	vec2 fractures = vec2(0.17*p.x + 0.076*p.z, 0.16*p.z + 0.13*p.y);
	float plate = texture(vein_map, fractures + (bank-0.5)*0.13).r;
	float grain = texture(drift_map, p.xz*1.35 + p.y*0.65).r;
	// Wind scours the lip of each ridge and leaves soft elongated ripples below.
	vec2 scud = vec2(p.z - p.x*0.14, p.x + p.z*0.14);
	scud.y += 0.75*bank + 0.042*crust + 0.18*pos.y;
	float furrow = texture(drift_map, scud*vec2(0.035, 0.153)).r;
	float rim = mix(ledges, furrow, w.y);
	float ice = 1.0 - smoothstep(-12.0, -5.0, pos.z);
	float powder = smoothstep(0.38, 0.81, up.y + 0.41*(bank-0.5) +
		0.21*(rim-0.5) + 0.24*(crust-0.5) + 0.15*(plate-0.5)
		- 0.24*smoothstep(15.0,22.0,pos.z));
	float stone = smoothstep(0.26,0.61, bank*0.72 + 0.22*plate + 0.17*crust - 0.13*up.y);
	vec3 rock = mix(vec3(0.165,0.185,0.202), vec3(0.37,0.42,0.49), stone);
	rock = mix(rock, vec3(0.49,0.60,0.72), ice * (0.61+0.37*stone));
	rock *= (0.61 + 0.47*ledges + 0.36*crust + 0.21*(plate-0.5));
	vec3 snow = mix(vec3(0.695,0.744,0.802), vec3(0.895,0.921,0.955),
		smoothstep(0.15, 0.77, 0.42*furrow + 0.36*bank + 0.22*crust));
	snow *= 0.84 + 0.23*rim + 0.08*grain;
	float occlusion = COLOR.r * mix(0.53,1.0,smoothstep(3.55,5.95,abs(pos.z)));
	// The giant rests on the middle tile only, unlike the repeating banks.
	vec2 sentry = (pos.xz - vec2(24.0,6.0))/1.55;
	float under = dot(sentry*vec2(0.31,0.43), sentry*vec2(0.31,0.43));
	vec2 arm = vec2(abs(sentry.x + 0.14 + 0.15*sentry.y) - 3.56,
		sentry.y - 1.02 - 0.12*sentry.x);
	float braced = dot(arm*vec2(1.42,0.60),arm*vec2(1.42,0.60));
	occlusion *= (1.0 - 0.79*exp(-under)) * (1.0 - 0.59*exp(-braced));
	float shade = smoothstep(12.7,17.0,pos.z+1.0*bank+rim);
	occlusion *= 1.0 - .25*shade;
	occlusion *= 1.0 - .15*smoothstep(29.0,36.0,abs(pos.x))*smoothstep(7.,13.,pos.z);
	occlusion *= 1.0 - .17*smoothstep(2.,13.,pos.x)*ice;
	ALBEDO = mix(rock, snow, powder)*occlusion*mix(vec3(0.91),vec3(0.48,0.532,0.63),ice);
	ROUGHNESS = mix(0.67 - 0.22*stone, 0.86, powder);
	SPECULAR = mix(0.42, 0.22, powder);
	// Screen-space surface gradient, independent of model tangents.
	float h = mix(0.042*ledges + 0.018*crust + 0.028*plate,
		0.077*furrow + 0.022*crust + 0.004*grain, powder);
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 r1 = cross(dy,NORMAL);
	vec3 r2 = cross(NORMAL,dx);
	float det = dot(dx,r1);
	vec3 grad = dFdx(h)*r1 + dFdy(h)*r2;
	NORMAL = normalize(abs(det)*NORMAL - sign(det)*grad);
	// Blue scattered light in the ice. Distant rock recedes into the gorge.
	float mist = smoothstep(9.0, 52.0, -pos.z);
	EMISSION = vec3(0.030,0.059,0.096)*(0.16+stone*0.42)*occlusion
		+ vec3(0.086,0.129,0.188)*mist + vec3(0.039,0.053,0.071)*ice;
}

void light() {
	float sunlight = max(0.0,dot(NORMAL,LIGHT));
	float bounce = smoothstep(-17.0,-7.0,pos.z) * (1.0 - 0.61*smoothstep(12.0, 19.0, pos.z));
	float shadow = max(smoothstep(11.7, 16.5, pos.z+dot(slope.xz,vec2(0.33,0.48))),smoothstep(26.4,34.,pos.x));
	sunlight *= 1.0 - shadow*.92;
	DIFFUSE_LIGHT += (0.128 + 0.335*bounce)*sunlight*ATTENUATION*LIGHT_COLOR/PI;
}
"""


static func build(parent: Node3D) -> void:
	if _mesh == null:
		_mesh = _make_mesh()
	var cliff := MeshInstance3D.new()
	cliff.name = "GlacierRavine"
	cliff.mesh = _mesh
	parent.add_child(cliff)


static func _noise(seed_value: int, frequency: float, octaves: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_value
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX
	n.frequency = frequency
	n.fractal_octaves = octaves
	n.fractal_gain = 0.52
	return n


static func _texture(n: FastNoiseLite, size: int) -> ImageTexture:
	var image := n.get_seamless_image(size, size)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


static func _make_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = GLACIER
	var material := ShaderMaterial.new()
	material.shader = shader
	var veins := _noise(579, 0.059, 3)
	veins.noise_type = FastNoiseLite.TYPE_CELLULAR
	veins.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	material.set_shader_parameter("vein_map", _texture(veins, 256))
	material.set_shader_parameter("drift_map", _texture(_noise(193, 0.032, 6), 512))
	return material


static func _make_mesh() -> ArrayMesh:
	var broad := _noise(430, 0.031, 2)
	var ridge := _noise(739, 0.077, 3)
	var chips := _noise(959, 0.39, 3)
	var xyz := PackedVector3Array()
	var normals := PackedVector3Array()
	var tint := PackedColorArray()
	var faces := PackedInt32Array()
	for back in [true, false]:
		var start := xyz.size()
		var rows := PackedFloat32Array()
		for i in 97:
			rows.append(3.5 + 0.30*i)
		for i in range(1, 33):
			rows.append(32.3 + 0.87*i)
		if back:
			for i in range(1, 20):
				rows.append(60.14 + 1.85*i)
			rows.reverse()
		for col in STRIDE:
			var x := WIDTH*(float(col)/COLUMNS - 0.5)
			# A single turn around a noise cylinder matches both height and slope.
			var theta := TAU*float(col % COLUMNS)/COLUMNS
			var a := cos(theta)*WIDTH/TAU
			var b := sin(theta)*WIDTH/TAU
			for row in rows.size():
				var d := rows[row]
				var z := -d if back else d
				var basin := broad.get_noise_3d(a, b, z*0.80)
				var fold := ridge.get_noise_3d(a, b, z*0.37 + basin*1.2)
				var grit := chips.get_noise_3d(a, b, z*0.86)
				var toe := 1.0-smoothstep(3.5, 8.5, d)
				var y := -10.25 + basin*1.10 + fold*0.55 + grit*0.069
				y += toe*(1.93 + 1.73*fold + 0.82*basin)
				var depth := d + basin*5.1 + 1.3*fold + 0.19*grit
				var spine := pow(1.0 - absf(fold), 2.0)
				if back:
					# Glacial steps, fluted walls and sharp, wind-eroded ribs.
					y += smoothstep(10.0, 20.5, depth)*3.6 + smoothstep(20.0, 27.0, depth)*4.5
					y += smoothstep(11.0, 24.0, d)*(basin*3.7 + spine*1.18 + fold*0.75 + 0.23*grit)
					y += clampf(depth - 23.0, 0.0, 35.0)*0.64 + smoothstep(25.5, 36.0, depth)*4.0
					# The front of the icefall fractures into tilted shelves.
					var moraine := smoothstep(9.0, 16.0, d)*(1.0-smoothstep(26.0, 33.0, d))
					var break_line := sin(theta*3.0 + 0.12*d + 1.2) + 0.56*fold + grit*0.13 + basin*1.05
					var bevel := smoothstep(-0.64, -0.29, break_line) - smoothstep(-0.26, 0.84, break_line)
					y += moraine*(3.23*bevel + 1.54*maxf(-break_line,0.0))
					# Tilted broken ledges catch light on the lip of the ravine.
					var bluff := 1.0-smoothstep(3.2,11.0, absf(x - 0.8 - (d - 20.0)*0.32))
					var course := d - (x-6.0)*0.33 + grit*0.46 + fold*1.45 + 1.6*basin
					var slabs := smoothstep(14.3, 15.4, course)*2.14 + smoothstep(17.4,18.4,course)*1.42
					slabs += smoothstep(20.4,21.2,course)*2.18
					y += (bluff+0.23)*(grit*.72+fold*.88+spine*1.51)
					y += bluff*slabs*(1.0-smoothstep(23.0,33.0,d))
				else:
					# Leave a partially buried shelf under the fallen giant.
					var rest := (1.0-smoothstep(7.5, 10.5, absf(x-21.5)))*(1.0-smoothstep(13.0, 16.0, d))
					var ridge_edge := d + 1.5*basin + 0.68*fold + 0.24*grit
					y += 0.77*fold + 0.199*grit + 0.64*spine
					y += (1.0-smoothstep(5.0, 8.6,d))*(1.24 + 0.40*grit + 0.93*fold)
					y += 1.19*(1.0-smoothstep(1.5,5.6,absf(ridge_edge-9.9)))
					y -= smoothstep(11.0, 16.0, ridge_edge)*2.44
					y += smoothstep(22.0, 29.0, ridge_edge)*(4.1+basin*3.1+spine*1.76+fold*1.54+grit*.83)
					y += smoothstep(23.0, 38.0, ridge_edge)*(4.5+1.19*spine)
					y = lerpf(y, -8.87 + 0.93*basin + 0.55*fold + 0.30*grit, rest)
				xyz.append(Vector3(x,y,z))
		_append_bank(start, rows.size(), xyz, normals, tint, faces)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = xyz
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = tint
	arrays[Mesh.ARRAY_INDEX] = faces
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _make_material())
	return mesh


static func _append_bank(start: int, rows: int, points: PackedVector3Array,
		normals: PackedVector3Array, tint: PackedColorArray, faces: PackedInt32Array) -> void:
	for col in STRIDE:
		var left := start + posmod(col-1, COLUMNS)*rows
		var right := start + ((col+1) % COLUMNS)*rows
		for row in rows:
			var i := start + col*rows + row
			var top := points[i + int(row < rows-1)]
			var base := points[i - int(row > 0)]
			var dx := Vector3(2.0*WIDTH/COLUMNS, points[right+row].y-points[left+row].y, 0.0)
			var n := (top-base).cross(dx).normalized()
			normals.append(n)
			# Static concavity term gives contact shadows even without screen-space AO.
			var dip := (points[right+row].y+points[left+row].y+top.y+base.y)*0.25 - points[i].y
			var shade := clampf(1.0 - dip*0.75, 0.56, 1.0)
			tint.append(Color(shade,shade,shade))
			if row == rows-1 or col == COLUMNS:
				continue
			var j := i + rows
			faces.append(i)
			faces.append(j)
			faces.append(i+1)
			faces.append(i+1)
			faces.append(j)
			faces.append(j+1)
