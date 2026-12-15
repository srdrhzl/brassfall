extends SceneTree
## Run only with an isolated APPDATA and a fresh test profile.
const Maps := preload("res://game/world_maps.gd")
const Menu := preload("res://game/main.gd")
const RETIRED := ["classic", "dust", "harbor", "forest", "snow", "night", "olive", "canyon"]
var checks := 0
var failures := 0


func _initialize() -> void:
	_test.call_deferred()


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		printerr("FAIL ", label)


func _test() -> void:
	if FileAccess.file_exists(Menu.SETTINGS):
		printerr("Map selection test requires an empty test profile.")
		quit(2)
		return
	check(Maps.ids() == PackedStringArray(["grove", "frost"]), "only the two surviving arenas")
	check(Maps.DEFAULT == "grove", "new profile defaults to grove")
	for id: String in RETIRED + ["", "unknown"]:
		check(Maps.find(id).id == Maps.DEFAULT, "fallback for " + id)
	var cfg := ConfigFile.new()
	cfg.set_value("survival", "map", "night")
	cfg.set_value("survival", "start_wave", 3)
	cfg.set_value("settings", "blackout", true)
	check(cfg.save(Menu.SETTINGS) == OK, "prepare legacy settings")
	var menu := Menu.new()
	root.add_child(menu)
	await process_frame
	check(await _scenario(menu), "selection and launch scenario completed")
	menu._remove_run()
	menu.queue_free()
	await process_frame
	await create_timer(0.35).timeout
	print("MAP_SELECTION_DONE checks=%d fails=%d" % [checks, failures])
	quit(1 if failures else 0)


func _scenario(menu: Menu) -> bool:
	check(menu.map_id == "grove" and menu.backdrop_id == "grove", "old save opens grove")
	check(menu.start_wave == 3 and not menu.settings.has("blackout"), "keep wave, drop obsolete option")
	check(menu.map_cards.size() == 2 and menu.map_cards.has_all(["grove", "frost"]), "exactly two cards")
	check(menu.map_cards.grove.button_pressed and menu.backdrop.has_node("LostGuardian"), "default selected")
	menu.map_cards.frost.button_pressed = true
	await create_timer(0.75).timeout
	check(menu.map_id == "frost" and menu.backdrop.has_node("FrostRampart"), "second card opens frost")
	check(menu.map_info_name.text == "Ayaz Surları" and not menu.map_cards.grove.button_pressed, "label and selection")
	menu.map_id = "grove"
	menu._load_settings()
	check(menu.map_id == "frost" and menu.start_wave == 3, "saved frost selection preserved")
	menu._choose_map("classic")
	await create_timer(0.75).timeout
	check(menu.map_id == "grove" and menu.map_cards.grove.button_pressed, "retired selection normalized")
	menu._show_backdrop("dust")
	check(menu.backdrop_id == "grove" and menu.backdrop.has_node("LostGuardian"), "stale preview normalized")
	menu.map_cards.frost.button_pressed = true
	await menu._launch()
	await create_timer(0.7).timeout
	check(menu.run.map_info.id == "frost" and menu.run.map_id == "frost", "immediate launch on frost")
	check(not is_instance_valid(menu.backdrop) and menu.run.camera.is_current(), "no late preview after launch")
	menu._remove_run()
	await process_frame
	menu._home()
	check(menu.backdrop_id == "frost" and menu.map_cards.frost.button_pressed, "return to chosen card")
	menu.map_id = "harbor"
	menu._start()
	check(menu.run.map_info.id == "grove" and menu.run.map_id == "grove" and menu.run.world == null, "stale launch uses grove")
	check(menu.run.has_node("LostGuardian") and menu.run.wave == 3, "default arena and wave")
	return true
