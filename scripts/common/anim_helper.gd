class_name AnimHelper
extends RefCounted
## Small helper so gameplay scripts can play animations on an imported model
## without knowing its exact node layout. Placeholder meshes have no
## AnimationPlayer, so every call is safely ignored until a real model is added.


## Finds the first AnimationPlayer anywhere under `root` (imported FBX scenes
## usually contain one).
static func find_animation_player(root: Node) -> AnimationPlayer:
	if root == null:
		return null
	if root is AnimationPlayer:
		return root
	for child in root.get_children():
		var found := find_animation_player(child)
		if found:
			return found
	return null


## Plays the animation mapped to `logical_name` (e.g. "run") if it exists.
## `name_map` maps logical names to the clip names inside the model.
## `duration` > 0 stretches or squeezes the clip to last exactly that long.
static func play(player: AnimationPlayer, name_map: Dictionary, logical_name: String, blend := 0.15, duration := 0.0) -> void:
	if player == null:
		return
	var clip: String = name_map.get(logical_name, logical_name)
	if clip.is_empty() or not player.has_animation(clip):
		return
	var speed := 1.0
	if duration > 0.0:
		speed = player.get_animation(clip).length / duration
	if duration <= 0.0 and player.assigned_animation == clip:
		# Already playing, or a one-shot clip that finished and holds its
		# last frame (e.g. block): leave it alone.
		if player.is_playing() or player.get_animation(clip).loop_mode == Animation.LOOP_NONE:
			return
	player.speed_scale = 1.0  # callers may raise it again (e.g. run speed)
	player.play(clip, blend, speed)
	if duration > 0.0:
		player.seek(0.0, true)


## True if `logical_name` maps to a clip the model actually has.
static func has(player: AnimationPlayer, name_map: Dictionary, logical_name: String) -> bool:
	if player == null:
		return false
	var clip: String = name_map.get(logical_name, logical_name)
	return not clip.is_empty() and player.has_animation(clip)
