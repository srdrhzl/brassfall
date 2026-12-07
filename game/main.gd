extends Node

const Assets = preload("res://game/asset_io.gd")

const Story = preload("res://game/story.gd")
const Survival = preload("res://game/survival.gd")
const Run = preload("res://game/run.gd")
const PROGRESS := "user://brassfall_story.cfg"
const CREAM := Color("#f6e8d1")
const GOLD := Color("#e3aa62")
var interface := CanvasLayer.new()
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
var start_wave := 1
var wave_count := 0
var game_paused := false

func _exit_tree() -> void:
	Input.set_custom_mouse_cursor(null)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var cursor := Assets.texture("res://game/art/pump_trial/aim_dot.png")
	if cursor:
		Input.set_custom_mouse_cursor(cursor, Input.CURSOR_ARROW, Vector2(8, 8))
	interface.layer = 10
	add_child(interface)
	chapters = Story.chapters()
	var save := ConfigFile.new()
	if save.load(PROGRESS) == OK:
		unlocked = clampi(int(save.get_value("campaign", "unlocked", 0)), 0, chapters.size()-1)
		completed = bool(save.get_value("campaign", "completed", false))
	_bind_inputs()
	mode = "survival"
	_home()

func _bind_inputs() -> void:
	var bindings := {
		"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"move_up": [KEY_W, KEY_UP], "move_down": [KEY_S, KEY_DOWN],
		"sprint": [KEY_SHIFT], "crouch": [KEY_CTRL],
		"aim_low": [], "aim_head": [], "aim_left": [], "aim_right": [], "aim_up": [], "aim_down": [],
		"fire": [KEY_SPACE], "reload": [KEY_R], "interact": [KEY_F],
		"switch_weapon": [KEY_TAB], "pause_game": [KEY_ESCAPE]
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
		"sprint":JOY_BUTTON_LEFT_SHOULDER, "aim_head":JOY_BUTTON_RIGHT_SHOULDER}
	for action: String in buttons:
		var button := InputEventJoypadButton.new()
		button.button_index = buttons[action]
		InputMap.action_add_event(action, button)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause_game") and is_instance_valid(run):
		get_viewport().set_input_as_handled()
		if game_paused: _resume()
		else: _pause()
	elif event.is_action_pressed("ui_cancel") and screen in ["chapters","scores","brief","credits"]:
		get_viewport().set_input_as_handled()
		_home()

func _clear_page() -> void:
	if is_instance_valid(page):
		interface.remove_child(page)
		page.queue_free()
	page = null
	first_button = null

func _page(id: String, kicker: String, title: String) -> void:
	_clear_page()
	screen = id
	var background := ColorRect.new()
	page = background
	background.color = Color("#181b18") if id != "pause" else Color(0.06,0.07,0.07,0.92)
	interface.add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if id == "home":
		var painting := TextureRect.new()
		painting.texture = Assets.texture("res://game/art/evacuation_road.jpg")
		painting.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		painting.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		painting.mouse_filter = Control.MOUSE_FILTER_IGNORE
		page.add_child(painting)
		painting.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var gradient := Gradient.new()
		gradient.colors = PackedColorArray([Color(0.04,0.06,0.06,0.95), Color(0.04,0.06,0.06,0.78), Color(0.04,0.06,0.06,0.16)])
		gradient.offsets = PackedFloat32Array([0, 0.45, 1])
		var wash := GradientTexture2D.new()
		wash.gradient = gradient
		wash.fill_from = Vector2.ZERO
		wash.fill_to = Vector2.RIGHT
		var veil := TextureRect.new()
		veil.texture = wash
		veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
		page.add_child(veil)
		veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scroll := ScrollContainer.new()
	page.add_child(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = 52
	scroll.offset_right = -52
	if id == "home": scroll.anchor_right = 0.75
	scroll.offset_top = 28
	scroll.offset_bottom = -24
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column = VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 7)
	scroll.add_child(column)
	_text(kicker, 14, GOLD)
	_text(title, 40, CREAM)
	column.add_child(HSeparator.new())

func _text(value: String, size: int = 18, color: Color = CREAM) -> void:
	var label := Label.new()
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	column.add_child(label)

func _button(title: String, callback: Callable, disabled := false) -> void:
	var button := Button.new()
	button.text = title
	button.disabled = disabled
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size.y = 38
	button.pressed.connect(callback)
	column.add_child(button)
	if not disabled and not is_instance_valid(first_button):
		first_button = button
		button.grab_focus()

