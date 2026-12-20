extends Node

const Mix32 := preload("res://game/mix32.gd")

const Assets = preload("res://game/asset_io.gd")

const Story = preload("res://game/story.gd")
const Survival = preload("res://game/survival.gd")
const Run = preload("res://game/run.gd")
const WorldMaps = preload("res://game/world_maps.gd")
const Frost := preload("res://game/frost_wall.gd")
const Grove := preload("res://game/grove.gd")
const Tower := preload("res://game/tower28.gd")
const Merkez := preload("res://game/merkez37.gd")
const Glacier := preload("res://game/glacier29.gd")
const UiTheme = preload("res://game/ui_theme.gd")
const Perks = preload("res://game/perks.gd")
const PerkIcons = preload("res://game/perk_icons.gd")
const PROGRESS := "user://brassfall_story.cfg"
const SETTINGS := "user://brassfall_settings.cfg"
const CREAM := Color("#f6e8d1")
const GOLD := Color("#e3aa62")
const MUTED := Color("#a9b6b2")
const FPS_CHOICES := [0, 60, 120, 144, 165, 240]
const HOME_MARGIN := 36
const MAP_ROW_TOP := 18
const MAP_CARD_HEIGHT := 128
const HOME_CONTENT_TOP := MAP_ROW_TOP + MAP_CARD_HEIGHT + 22
var interface := CanvasLayer.new()
var curtain := CanvasLayer.new()
var fader: ColorRect
var loading_label: Label
var page: Control
var column: VBoxContainer
var first_button: Button
var run: Node3D
var chapters: Array
var selected := 0
var unlocked := 0
var completed := false
var mode := "story"
var screen := ""
var evacuation := false
var team_size := 1
var start_wave := 1
var wave_count := 0
var game_paused := false
var map_id := WorldMaps.DEFAULT:
	set(value):
		map_id = WorldMaps.find(value).id
var ui_theme: Theme
var title_font: FontVariation
var backdrop: Node3D
var backdrop_id := ""
# The short dip to black while a map card rebuilds the backdrop; OYNA cancels it.
var map_dip: Tween
var backdrop_camera: Camera3D
var backdrop_plate: TextureRect
var backdrop_clock := 0.0
var menu_music: AudioStreamPlayer
var music_fade: Tween
var settings := {
	"events19": true, "sense19": true, "boss19": true, "break19": true,
	"fullscreen": false, "vsync": true, "fps": 0, "volume": 0.85,
	"quality": 2, "camera": true, "weather": true, "percussion": true,
	"pulse": true, "nemesis": false, "echo": false, "tactics": false,
}
var last_stats: Dictionary = {}
var map_info_name: Label
var map_info_tag: Label
var map_info_desc: Label
var map_info_chips: HBoxContainer
var map_cards := {}
var card_previews := {}

func _exit_tree() -> void:
	if is_instance_valid(menu_music):
		menu_music.stop()
	Input.set_custom_mouse_cursor(null)

func _ready() -> void:
	Mix32.install()
	process_mode = Node.PROCESS_MODE_ALWAYS
	var cursor := Assets.texture("res://game/art/pump_trial/aim_dot.png")
	if cursor:
		Input.set_custom_mouse_cursor(cursor, Input.CURSOR_ARROW, Vector2(8, 8))
	ui_theme = UiTheme.build()
	title_font = UiTheme.spaced(800, 6)
	interface.layer = 10
	add_child(interface)
	curtain.layer = 30
	add_child(curtain)
	fader = ColorRect.new()
	fader.color = Color(0.01, 0.012, 0.012, 0.0)
	fader.mouse_filter = Control.MOUSE_FILTER_IGNORE
	curtain.add_child(fader)
	fader.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	loading_label = Label.new()
	loading_label.add_theme_font_override("font", title_font)
	loading_label.add_theme_font_size_override("font_size", 30)
	loading_label.add_theme_color_override("font_color", GOLD)
	loading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loading_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	loading_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	loading_label.modulate.a = 0.0
	curtain.add_child(loading_label)
	loading_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	chapters = Story.chapters()
	var save := ConfigFile.new()
	if save.load(PROGRESS) == OK:
		unlocked = clampi(int(save.get_value("campaign", "unlocked", 0)), 0, chapters.size()-1)
		completed = bool(save.get_value("campaign", "completed", false))
	_load_settings()
	_bind_inputs()
	menu_music = AudioStreamPlayer.new()
	menu_music.bus = Mix32.SCORE
	# The combat intro is only the opening four bars. Keep the complete
	# arrangement in its own decoder and loop only after the final tail.
	var theme_song := AudioStreamMP3.load_from_file("res://game/menu41.mp3")
	if theme_song != null:
		theme_song.loop = true
	menu_music.stream = theme_song
	menu_music.volume_db = -60.0
	add_child(menu_music)
	mode = "survival"
	_home()

