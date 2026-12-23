class_name Building
extends StaticBody3D
## A destructible city block. Player melee and rifle hit it through its Hurtbox;
## the boss's slam, beam and orbs call receive_hit() on it directly.
## Damage cracks it (darker, shakes); at 0 health it collapses into a few
## rubble chunks that settle and then freeze, so they cost almost nothing.
## Built in code by arena.gd: set `size`, `base_material` and `glow_material`
## before add_child().

signal destroyed(building: Building)

## Health = base + height * per_meter, so tall towers take longer to bring down.
const HEALTH_BASE := 60.0
const HEALTH_PER_METER := 2.0
## Rubble chunks per collapse. Higher looks better but costs performance.
const RUBBLE_CHUNKS := 6
## Seconds rubble can tumble before it is frozen in place.
const RUBBLE_SETTLE_TIME := 4.0
## Collapse sound. The file starts with 0.9 s of silence, which is skipped.
const CollapseSfx := preload("res://assets/audio/house-collapse.mp3")
const COLLAPSE_SFX_FROM := 0.9
## At most this many collapse sounds play at once (a slam can flatten a
## whole block; more would just be noise).
const MAX_COLLAPSE_SOUNDS := 3

static var _collapse_sounds := 0

var size := Vector3(10, 30, 10)
var base_material: StandardMaterial3D
var glow_material: Material
var max_health := 0.0
var health := 0.0
var is_destroyed := false

var _material: StandardMaterial3D
var _visual: MeshInstance3D
var _lamp: MeshInstance3D
var _shape: CollisionShape3D
var _hurtbox: Hurtbox
var _base_color := Color.GRAY


func _ready() -> void:
	add_to_group("building")
	collision_layer = 1
	collision_mask = 0
	max_health = HEALTH_BASE + size.y * HEALTH_PER_METER
	health = max_health

	var box := BoxShape3D.new()
	box.size = size
	_shape = CollisionShape3D.new()
	_shape.shape = box
	_shape.position.y = size.y * 0.5
	add_child(_shape)

	# Hurtbox so the player's melee hitbox (which looks for areas) can find it.
	_hurtbox = Hurtbox.new()
	_hurtbox.collision_layer = 8
	_hurtbox.collision_mask = 0
	_hurtbox.monitoring = false
	var hb_shape := CollisionShape3D.new()
	hb_shape.shape = box
	hb_shape.position.y = size.y * 0.5
	_hurtbox.add_child(hb_shape)
	add_child(_hurtbox)

	_material = base_material.duplicate() if base_material else StandardMaterial3D.new()
	_base_color = _material.albedo_color
	var mesh := BoxMesh.new()
	mesh.size = size
	_visual = MeshInstance3D.new()
	_visual.mesh = mesh
	_visual.material_override = _material
	_visual.position.y = size.y * 0.5
	add_child(_visual)

	var light_mesh := BoxMesh.new()
	light_mesh.size = Vector3(1.0, 0.6, 1.0)
	light_mesh.material = glow_material
	_lamp = MeshInstance3D.new()
	_lamp.mesh = light_mesh
	_lamp.position.y = size.y + 0.3
	add_child(_lamp)


## Called by Hurtbox (player) or directly by boss attacks.
## Returns 0 so smashing scenery does not fill the sync meter.
func receive_hit(amount: float, _multiplier := 1.0, _source: Node = null) -> float:
	if is_destroyed:
		return 0.0
	health -= amount
	var damage_ratio := 1.0 - clampf(health / max_health, 0.0, 1.0)
	# Darken as it takes damage, flash bright on each hit.
	var cracked := _base_color.darkened(damage_ratio * 0.6)
	_material.albedo_color = Color(1.0, 0.75, 0.5)
	create_tween().tween_property(_material, "albedo_color", cracked, 0.2)
	_shake()
	if health <= 0.0:
		_collapse()
	return 0.0


