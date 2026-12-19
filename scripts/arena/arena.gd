extends Node3D
## Generates the placeholder city arena at runtime: ground, boundary walls and
## a dense city of destructible buildings (see building.gd), plus a skyline of
## background blocks outside the walls. Most buildings are lower than the mech
## so it feels giant; a few towers rise above it. Buildings block the boss
## beam, so they act as cover until something knocks them down. Change
## `seed_value` for a different layout.

@export var arena_size := 320.0
@export var clear_radius := 55.0
@export var grid_step := 15.0
@export_range(0.0, 1.0) var building_chance := 0.75
## Most buildings are low blocks between these heights (mech is ~9.5 m)...
@export var min_height := 3.0
@export var max_height := 11.0
## ...and this share of them become towers up to tower_max_height.
@export_range(0.0, 1.0) var tower_chance := 0.12
@export var tower_max_height := 40.0
## Background skyline blocks outside the walls (no collision, not destructible).
@export var skyline_count := 900
@export var skyline_depth := 260.0
@export var seed_value := 2015
## Keep this much space free around power pylons.
@export var pylon_clearance := 14.0


func _ready() -> void:
	_build_ground()
	_build_walls()
	_build_buildings()
	_build_skyline()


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
	mat.albedo_color = Color(0.3, 0.31, 0.33)
	mat.roughness = 0.95
	var plane := PlaneMesh.new()
	plane.size = Vector2(arena_size, arena_size)
	plane.material = mat
	var mesh := MeshInstance3D.new()
	mesh.mesh = plane
	body.add_child(mesh)

	# Simple road grid lines for scale reference.
	var line_mat := StandardMaterial3D.new()
	line_mat.albedo_color = Color(0.92, 0.92, 0.88)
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
	for c in [Color(0.55, 0.56, 0.6), Color(0.68, 0.64, 0.58), Color(0.45, 0.5, 0.56), Color(0.75, 0.74, 0.72)]:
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
			var pos := Vector3(gx + rng.randf_range(-2.5, 2.5), 0.0, gz + rng.randf_range(-2.5, 2.5))
			var keep := rng.randf() < building_chance and Vector2(pos.x, pos.z).length() > clear_radius
			for py in pylons:
				if Vector2(pos.x - py.x, pos.z - py.z).length() < pylon_clearance:
					keep = false
			if keep:
				_add_building(rng, pos, materials[rng.randi() % materials.size()], glow)
			gz += grid_step
		gx += grid_step


func _add_building(rng: RandomNumberGenerator, pos: Vector3, mat: StandardMaterial3D, glow: Material) -> void:
	var building := Building.new()
	var height := rng.randf_range(min_height, max_height)
	if rng.randf() < tower_chance:
		height = rng.randf_range(max_height, tower_max_height)
	building.size = Vector3(rng.randf_range(6.0, 11.0), height, rng.randf_range(6.0, 11.0))
	building.base_material = mat
	building.glow_material = glow
	building.position = pos
	add_child(building)


## Cheap background city outside the walls so the arena feels like part of a
## big city. One MultiMesh = one draw call for all blocks.
func _build_skyline() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 1
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.6, 0.63, 0.68)
	mat.roughness = 0.85
	box.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = box
	mm.instance_count = skyline_count
	var half := arena_size * 0.5
	for i in skyline_count:
		var p := Vector2.ZERO
		while true:  # pick a point in the band outside the walls
			p = Vector2(rng.randf_range(-half - skyline_depth, half + skyline_depth), rng.randf_range(-half - skyline_depth, half + skyline_depth))
			if absf(p.x) > half + 6.0 or absf(p.y) > half + 6.0:
				break
		var far := clampf((maxf(absf(p.x), absf(p.y)) - half) / skyline_depth, 0.0, 1.0)
		var h := rng.randf_range(6.0, 25.0) + far * rng.randf_range(0.0, 60.0)
		var size := Vector3(rng.randf_range(8.0, 18.0), h, rng.randf_range(8.0, 18.0))
		var xf := Transform3D(Basis.IDENTITY.scaled(size), Vector3(p.x, h * 0.5, p.y))
		mm.set_instance_transform(i, xf)
		var shade := rng.randf_range(0.8, 1.1)
		mm.set_instance_color(i, Color(shade, shade, shade * 1.03))
	mat.vertex_color_use_as_albedo = true
	var inst := MultiMeshInstance3D.new()
	inst.name = "Skyline"
	inst.multimesh = mm
	add_child(inst)
	# Ground under the skyline.
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.3, 0.31, 0.33)
	var plane := PlaneMesh.new()
	plane.size = Vector2(arena_size + skyline_depth * 2.0, arena_size + skyline_depth * 2.0)
	plane.material = gmat
	var ground := MeshInstance3D.new()
	ground.mesh = plane
	ground.position.y = -0.05
	add_child(ground)