func _bind_inputs() -> void:
	var bindings := {
		"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"move_up": [KEY_W, KEY_UP], "move_down": [KEY_S, KEY_DOWN],
		"sprint": [KEY_SHIFT], "crouch": [KEY_CTRL],
		"aim_low": [], "aim_head": [], "aim_left": [], "aim_right": [], "aim_up": [], "aim_down": [],
		"fire": [KEY_SPACE], "reload": [KEY_R], "interact": [KEY_F],
		"switch_weapon": [KEY_TAB], "pause_game": [KEY_ESCAPE], "perk_menu": [KEY_Q],
		"throw_grenade": [KEY_G], "knife": [], "underbarrel": [KEY_T]
	}
	for action: String in bindings:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.18)
		for code: int in bindings[action]:
			var key := InputEventKey.new()
			key.physical_keycode = code
			InputMap.action_add_event(action, key)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event("fire", click)
	var blade := InputEventMouseButton.new()
	blade.button_index = MOUSE_BUTTON_RIGHT
	InputMap.action_add_event("knife", blade)
	var launcher_click := InputEventMouseButton.new()
	launcher_click.button_index = MOUSE_BUTTON_MIDDLE
	InputMap.action_add_event("underbarrel", launcher_click)
	var axes := {
		"move_left": [JOY_AXIS_LEFT_X,-1], "move_right": [JOY_AXIS_LEFT_X,1],
		"move_up": [JOY_AXIS_LEFT_Y,-1], "move_down": [JOY_AXIS_LEFT_Y,1],
		"aim_left": [JOY_AXIS_RIGHT_X,-1], "aim_right": [JOY_AXIS_RIGHT_X,1],
		"aim_up": [JOY_AXIS_RIGHT_Y,-1], "aim_down": [JOY_AXIS_RIGHT_Y,1],
		"fire": [JOY_AXIS_TRIGGER_RIGHT,1], "aim_low": [JOY_AXIS_TRIGGER_LEFT,1]
	}
	for action: String in axes:
		var axis := InputEventJoypadMotion.new()
		axis.axis = axes[action][0]
		axis.axis_value = axes[action][1]
		InputMap.action_add_event(action, axis)
	var buttons := {"crouch":JOY_BUTTON_B, "interact":JOY_BUTTON_A, "reload":JOY_BUTTON_X, "switch_weapon":JOY_BUTTON_Y, "pause_game":JOY_BUTTON_START,
		"sprint":JOY_BUTTON_LEFT_SHOULDER, "aim_head":JOY_BUTTON_RIGHT_SHOULDER, "perk_menu":JOY_BUTTON_BACK,
		"knife":JOY_BUTTON_RIGHT_STICK, "underbarrel":JOY_BUTTON_DPAD_RIGHT}
	for action: String in buttons:
		var button := InputEventJoypadButton.new()
		button.button_index = buttons[action]
		InputMap.action_add_event(action, button)
	var dpad := InputEventJoypadButton.new()
	dpad.button_index = JOY_BUTTON_DPAD_UP
	InputMap.action_add_event("perk_menu", dpad)
	var lob_pad := InputEventJoypadButton.new()
	lob_pad.button_index = JOY_BUTTON_DPAD_DOWN
	InputMap.action_add_event("throw_grenade", lob_pad)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause_game") and is_instance_valid(run) and screen != "loading":
		get_viewport().set_input_as_handled()
		if run.get("ended"): return
		if game_paused: _resume()
		else: _pause()
	elif event.is_action_pressed("ui_cancel") and screen in ["chapters","scores","brief","credits","settings"]:
		get_viewport().set_input_as_handled()
		_home()


func _process(delta: float) -> void:
	if not is_instance_valid(backdrop):
		return
	# The menu drifts slowly over the chosen map.
	backdrop_clock += delta
	if is_instance_valid(backdrop_plate):
		# Keep the far skyline in frame and pan inside the image edges.
		backdrop_plate.pivot_offset = Vector2(backdrop_plate.size.x * (0.49 + 0.39 * sin(backdrop_clock * 0.105)), 0.0)
		backdrop_plate.scale = Vector2.ONE * (1.055 + 0.022 * sin(backdrop_clock * 0.146))
		return
	if not is_instance_valid(backdrop_camera):
		return
	if backdrop_id == "tower":
		Tower.menu_camera(backdrop_camera, backdrop_clock)
		return
	if backdrop_id == "city":
		Merkez.menu_camera(backdrop_camera,backdrop_clock)
		return
	if backdrop_id == "glacier":
		Glacier.menu_camera(backdrop_camera, backdrop_clock)
		return
	var focus: Vector3
	var offset: Vector3
	if backdrop_id == "grove":
		focus = Grove.FOCUS + Vector3.RIGHT * sin(backdrop_clock * 0.075) * 2.8
		offset = Grove.OFFSET
	else:
		focus = Frost.FOCUS + Vector3.RIGHT * sin(backdrop_clock * 0.065) * 6.0
		offset = Frost.OFFSET
	backdrop_camera.global_position = focus + offset
	backdrop_camera.look_at(focus, Vector3.UP)


# ---------------------------------------------------------------- settings

# Existing profiles used Balanced as the default. Honour later choices on every load.
func _profile_quality(file: ConfigFile) -> int:
	var value := clampi(int(file.get_value("settings", "quality", 2)), 0, 2)
	if value == 1 and not file.has_section_key("settings", "quality_version"):
		return 2
	return value


func _load_settings() -> void:
	var file := ConfigFile.new()
	if file.load(SETTINGS) != OK:
		_apply_volume()
		return
	for key: String in settings:
		settings[key] = file.get_value("settings", key, settings[key])
	settings.quality = _profile_quality(file)
	map_id = str(file.get_value("survival", "map", map_id))
	start_wave = clampi(int(file.get_value("survival", "start_wave", start_wave)), 1, Survival.MAX_WAVE)
	_apply_settings()


func _save_settings() -> void:
	var file := ConfigFile.new()
	for key: String in settings:
		file.set_value("settings", key, settings[key])
	file.set_value("settings", "quality_version", 1)
	file.set_value("survival", "map", map_id)
	file.set_value("survival", "start_wave", start_wave)
	if file.save(SETTINGS) != OK:
		push_warning("Ayarlar kaydedilemedi")


func _apply_settings() -> void:
	var window_mode := DisplayServer.window_get_mode()
	var full := window_mode in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
	if bool(settings.fullscreen) != full:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if settings.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if settings.vsync else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = int(settings.fps)
	_apply_volume()


func _apply_volume() -> void:
	var master := clampf(float(settings.volume),0.,1.)
	AudioServer.set_bus_volume_db(0,linear_to_db(maxf(.0001,master)))
	AudioServer.set_bus_mute(0,master<=0.)


# ---------------------------------------------------------------- menu world

func _show_backdrop(id: String) -> void:
	# Never build a menu world once a run is starting: it would take the run's camera.
	if screen == "loading" or screen == "run":
		return
	id = WorldMaps.find(id).id
	if is_instance_valid(backdrop) and backdrop_id == id:
		return
	_free_backdrop()
	backdrop_id = id
	backdrop = Node3D.new()
	backdrop.name = "Menu backdrop"
	add_child(backdrop)
	var plate := WorldMaps.plate(id)
	if plate != null:
		backdrop_plate = TextureRect.new()
		backdrop_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		backdrop_plate.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		backdrop_plate.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		backdrop_plate.texture = plate
		backdrop.add_child(backdrop_plate)
		backdrop_plate.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_process(0.0)
		return
	backdrop_camera = Camera3D.new()
	backdrop_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	backdrop_camera.size = 24.0
	backdrop_camera.far = 320.0
	backdrop.add_child(backdrop_camera)
	backdrop_camera.make_current()
	if id == "grove":
		backdrop_camera.size = Grove.SIZE
		Grove.build(backdrop, clampi(int(settings.quality), 0, 2))
	elif id == "tower":
		Tower.build(backdrop, int(settings.quality))
	elif id == "city":
		Merkez.build(backdrop, int(settings.quality))
	elif id == "glacier":
		Glacier.build(backdrop, int(settings.quality))
	else:
		backdrop_camera.size = minf(38.0, Frost.SIZE)
		Frost.build(backdrop)
	_process(0.0)


