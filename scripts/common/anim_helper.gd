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
static func play(player: AnimationPlayer, name_map: Dictionary, logical_name: String, blend := 0.15) -> void:
	if player == null:
		return
	var clip: String = name_map.get(logical_name, logical_name)
	if clip.is_empty() or not player.has_animation(clip):
		return
	if player.current_animation == clip and player.is_playing():
		return
	player.play(clip, blend)
