extends Control
## Combat HUD effects drawn over the run: wave banners, score pop-ups, a kill combo meter,
## hit markers at the aim point, damage direction wedges, a low-health pulse and a radar.
## The run feeds it events; everything here is presentation only.

const GOLD := Color("#f2b04e")
const CREAM := Color("#f6e8d1")
const BLOOD := Color("#e0402c")
const COMBO_WINDOW := 2.6
const RADAR_RANGE := 34.0
const RADAR_RADIUS := 58.0
const STREAKS := {5: "SERİ!", 10: "KATLİAM!", 20: "DURDURULAMAZ!", 35: "KIYAMET!", 50: "EFSANE!"}
const PerkIcons := preload("res://game/perk_icons.gd")
const Perks := preload("res://game/perks.gd")
const XP_WIDTH := 260.0
const XP_Y := 72.0

var run: Node3D
var relief: ShaderMaterial
var font: Font
var title_font: Font
var accent := GOLD

var banner: VBoxContainer
var banner_title: Label
var banner_sub: Label
var banner_tween: Tween

var score_label: Label
var score_caption: Label
var shown_score := 0.0
var target_score := 0
var score_punch := 0.0

var combo := 0
var combo_left := 0.0
var best_combo := 0
var combo_label: Label
var combo_punch := 0.0
var streak_label: Label

var popups: Array[Dictionary] = []
var popup_pool: Array[Label] = []

var marker := 0.0
var marker_kill := false
var marker_head := false
var marker_at := Vector2.ZERO

var wedges: Array[Dictionary] = []
var low_health := 0.0
var pulse := 0.0
var sweep := 0.0
var vignette: ColorRect
static var blips: Dictionary = {}

var xp_shown := 0.0
var xp_flash := 0.0
var level_label: Label
var prompt: Label
var prompt_clock := 0.0
var adrenaline := 0.0

const VIGNETTE := """
shader_type canvas_item;
uniform float strength = 0.0;
uniform float hurt = 0.0;
uniform float rush = 0.0;
uniform vec4 tint : source_color = vec4(0.85, 0.08, 0.05, 1.0);
void fragment() {
	vec2 p = UV - 0.5;
	p.x *= 1.6;
	float edge = smoothstep(0.32, 0.92, length(p));
	vec4 hurt_color = vec4(tint.rgb, clamp(edge * strength + hurt * (0.25 + edge * 0.75), 0.0, 0.85));
	// Adrenaline: a warm gold rim that breathes while it lasts.
	float gold = rush * smoothstep(0.45, 1.0, length(p)) * 0.55;
	COLOR = vec4(mix(hurt_color.rgb, vec3(1.0, 0.72, 0.25), gold / max(gold + hurt_color.a, 0.001)), max(hurt_color.a, gold));
}
"""


