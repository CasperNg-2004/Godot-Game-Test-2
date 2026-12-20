class_name CityFacilities
extends Node3D
## Tokyo-3 style city details, built in code by arena.gd after the roads and
## buildings. Settings live on the Arena node (group "Tokyo-3 facilities"):
##  - Power poles with sagging cables along the roads (visual only). Dark grey
##    with no lamp, so they do not look like the glowing umbilical pylons.
##  - Weapon buildings: armoured towers with missile pods and a gun turret.
##    Destructible like other buildings; decorative, they do not shoot.
##  - Armoured barriers at the corners of some road crossings. Solid (they
##    block movement and the boss beam) but the lanes stay open.
##  - A train track (rails and sleepers) along the city's south edge.
## Many copies use MultiMesh, so each facility type costs only a few draw calls.

const POLE_HEIGHT := 7.0
const CABLE_SAG := 0.9
const CABLE_SEGMENTS := 8
## Barriers and weapon towers keep this far from power pylons so the way to a
## pylon is never blocked.
const PYLON_KEEP_OUT := 28.0

var _arena: Node3D
var _pylons: Array[Vector3] = []


func build(arena: Node3D) -> void:
	_arena = arena
	for p in get_tree().get_nodes_in_group("power_pylon"):
		_pylons.append((p as Node3D).global_position)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(arena.seed_value) + 77
	if arena.power_poles:
		_build_power_poles()
	if arena.weapon_buildings > 0:
		_build_weapon_buildings(rng)
	if arena.barrier_crossings > 0:
		_build_barriers(rng)
	if arena.train_track:
		_build_train_track()


func _near_pylon(pos: Vector3, dist: float) -> bool:
	for py in _pylons:
		if Vector2(pos.x - py.x, pos.z - py.z).length() < dist:
			return true
	return false


func _mat(color: Color, rough := 0.8, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m


func _multimesh(mesh: Mesh, xforms: Array[Transform3D], shadows := true) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	if not shadows:
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)
	return inst


# ----------------------------------------------------------- power poles ---

func _build_power_poles() -> void:
	var roads: Array[float] = _arena.road_positions()
	var half: float = _arena.arena_size * 0.5
	var road_half: float = _arena.road_width * 0.5
	var walk: float = _arena.sidewalk_width
	var corridor := road_half + walk
	# Poles stand on one sidewalk of every road (the +side), in the stretches
	# between crossings, so cables never cross a road.
	var poles: Array[Transform3D] = []
	var arms: Array[Transform3D] = []
	var verts := PackedVector3Array()
	for r in roads:
		for along_x in [true, false]:
			var prev := -half
			var stops: Array[float] = []
			for r2 in roads:
				stops.append(r2)
			stops.append(half + corridor)
			for stop in stops:
				var a := prev + 3.0
				var b: float = stop - corridor - 3.0
				prev = stop + corridor
				if b - a < 6.0:
					continue
				var count := maxi(1, int(floor((b - a) / _arena.pole_spacing)))
				var tops: Array[Vector3] = []
				for k in count + 1:
					var along := lerpf(a, b, float(k) / float(count))
					var across: float = r + road_half + walk * 0.5
					var pos := Vector3(along, 0.0, across) if along_x else Vector3(across, 0.0, along)
					if _near_pylon(pos, 8.0):
						tops.append(Vector3.INF)  # gap: break the cable here
						continue
					var rot := Basis.IDENTITY if along_x else Basis(Vector3.UP, PI / 2.0)
					poles.append(Transform3D(Basis.IDENTITY, pos + Vector3(0.0, POLE_HEIGHT * 0.5, 0.0)))
					arms.append(Transform3D(rot, pos + Vector3(0.0, POLE_HEIGHT - 0.4, 0.0)))
					tops.append(pos + Vector3(0.0, POLE_HEIGHT - 0.35, 0.0))
				# Three wires between neighbouring poles, sagging in the middle.
				for k in tops.size() - 1:
					if tops[k] == Vector3.INF or tops[k + 1] == Vector3.INF:
						continue
					var side := Vector3(0, 0, 1) if along_x else Vector3(1, 0, 0)
					for w in [-0.9, 0.0, 0.9]:
						var p0: Vector3 = tops[k] + side * w
						var p1: Vector3 = tops[k + 1] + side * w
						for s in CABLE_SEGMENTS:
							var t0 := float(s) / CABLE_SEGMENTS
							var t1 := float(s + 1) / CABLE_SEGMENTS
							verts.append(p0.lerp(p1, t0) - Vector3(0, CABLE_SAG * 4.0 * t0 * (1.0 - t0), 0))
							verts.append(p0.lerp(p1, t1) - Vector3(0, CABLE_SAG * 4.0 * t1 * (1.0 - t1), 0))
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.15
	pole_mesh.bottom_radius = 0.22
	pole_mesh.height = POLE_HEIGHT
	pole_mesh.radial_segments = 6
	pole_mesh.material = _mat(Color(0.28, 0.27, 0.26))
	var arm_mesh := BoxMesh.new()
	arm_mesh.size = Vector3(0.2, 0.2, 2.4)
	arm_mesh.material = _mat(Color(0.2, 0.2, 0.2))
	_multimesh(pole_mesh, poles)
	_multimesh(arm_mesh, arms, false)
	if verts.size() > 0:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		var cable_mesh := ArrayMesh.new()
		cable_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
		var cmat := _mat(Color(0.05, 0.05, 0.05))
		cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		cable_mesh.surface_set_material(0, cmat)
		var cables := MeshInstance3D.new()
		cables.mesh = cable_mesh
		cables.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(cables)