func _free_backdrop() -> void:
	if is_instance_valid(backdrop):
		remove_child(backdrop)
		backdrop.queue_free()
	backdrop = null
	backdrop_camera = null
	backdrop_plate = null
	backdrop_id = ""


func _music(on: bool) -> void:
	if menu_music == null or menu_music.stream == null:
		return
	if music_fade != null and music_fade.is_valid():
		music_fade.kill()
	music_fade = create_tween()
	if on:
		menu_music.stream_paused = false
		if not menu_music.playing:
			menu_music.play()
		music_fade.tween_property(menu_music, "volume_db", Mix32.MENU, 1.2)
	else:
		music_fade.tween_property(menu_music, "volume_db", -60.0, 0.5)
		# Preserve the exact sample when the player returns from a run.
		music_fade.tween_callback(func(): menu_music.stream_paused = true)


# ---------------------------------------------------------------- pages

func _clear_page() -> void:
	if is_instance_valid(page):
		interface.remove_child(page)
		page.queue_free()
	page = null
	first_button = null


func _page(id: String, kicker: String, title: String) -> void:
	_clear_page()
	screen = id
	var root := Control.new()
	page = root
	root.theme = ui_theme
	interface.add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if id != "pause":
		_show_backdrop(map_id)
		_music(true)
	var veil := ColorRect.new()
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.color = Color(0.02, 0.025, 0.025, 0.72 if id in ["pause", "brief", "chapters", "scores", "credits", "settings", "result"] else 0.0)
	page.add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if id == "home":
		var gradient := Gradient.new()
		gradient.colors = PackedColorArray([Color(0.02, 0.03, 0.03, 0.94), Color(0.02, 0.03, 0.03, 0.72), Color(0.02, 0.03, 0.03, 0.0)])
		gradient.offsets = PackedFloat32Array([0, 0.36, 0.72])
		var wash := GradientTexture2D.new()
		wash.gradient = gradient
		wash.fill_from = Vector2.ZERO
		wash.fill_to = Vector2.RIGHT
		var shade := TextureRect.new()
		shade.texture = wash
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		page.add_child(shade)
		shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scroll := ScrollContainer.new()
	page.add_child(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = 56
	scroll.offset_right = -56
	if id == "home":
		scroll.offset_left = HOME_MARGIN
		scroll.anchor_right = 0.56
		scroll.offset_bottom = -16
	elif id in ["pause", "result", "settings"]:
		scroll.anchor_left = 0.5
		scroll.anchor_right = 0.5
		var half_width := 338 if id == "result" else 300
		scroll.offset_left = -half_width
		scroll.offset_right = half_width
		scroll.offset_bottom = -24
	else:
		scroll.anchor_right = 0.62
		scroll.offset_bottom = -24
	scroll.offset_top = HOME_CONTENT_TOP if id == "home" else 34
	if id != "home":
		scroll.offset_bottom = -24
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column = VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 8)
	scroll.add_child(column)
	if kicker != "":
		_text(kicker, 14, GOLD)
	if title != "":
		var heading := Label.new()
		heading.text = title
		heading.add_theme_font_override("font", title_font)
		heading.add_theme_font_size_override("font_size", 44)
		heading.add_theme_color_override("font_color", CREAM)
		column.add_child(heading)
		column.add_child(HSeparator.new())
	_reveal.call_deferred()


# Fade the page's rows in one after another.
func _reveal() -> void:
	if not is_instance_valid(column):
		return
	var delay := 0.0
	for child in column.get_children():
		if child is CanvasItem:
			var item := child as CanvasItem
			item.modulate.a = 0.0
			var tween := item.create_tween()
			tween.tween_interval(delay)
			tween.tween_property(item, "modulate:a", 1.0, 0.28)
			delay += 0.035


func _text(value: String, size: int = 18, color: Color = CREAM) -> Label:
	var label := Label.new()
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	column.add_child(label)
	return label


func _button(title: String, callback: Callable, disabled := false, parent: Control = null) -> Button:
	var button := Button.new()
	button.text = title
	button.disabled = disabled
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size.y = 40
	button.pressed.connect(callback)
	(parent if parent != null else column).add_child(button)
	if not disabled and not is_instance_valid(first_button):
		first_button = button
		_focus_later.call_deferred(button.get_instance_id())
	return button


func _focus_later(button_id: int) -> void:
	# A quick page change may have already freed the original focus target.
	if is_instance_valid(first_button) and first_button.get_instance_id() == button_id and first_button.is_inside_tree():
		first_button.grab_focus()