func setup(owner_run: Node3D, map_accent: Color) -> void:
	if blips.is_empty():
		# Draw the 3 soft markers once instead of rebuilding two circle
		# polygons per radar contact on every render.
		for radius: float in [2.6, 2.8, 5.0]:
			var image := Image.create(32, 32, false, Image.FORMAT_RGBA8)
			for y in 32:
				for x in 32:
					var d := (Vector2(x, y) - Vector2(15.5, 15.5)).length() * (radius + 2.5) / 16.0
					var inner := 1.0 - smoothstep(radius - 0.36, radius + 0.36, d)
					var rim := 1.0 - smoothstep(radius + 1.92, radius + 2.5, d)
					image.set_pixel(x, y, Color(1.0, 1.0, 1.0, maxf(inner, rim * 0.18)))
			blips[radius] = ImageTexture.create_from_image(image)
	run = owner_run
	accent = map_accent
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if owner_run.get("glacier")==true:
		relief=owner_run.Glacier.terrain_radar(self,RADAR_RADIUS,RADAR_RANGE)
	var system := SystemFont.new()
	system.font_names = PackedStringArray(["Bahnschrift", "Segoe UI", "Arial", "Sans-Serif"])
	system.font_weight = 600
	font = system
	var heavy := SystemFont.new()
	heavy.font_names = PackedStringArray(["Bahnschrift", "Impact", "Segoe UI", "Arial", "Sans-Serif"])
	heavy.font_weight = 800
	var spaced := FontVariation.new()
	spaced.base_font = heavy
	spaced.spacing_glyph = 3
	title_font = spaced

	vignette = ColorRect.new()
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = VIGNETTE
	var material := ShaderMaterial.new()
	material.shader = shader
	vignette.material = material
	add_child(vignette)
	vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	banner = VBoxContainer.new()
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(banner)
	banner.anchor_left = 0.0
	banner.anchor_right = 1.0
	banner.anchor_top = 0.31
	banner.anchor_bottom = 0.31
	banner.offset_top = -50
	banner.offset_bottom = 70
	banner_title = _label(banner, 54, CREAM, title_font)
	banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_sub = _label(banner, 20, accent, font)
	banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.modulate.a = 0.0

	score_caption = _label(self, 13, Color(accent, 0.85), font)
	score_caption.text = "PUAN"
	score_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_caption.anchor_left = 0.5
	score_caption.anchor_right = 0.5
	score_caption.offset_left = -120
	score_caption.offset_right = 120
	score_caption.offset_top = 14
	score_label = _label(self, 34, GOLD, title_font)
	score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_label.anchor_left = 0.5
	score_label.anchor_right = 0.5
	score_label.offset_left = -160
	score_label.offset_right = 160
	score_label.offset_top = 28
	score_label.pivot_offset = Vector2(160, 22)

	combo_label = _label(self, 30, CREAM, title_font)
	combo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	combo_label.anchor_left = 0.5
	combo_label.anchor_right = 0.5
	combo_label.offset_left = -160
	combo_label.offset_right = 160
	combo_label.offset_top = 104
	combo_label.pivot_offset = Vector2(160, 20)
	combo_label.modulate.a = 0.0
	streak_label = _label(self, 18, accent, font)
	streak_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	streak_label.anchor_left = 0.5
	streak_label.anchor_right = 0.5
	streak_label.offset_left = -200
	streak_label.offset_right = 200
	streak_label.offset_top = 152
	streak_label.modulate.a = 0.0

	level_label = _label(self, 22, GOLD, title_font)
	level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	level_label.anchor_left = 0.5
	level_label.anchor_right = 0.5
	level_label.offset_left = -200
	level_label.offset_right = 200
	level_label.offset_top = 80
	level_label.pivot_offset = Vector2(200, 14)
	level_label.modulate.a = 0.0
	prompt = _label(self, 14, CREAM, font)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.anchor_left = 0.5
	prompt.anchor_right = 0.5
	prompt.offset_left = -200
	prompt.offset_right = 200
	prompt.offset_top = 80
	prompt.hide()


func _label(parent: Control, size: int, color: Color, face: Font) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", face)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.04, 0.95))
	label.add_theme_constant_override("outline_size", maxi(4, size / 6))
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.45))
	label.add_theme_constant_override("shadow_offset_y", 3)
	parent.add_child(label)
	return label


# ---------------------------------------------------------------- events

