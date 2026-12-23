class_name AudioSettings
## Player-facing volume settings. Reads and changes the volume of the audio
## buses in default_bus_layout.tres, and remembers the choice in a small file
## in the user data folder (%APPDATA%\Godot\app_userdata\ on Windows).
##
## Volumes here are 0..1 loudness fractions (0.2 = 20%), not decibels. Until
## the player moves a slider, the bus layout's own levels are used.

const MUSIC := &"Music"
const SFX := &"SFX"
const BUSES: Array[StringName] = [MUSIC, SFX]
const SECTION := "audio"

## A variable so that tests can point it away from the player's real file.
static var path := "user://settings.cfg"


static func get_volume(bus: StringName) -> float:
	var i := AudioServer.get_bus_index(bus)
	if i < 0 or AudioServer.is_bus_mute(i):
		return 0.0
	return clampf(db_to_linear(AudioServer.get_bus_volume_db(i)), 0.0, 1.0)


static func set_volume(bus: StringName, volume: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i < 0:
		push_warning("Audio bus '%s' not found" % bus)
		return
	volume = clampf(volume, 0.0, 1.0)
	# 0 is minus infinity in decibels, so silence is done with mute instead.
	AudioServer.set_bus_mute(i, volume <= 0.0)
	if volume > 0.0:
		AudioServer.set_bus_volume_db(i, linear_to_db(volume))


static func save_file() -> void:
	var cfg := ConfigFile.new()
	cfg.load(path)  # keep any other settings; a missing file is fine
	for bus in BUSES:
		cfg.set_value(SECTION, bus, get_volume(bus))
	var err := cfg.save(path)
	if err != OK:
		push_warning("Could not save settings: %s" % error_string(err))


static func load_file() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return  # first run: keep the bus layout's levels
	for bus in BUSES:
		var v: Variant = cfg.get_value(SECTION, bus, null)
		if v is float or v is int:
			set_volume(bus, v)
