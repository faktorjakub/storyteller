class_name Interactor
extends RayCast3D
## The player's "hand": a ray from the camera that finds the [Interactable]
## being aimed at and uses it when the "interact" action is pressed.
##
## The ray must collide with the world layer as well as the interactable layer,
## otherwise things could be used through walls.

var _focused: Interactable

## The interactable currently aimed at, or null.
var focused: Interactable:
	get:
		return _focused if is_instance_valid(_focused) else null


func _physics_process(_delta: float) -> void:
	var hit := get_collider() as Interactable
	_focused = hit if hit != null and hit.enabled else null


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"interact") and focused != null:
		focused.interact(owner as Node3D)
		get_viewport().set_input_as_handled()
