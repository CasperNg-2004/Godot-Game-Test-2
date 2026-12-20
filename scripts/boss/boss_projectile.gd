extends Area3D
## Slow homing orb fired by the boss. Built entirely in code, so it needs no
## scene file. Blocking reduces its damage; dodging passes through it.

var damage := 10.0
var building_damage := 40.0
var speed := 30.0
var direction := Vector3.FORWARD
var target: Node3D
var homing := 1.2
var lifetime := 6.0


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1 | 2  # world + player
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 1.0
	shape.shape = sphere
	add_child(shape)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.2, 0.3)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.15, 0.25)
	mat.emission_energy_multiplier = 3.0
	var mesh := SphereMesh.new()
	mesh.radius = 0.9
	mesh.height = 1.8
	mesh.material = mat
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	add_child(visual)

	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()
		return
	if is_instance_valid(target):
		var desired := (target.global_position + Vector3(0.0, 4.5, 0.0) - global_position).normalized()
		direction = direction.slerp(desired, clampf(homing * delta, 0.0, 1.0)).normalized()
	global_position += direction * speed * delta


func _on_body_entered(body: Node3D) -> void:
	if body is Player:
		var player := body as Player
		if player.is_invulnerable():
			return  # dodged through it
		player.take_damage(damage, global_position, self)
	elif body.has_method("receive_hit"):
		body.receive_hit(building_damage)
	queue_free()
