class_name PowerPylon
extends StaticBody3D
## A power socket the mech can plug its cable into (press E nearby).

@onready var socket: Marker3D = $Socket
@onready var lamp: MeshInstance3D = $Lamp

var _lamp_material: StandardMaterial3D


func _ready() -> void:
	add_to_group("power_pylon")
	_lamp_material = lamp.get_active_material(0).duplicate()
	lamp.material_override = _lamp_material
	set_in_use(false)


func socket_position() -> Vector3:
	return socket.global_position


## Lamp turns green while the player is drawing power from this pylon.
func set_in_use(in_use: bool) -> void:
	var c := Color(0.2, 1.0, 0.35) if in_use else Color(1.0, 0.55, 0.1)
	_lamp_material.albedo_color = c
	_lamp_material.emission = c