# ------------------------------------------------------ weapon buildings ---

func _build_weapon_buildings(rng: RandomNumberGenerator) -> void:
	var slots: Array[Vector3] = []
	for s in _arena.free_slots:
		if not _near_pylon(s, PYLON_KEEP_OUT * 0.5):
			slots.append(s)
	# Spread them out: shuffle, then skip slots too close to a chosen one.
	for i in range(slots.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := slots[i]
		slots[i] = slots[j]
		slots[j] = tmp
	var chosen: Array[Vector3] = []
	for s in slots:
		if chosen.size() >= _arena.weapon_buildings:
			break
		var ok := true
		for c in chosen:
			if c.distance_to(s) < 40.0:
				ok = false
		if ok:
			chosen.append(s)

	var armour := _mat(Color(0.32, 0.34, 0.3), 0.55, 0.4)
	var dark := _mat(Color(0.15, 0.16, 0.15), 0.5, 0.5)
	var warn := _mat(Color(0.9, 0.6, 0.1), 0.6)
	var glow := _mat(Color(1.0, 0.2, 0.1))
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.15, 0.05)
	glow.emission_energy_multiplier = 2.0
	for pos in chosen:
		var b := Building.new()
		b.size = Vector3(8.0, rng.randf_range(10.0, 15.0), 8.0)
		b.base_material = armour
		b.glow_material = glow
		b.position = pos
		_arena.add_child(b)
		var h := b.size.y
		# Missile pods: two boxes of tube openings on the roof.
		for side in [-1.0, 1.0]:
			var pod := MeshInstance3D.new()
			var pm := BoxMesh.new()
			pm.size = Vector3(2.2, 1.6, 3.4)
			pm.material = dark
			pod.mesh = pm
			b.add_decoration(pod, Vector3(side * 2.2, h + 0.8, -0.6))
			for row in 2:
				for col in 3:
					var tube := MeshInstance3D.new()
					var tm := CylinderMesh.new()
					tm.top_radius = 0.28
					tm.bottom_radius = 0.28
					tm.height = 0.2
					tm.radial_segments = 8
					tm.material = warn
					tube.mesh = tm
					tube.rotation.x = PI / 2.0
					b.add_decoration(tube, Vector3(side * 2.2 + (col - 1) * 0.6, h + 0.45 + row * 0.7, -2.35))
		# Gun turret: drum with a long barrel pointing over the city.
		var drum := MeshInstance3D.new()
		var dm := CylinderMesh.new()
		dm.top_radius = 1.3
		dm.bottom_radius = 1.5
		dm.height = 1.2
		dm.material = dark
		drum.mesh = dm
		b.add_decoration(drum, Vector3(0.0, h + 0.6, 2.2))
		var barrel := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 0.22
		bm.bottom_radius = 0.3
		bm.height = 5.0
		bm.material = dark
		barrel.mesh = bm
		barrel.rotation.x = deg_to_rad(70.0)
		b.add_decoration(barrel, Vector3(0.0, h + 1.5, 4.4))
		# Yellow hazard band around the top.
		var band := MeshInstance3D.new()
		var bnd := BoxMesh.new()
		bnd.size = Vector3(8.2, 0.5, 8.2)
		bnd.material = warn
		band.mesh = bnd
		b.add_decoration(band, Vector3(0.0, h - 0.6, 0.0))
		b.rotation.y = rng.randi_range(0, 3) * PI / 2.0