func _home() -> void:
	mode = "survival"
	_page("home", "", "")
	# The map cards span the top. Both columns begin below them.
	var brand := VBoxContainer.new()
	brand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	brand.alignment = BoxContainer.ALIGNMENT_END
	page.add_child(brand)
	brand.anchor_left = 1.0
	brand.anchor_right = 1.0
	brand.offset_left = -HOME_MARGIN - 376
	brand.offset_right = -HOME_MARGIN
	brand.offset_top = HOME_CONTENT_TOP - 4
	brand.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var title := Label.new()
	title.text = "BRASSFALL"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	title.add_theme_font_override("font", title_font)
	title.add_theme_font_size_override("font_size", 60)
	title.add_theme_color_override("font_color", CREAM)
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	title.add_theme_constant_override("shadow_offset_y", 4)
	brand.add_child(title)
	var underline := ColorRect.new()
	underline.color = GOLD
	underline.custom_minimum_size = Vector2(0, 3)
	underline.size_flags_horizontal = Control.SIZE_SHRINK_END
	brand.add_child(underline)
	create_tween().tween_property(underline, "custom_minimum_size:x", 300.0, 0.7).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var tagline := Label.new()
	tagline.text = "HAYATTA KALMA  /  SON TAHLİYE"
	tagline.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tagline.add_theme_font_override("font", UiTheme.spaced(600, 3))
	tagline.add_theme_font_size_override("font_size", 13)
	tagline.add_theme_color_override("font_color", GOLD)
	tagline.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	brand.add_child(tagline)
	brand.modulate.a = 0.0
	create_tween().tween_property(brand, "modulate:a", 1.0, 0.6)
	column.add_theme_constant_override("separation", 6)

	map_info_name = _text("", 28, CREAM)
	map_info_name.add_theme_font_override("font", UiTheme.spaced(700, 2))
	map_info_tag = _text("", 13, GOLD)
	map_info_desc = _text("", 15, MUTED)
	map_info_desc.custom_minimum_size.x = 380
	map_info_chips = HBoxContainer.new()
	map_info_chips.add_theme_constant_override("separation", 8)
	column.add_child(map_info_chips)
	_describe_map(false)
	column.add_child(HSeparator.new())

	var pickers := HBoxContainer.new()
	pickers.add_theme_constant_override("separation", 10)
	column.add_child(pickers)
	var start := _wave_picker("Başlangıç dalgası", start_wave, 1, pickers)
	var count := _wave_picker("Dalga sayısı", wave_count, 0, pickers)
	var presets := HBoxContainer.new()
	presets.add_theme_constant_override("separation", 6)
	column.add_child(presets)
	for value: int in [5, 10, 0]:
		var preset := Button.new()
		preset.text = "30. dalgaya kadar" if value == 0 else "%d dalga" % value
		preset.add_theme_font_size_override("font_size", 15)
		preset.pressed.connect(count.set_value.bind(value))
		presets.add_child(preset)
	var summary := Label.new()
	summary.add_theme_font_size_override("font_size", 14)
	summary.add_theme_color_override("font_color", MUTED)
	presets.add_child(summary)
	var update := func(_value: float):
		start_wave = int(start.value)
		count.max_value = Survival.MAX_WAVE - start_wave + 1
		wave_count = int(count.value)
		summary.text = "%d. dalgadan 30. dalgaya kadar" % start_wave if wave_count == 0 else "İlk dalga %d   ·   Son dalga %d" % [start_wave, start_wave + wave_count - 1]
	start.value_changed.connect(update)
	count.value_changed.connect(update)
	update.call(0)

	var play := _button("OYNA", _launch)
	play.alignment = HORIZONTAL_ALIGNMENT_CENTER
	play.custom_minimum_size.y = 50
	play.add_theme_font_override("font", UiTheme.spaced(800, 5))
	play.add_theme_font_size_override("font_size", 26)
	play.add_theme_stylebox_override("normal", UiTheme.box(Color(0.42, 0.24, 0.08, 0.92), GOLD, 1, 6))
	play.add_theme_stylebox_override("hover", UiTheme.box(Color(0.6, 0.34, 0.1, 0.96), Color("#ffd28a"), 2, 6))
	play.add_theme_stylebox_override("focus", UiTheme.box(Color(0, 0, 0, 0), Color("#ffd28a"), 2, 6))
	# Bound to the button, so the endless loop dies with the page.
	var breathe := play.create_tween().set_loops()
	breathe.tween_property(play, "self_modulate", Color(1.12, 1.06, 1.0), 0.9).set_trans(Tween.TRANS_SINE)
	breathe.tween_property(play, "self_modulate", Color.WHITE, 0.9).set_trans(Tween.TRANS_SINE)
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 6)
	column.add_child(nav)
	for entry: Array in [["Hikâye", _chapter_list], ["Skorlar", _scores], ["Ayarlar", _settings], ["Jenerik", _credits], ["Çıkış", get_tree().quit]]:
		var link := _button(entry[0], entry[1], false, nav)
		link.alignment = HORIZONTAL_ALIGNMENT_CENTER
		link.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_strip()
	_session_panel(play, pickers, presets)


# Keep both mode and seat selection visible beside the map. They are scoped to
# this session. A story chapter always starts solo and ignores these controls.
func _session_panel(play: Button, pickers: Control, presets: Control) -> void:
	var panel := PanelContainer.new()
	panel.name = "SessionPanel"
	panel.add_theme_stylebox_override("panel", UiTheme.box(Color(0.035, 0.058, 0.062, 0.92), Color("#566761"), 1, 7))
	page.add_child(panel)
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.offset_left = -HOME_MARGIN - 376
	panel.offset_right = -HOME_MARGIN
	panel.offset_top = HOME_CONTENT_TOP + 127
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 6)
	var inset := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		inset.add_theme_constant_override("margin_" + side, 12)
	panel.add_child(inset)
	inset.add_child(stack)
	var modes := HBoxContainer.new()
	modes.add_theme_constant_override("separation", 5)
	stack.add_child(modes)
	var hint := Label.new()
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.y = 38
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", CREAM)
	stack.add_child(hint)
	var seats := HBoxContainer.new()
	stack.add_child(seats)
	var caption := Label.new()
	caption.text = "YEREL EKİP   "
	caption.add_theme_font_size_override("font_size", 14)
	caption.add_theme_color_override("font_color", GOLD)
	seats.add_child(caption)
	var controls := Label.new()
	controls.add_theme_color_override("font_color", MUTED)
	controls.add_theme_font_size_override("font_size", 13)
	controls.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(controls)
	var update := func():
		if not is_instance_valid(stack): return
		pickers.visible = not evacuation
		presets.visible = not evacuation
		var pads := Input.get_connected_joypads().size()
		for i in 2:
			modes.get_child(i).set_pressed_no_signal(i == int(evacuation))
		for i in range(1, 5):
			var seat: Button = seats.get_child(i)
			seat.set_pressed_no_signal(i == team_size)
			seat.disabled = i > pads + 2
			seat.tooltip_text = "En az %d kumanda bağla" % (i - 2) if seat.disabled else "Aynı ekranda %d kişi" % i
		play.disabled = team_size > pads + 2
		play.text = "BAŞLAT" if evacuation else "OYNA"
		hint.text = "Üç görevi bitir. İniş alanını 90 saniye koru. Son çağrıya cevap vermek sana kalmış." if evacuation else "Dalgaları aş. Her 5. dalgada bir liderle yüzleş." if settings.boss19 else "Seçtiğin dalgalardaki tüm enfekteleri temizle."
		if play.disabled:
			controls.text = "Devam etmek için kumanda bağla veya kişi sayısını azalt."
		elif team_size > 1:
			controls.text = "2. oyuncu   IJKL · Enter · P · O · U\nKaldırma   F / U / A basılı   ·   Ortak ekran"
		else:
			controls.text = "2 kişi tek klavye   ·   3–4 kişi için kumanda ekle.\nF etkileşim   ·   Q kartlar"
	for i in 2:
		var option := Button.new()
		option.text = ["HAYATTA KALMA", "SON TAHLİYE"][i]
		option.add_theme_font_size_override("font_size", 15)
		option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		option.toggle_mode = true
		option.add_theme_stylebox_override("pressed", UiTheme.box(Color("#744622"), GOLD, 1, 4))
		option.pressed.connect(func():
			evacuation = i == 1
			update.call())
		modes.add_child(option)
	for i in range(1, 5):
		var seat := Button.new()
		seat.text = str(i)
		seat.toggle_mode = true
		seat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		seat.add_theme_stylebox_override("pressed", UiTheme.box(Color("#19584e"), Color("#6fe4c5"), 1, 4))
		seat.pressed.connect(func():
			team_size = i
			update.call())
		seats.add_child(seat)
	var refresh := func(_device: int, _on: bool): update.call()
	Input.joy_connection_changed.connect(refresh)
	panel.tree_exiting.connect(func():
		if Input.joy_connection_changed.is_connected(refresh):
			Input.joy_connection_changed.disconnect(refresh))
	update.call()


