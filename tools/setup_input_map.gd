extends SceneTree
## One-off helper: writes the game's input actions into project.godot so they
## show up (and can be rebound) in Project > Project Settings > Input Map.
## Run with:  godot --headless --script res://tools/setup_input_map.gd

const KEY_ACTIONS := {
	"move_forward": KEY_W,
	"move_back": KEY_S,
	"move_left": KEY_A,
	"move_right": KEY_D,
	"dodge": KEY_SPACE,
	"block": KEY_SHIFT,
	"fire": KEY_F,
	"reload": KEY_R,
	"interact": KEY_E,
	"berserk": KEY_V,
	"restart": KEY_ENTER,
	"release_mouse": KEY_ESCAPE,
}

const MOUSE_ACTIONS := {
	"light_attack": MOUSE_BUTTON_LEFT,
	"heavy_attack": MOUSE_BUTTON_RIGHT,
}


func _init() -> void:
	for action: String in KEY_ACTIONS:
		var ev := InputEventKey.new()
		ev.physical_keycode = KEY_ACTIONS[action]
		ProjectSettings.set_setting("input/" + action, {"deadzone": 0.2, "events": [ev]})
	for action: String in MOUSE_ACTIONS:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_ACTIONS[action]
		ProjectSettings.set_setting("input/" + action, {"deadzone": 0.2, "events": [ev]})
	var err := ProjectSettings.save()
	print("Input map saved: ", error_string(err))
	quit()