# -------------------------------------------------------------- barriers ---

func _build_barriers(rng: RandomNumberGenerator) -> void:
	var roads: Array[float] = _arena.road_positions()
	var crossings: Array[Vector3] = []
	for x in roads:
		for z in roads:
			var c := Vector3(x, 0.0, z)
			if Vector2(x, z).length() < _arena.clear_radius * 0.6:
				continue  # keep the central plaza open
			if _near_pylon(c, PYLON_KEEP_OUT):
				continue
			crossings.append(c)
	for i in range(crossings.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := crossings[i]
		crossings[i] = crossings[j]
		crossings[j] = tmp
	crossings = crossings.slice(0, _arena.barrier_crossings)

	var road_half: float = _arena.road_width * 0.5
	var walk: float = _arena.sidewalk_width
	var size := Vector3(6.0, 2.2, 1.2)
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _mat(Color(0.55, 0.53, 0.48), 0.9)
	var stripe := BoxMesh.new()
	stripe.size = Vector3(6.05, 0.35, 1.25)
	stripe.material = _mat(Color(0.9, 0.6, 0.1), 0.6)
	var shape := BoxShape3D.new()
	shape.size = size
	var blocks: Array[Transform3D] = []
	var stripes: Array[Transform3D] = []
	for c in crossings:
		# One block on each corner, standing on the sidewalk corner and turned
		# 45 degrees, like a chicane: the lanes through the crossing stay open.
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var off := road_half + walk * 0.5 + 0.8
				var pos := c + Vector3(sx * off, size.y * 0.5, sz * off)
				var basis := Basis(Vector3.UP, PI / 4.0 * sx * sz)
				blocks.append(Transform3D(basis, pos))
				stripes.append(Transform3D(basis, pos + Vector3(0.0, 0.5, 0.0)))
				var body := StaticBody3D.new()
				body.collision_layer = 1
				var cs := CollisionShape3D.new()
				cs.shape = shape
				body.add_child(cs)
				body.transform = Transform3D(basis, pos)
				add_child(body)
	_multimesh(mesh, blocks)
	_multimesh(stripe, stripes, false)


# ----------------------------------------------------------- train track ---

func _build_train_track() -> void:
	# The strip between the south wall and the first road has no buildings.
	var half: float = _arena.arena_size * 0.5
	var roads: Array[float] = _arena.road_positions()
	var corridor: float = _arena.road_width * 0.5 + _arena.sidewalk_width
	var z := (-half + roads[0] - corridor) * 0.5
	var gauge := 1.6
	var ballast := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(_arena.arena_size, 0.3, 3.6)
	bm.material = _mat(Color(0.35, 0.33, 0.3), 1.0)
	ballast.mesh = bm
	ballast.position = Vector3(0.0, 0.15, z)
	add_child(ballast)
	var rail_mat := _mat(Color(0.55, 0.55, 0.58), 0.3, 0.9)
	for side in [-1.0, 1.0]:
		var rail := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(_arena.arena_size, 0.18, 0.14)
		rm.material = rail_mat
		rail.mesh = rm
		rail.position = Vector3(0.0, 0.48, z + side * gauge * 0.5)
		add_child(rail)
	var sleeper := BoxMesh.new()
	sleeper.size = Vector3(0.35, 0.12, 2.6)
	sleeper.material = _mat(Color(0.3, 0.22, 0.16), 0.9)
	var sleepers: Array[Transform3D] = []
	var x := -half + 0.5
	while x < half:
		sleepers.append(Transform3D(Basis.IDENTITY, Vector3(x, 0.36, z)))
		x += 1.0
	_multimesh(sleeper, sleepers, false)
