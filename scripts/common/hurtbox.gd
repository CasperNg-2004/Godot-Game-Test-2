class_name Hurtbox
extends Area3D
## A damageable zone. Weapons look for Hurtbox areas and call apply_hit().
## The hit is forwarded to the receiver node (by default the parent), which must
## implement: receive_hit(amount: float, multiplier: float, source: Node) -> float

## Extra damage taken through this zone (e.g. 3.0 for a weak core).
@export var damage_multiplier := 1.0
## Node that actually takes the damage. Empty = parent node.
@export var receiver_path: NodePath

var receiver: Node


func _ready() -> void:
	receiver = get_node(receiver_path) if not receiver_path.is_empty() else get_parent()


## Returns the damage that was actually dealt (used to fill the sync meter).
func apply_hit(amount: float, source: Node) -> float:
	if receiver and receiver.has_method("receive_hit"):
		return receiver.receive_hit(amount, damage_multiplier, source)
	return 0.0
