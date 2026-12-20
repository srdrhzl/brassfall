extends Control

const Mix32 := preload("res://game/mix32.gd")
## The level-up screen: three perk cards over the paused run.
## Opens on the player's request (Q / Select), pauses the tree, and stays until a card is
## chosen or the player backs out to pick later. Mouse, keys 1-3, arrows and a pad all work.

signal chosen(id: String)
signal closed

const Perks := preload("res://game/perks.gd")
const Combos := preload("res://game/combos19.gd")
const PerkIcons := preload("res://game/perk_icons.gd")
const Synth := preload("res://game/synth.gd")
const CARD_SIZE := Vector2(250, 352)
const GAP := 30.0
## Cards show at this share of their layout size, smaller still when five must fit.
const CARD_SCALE := 0.78
## Card scale: below one when five cards (perk expert) must share the screen.
var fit := 1.0
const CREAM := Color("#f6e8d1")
const GOLD := Color("#f2b04e")
const MUTED := Color("#a9b6b2")

var perks: Perks
var rng: RandomNumberGenerator
var title_font: Font
var body_font: Font
var shade: ColorRect
var header: Label
var subheader: Label
var footer: Label
var row: Control
var cards: Array[Card] = []
var offer: Array[String] = []
var opened_clock := 0.0
var busy := false
var voice: AudioStreamPlayer
var tick_voice: AudioStreamPlayer
var pad := false

const SHADE := """
shader_type canvas_item;
uniform float amount = 0.0;
uniform vec4 glow : source_color = vec4(0.95, 0.68, 0.3, 1.0);
void fragment() {
	vec2 p = UV - vec2(0.5, 0.56);
	p.x *= 1.7;
	float d = length(p);
	vec3 base = mix(vec3(0.01, 0.015, 0.016), glow.rgb * 0.16, smoothstep(0.75, 0.0, d) * 0.6);
	COLOR = vec4(base, amount * mix(0.72, 0.92, smoothstep(0.2, 0.9, d)));
}
"""


