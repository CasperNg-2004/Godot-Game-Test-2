extends SceneTree
## One-off helper: writes the game's input actions into project.godot so they
## show up (and can be rebound) in Project > Project Settings > Input Map.
## Run with:  godot --headless --script res://tools/setup_input_map.gd

const KEY_ACTIONS := {
	"move_forward": KEY_W,
	"move_back": KEY_S,
	"move_left": KEY_A,
	"move_right": KEY_D,
	"jump": KEY_SPACE,
	"sprint": KEY_SHIFT,  # hold to sprint
	"block": KEY_E,
	"reload": KEY_R,
	"interact": KEY_F,  # power cable
	"berserk": KEY_Q,
	"restart": KEY_ENTER,
	"release_mouse": KEY_ESCAPE,
}

const MOUSE_ACTIONS := {
	"attack": MOUSE_BUTTON_LEFT,
	"switch_weapon": MOUSE_BUTTON_RIGHT,
}

## Old actions replaced by the ones above.
const REMOVED := ["fire", "light_attack", "heavy_attack", "dodge"]


func _init() -> void:
	for action: String in REMOVED:
		if ProjectSettings.has_setting("input/" + action):
			ProjectSettings.clear("input/" + action)
	for action: String in KEY_ACTIONS:
		var ev := InputEventKey.new()
		ev.device = -1  # all devices
		ev.physical_keycode = KEY_ACTIONS[action]
		ProjectSettings.set_setting("input/" + action, {"deadzone": 0.2, "events": [ev]})
	for action: String in MOUSE_ACTIONS:
		var ev := InputEventMouseButton.new()
		ev.device = -1
		ev.button_index = MOUSE_ACTIONS[action]
		ProjectSettings.set_setting("input/" + action, {"deadzone": 0.2, "events": [ev]})
	var err := ProjectSettings.save()
	print("Input map saved: ", error_string(err))
	quit()