func _home() -> void:
	mode = "survival"
	_page("home", "BRASSFALL", "Dalga seçimi")
	var start := _wave_picker("Başlangıç dalgası", start_wave, 1)
	var count := _wave_picker("Oynanacak dalga sayısı", wave_count, 0)
	var presets := HBoxContainer.new()
	column.add_child(presets)
	for value: int in [5, 10, 0]:
		var preset := Button.new()
		preset.text = "30. dalgaya kadar" if value == 0 else "%d dalga" % value
		preset.pressed.connect(count.set_value.bind(value))
		presets.add_child(preset)
	var summary := Label.new()
	column.add_child(summary)
	var update := func(_value: float):
		start_wave = int(start.value)
		count.max_value = Survival.MAX_WAVE - start_wave + 1
		wave_count = int(count.value)
		summary.text = "%d. dalgadan 30. dalgaya kadar" % start_wave if wave_count == 0 else "İlk dalga %d   ·   Son dalga %d" % [start_wave, start_wave + wave_count - 1]
	start.value_changed.connect(update)
	count.value_changed.connect(update)
	update.call(0)
	_button("Başlat", _start)
	_button("Hikâye bölümleri", _chapter_list)
	_button("Skor tablosu", _scores)
	_button("Jenerik", _credits)
	_button("Çıkış", get_tree().quit)


func _wave_picker(caption: String, initial: int, minimum: int) -> SpinBox:
	var row := HBoxContainer.new()
	column.add_child(row)
	var label := Label.new()
	label.text = caption
	label.custom_minimum_size.x = 205
	row.add_child(label)
	var picker := SpinBox.new()
	picker.min_value = minimum
	picker.max_value = Survival.MAX_WAVE
	picker.value = initial
	picker.update_on_text_changed = true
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
		_page("brief","BRASSFALL / SURVIVAL","Son nöbet")
		_text("Tek arenada dayanabildiğin kadar hayatta kal. Her dalgada yeni düşmanlar gelir. Düşmanları düşürerek ve dalgaları tamamlayarak puan kazanırsın.")
		_text("En iyi 10 koşu bu cihazın skor tablosuna kaydedilir.", 17, GOLD)
	_text("F / A silahı al veya hedefle etkileş · R / X doldur · Tab / Y silah değiştir · Esc / Menü duraklat", 15)
	_text("Shift / LB ile koş. Fareyle nişan al. Tekerlekle 1×–4× yakınlaştır veya uzaklaştır. R ile yeniden doldur. Kumandada sağ çubukla nişan alırken baş için RB, bacak için LT basılı tut.", 15)
	_button("Başlat", _start)
	_button("Geri", _home)

func _start() -> void:
	_clear_page()
	screen = "run"
	run = Run.new()
	run.mode = mode
	if mode == "survival":
		run.wave = start_wave
		run.final_wave = mini(Survival.MAX_WAVE, start_wave + wave_count - 1) if wave_count > 0 else Survival.MAX_WAVE
	run.chapter_index = selected
	run.process_mode = Node.PROCESS_MODE_PAUSABLE
	run.finished.connect(_finish, CONNECT_DEFERRED | CONNECT_ONE_SHOT)
	add_child(run)

func _pause() -> void:
	game_paused = true
	get_tree().paused = true
	_page("pause", "BRASSFALL", "Duraklatıldı")
	_button("Devam et", _resume)
	_button("Dalga seçimine dön", func():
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
	if mode=="survival":
		Survival.record(score,wave)
	elif victory:
		unlocked = maxi(unlocked,mini(selected+1,chapters.size()-1))
		completed = completed or selected==chapters.size()-1
		var config := ConfigFile.new()
		config.set_value("campaign","unlocked",unlocked)
		config.set_value("campaign","completed",completed)
		if config.save(PROGRESS)!=OK: push_warning("Bölüm ilerlemesi kaydedilemedi")
	_remove_run()
	_page("result", "BRASSFALL", "Alan temiz" if victory else "Koşu sona erdi")
	_text("%d puan   ·   Dalga %d" % [score,wave], 26, GOLD)
	_button("Yeniden oyna", _start)
	_button("Dalga seçimi", _home)
	_button("Çıkış", get_tree().quit)


func _scores() -> void:
	_page("scores","SURVIVAL / BU CİHAZ","Skor tablosu")
	var scores := Survival.leaderboard()
	if scores.is_empty(): _text("İlk skor için Survival modunda bir koşu tamamla.")
	for i in scores.size():
		var entry: Dictionary = scores[i]
		_text("%02d     %d puan     ·     Dalga %d" % [i+1,entry.score,entry.wave], 18)
	_button("Survival oyna", _brief.bind("survival",0))
	_button("Ana menü", _home)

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

