extends Node3D
## Generates the placeholder city arena at runtime: ground, boundary walls and
## a ring of blocky buildings. Buildings block the boss beam, so they act as
## cover. Change `seed_value` for a different layout.

@export var arena_size := 320.0
@export var clear_radius := 55.0
@export var grid_step := 22.0
@export_range(0.0, 1.0) var building_chance := 0.55
@export var min_height := 12.0
@export var max_height := 60.0
@export var seed_value := 2015
## Keep this much space free around power pylons.
@export var pylon_clearance := 14.0


func _ready() -> void:
	_build_ground()
	_build_walls()
	_build_buildings()


func _build_ground() -> void:
	var body := StaticBody3D.new()
	body.name = "Ground"
	body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(arena_size, 2.0, arena_size)
	shape.shape = box
	shape.position.y = -1.0
	body.add_child(shape)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.16, 0.16, 0.17)
	mat.roughness = 0.95
	var plane := PlaneMesh.new()
	plane.size = Vector2(arena_size, arena_size)
	plane.material = mat
	var mesh := MeshInstance3D.new()
	mesh.mesh = plane
	body.add_child(mesh)

	# Simple road grid lines for scale reference.
	var line_mat := StandardMaterial3D.new()
	line_mat.albedo_color = Color(0.85, 0.65, 0.15)
	line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var half := arena_size * 0.5
	var x := -half
	while x <= half:
		for horizontal in [true, false]:
			var strip := PlaneMesh.new()
			strip.size = Vector2(0.4, arena_size) if horizontal else Vector2(arena_size, 0.4)
			strip.material = line_mat
			var m := MeshInstance3D.new()
			m.mesh = strip
			m.position = Vector3(x, 0.02, 0.0) if horizontal else Vector3(0.0, 0.02, x)
			body.add_child(m)
		x += grid_step * 2.0
	add_child(body)


func _build_walls() -> void:
	var half := arena_size * 0.5
	for i in 4:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		var horizontal := i < 2
		box.size = Vector3(arena_size, 200.0, 2.0) if horizontal else Vector3(2.0, 200.0, arena_size)
		shape.shape = box
		body.add_child(shape)
		var sign_dir := 1.0 if i % 2 == 0 else -1.0
		body.position = Vector3(0.0, 100.0, half * sign_dir) if horizontal else Vector3(half * sign_dir, 100.0, 0.0)
		add_child(body)


func _build_buildings() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var pylons: Array[Vector3] = []
	for p in get_tree().get_nodes_in_group("power_pylon"):
		pylons.append((p as Node3D).global_position)
	# (power_pylon.tscn puts its root in this group in the scene file itself,
	# so the group is filled before any _ready() runs.)

	var materials: Array[StandardMaterial3D] = []
	for c in [Color(0.22, 0.23, 0.27), Color(0.3, 0.3, 0.33), Color(0.18, 0.2, 0.22)]:
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.8
		materials.append(m)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(1.0, 0.5, 0.1)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.45, 0.05)
	glow.emission_energy_multiplier = 2.0

	var half := arena_size * 0.5 - grid_step
	var gx := -half
	while gx <= half:
		var gz := -half
		while gz <= half:
			var pos := Vector3(gx + rng.randf_range(-4.0, 4.0), 0.0, gz + rng.randf_range(-4.0, 4.0))
			var keep := rng.randf() < building_chance and Vector2(pos.x, pos.z).length() > clear_radius
			for py in pylons:
				if Vector2(pos.x - py.x, pos.z - py.z).length() < pylon_clearance:
					keep = false
			if keep:
				_add_building(rng, pos, materials[rng.randi() % materials.size()], glow)
			gz += grid_step
		gx += grid_step


func _add_building(rng: RandomNumberGenerator, pos: Vector3, mat: Material, glow: Material) -> void:
	var size := Vector3(rng.randf_range(8.0, 14.0), rng.randf_range(min_height, max_height), rng.randf_range(8.0, 14.0))
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.position = pos
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position.y = size.y * 0.5
	body.add_child(shape)
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.position.y = size.y * 0.5
	body.add_child(visual)
	# Warning light on the roof.
	var light_mesh := BoxMesh.new()
	light_mesh.size = Vector3(1.0, 0.6, 1.0)
	light_mesh.material = glow
	var lamp := MeshInstance3D.new()
	lamp.mesh = light_mesh
	lamp.position.y = size.y + 0.3
	body.add_child(lamp)
	add_child(body)