func _map_strip() -> void:
	var strip := ScrollContainer.new()
	strip.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	strip.follow_focus = true
	page.add_child(strip)
	strip.anchor_left = 0.0
	strip.anchor_right = 1.0
	strip.offset_left = HOME_MARGIN
	strip.offset_right = -HOME_MARGIN
	strip.offset_top = MAP_ROW_TOP
	strip.offset_bottom = MAP_ROW_TOP + MAP_CARD_HEIGHT
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 8)
	strip.add_child(row)
	var group := ButtonGroup.new()
	map_cards.clear()
	var index := 0
	for info: Dictionary in WorldMaps.MAPS:
		var card := _map_card(info, group, index + 1)
		map_cards[str(info.id)] = card
		if str(info.id) == map_id:
			strip.ensure_control_visible.call_deferred(card)
		row.add_child(card)
		card.modulate.a = 0.0
		var tween := create_tween()
		tween.tween_interval(0.08 + index * 0.05)
		tween.tween_property(card, "modulate:a", 1.0, 0.3)
		index += 1


func _map_card(info: Dictionary, group: ButtonGroup, number: int) -> Button:
	var accent: Color = info.get("accent", GOLD)
	var card := Button.new()
	card.toggle_mode = true
	card.button_group = group
	# Seven cards fit the 960-wide logical canvas. Scroll on narrower windows.
	card.custom_minimum_size = Vector2(114, MAP_CARD_HEIGHT)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.focus_mode = Control.FOCUS_ALL
	card.add_theme_stylebox_override("normal", UiTheme.box(Color(0.04, 0.05, 0.05, 0.86), Color("#2c3533"), 1, 8))
	card.add_theme_stylebox_override("hover", UiTheme.box(Color(0.07, 0.08, 0.08, 0.92), accent, 1, 8))
	card.add_theme_stylebox_override("pressed", UiTheme.box(Color(accent.r * 0.2, accent.g * 0.2, accent.b * 0.2, 0.95), accent, 2, 8))
	card.add_theme_stylebox_override("hover_pressed", UiTheme.box(Color(accent.r * 0.24, accent.g * 0.24, accent.b * 0.24, 0.95), accent, 2, 8))
	card.add_theme_stylebox_override("focus", UiTheme.box(Color(0, 0, 0, 0), Color(accent, 0.8), 1, 8))
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", 2)
	card.add_child(stack)
	stack.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stack.offset_left = 8
	stack.offset_right = -8
	stack.offset_top = 8
	stack.offset_bottom = -6
	var swatch := TextureRect.new()
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	swatch.custom_minimum_size.y = 70
	swatch.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	swatch.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	swatch.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	swatch.texture = _map_preview(info)
	stack.add_child(swatch)
	var badge := Label.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.text = "%02d" % number
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_theme_font_override("font", UiTheme.spaced(700, 1))
	badge.add_theme_font_size_override("font_size", 13)
	badge.add_theme_color_override("font_color", accent)
	var tab := StyleBoxFlat.new()
	tab.bg_color = Color(0.025, 0.035, 0.04, 0.92)
	tab.corner_radius_bottom_right = 5
	badge.add_theme_stylebox_override("normal", tab)
	badge.size = Vector2(30, 21)
	swatch.add_child(badge)
	var name_label := Label.new()
	name_label.text = str(info.name)
	name_label.add_theme_font_override("font", UiTheme.font(700))
	name_label.add_theme_font_size_override("font_size", 14)
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	stack.add_child(name_label)
	var tag := Label.new()
	tag.text = str(info.tag).get_slice("·", 0).strip_edges()
	tag.add_theme_font_size_override("font_size", 10)
	tag.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tag.add_theme_color_override("font_color", accent)
	stack.add_child(tag)
	card.button_pressed = info.id == map_id
	card.toggled.connect(func(on: bool):
		if on:
			_choose_map(str(info.id)))
	card.mouse_entered.connect(func():
		var lift := create_tween()
		lift.tween_property(swatch, "self_modulate", Color(1.25, 1.25, 1.25), 0.12))
	card.mouse_exited.connect(func():
		var drop := create_tween()
		drop.tween_property(swatch, "self_modulate", Color.WHITE, 0.2))
	return card


func _map_preview(info: Dictionary) -> Texture2D:
	var id := str(info.id)
	if card_previews.has(id):
		return card_previews[id]
	var preview: Texture2D
	if info.has("plate"):
		var source := WorldMaps.plate(id)
		if source != null:
			# A panorama of the gateway rather than an empty strip of floor.
			var frame := AtlasTexture.new()
			frame.atlas = source
			frame.region = Rect2(0, 0, source.get_width(), source.get_height() * 0.65)
			preview = frame
	else:
		# These small cards need only a fraction of the capture resolution.
		var image := Image.new()
		var path := str(info.get("preview", ""))
		if FileAccess.file_exists(path) and image.load(path) == OK:
			image.resize(512, maxi(1, roundi(512.0 * image.get_height() / image.get_width())), Image.INTERPOLATE_BILINEAR)
			image.generate_mipmaps()
			preview = ImageTexture.create_from_image(image)
	if preview == null:
		preview = _swatch(info)
	card_previews[id] = preview
	return preview


# A small painted landscape for a map card: sky band, horizon glow and ground tones.
func _swatch(info: Dictionary) -> GradientTexture2D:
	var gradient := Gradient.new()
	var ground: Array = info.get("ground", [Color("#62533e"), Color("#a1865d"), Color("#e3aa62")])
	var sky: Color = info.get("sky", Color("#463e39"))
	var accent: Color = info.get("accent", GOLD)
	gradient.colors = PackedColorArray([sky.darkened(0.25), sky.lerp(accent, 0.35), Color(ground[1]), Color(ground[0]).darkened(0.2)])
	gradient.offsets = PackedFloat32Array([0.0, 0.42, 0.5, 1.0])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0.5, 0.0)
	texture.fill_to = Vector2(0.5, 1.0)
	texture.width = 64
	texture.height = 64
	return texture