## Adds a piece of decoration (e.g. turrets on a weapon building). It is placed
## relative to the building's base centre and hides with the building when it
## collapses. Call after the building is in the tree.
func add_decoration(node: Node3D, base_offset: Vector3) -> void:
	_visual.add_child(node)
	node.position = base_offset - Vector3(0.0, size.y * 0.5, 0.0)


func _shake() -> void:
	var tween := create_tween()
	for i in 3:
		tween.tween_property(_visual, "position:x", randf_range(-0.4, 0.4), 0.04)
	tween.tween_property(_visual, "position:x", 0.0, 0.04)


func _collapse() -> void:
	is_destroyed = true
	remove_from_group("building")
	_shape.set_deferred("disabled", true)
	_hurtbox.queue_free()
	_visual.visible = false
	_lamp.visible = false
	_spawn_rubble()
	_play_collapse_sound()
	destroyed.emit(self)


func _play_collapse_sound() -> void:
	if _collapse_sounds >= MAX_COLLAPSE_SOUNDS:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = CollapseSfx
	p.bus = &"SFX"
	p.unit_size = 40.0
	p.max_distance = 600.0
	p.pitch_scale = randf_range(0.9, 1.1)
	add_child(p)
	p.position.y = size.y * 0.3
	_collapse_sounds += 1
	# Count down when the player leaves the tree, also if the level is freed
	# before the sound ends.
	p.tree_exiting.connect(func() -> void: _collapse_sounds -= 1)
	p.finished.connect(p.queue_free)
	p.play(COLLAPSE_SFX_FROM)


func _spawn_rubble() -> void:
	var rubble_mat := _material.duplicate() as StandardMaterial3D
	rubble_mat.albedo_color = _base_color.darkened(0.45)
	var pieces: Array[RigidBody3D] = []
	# Chunks start stacked where the building stood, so they tumble down.
	var chunk_h := size.y / RUBBLE_CHUNKS
	for i in RUBBLE_CHUNKS:
		var csize := Vector3(size.x * randf_range(0.45, 0.8), minf(chunk_h, 8.0), size.z * randf_range(0.45, 0.8))
		var body := RigidBody3D.new()
		# Layer 5 "debris": collides with the world and other debris only, so
		# rubble never traps the mechs and does not block the beam.
		body.collision_layer = 16
		body.collision_mask = 1 | 16
		body.mass = 50.0
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = csize
		shape.shape = box
		body.add_child(shape)
		var mesh := BoxMesh.new()
		mesh.size = csize
		mesh.material = rubble_mat
		var visual := MeshInstance3D.new()
		visual.mesh = mesh
		body.add_child(visual)
		add_child(body)
		body.position = Vector3(randf_range(-1.5, 1.5), chunk_h * (i + 0.5), randf_range(-1.5, 1.5))
		body.rotation = Vector3(randf_range(-0.3, 0.3), randf(), randf_range(-0.3, 0.3))
		body.linear_velocity = Vector3(randf_range(-6, 6), randf_range(0, 4), randf_range(-6, 6))
		body.angular_velocity = Vector3(randf_range(-2, 2), randf_range(-2, 2), randf_range(-2, 2))
		pieces.append(body)
	_spawn_dust()
	get_tree().create_timer(RUBBLE_SETTLE_TIME, false).timeout.connect(func() -> void:
		for p in pieces:
			if is_instance_valid(p):
				p.freeze = true
	)


func _spawn_dust() -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.6, 0.5, 0.45, 0.6)
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.material = mat
	var dust := MeshInstance3D.new()
	dust.mesh = mesh
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dust)
	dust.position.y = 3.0
	var r := maxf(size.x, size.z)
	var tween := dust.create_tween()
	tween.tween_property(dust, "scale", Vector3(r, r * 0.6, r), 0.6)
	tween.parallel().tween_property(mat, "albedo_color:a", 0.0, 1.5)
	tween.tween_callback(dust.queue_free)