## One card: a button whose face is drawn here (gradient band, emblem, rank pips).
class Card extends Button:
	var id := ""
	var tint := Color.WHITE
	var next_rank := 1
	var max_rank := 1
	var index := 0
	var spin := 0.0
	var heat := 0.0
	var title_label: Label
	var text_label: Label
	var group_label: Label
	var rank_label: Label

	func _process(delta: float) -> void:
		heat = move_toward(heat, 1.0 if has_focus() else 0.0, delta * 6.0)
		spin += delta * (0.25 + heat * 0.9)
		queue_redraw()

	func _draw() -> void:
		var area := Rect2(Vector2.ZERO, size)
		# Group colour washing down from the top edge.
		var band := PackedVector2Array([Vector2(0, 0), Vector2(size.x, 0), Vector2(size.x, size.y * 0.5), Vector2(0, size.y * 0.5)])
		var top := Color(tint, 0.22 + heat * 0.12)
		draw_polygon(band, PackedColorArray([top, top, Color(tint, 0.0), Color(tint, 0.0)]))
		var center := Vector2(size.x * 0.5, 112)
		# Slow light rays behind the emblem.
		for i in 12:
			var angle := spin + i * TAU / 12.0
			var reach := 86.0 + heat * 14.0
			var spread := 0.09
			draw_colored_polygon(PackedVector2Array([center, center + Vector2(cos(angle - spread), sin(angle - spread)) * reach,
				center + Vector2(cos(angle + spread), sin(angle + spread)) * reach]), Color(tint, 0.05 + heat * 0.05))
		draw_circle(center, 60.0, Color(0.03, 0.04, 0.04, 0.92))
		draw_arc(center, 60.0, 0, TAU, 64, Color(tint, 0.55 + heat * 0.45), 2.0, true)
		draw_arc(center, 68.0, spin * 0.6, spin * 0.6 + PI * 0.6, 24, Color(tint, 0.35 * heat), 2.0, true)
		draw_arc(center, 68.0, spin * 0.6 + PI, spin * 0.6 + PI * 1.6, 24, Color(tint, 0.35 * heat), 2.0, true)
		PerkIcons.draw(self, id, center, 38.0, tint.lerp(Color.WHITE, 0.15 + heat * 0.2))
		# Rank pips along the bottom; the one this card adds glows.
		if max_rank <= 5:
			var pip := 9.0
			var total := max_rank * pip * 2.0 - pip
			for i in max_rank:
				var at := Vector2(size.x * 0.5 - total * 0.5 + i * pip * 2.0 + pip * 0.5, size.y - 26.0)
				if i < next_rank - 1:
					draw_circle(at, pip * 0.5, tint)
				elif i == next_rank - 1:
					draw_circle(at, pip * 0.5 + 2.0 + heat * 1.5, Color(tint, 0.35))
					draw_circle(at, pip * 0.5, CREAM)
				else:
					draw_arc(at, pip * 0.5, 0, TAU, 16, Color(tint, 0.5), 1.5, true)
		# Key hint in the corner.
		var key := Rect2(Vector2(12, size.y - 38), Vector2(24, 24))
		draw_rect(key, Color(1, 1, 1, 0.06 + heat * 0.08))
		draw_rect(key, Color(tint, 0.5), false, 1.0)
		draw_string(get_theme_font("font"), key.position + Vector2(7, 18), str(index + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(CREAM, 0.8))
		if heat > 0.01:
			draw_rect(area.grow(-1), Color(tint, 0.6 * heat), false, 2.0)


func setup(state: Perks, random: RandomNumberGenerator) -> void:
	perks = state
	rng = random
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var heavy := SystemFont.new()
	heavy.font_names = PackedStringArray(["Bahnschrift", "Impact", "Segoe UI", "Arial", "Sans-Serif"])
	heavy.font_weight = 800
	var spaced := FontVariation.new()
	spaced.base_font = heavy
	spaced.spacing_glyph = 3
	title_font = spaced
	var plain := SystemFont.new()
	plain.font_names = PackedStringArray(["Bahnschrift", "Segoe UI", "Arial", "Sans-Serif"])
	plain.font_weight = 500
	body_font = plain

	shade = ColorRect.new()
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = SHADE
	shade.material = material
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	header = _label(54, GOLD, title_font)
	subheader = _label(18, CREAM, body_font)
	footer = _label(14, MUTED, body_font)
	row = Control.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	resized.connect(_layout)

	voice = AudioStreamPlayer.new()
	voice.bus = Mix32.CUES
	voice.volume_db = -6.7
	add_child(voice)
	tick_voice = AudioStreamPlayer.new()
	tick_voice.bus = Mix32.CUES
	tick_voice.volume_db = 1.0
	tick_voice.stream = Synth.tick()
	add_child(tick_voice)
	hide()


func _label(font_size: int, color: Color, face: Font) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", face)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("outline_size", maxi(3, font_size / 8))
	add_child(label)
	return label


func is_open() -> bool:
	return visible


func open(using_pad: bool) -> void:
	pad = using_pad
	show()
	busy = false
	opened_clock = 0.0
	var material := shade.material as ShaderMaterial
	material.set_shader_parameter("amount", 0.0)
	var fade := create_tween()
	fade.tween_method(func(value: float): material.set_shader_parameter("amount", value), 0.0, 1.0, 0.25)
	voice.stream = Synth.swell()
	voice.play()
	_deal()


func _deal() -> void:
	opened_clock = 0.0
	if perks.pending <= 0:
		close()
		return
	for card in cards:
		card.hide()
		card.queue_free()
	cards.clear()
	offer = perks.offer(rng)
	header.text = "SEVİYE %d" % perks.level if perks.pending <= 1 else "SEVİYE %d  ·  %d SEÇİM" % [perks.level, perks.pending]
	if offer.size() == 1:
		subheader.text = "Tüm yetenekler tamamlandı"
		footer.text = "A ile al   ·   Select sonra al" if pad else "1 ya da tıkla   ·   Q / Esc sonra al"
	else:
		subheader.text = "Bir yetenek seç"
		footer.text = ("◀ ▶ gez   ·   A seç   ·   Select sonra seç" if pad else ("1 – %d ya da tıkla   ·   Q / Esc sonra seç" % offer.size()))
	header.pivot_offset = Vector2(size.x * 0.5, 30)
	header.scale = Vector2(1.25, 1.25)
	header.modulate.a = 0.0
	var title_in := create_tween().set_parallel(true)
	title_in.tween_property(header, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	title_in.tween_property(header, "modulate:a", 1.0, 0.2)
	for i in offer.size():
		var card := _make_card(offer[i], i)
		row.add_child(card)
		cards.append(card)
	_layout()
	for i in cards.size():
		var card := cards[i]
		var rest := card.position
		card.position = rest + Vector2(0, 90)
		card.modulate.a = 0.0
		card.rotation = deg_to_rad(4.0 - i * 4.0)
		var deal := create_tween().set_parallel(true)
		deal.tween_property(card, "position", rest, 0.42).set_delay(0.06 + i * 0.07).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		deal.tween_property(card, "modulate:a", 1.0, 0.25).set_delay(0.06 + i * 0.07)
		deal.tween_property(card, "rotation", 0.0, 0.45).set_delay(0.06 + i * 0.07).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	cards[cards.size() / 2].grab_focus.call_deferred()


func _make_card(id: String, index: int) -> Card:
	var info := Perks.info(id)
	var card := Card.new()
	card.id = id
	card.index = index
	card.tint = Perks.color(id)
	card.max_rank = int(info.max)
	card.next_rank = perks.rank(id) + 1
	card.custom_minimum_size = CARD_SIZE
	card.size = CARD_SIZE
	card.pivot_offset = CARD_SIZE * 0.5
	card.focus_mode = Control.FOCUS_ALL
	card.add_theme_font_override("font", body_font)
	var face := StyleBoxFlat.new()
	face.bg_color = Color(0.055, 0.07, 0.072, 0.97)
	face.border_color = Color(card.tint, 0.35)
	face.set_border_width_all(1)
	face.set_corner_radius_all(10)
	face.shadow_color = Color(0, 0, 0, 0.55)
	face.shadow_size = 18
	face.shadow_offset = Vector2(0, 8)
	var lit := face.duplicate() as StyleBoxFlat
	lit.bg_color = Color(0.075, 0.09, 0.092, 0.98)
	lit.border_color = card.tint
	lit.shadow_color = Color(card.tint, 0.28)
	lit.shadow_size = 26
	for state in ["normal", "disabled"]:
		card.add_theme_stylebox_override(state, face)
	for state in ["hover", "pressed", "hover_pressed", "focus"]:
		card.add_theme_stylebox_override(state, lit)

	card.group_label = _card_label(card, 12, card.tint, title_font)
	card.group_label.text = str(info.group)
	card.group_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	card.group_label.position = Vector2(16, 14)
	card.group_label.size = Vector2(120, 18)
	card.rank_label = _card_label(card, 12, CREAM, title_font)
	card.rank_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	card.rank_label.text = "YENİ" if card.next_rank == 1 and id != Perks.SUPPLY.id else ("" if id == Perks.SUPPLY.id else "SEVİYE %d" % card.next_rank)
	card.rank_label.position = Vector2(CARD_SIZE.x - 136, 14)
	card.rank_label.size = Vector2(120, 18)
	card.title_label = _card_label(card, 25, CREAM, title_font)
	card.title_label.text = str(info.name).to_upper()
	card.title_label.position = Vector2(10, 190)
	card.title_label.size = Vector2(CARD_SIZE.x - 20, 34)
	# Long names shrink to fit the card.
	var title_size := 25
	while title_size > 15 and title_font.get_string_size(card.title_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x > CARD_SIZE.x - 28:
		title_size -= 1
	card.title_label.add_theme_font_size_override("font_size", title_size)
	card.text_label = _card_label(card, 16, MUTED, body_font)
	card.text_label.text = perks.describe(id)
	card.text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card.text_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	card.text_label.position = Vector2(20, 234)
	card.text_label.size = Vector2(CARD_SIZE.x - 40, 80)

	card.pressed.connect(_choose.bind(card))
	card.mouse_entered.connect(func():
		if not busy:
			card.grab_focus())
	card.focus_entered.connect(func():
		if offer.size() > 1:
			subheader.text = Combos.HINTS.get(id, "Bir yetenek seç")
		if opened_clock > 0.1:
			tick_voice.play()
		var lift := card.create_tween().set_parallel(true)
		lift.tween_property(card, "scale", Vector2.ONE * 1.05 * fit, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		card.text_label.add_theme_color_override("font_color", CREAM))
	card.focus_exited.connect(func():
		var drop := card.create_tween()
		drop.tween_property(card, "scale", Vector2.ONE * fit, 0.16)
		card.text_label.add_theme_color_override("font_color", MUTED))
	return card


func _card_label(card: Card, font_size: int, color: Color, face: Font) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", face)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	card.add_child(label)
	return label


func _layout() -> void:
	if cards.is_empty():
		return
	# Five cards (perk expert) shrink to fit the screen.
	fit = minf(CARD_SCALE, (size.x - 60.0) / (cards.size() * CARD_SIZE.x + maxi(0, cards.size() - 1) * GAP))
	var card_size := CARD_SIZE * fit
	var gap := GAP * fit
	var total := cards.size() * card_size.x + maxi(0, cards.size() - 1) * gap
	var top := size.y * 0.5 - card_size.y * 0.5 + 34.0
	for i in cards.size():
		cards[i].scale = Vector2.ONE * fit
		# Cards scale about their centers.
		cards[i].position = Vector2(size.x * 0.5 - total * 0.5 + i * (card_size.x + gap), top) - CARD_SIZE * 0.5 * (1.0 - fit)
	header.position = Vector2(0, top - 118)
	header.size = Vector2(size.x, 64)
	subheader.position = Vector2(0, top - 50)
	subheader.size = Vector2(size.x, 26)
	footer.position = Vector2(0, top + card_size.y + 30)
	footer.size = Vector2(size.x, 22)


func _process(delta: float) -> void:
	if not visible or busy:
		return
	opened_clock += delta
	for card in cards:
		if perks.pending <= 0 or card.next_rank != perks.rank(card.id) + 1:
			_deal()
			return


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var number := -1
		match event.physical_keycode:
			KEY_1, KEY_KP_1: number = 0
			KEY_2, KEY_KP_2: number = 1
			KEY_3, KEY_KP_3: number = 2
			KEY_4, KEY_KP_4: number = 3
			KEY_5, KEY_KP_5: number = 4
		if number >= 0 and number < cards.size():
			get_viewport().set_input_as_handled()
			_choose(cards[number])
			return
	if event.is_action_pressed("pause_game") or (InputMap.has_action("perk_menu") and event.is_action_pressed("perk_menu")) or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func _choose(card: Card) -> void:
	# Cards still flying in, or a choice already playing out.
	if not visible or busy or opened_clock < 0.4 or not is_instance_valid(card) or not cards.has(card):
		return
	if card.next_rank != perks.rank(card.id) + 1 or not perks.can_take(card.id):
		_deal()
		return
	busy = true
	voice.stream = Synth.pick()
	voice.play()
	for other in cards:
		if other == card:
			continue
		var away := other.create_tween().set_parallel(true)
		away.tween_property(other, "modulate:a", 0.0, 0.22)
		away.tween_property(other, "position:y", other.position.y + 60.0, 0.26).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	var take := card.create_tween()
	take.tween_property(card, "scale", Vector2.ONE * 1.14 * fit, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	take.parallel().tween_property(card, "modulate", Color(1.7, 1.6, 1.4, 1.0), 0.12)
	take.tween_property(card, "modulate", Color(1, 1, 1, 0), 0.28)
	take.parallel().tween_property(card, "position:y", card.position.y - 70.0, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	take.tween_callback(func():
		# A pause, new hand or outside reward may invalidate the animated card.
		if not visible or not cards.has(card):
			return
		if card.next_rank == perks.rank(card.id) + 1 and perks.can_take(card.id):
			chosen.emit(card.id)
		busy = false
		if perks.pending > 0:
			_deal()
		else:
			close())


func close() -> void:
	if not visible or busy:
		return
	busy = true
	var material := shade.material as ShaderMaterial
	var fade := create_tween().set_parallel(true)
	fade.tween_method(func(value: float): material.set_shader_parameter("amount", value), 1.0, 0.0, 0.18)
	for node: CanvasItem in [header, subheader, footer, row]:
		fade.tween_property(node, "modulate:a", 0.0, 0.15)
	fade.chain().tween_callback(func():
		hide()
		busy = false
		for node: CanvasItem in [header, subheader, footer, row]:
			node.modulate.a = 1.0
		for card in cards:
			card.queue_free()
		cards.clear()
		closed.emit())