func wave_banner(title: String, subtitle: String, color := CREAM) -> void:
	banner_title.text = title
	banner_title.add_theme_color_override("font_color", color)
	banner_sub.text = subtitle
	if banner_tween != null and banner_tween.is_valid():
		banner_tween.kill()
	banner.pivot_offset = Vector2(size.x * 0.5, 60)
	banner.scale = Vector2(1.35, 1.35)
	banner.modulate.a = 0.0
	banner_tween = create_tween()
	banner_tween.set_parallel(true)
	banner_tween.tween_property(banner, "modulate:a", 1.0, 0.22)
	banner_tween.tween_property(banner, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	banner_tween.chain().tween_interval(1.6)
	banner_tween.chain().tween_property(banner, "modulate:a", 0.0, 0.5)


func popup(at: Vector3, text: String, color: Color, big := false) -> void:
	var label: Label = popup_pool.pop_back() if not popup_pool.is_empty() else _label(self, 22, color, title_font)
	label.text = text
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", 30 if big else 21)
	label.show()
	# Kills landing together stack their numbers instead of printing over each other.
	var lane := 0
	for entry: Dictionary in popups:
		if float(entry.age) < 0.45 and (entry.at as Vector3).distance_to(at) < 3.0:
			lane = maxi(lane, int(entry.lane) + 1)
	popups.append({"label": label, "at": at, "age": 0.0, "drift": randf_range(-18.0, 18.0), "big": big, "lane": mini(lane, 5)})


func hit(kill: bool, head: bool) -> void:
	marker_kill = kill or (marker_kill and marker > 0.5)
	marker = 1.0
	marker_head = head
	if kill:
		combo_kill(head)


func combo_kill(_head := false) -> void:
	combo = combo + 1 if combo_left > 0.0 else 1
	combo_left = COMBO_WINDOW
	best_combo = maxi(best_combo, combo)
	combo_punch = 1.0
	if combo >= 2:
		combo_label.text = "×%d KOMBO" % combo
		combo_label.modulate.a = 1.0
	if STREAKS.has(combo):
		streak_label.text = STREAKS[combo]
		streak_label.modulate.a = 1.0
		streak_label.scale = Vector2(1.4, 1.4)
		streak_label.pivot_offset = Vector2(200, 12)
		var pop := create_tween()
		pop.tween_property(streak_label, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		pop.tween_interval(1.0)
		pop.tween_property(streak_label, "modulate:a", 0.0, 0.6)


func hurt_from(source: Vector3) -> void:
	if run == null or not source.is_finite():
		return
	var camera: Camera3D = run.camera
	var player: Node3D = run.player
	var offset := source - player.global_position
	var right := camera.global_basis.x
	var down := Vector3(camera.global_basis.z.x, 0, camera.global_basis.z.z).normalized()
	var angle := atan2(offset.dot(down), offset.dot(right))
	wedges.append({"angle": angle, "age": 0.0})


## The run gained a level: flash the bar and call it out under the score.
func level_up(level: int) -> void:
	xp_flash = 1.0
	xp_shown = 0.0
	level_label.text = "SEVİYE %d" % level
	level_label.scale = Vector2(1.5, 1.5)
	level_label.modulate.a = 1.0
	var pop := create_tween()
	pop.tween_property(level_label, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pop.tween_interval(1.1)
	pop.tween_property(level_label, "modulate:a", 0.0, 0.4)


func set_score(value: int) -> void:
	if value > target_score:
		score_punch = 1.0
	target_score = value


# ---------------------------------------------------------------- per frame

func _process(delta: float) -> void:
	if run == null:
		return
	shown_score = move_toward(shown_score, target_score, maxf(30.0, (target_score - shown_score) * 9.0) * delta)
	score_label.text = _grouped(roundi(shown_score))
	score_punch = move_toward(score_punch, 0.0, delta * 4.0)
	score_label.scale = Vector2.ONE * (1.0 + score_punch * 0.16)
	if combo_left > 0.0:
		combo_left -= delta
		if combo_left <= 0.0:
			combo = 0
			var fade := create_tween()
			fade.tween_property(combo_label, "modulate:a", 0.0, 0.35)
	combo_punch = move_toward(combo_punch, 0.0, delta * 5.0)
	combo_label.scale = Vector2.ONE * (1.0 + combo_punch * 0.3)
	combo_label.add_theme_color_override("font_color", CREAM.lerp(BLOOD, clampf(combo / 20.0, 0.0, 1.0)))

	var camera: Camera3D = run.camera
	for i in range(popups.size() - 1, -1, -1):
		var entry: Dictionary = popups[i]
		entry.age += delta
		var label: Label = entry.label
		var life := 1.1 if entry.big else 0.85
		if entry.age >= life:
			label.hide()
			popup_pool.append(label)
			popups.remove_at(i)
			continue
		var t: float = entry.age / life
		var pixel := camera.unproject_position(entry.at)
		label.position = pixel + Vector2(float(entry.drift) * t - label.size.x * 0.5, -40.0 * t - 30.0 - 18.0 * sin(minf(t * 6.0, PI)) - 26.0 * float(entry.lane))
		label.modulate.a = 1.0 - smoothstep(0.6, 1.0, t)
		label.scale = Vector2.ONE * (1.0 + 0.35 * maxf(0.0, 1.0 - t * 6.0))

	marker = move_toward(marker, 0.0, delta * 4.5)
	if marker <= 0.0:
		marker_kill = false
	marker_at = get_viewport().get_mouse_position() if not run.using_pad else camera.unproject_position(run.weapon_target)
	for i in range(wedges.size() - 1, -1, -1):
		wedges[i].age += delta
		if wedges[i].age > 0.9:
			wedges.remove_at(i)
	var hp: float = run.player.hp
	low_health = move_toward(low_health, clampf((38.0 - hp) / 38.0, 0.0, 1.0), delta * 2.0)
	pulse += delta * (2.4 + low_health * 3.0)
	var beat := 0.5 + 0.5 * sin(pulse * TAU * 0.5)
	vignette.visible = low_health > 0.0 or run.immunity > 0.0 or adrenaline > 0.0
	if vignette.visible:
		var material := vignette.material as ShaderMaterial
		material.set_shader_parameter("strength", low_health * (0.35 + 0.45 * beat))
		material.set_shader_parameter("hurt", float(run.immunity) * 0.45)
		material.set_shader_parameter("rush", adrenaline * (0.75 + 0.25 * sin(pulse * 5.0)))
	sweep = fmod(sweep + delta * 1.7, TAU)
	var perks: Perks = run.get("perks")
	if perks != null and run.mode == "survival":
		xp_shown = move_toward(xp_shown, perks.progress(), delta * 1.6)
		xp_flash = move_toward(xp_flash, 0.0, delta * 1.8)
		prompt_clock += delta
		var waiting := perks.pending > 0 and level_label.modulate.a < 0.05
		prompt.visible = waiting
		if waiting:
			var key := "SELECT" if run.using_pad else "Q"
			prompt.text = "%s  ·  KART SEÇ%s" % [key, ("  ×%d" % perks.pending) if perks.pending > 1 else ""]
			prompt.modulate.a = 0.65 + 0.35 * sin(prompt_clock * 5.0)
	queue_redraw()


func _grouped(value: int) -> String:
	var text := str(absi(value))
	var out := ""
	while text.length() > 3:
		out = " " + text.substr(text.length() - 3) + out
		text = text.substr(0, text.length() - 3)
	return text + out


func _draw() -> void:
	if run == null:
		return
	_draw_experience()
	_draw_combo_bar()
	_draw_marker()
	_draw_wedges()
	_draw_radar()


func _draw_experience() -> void:
	var perks: Perks = run.get("perks")
	if perks == null or run.mode != "survival":
		return
	var left := size.x * 0.5 - XP_WIDTH * 0.5
	var bar := Rect2(left, XP_Y, XP_WIDTH, 5)
	draw_rect(bar.grow(1), Color(0, 0, 0, 0.55))
	var fill := Rect2(bar.position, Vector2(XP_WIDTH * xp_shown, bar.size.y))
	draw_rect(fill, GOLD.lerp(CREAM, xp_flash))
	if xp_flash > 0.0:
		draw_rect(bar.grow(2.0 + 6.0 * (1.0 - xp_flash)), Color(GOLD, 0.6 * xp_flash), false, 2.0)
	var tag := "SV %d" % perks.level
	draw_string_outline(font, Vector2(left - 46, XP_Y + 7), tag, HORIZONTAL_ALIGNMENT_RIGHT, 40, 13, 4, Color(0.03, 0.04, 0.04, 0.9))
	draw_string(font, Vector2(left - 46, XP_Y + 7), tag, HORIZONTAL_ALIGNMENT_RIGHT, 40, 13, Color(GOLD, 0.95))
	if perks.pending > 0:
		# A glowing tip tells the player a choice is waiting.
		var glow := 0.5 + 0.5 * sin(prompt_clock * 5.0)
		draw_circle(Vector2(left + XP_WIDTH + 10, XP_Y + 2.5), 4.0 + glow * 1.5, Color(GOLD, 0.6 + 0.4 * glow))
	_draw_perk_tray(perks)


# Chosen perks as small emblems under the wave counter, with their rank.
func _draw_perk_tray(perks: Perks) -> void:
	var x := 24.0
	var y := 78.0
	for perk: Dictionary in Perks.PERKS:
		var rank := perks.rank(perk.id)
		if rank == 0:
			continue
		var tint := Perks.color(perk.id)
		var box := Rect2(x, y, 26, 26)
		draw_rect(box, Color(0.05, 0.07, 0.07, 0.6))
		draw_rect(box, Color(tint, 0.45), false, 1.0)
		PerkIcons.draw(self, perk.id, box.get_center(), 9.0, tint)
		if int(perk.max) > 1:
			draw_string(font, Vector2(x + 18, y + 25), str(rank), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, CREAM)
		x += 30.0


func _draw_combo_bar() -> void:
	if combo < 2 or combo_left <= 0.0:
		return
	var width := 150.0
	var center := Vector2(size.x * 0.5, 146.0)
	draw_rect(Rect2(center.x - width * 0.5, center.y, width, 4), Color(0, 0, 0, 0.5))
	draw_rect(Rect2(center.x - width * 0.5, center.y, width * combo_left / COMBO_WINDOW, 4), CREAM.lerp(BLOOD, clampf(combo / 20.0, 0.0, 1.0)))


func _draw_marker() -> void:
	if marker <= 0.0:
		return
	var color := BLOOD if marker_kill else (GOLD if marker_head else CREAM)
	color.a = marker
	var gap := 7.0 + (1.0 - marker) * 6.0
	var length := 9.0 if marker_kill else 6.0
	var width := 3.0 if marker_kill else 2.0
	for corner: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		var direction := corner.normalized()
		draw_line(marker_at + direction * gap, marker_at + direction * (gap + length), color, width, true)


func _draw_wedges() -> void:
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.42
	for wedge: Dictionary in wedges:
		var fade := 1.0 - float(wedge.age) / 0.9
		var angle: float = wedge.angle
		var points := PackedVector2Array()
		for i in 9:
			var a := angle - 0.32 + 0.64 * i / 8.0
			points.append(center + Vector2(cos(a), sin(a)) * radius)
		for i in range(8, -1, -1):
			var a := angle - 0.22 + 0.44 * i / 8.0
			points.append(center + Vector2(cos(a), sin(a)) * (radius - 20.0))
		draw_colored_polygon(points, Color(BLOOD, 0.75 * fade))


func _draw_radar() -> void:
	# Tucked into the corner right above the ammo line.
	var center := Vector2(size.x - 24.0 - RADAR_RADIUS - 4.0, size.y - 56.0 - RADAR_RADIUS - 8.0)
	draw_circle(center, RADAR_RADIUS + 3.0, Color(0.02, 0.03, 0.03, 0.4))
	draw_arc(center, RADAR_RADIUS + 3.0, 0, TAU, 48, Color(accent, 0.55), 1.5, true)
	draw_arc(center, RADAR_RADIUS * 0.5, 0, TAU, 32, Color(accent, 0.16), 1.0, true)
	draw_line(center + Vector2(-RADAR_RADIUS, 0), center + Vector2(RADAR_RADIUS, 0), Color(accent, 0.1), 1.0)
	draw_line(center + Vector2(0, -RADAR_RADIUS), center + Vector2(0, RADAR_RADIUS), Color(accent, 0.1), 1.0)
	# A rotating sweep with a fading trail.
	for i in 14:
		var a := sweep - i * 0.045
		draw_line(center, center + Vector2(cos(a), sin(a)) * RADAR_RADIUS, Color(accent, 0.22 * (1.0 - i / 14.0)), 2.0, true)
	var camera: Camera3D = run.camera
	var right := camera.global_basis.x
	var down := Vector3(camera.global_basis.z.x, 0, camera.global_basis.z.z).normalized()
	var origin: Vector3 = run.player.global_position
	if relief!=null:
		relief.set_shader_parameter("origin",Vector2(origin.x,origin.z))
	var unit := RADAR_RADIUS / RADAR_RANGE
	var props: Array = run.props.props
	for body: Node3D in props:
		if not is_instance_valid(body) or int(body.get_meta(&"prop_kind", 1)) != 0:
			continue
		var dot := _radar_point(body.global_position - origin, right, down, unit)
		if dot.length() < RADAR_RADIUS:
			draw_rect(Rect2(center + dot - Vector2(2, 2), Vector2(4, 4)), Color(1.0, 0.82, 0.2, 0.8))
	for creature: Node3D in run.creatures.living:
		var dot := _radar_point(creature.global_position - origin, right, down, unit)
		_blip(center, dot, 2.6, Color(1.0, 0.55, 0.15))
	for enemy: Node3D in run.enemies:
		var dot := _radar_point(enemy.global_position - origin, right, down, unit)
		var giant: bool = enemy.get("giant") == true
		_blip(center, dot, 5.0 if giant else 2.8, Color(1.0, 0.25, 0.18) if not giant else Color(1.0, 0.1, 0.4))
	draw_colored_polygon(PackedVector2Array([center + Vector2(0, -6), center + Vector2(4.5, 5), center + Vector2(-4.5, 5)]), CREAM)


func _radar_point(offset: Vector3, right: Vector3, down: Vector3, unit: float) -> Vector2:
	return Vector2(offset.dot(right), offset.dot(down)) * unit


func _blip(center: Vector2, dot: Vector2, radius: float, color: Color) -> void:
	if dot.length() > RADAR_RADIUS:
		# Threats beyond range sit on the rim as small ticks.
		var edge := center + dot.normalized() * (RADAR_RADIUS + 1.0)
		draw_circle(edge, 1.8, Color(color, 0.7))
		return
	var extent := Vector2.ONE * (radius + 2.5)
	draw_texture_rect(blips[radius], Rect2(center + dot - extent, 2.0 * extent), false, color)
