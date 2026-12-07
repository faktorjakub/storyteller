extends Interactable
## Example interactable: switches a light on and off.

@export var light: Light3D


func _ready() -> void:
	interacted.connect(_on_interacted)
	_update_prompt()


func _on_interacted(_by: Node3D) -> void:
	if light == null:
		return
	light.visible = not light.visible
	_update_prompt()


func _update_prompt() -> void:
	prompt = "Turn light off" if light != null and light.visible else "Turn light on"
