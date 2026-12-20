class_name CombatFx
extends RefCounted
## Shared "hit feel" helpers.
##
## hit_stop(): freezes the game for a moment when a blow lands, by setting
## Engine.time_scale close to 0. The timer that restores it ignores the time
## scale, so the freeze always lasts the given real time. Overlapping calls
## keep the longest freeze. The HUD uses real time for its animations, so it
## is not frozen.

## Time scale during a hit-stop (0 = full freeze, 0.03 = almost frozen).
const STOP_SCALE := 0.03

static var _stop_until_msec := 0
## Bumped by every freeze that extends the current one; only the timer of the
## latest freeze restores normal speed.
static var _generation := 0


static func hit_stop(tree: SceneTree, duration: float) -> void:
	if tree == null or duration <= 0.0:
		return
	var until := Time.get_ticks_msec() + int(duration * 1000.0)
	if Engine.time_scale < 1.0 and until <= _stop_until_msec:
		return  # a longer freeze is already running
	_stop_until_msec = until
	_generation += 1
	var gen := _generation
	Engine.time_scale = STOP_SCALE
	tree.create_timer(duration, true, false, true).timeout.connect(func() -> void:
		if gen == _generation:
			Engine.time_scale = 1.0)