func _choose_map(id: String) -> void:
	if screen == "loading" or screen == "run":
		return
	id = WorldMaps.find(id).id
	if id == map_id and is_instance_valid(backdrop) and backdrop_id == id:
		return
	map_id = id
	_save_settings()
	_describe_map(true)
	var card: Button = map_cards.get(id)
	if is_instance_valid(card) and not card.button_pressed:
		card.set_pressed_no_signal(true)
		var strip := card.get_parent().get_parent() as ScrollContainer
		if strip != null:
			strip.ensure_control_visible(card)
		for other: Button in map_cards.values():
			if other != card and is_instance_valid(other):
				other.set_pressed_no_signal(false)
	# A short dip to black hides the world being rebuilt.
	if map_dip != null and map_dip.is_valid():
		map_dip.kill()
	fader.color.a = 0.0
	map_dip = create_tween()
	map_dip.tween_property(fader, "color:a", 1.0, 0.14)
	map_dip.tween_callback(_show_backdrop.bind(id))
	map_dip.tween_property(fader, "color:a", 0.0, 0.45)


func _describe_map(animate: bool) -> void:
	if not is_instance_valid(map_info_name):
		return
	var info := WorldMaps.find(map_id)
	var accent: Color = info.get("accent", GOLD)
	map_info_name.text = str(info.name)
	map_info_tag.text = str(info.tag)
	map_info_tag.add_theme_color_override("font_color", accent)
	map_info_desc.text = str(info.desc)
	for chip in map_info_chips.get_children():
		chip.queue_free()
	var area := str(info.get("area", "Sınırsız" if info.get("endless", false) else "Sınırlı"))
	for pair: Array in [["IŞIK", info.get("light", "")], ["TEHDİT", info.get("threat", "")], ["ALAN", area]]:
		var chip := PanelContainer.new()
		var outline := UiTheme.box(Color(0, 0, 0, 0.35), Color(accent, 0.5), 1, 8)
		outline.content_margin_left = 9
		outline.content_margin_right = 9
		outline.content_margin_top = 5
		outline.content_margin_bottom = 5
		chip.add_theme_stylebox_override("panel", outline)
		var text := Label.new()
		text.text = "%s  %s" % pair
		text.add_theme_font_size_override("font_size", 13)
		chip.add_child(text)
		map_info_chips.add_child(chip)
	if animate:
		for label: Control in [map_info_name, map_info_tag, map_info_desc, map_info_chips]:
			label.modulate.a = 0.0
			create_tween().tween_property(label, "modulate:a", 1.0, 0.35)


func _wave_picker(caption: String, initial: int, minimum: int, row: HBoxContainer = null) -> SpinBox:
	if row == null:
		row = HBoxContainer.new()
		column.add_child(row)
	var label := Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size", 16)
	row.add_child(label)
	var picker := SpinBox.new()
	picker.min_value = minimum
	picker.max_value = Survival.MAX_WAVE
	picker.value = initial
	picker.update_on_text_changed = true
	picker.custom_minimum_size.x = 92
	row.add_child(picker)
	return picker


func _chapter_list() -> void:
	_page("chapters", "BRASSFALL / HİKÂYE", "Bölüm seç")
	_button("Devam et  ·  "+str(chapters[unlocked].title), _brief.bind("story", unlocked))
	var act := ""
	for i in chapters.size():
		var entry: Dictionary = chapters[i]
		if str(entry.act) != act:
			act = str(entry.act)
			_text(act, 20, GOLD)
		var suffix := "   ·   Kilitli" if i > unlocked else ""
		_button("%02d  %s%s" % [i+1, entry.title, suffix], _brief.bind("story",i), i>unlocked)
	_button("Ana menü", _home)

func _brief(which: String, index: int) -> void:
	mode = which
	selected = index
	if mode == "story":
		var entry: Dictionary = chapters[index]
		_page("brief", "%s   /   BÖLÜM %02d" % [entry.act,index+1], entry.title)
		_text(entry.brief)
		_text("Görev  ·  "+str(entry.objective), 19, GOLD)
	else:
		var info := WorldMaps.find(map_id)
		_page("brief","BRASSFALL / HAYATTA KALMA", str(info.name))
		_text(str(info.desc))
		_text("En iyi 10 koşu bu cihazın skor tablosuna kaydedilir.", 17, GOLD)
	_text("F / A sandık aç veya silah değiştir · R / X doldur · Tab / Y silah seç · Esc / Menü duraklat", 15)
	_text("Bıçak · Sağ tık veya sağ çubuğa bas. El bombası · G veya yön tuşu aşağı. T40 · T, orta tık veya yön tuşu sağ.", 15)
	_text("WASD veya sol çubukla otomatik koş. Fare ya da sağ çubukla nişan al. Tekerlek, + ve - ile yakınlığı ayarla. Kumandada baş için RB, bacak için LT basılı tut.", 15)
	_button("Başlat", _launch)
	_button("Geri", _home)


# From a menu: dip to black, name the map, then build the run.
func _launch() -> void:
	if screen == "loading":
		return
	screen = "loading"
	# A map card clicked just before OYNA must not fade the loading curtain back out.
	if map_dip != null and map_dip.is_valid():
		map_dip.kill()
	var info := WorldMaps.find(map_id)
	loading_label.text = (str(info.name).to_upper() + "\n") if mode == "survival" else ""
	loading_label.text += "YÜKLENİYOR"
	var dip := create_tween()
	dip.set_parallel(true)
	dip.tween_property(fader, "color:a", 1.0, 0.22)
	dip.tween_property(loading_label, "modulate:a", 1.0, 0.22)
	await dip.finished
	await get_tree().process_frame
	await get_tree().process_frame
	var prime := DisplayServer.get_name() != "headless"
	_start(prime)
	if prime:
		var was_paused:=get_tree().paused
		get_tree().paused=true
		await preload("res://game/prime26.gd").prepare(run,loading_label,str(info.name) if mode=="survival" else "Brassfall")
		get_tree().paused=was_paused
		screen="run"
		_reveal_arena()


