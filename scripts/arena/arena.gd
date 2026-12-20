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
## Every this-many-th row of the building grid becomes a road (both ways).
@export var road_every := 3
@export var road_width := 9.0
@export var sidewalk_width := 2.0

@export_group("Tokyo-3 facilities")
@export var power_poles := true
## Metres between power poles along a road.
@export var pole_spacing := 15.0
## Armoured weapon towers (destructible, decorative: they do not shoot).
@export_range(0, 20) var weapon_buildings := 6
## Road crossings that get armoured barriers at their corners.
@export_range(0, 20) var barrier_crossings := 6
@export var train_track := true
@export_group("")

## Empty building slots (inside blocks, away from roads, plaza and pylons),
## filled by _build_buildings() and used for facilities.
var free_slots: Array[Vector3] = []
## Facade texture for the destructible buildings.
@export_file("*.png") var building_texture_path := "res://assets/textures/building.png"


func _ready() -> void:
	_build_ground()
	_build_walls()
	_build_buildings()
	_build_skyline()
	var facilities := CityFacilities.new()
	facilities.name = "Facilities"
	add_child(facilities)
	facilities.build(self)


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

	add_child(body)
	_build_roads()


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

	# Office-window facade texture. Triplanar mapping in the building's own
	# space keeps the windows the same size on every building, whatever its
	# size (one texture tile = about 12 m wide x 18 m tall). The colours are
	# light tints so the texture shows; damage still darkens them.
	var facade: Texture2D = load(building_texture_path) if ResourceLoader.exists(building_texture_path) else null
	var materials: Array[StandardMaterial3D] = []
	for c in [Color(1.0, 1.0, 1.0), Color(1.0, 0.94, 0.86), Color(0.86, 0.92, 1.0), Color(0.92, 0.92, 0.92)]:
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.6
		if facade:
			m.albedo_texture = facade
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(1.0 / 12.0, 1.0 / 18.0, 1.0 / 12.0)
		materials.append(m)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(1.0, 0.5, 0.1)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.45, 0.05)
	glow.emission_energy_multiplier = 2.0

	var half := arena_size * 0.5 - grid_step
	var gx := -half
	var ix := 0
	while gx <= half:
		var gz := -half
		var iz := 0
		while gz <= half:
			var pos := Vector3(gx + rng.randf_range(-2.5, 2.5), 0.0, gz + rng.randf_range(-2.5, 2.5))
			var keep := rng.randf() < building_chance and Vector2(pos.x, pos.z).length() > clear_radius
			for py in pylons:
				if Vector2(pos.x - py.x, pos.z - py.z).length() < pylon_clearance:
					keep = false
			# Roads run along every road_every-th row and column.
			var on_road := ix % road_every == 0 or iz % road_every == 0
			if on_road:
				keep = false
			elif not keep and Vector2(pos.x, pos.z).length() > clear_radius:
				var near_pylon := false
				for py in pylons:
					if Vector2(pos.x - py.x, pos.z - py.z).length() < pylon_clearance:
						near_pylon = true
				if not near_pylon:
					free_slots.append(Vector3(gx, 0.0, gz))
			if keep:
				_add_building(rng, pos, materials[rng.randi() % materials.size()], glow)
			gz += grid_step
			iz += 1
		gx += grid_step
		ix += 1


## Road centre lines (same on X and Z): every `road_every`-th row of the
## building grid is a road instead of buildings.
func road_positions() -> Array[float]:
	var out: Array[float] = []
	var half := arena_size * 0.5 - grid_step
	var g := -half
	var i := 0
	while g <= half + 0.01:
		if i % road_every == 0:
			out.append(g)
		g += grid_step
		i += 1
	return out


## Asphalt roads with dashed centre lines, edge lines and raised sidewalks.
## Visual only (no collision), so they never block the mechs or the boss.
## Sidewalks and markings stop at crossings.
func _build_roads() -> void:
	var roads := road_positions()
	var half := arena_size * 0.5
	var road_half := road_width * 0.5
	var corridor_half := road_half + sidewalk_width

	var asphalt := StandardMaterial3D.new()
	asphalt.albedo_color = Color(0.13, 0.13, 0.14)
	asphalt.roughness = 0.9
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.95, 0.95, 0.9)
	paint.roughness = 0.7
	var yellow := StandardMaterial3D.new()
	yellow.albedo_color = Color(0.95, 0.75, 0.15)
	yellow.roughness = 0.7
	var curb := StandardMaterial3D.new()
	curb.albedo_color = Color(0.62, 0.62, 0.6)
	curb.roughness = 0.85

	var root := Node3D.new()
	root.name = "Roads"
	add_child(root)

	# Asphalt strips across the whole arena (crossings simply overlap).
	for r in roads:
		for along_x in [true, false]:
			var strip := PlaneMesh.new()
			strip.size = Vector2(arena_size, road_width) if along_x else Vector2(road_width, arena_size)
			strip.material = asphalt
			var m := MeshInstance3D.new()
			m.mesh = strip
			m.position = Vector3(0.0, 0.03, r) if along_x else Vector3(r, 0.03, 0.0)
			root.add_child(m)

	# Stretches between crossings (and the arena walls) along one road.
	var bounds: Array[Vector2] = []
	var prev := -half
	for r in roads:
		bounds.append(Vector2(prev, r - corridor_half))
		prev = r + corridor_half
	bounds.append(Vector2(prev, half))

	var dash := BoxMesh.new()
	dash.size = Vector3(3.0, 0.02, 0.3)
	dash.material = yellow
	var edge := BoxMesh.new()
	edge.size = Vector3(1.0, 0.02, 0.25)
	edge.material = paint
	var walk := BoxMesh.new()
	walk.size = Vector3(1.0, 0.25, sidewalk_width)
	walk.material = curb

	var dashes: Array[Transform3D] = []
	var edges: Array[Transform3D] = []
	var walks: Array[Transform3D] = []
	for r in roads:
		for along_x in [true, false]:
			var rot := Basis.IDENTITY if along_x else Basis(Vector3.UP, PI / 2.0)
			for b in bounds:
				var length := b.y - b.x
				if length <= 1.0:
					continue
				var mid := (b.x + b.y) * 0.5
				# Dashed centre line: 3 m dash, 3 m gap.
				var d := b.x + 2.0
				while d + 1.5 < b.y:
					dashes.append(_road_xf(rot, along_x, d + 1.5, r, 0.05, Vector3.ONE))
					d += 6.0
				for side in [-1.0, 1.0]:
					edges.append(_road_xf(rot, along_x, mid, r + side * (road_half - 0.5), 0.05, Vector3(length, 1.0, 1.0)))
					walks.append(_road_xf(rot, along_x, mid, r + side * (road_half + sidewalk_width * 0.5), 0.125, Vector3(length, 1.0, 1.0)))
	_add_multimesh(root, dash, dashes)
	_add_multimesh(root, edge, edges)
	_add_multimesh(root, walk, walks)


## Transform for a piece lying along a road. `along` is the position along the
## road, `across` the road's centre coordinate (plus any sideways offset).
func _road_xf(rot: Basis, along_x: bool, along: float, across: float, y: float, scale_v: Vector3) -> Transform3D:
	var pos := Vector3(along, y, across) if along_x else Vector3(across, y, along)
	return Transform3D(rot * Basis.from_scale(scale_v), pos)


func _add_multimesh(parent: Node, mesh: Mesh, xforms: Array[Transform3D]) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)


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
