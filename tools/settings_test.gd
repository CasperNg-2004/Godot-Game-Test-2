extends SceneTree
## Headless test of the settings menu. Run with:
##   godot --headless --path . --script res://tools/settings_test.gd

const TEST_FILE := "user://settings_test.cfg"

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(cond: bool, label: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + label)
	if not cond:
		_failures += 1


func _press(key: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = key
		e.physical_keycode = key
		e.pressed = down
		Input.parse_input_event(e)
		await process_frame
		await process_frame


func _db(bus: StringName) -> float:
	return AudioServer.get_bus_volume_db(AudioServer.get_bus_index(bus))


func _load_main() -> Node:
	change_scene_to_file("res://scenes/main.tscn")
	await process_frame
	for i in 300:
		if current_scene != null:
			break
		await process_frame
	await process_frame
	return current_scene


func _run() -> void:
	# Never touch the player's own settings file.
	AudioSettings.path = TEST_FILE
	DirAccess.remove_absolute(TEST_FILE)

	var main := await _load_main()
	var menu: SettingsMenu = main.get_node("SettingsMenu")
	var player: Player = main.get_node("Player")
	_check(absf(_db(&"Music") + 13.979) < 0.01 and absf(_db(&"SFX") + 3.0) < 0.01, "first run keeps the default levels")

	await _press(KEY_ESCAPE)
	_check(menu.is_open and paused, "Esc opens the menu and pauses")
	var music: HSlider = menu._sliders[&"Music"]
	var sfx: HSlider = menu._sliders[&"SFX"]
	_check(music.value == 20.0 and sfx.value == 71.0, "sliders show the current levels (20%, 71%)")
	_check(absf(_db(&"SFX") + 3.0) < 0.01, "opening the menu changes no volume")

	player.plugged_pylon = null
	var batt := player.battery
	var pos := player.global_position
	await create_timer(0.5).timeout
	_check(player.battery == batt and player.global_position == pos, "battery and fight are frozen")

	await _press(KEY_RIGHT)
	_check(music.value == 21.0, "arrow keys move the focused slider")
	music.value = 50.0
	_check(absf(_db(&"Music") - linear_to_db(0.5)) < 0.01 and absf(_db(&"SFX") + 3.0) < 0.01, "music slider changes only music")
	sfx.value = 0.0
	_check(AudioServer.is_bus_mute(AudioServer.get_bus_index(&"SFX")), "0% is silent")
	sfx.value = 40.0
	_check(not AudioServer.is_bus_mute(AudioServer.get_bus_index(&"SFX")) and absf(_db(&"SFX") - linear_to_db(0.4)) < 0.01, "SFX slider changes SFX and unmutes")
	await create_timer(0.4).timeout
	_check(menu._preview.playing, "a sample plays after the SFX slider moves")
	_check(FileAccess.file_exists(TEST_FILE), "volumes are saved")

	await _press(KEY_ESCAPE)
	_check(not menu.is_open and not paused, "Esc closes the menu and resumes")
	await create_timer(0.3).timeout
	_check(player.battery < batt, "battery counts down again")

	# Pretend the game was restarted: default levels, then a fresh scene.
	AudioSettings.set_volume(&"Music", 1.0)
	AudioSettings.set_volume(&"SFX", 1.0)
	main = await _load_main()
	_check(absf(_db(&"Music") - linear_to_db(0.5)) < 0.01 and absf(_db(&"SFX") - linear_to_db(0.4)) < 0.01, "saved volumes come back next time")

	DirAccess.remove_absolute(TEST_FILE)
	print("SETTINGS TEST: %s" % ("OK" if _failures == 0 else "%d FAILURES" % _failures))
	quit(1 if _failures else 0)