func _start(preparing:=false) -> void:
	_clear_page()
	screen = "loading" if preparing else "run"
	_free_backdrop()
	_music(false)
	run = Run.new()
	run.cinema.quality = clampi(int(settings.quality), 0, 2)
	run.cinema.enabled = bool(settings.camera)
	run.weather_enabled = bool(settings.weather)
	run.music.percussion_enabled = bool(settings.percussion)
	run.second_pulse.enabled = bool(settings.pulse)
	run.nemesis_enabled = bool(settings.nemesis)
	run.echo_trail.enabled = bool(settings.echo)
	run.crowd_tactics = bool(settings.tactics)
	run.mode = mode
	run.team_size = team_size if mode == "survival" else 1
	run.evacuation = evacuation and mode == "survival"
	run.events_enabled = bool(settings.events19)
	run.scenery_enabled = bool(settings.break19)
	run.senses.enabled = bool(settings.sense19) and mode == "survival"
	run.boss19.enabled = bool(settings.boss19) and mode == "survival"
	if run.evacuation:
		run.nemesis_enabled = false
		run.second_pulse.enabled = false
	if mode == "survival" and not run.evacuation:
		run.wave = start_wave
		run.final_wave = mini(Survival.MAX_WAVE, start_wave + wave_count - 1) if wave_count > 0 else Survival.MAX_WAVE
	run.chapter_index = selected
	run.map_id = map_id
	run.process_mode = Node.PROCESS_MODE_PAUSABLE
	run.finished.connect(_finish, CONNECT_DEFERRED | CONNECT_ONE_SHOT)
	add_child(run)
	if not preparing: _reveal_arena()


func _reveal_arena() -> void:
	if fader.color.a > 0.0:
		var reveal := create_tween()
		reveal.set_parallel(true)
		reveal.tween_property(fader, "color:a", 0.0, 0.6).set_delay(0.1)
		reveal.tween_property(loading_label, "modulate:a", 0.0, 0.3)


func _pause() -> void:
	if is_instance_valid(run):
		run.cinema.stop()
	# Perk cards give way to the pause menu; the choice stays banked.
	if is_instance_valid(run) and run.has_method("close_perks_now"):
		run.call("close_perks_now")
	game_paused = true
	get_tree().paused = true
	_page("pause", "BRASSFALL", "Duraklatıldı")
	_button("Devam et", _resume)
	_button("Harita seçimine dön", func():
		_remove_run()
		_home())
	_button("Koşuyu bitir" if mode == "survival" else "Bölümden çık", _leave)

func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and screen=="run" and is_instance_valid(run) and not game_paused and not run.get("ended"):
		_pause()

func _resume() -> void:
	_clear_page()
	screen = "run"
	get_tree().paused = false
	game_paused = false

func _leave() -> void:
	if mode == "survival":
		_finish(false, int(run.get("score")), int(run.get("wave")))
	else:
		_remove_run()
		_home()

func _remove_run() -> void:
	if is_instance_valid(run):
		remove_child(run)
		run.queue_free()
	run = null
	get_tree().paused = false
	game_paused = false

func _finish(victory: bool, score: int, wave: int) -> void:
	if not is_instance_valid(run): return
	last_stats = run.call("stats") if run.has_method("stats") else {}
	var best := 0
	for entry: Dictionary in Survival.leaderboard():
		best = maxi(best, int(entry.score))
	var evac_run: bool = run.evacuation
	var sos_ok: bool = evac_run and run.evac.rescued
	var ranked: bool = mode == "survival" and not evac_run and run.team_size == 1
	if mode=="survival":
		if ranked: Survival.record(score,wave)
	elif victory:
		unlocked = maxi(unlocked,mini(selected+1,chapters.size()-1))
		completed = completed or selected==chapters.size()-1
		var config := ConfigFile.new()
		config.set_value("campaign","unlocked",unlocked)
		config.set_value("campaign","completed",completed)
		if config.save(PROGRESS)!=OK: push_warning("Bölüm ilerlemesi kaydedilemedi")
	_remove_run()
	_page("result", "BRASSFALL  ·  " + str(last_stats.get("map", "")), ("Tahliye tamamlandı" if evac_run else "Alan temiz") if victory else "Koşu sona erdi")
	# The entire report must fit the 960 x 540 canvas. Otherwise focusing
	# replay scrolls the heading and the points out of view.
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	if evac_run and victory:
		_text("SOS çağrısına yetiştin. Ekip güvende." if sos_ok else "Ekip helikoptere ulaştı.", 17, GOLD)
	var headline := HBoxContainer.new()
	headline.add_theme_constant_override("separation", 16)
	column.add_child(headline)
	var total := _result_label(headline, "0", 44, GOLD)
	total.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	total.add_theme_font_override("font", title_font)
	var count_up := total.create_tween()
	count_up.tween_method(func(value: float): total.text = "%d puan" % roundi(value), 0.0, float(score), 1.2).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if ranked and score > best and score > 0:
		var record := _result_label(headline, "YENİ REKOR!", 20, Color("#ff7a52"))
		record.add_theme_font_override("font", UiTheme.spaced(800, 2))
		var flash := record.create_tween().set_loops(4)
		flash.tween_property(record, "modulate:a", 0.35, 0.25)
		flash.tween_property(record, "modulate:a", 1.0, 0.25)
	if int(last_stats.get("level", 0)) > 0:
		_result_label(headline, "SEVİYE  %d" % int(last_stats.level), 19, GOLD)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	column.add_child(grid)
	var shots := int(last_stats.get("shots", 0))
	var seconds := int(last_stats.get("time", 0.0))
	var rows := [["AŞAMA" if evac_run else "DALGA", str(wave)], ["LEŞ", str(last_stats.get("kills", 0))], ["KAFADAN VURUŞ", str(last_stats.get("headshots", 0))],
		["İSABET", "%d%%" % roundi(100.0 * minf(1.0, float(last_stats.get("hits", 0)) / maxf(1.0, shots))) if shots > 0 else "-"],
		["EN İYİ KOMBO", "×%d" % int(last_stats.get("best_combo", 0))], ["SÜRE", "%d:%02d" % [seconds / 60, seconds % 60]]]
	for pair: Array in rows:
		var cell := PanelContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(cell)
		var stat := HBoxContainer.new()
		cell.add_child(stat)
		var key := _result_label(stat, str(pair[0]), 14, MUTED)
		key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_result_label(stat, str(pair[1]), 22, CREAM)
	_result_perks(last_stats.get("perks", {}))
	column.add_child(HSeparator.new())
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	column.add_child(actions)
	for entry: Array in [["Yeniden oyna", _launch], ["Harita seçimi", _home], ["Çıkış", get_tree().quit]]:
		var action := _button(entry[0], entry[1], false, actions)
		action.alignment = HORIZONTAL_ALIGNMENT_CENTER
		action.custom_minimum_size.y = 44
		action.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	first_button.add_theme_stylebox_override("normal", UiTheme.box(Color("#663b1b"), GOLD, 1, 4))


