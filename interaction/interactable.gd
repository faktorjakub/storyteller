class_name Interactable
extends Area3D
## Something the player can look at and use.
##
## Add one as a child of any object, give it a CollisionShape3D that covers the
## part the player should aim at, and connect to [signal interacted] (or extend
## this script, see levels/sample_room/light_switch.gd).
##
## The player's [Interactor] ray finds these by physics layer, so the area
## lives on the "interactable" layer and nothing else.

## Emitted when the player uses this. [param by] is the node that did it,
## normally the [Player].
signal interacted(by: Node3D)

## Physics layer 3, named "interactable" in the project settings.
const PHYSICS_LAYER: int = 1 << 2

## Shown on the HUD while the player is aiming at this, after the key name.
@export var prompt: String = "Use"
## Disabled interactables are ignored by the player and show no prompt.
@export var enabled: bool = true


func _init() -> void:
	# Defaults for a freshly added node; values saved in a scene override them.
	collision_layer = PHYSICS_LAYER
	collision_mask = 0
	monitoring = false


func interact(by: Node3D) -> void:
	if enabled:
		interacted.emit(by)