func _result_label(parent: Control, value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _result_perks(chosen: Dictionary) -> void:
	if chosen.is_empty():
		return
	# 13 badges per line, with room for all 20 upgrades on two lines.
	var badges := HFlowContainer.new()
	badges.add_theme_constant_override("h_separation", 8)
	badges.add_theme_constant_override("v_separation", 6)
	column.add_child(badges)
	for perk: Dictionary in Perks.PERKS:
		var id := str(perk.id)
		var rank := int(chosen.get(id, 0))
		if rank <= 0:
			continue
		var badge := Control.new()
		badge.custom_minimum_size = Vector2(44, 44)
		badge.tooltip_text = str(perk.name)
		badges.add_child(badge)
		var tint := Perks.color(id)
		badge.draw.connect(func():
			var box := Rect2(Vector2.ONE, badge.size - Vector2.ONE * 2)
			badge.draw_rect(box, Color(0.05, 0.07, 0.07, 0.9))
			badge.draw_rect(box, Color(tint, 0.6), false, 1.0)
			PerkIcons.draw(badge, id, box.get_center(), 15.0, tint))
		if int(perk.max) > 1:
			var number := _result_label(badge, str(rank), 13, CREAM)
			number.mouse_filter = Control.MOUSE_FILTER_IGNORE
			number.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
			number.position -= Vector2(4, 2)


func _scores() -> void:
	_page("scores","HAYATTA KALMA / BU CİHAZ","Skor tablosu")
	var scores := Survival.leaderboard()
	if scores.is_empty(): _text("İlk skor için Hayatta Kalma modunda bir koşu tamamla.")
	for i in scores.size():
		var entry: Dictionary = scores[i]
		var line := _text("%02d     %d puan     ·     Dalga %d" % [i+1,entry.score,entry.wave], 20 if i < 3 else 18, GOLD if i == 0 else CREAM)
		if i == 0:
			line.add_theme_font_override("font", UiTheme.spaced(700, 2))
	_button("Hayatta kal", _home)
	_button("Ana menü", _home)


func _switch(key: String, caption: String) -> void:
	var toggle := CheckButton.new()
	toggle.text = caption
	toggle.button_pressed = bool(settings[key])
	toggle.toggled.connect(func(on: bool):
		settings[key] = on
		_save_settings())
	column.add_child(toggle)


func _settings() -> void:
	_page("settings", "BRASSFALL", "Ayarlar")
	var presets := OptionButton.new()
	for title in ["Performans", "Dengeli", "Ultra  ·  4× MSAA"]:
		presets.add_item(title)
	presets.selected = clampi(int(settings.quality), 0, 2)
	presets.item_selected.connect(func(index: int):
		settings.quality = index
		_save_settings())
	_text("GÖRÜNTÜ", 16, GOLD)
	column.add_child(presets)
	_text("Performans modunda temas gölgeleri korunur. Dinamik gölgeler, renk filtresi ve hava geçişleri kapanır.", 14, MUTED)
	var full := CheckButton.new()
	full.text = "Tam ekran"
	full.button_pressed = bool(settings.fullscreen)
	full.toggled.connect(func(on: bool):
		settings.fullscreen = on
		_apply_settings()
		_save_settings())
	column.add_child(full)
	var sync := CheckButton.new()
	sync.text = "Dikey eşitleme (VSync)"
	sync.button_pressed = bool(settings.vsync)
	sync.toggled.connect(func(on: bool):
		settings.vsync = on
		_apply_settings()
		_save_settings())
	column.add_child(sync)
	var rate_row := HBoxContainer.new()
	column.add_child(rate_row)
	var rate_label := Label.new()
	rate_label.text = "Kare sınırı"
	rate_label.custom_minimum_size.x = 230
	rate_row.add_child(rate_label)
	var rate := OptionButton.new()
	for choice: int in FPS_CHOICES:
		rate.add_item("Sınırsız" if choice == 0 else "%d FPS" % choice)
	rate.selected = maxi(0, FPS_CHOICES.find(int(settings.fps)))
	rate.item_selected.connect(func(index: int):
		settings.fps = FPS_CHOICES[index]
		_apply_settings()
		_save_settings())
	rate_row.add_child(rate)
	var volume_row := HBoxContainer.new()
	column.add_child(volume_row)
	var volume_label := Label.new()
	volume_label.text = "Ses düzeyi"
	volume_label.custom_minimum_size.x = 230
	volume_row.add_child(volume_label)
	var volume := HSlider.new()
	volume.min_value = 0.0
	volume.max_value = 1.0
	volume.step = 0.05
	volume.value = float(settings.volume)
	volume.custom_minimum_size.x = 220
	volume.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	volume.value_changed.connect(func(value: float):
		settings.volume = value
		_apply_volume())
	volume.drag_ended.connect(func(_changed: bool): _save_settings())
	volume_row.add_child(volume)
	_switch("percussion", "Müzikte dinamik ritim")
	_text("HAYATTA KALMA", 16, GOLD)
	_switch("events19", "Haritaya özgü olaylar ve ikmal")
	_switch("sense19", "Görüş, ses ve iz sürme")
	_switch("boss19", "Her beş dalgada bir lider")
	_switch("break19", "Çevre hasarı ve ayak izleri")
	_switch("camera", "Son düşman kamerası  ·  Atlamak için bir tuşa bas")
	_switch("weather", "Rüzgâr ve çevre olayları")
	_switch("pulse", "İkinci Nabız  ·  Her 10 dalgada bir")
	_switch("nemesis", "İntikam  ·  Seni düşüren enfekte geri dönsün")
	_switch("echo", "Hayalet  ·  Mermi zamanı bitince H")
	_switch("tactics", "Sürü taktikleri  ·  Kuşatma ve devler")
	_button("Geri", _home)

func _credits() -> void:
	_page("credits", "BRASSFALL", "Motor ve lisanslar")
	_button("Ana menü", _home)
	if ResourceLoader.exists("res://game/art/hero_mocap.glb"):
		_text("Oyuncu hareketleri · Rifle Starter, MoCap Online", 17, GOLD)
	if ResourceLoader.exists("res://game/art/zombie_mocap.glb"):
		_text("Zombi hareketleri · Zombie Starter, MoCap Online", 17, GOLD)
	_text(Engine.get_license_text(), 14)
	var licenses := Engine.get_license_info()
	for component: Dictionary in Engine.get_copyright_info():
		_text(str(component.name), 17, GOLD)
		for part: Dictionary in component.parts:
			_text("\n".join(part.copyright) + "\n" + str(part.license), 13)
	for key: String in licenses:
		_text(key, 16, GOLD)
		_text(licenses[key], 13)
